-- Additive KAWANI V2 upgrade. Run AFTER V1 setup.sql in the SAME KAWANI database.
-- Never run against FLOW. No existing tables/records/accounts are dropped.
begin;
create table if not exists public.k2_state(
 record_id uuid primary key references public.k_records(id) on delete restrict,
 data jsonb not null default '{}'
);
alter table public.k2_state enable row level security;
revoke all on public.k2_state from anon,authenticated;
alter table public.k_submissions add column if not exists review_status text not null default 'New';
alter table public.k_submissions add column if not exists review_note text not null default '';
alter table public.k_submissions add column if not exists reviewed_at timestamptz;
create unique index if not exists k2_repeat_once on public.k_records(owner_id,(data->>'repeat_from')) where kind='tasks' and data ? 'repeat_from';
create unique index if not exists k2_convert_once on public.k_records(owner_id,kind,(data->>'workflow_source')) where data ? 'workflow_source';
-- Expose operational history only to existing authorized record readers.
create or replace function public.k_list_records() returns jsonb language sql stable security definer set search_path=pg_catalog,public as $$
 select coalesce(jsonb_agg(to_jsonb(r)||jsonb_build_object('access',public.k_access(r.id,auth.uid()),'owner_name',coalesce(p.data->>'name','Colleague'),'v2',coalesce(s.data,'{}'::jsonb)) order by r.updated_at desc),'[]'::jsonb)
 from public.k_records r left join public.k_profiles p on p.id=r.owner_id left join public.k2_state s on s.record_id=r.id
 where public.k_access(r.id,auth.uid()) is not null
$$;
-- Prevent stale or legacy clients from rewriting ledger-derived totals and custody.
create or replace function public.k2_guard() returns trigger language plpgsql security definer set search_path=pg_catalog,public as $$
declare s jsonb; k text; v jsonb; reserved numeric; paid numeric;
begin
 if TG_OP='DELETE' then
  if exists(select 1 from public.k_records x where x.owner_id=old.owner_id and (x.data->>'project_id'=old.id::text or x.data->>'workflow_source'=old.id::text or x.data->>'repeat_from'=old.id::text)) then raise exception 'Remove or unlink related records first'; end if;
  return old;
 end if;
 if coalesce(new.data->>'project_id','')<>'' and not exists(select 1 from public.k_records p where p.id::text=new.data->>'project_id' and p.kind='projects' and p.owner_id=new.owner_id) then raise exception 'Choose a project owned by the record owner';end if;
 if TG_OP='UPDATE' then
  if coalesce(old.data->>'workflow_source','')<>coalesce(new.data->>'workflow_source','') or coalesce(old.data->>'repeat_from','')<>coalesce(new.data->>'repeat_from','') then raise exception 'Workflow origin cannot be changed';end if;
  select data into s from public.k2_state where record_id=new.id;
  if found then
   for k,v in select x.key,x.value from jsonb_each(coalesce(s->'protected','{}')) x loop
    if new.data->k is distinct from v then raise exception 'Use the dedicated V2 workflow to change %',k;end if;
   end loop;
   if s->>'ledger'='finance' then
    paid:=coalesce((s->>'opening_paid')::numeric,0)+(select coalesce(sum((x->>'amount')::numeric),0) from jsonb_array_elements(coalesce(s->'payments','[]')) x where x->>'status'='Confirmed');
    reserved:=(select coalesce(sum((x->>'amount')::numeric),0) from jsonb_array_elements(coalesce(s->'payments','[]')) x where x->>'status' in ('Prepared','Released'));
    if paid+reserved>(new.data->>'amount')::numeric then raise exception 'Expected amount is below recorded or reserved payments';end if;
    if new.data->>'status'='Cancelled' and paid+reserved>0 then raise exception 'Clear payment commitments before cancelling';end if;
    if old.data->>'status' is distinct from new.data->>'status' and new.data->>'status'='Liquidated' and coalesce(s->>'liquidated_at','')='' then raise exception 'Use Finalize liquidation after completing the requirements';end if;
   end if;
   if s->>'ledger' in ('stock','property') and coalesce(new.data->>'item_type','Consumable')<>coalesce(old.data->>'item_type','Consumable') then raise exception 'Cannot change item type after movements';end if;
  end if;
 end if;
 return new;
end $$;
drop trigger if exists k2_guard_record on public.k_records;
create trigger k2_guard_record before insert or update or delete on public.k_records for each row execute function public.k2_guard();
create or replace function public.k2_next_move(direction text,status text) returns text language sql immutable set search_path=pg_catalog as $$
 select case when status in ('Returned','Needs clarification') then case when direction='Incoming' then 'Received' else 'Registered' end
 when direction='Incoming' then case status when 'Received' then 'Ready for collection' when 'Ready for collection' then 'Released' when 'Released' then 'Acknowledged' end
 else case status when 'Registered' then 'Collected' when 'Collected' then 'In transit' when 'In transit' then 'Delivered' when 'Delivered' then 'Acknowledged' end end
$$;
-- Each operation is serialized by row lock and consumes the current canonical state.
create or replace function public.k2_apply(p_id uuid,p_op text,p_payload jsonb) returns jsonb
language plpgsql security definer set search_path=pg_catalog,public as $$
declare r public.k_records%rowtype; d jsonb;s jsonb;ev jsonb;evs jsonb;py jsonb;ps jsonb;pt jsonb;protected jsonb;
 u uuid:=auth.uid();actor text;note text;target text;prior numeric;amount numeric;expected numeric;paid numeric;reserved numeric;baseline numeric;q bigint;total bigint;balance bigint;idx integer;dt date;lastdate text;direction text;eventid uuid:=gen_random_uuid();
begin
 if u is null or jsonb_typeof(p_payload)<>'object' or octet_length(p_payload::text)>16000 then raise exception 'Invalid operation';end if;
 select * into r from public.k_records where id=p_id for update;
 if not found or coalesce(public.k_access(p_id,u),'') not in ('owner','edit') then raise exception 'Not authorized';end if;
 d:=r.data;select data into s from public.k2_state where record_id=p_id;s:=coalesce(s,'{}');evs:=coalesce(s->'events','[]');
 if jsonb_array_length(evs)>=500 then raise exception 'Operational history is full';end if;
 note:=left(trim(coalesce(p_payload->>'note','')),2000);select data->>'name' into actor from public.k_profiles where id=u;
 ev:=jsonb_build_object('id',eventid,'op',p_op,'at',now(),'actor',coalesce(actor,'Colleague'),'note',note);
 if p_op in ('payment_add','payment_step','liquidate','reopen_finance') then
  if r.kind<>'liquidation' then raise exception 'Choose a liquidation transaction';end if;
  expected:=(d->>'amount')::numeric;baseline:=coalesce((s->>'opening_paid')::numeric,nullif(d->>'actual','')::numeric,0);ps:=coalesce(s->'payments','[]');
  paid:=baseline+(select coalesce(sum((x->>'amount')::numeric),0) from jsonb_array_elements(ps) x where x->>'status'='Confirmed');
  reserved:=(select coalesce(sum((x->>'amount')::numeric),0) from jsonb_array_elements(ps) x where x->>'status' in ('Prepared','Released'));
  if p_op='reopen_finance' then
   if d->>'status'<>'Liquidated' or note='' then raise exception 'A reopening reason is required';end if;
   d:=jsonb_set(d,'{status}','"For processing"');s:=s-'liquidated_at';
  elsif p_op='liquidate' then
   if d->>'status' in ('Cancelled','Liquidated') or paid<=0 or reserved<>0 or coalesce(d->>'paid_date','')='' then raise exception 'A confirmed payment and no pending checks are required';end if;
   if jsonb_array_length(coalesce(d->'checklist','[]'))=0 or exists(select 1 from jsonb_array_elements(d->'checklist') x where coalesce(x->>'done','false')<>'true') then raise exception 'Complete all documentary requirements first';end if;
   if expected<>paid and note='' then raise exception 'Explain the difference from expected amount';end if;
   d:=jsonb_set(d,'{status}','"Liquidated"');s:=s||jsonb_build_object('liquidated_at',now());
  else
   if d->>'status' in ('Cancelled','Liquidated') then raise exception 'Reopen a liquidated transaction before changing payments';end if;
   if p_op='payment_add' then
    amount:=round((p_payload->>'amount')::numeric,2);dt:=(p_payload->>'date')::date;direction:=p_payload->>'method';
    if amount is null or amount<=0 or amount>10000000000 or paid+reserved+amount>expected or dt is null or coalesce(direction,'') not in ('Check','Cash','ADA','Other') or length(trim(coalesce(p_payload->>'reference','')))=0 then raise exception 'Invalid amount, method, date or reference; check outstanding balance';end if;
    if exists(select 1 from jsonb_array_elements(ps) x where x->>'id'=p_payload->>'payment_id') then raise exception 'Payment already exists';end if;
    py:=jsonb_build_object('id',coalesce(nullif(p_payload->>'payment_id',''),gen_random_uuid()::text),'amount',amount,'method',direction,'reference',left(trim(p_payload->>'reference'),200),'date',dt,'status',case when direction='Check' then 'Prepared' else 'Confirmed' end);
    if direction<>'Check' then py:=py||jsonb_build_object('paid_date',dt);end if;
    ps:=ps||jsonb_build_array(py);ev:=ev||jsonb_build_object('payment',py);
   else
    select ordinality-1,value into idx,py from jsonb_array_elements(ps) with ordinality where value->>'id'=p_payload->>'payment_id';
    if not found then raise exception 'Payment unavailable';end if;
    target:=p_payload->>'status';
    if not coalesce((py->>'status'='Prepared' and target in ('Released','Voided')) or (py->>'status'='Released' and target in ('Confirmed','Voided')) or (py->>'status'='Confirmed' and target='Reversed'),false) then raise exception 'Invalid payment transition';end if;
    if target in ('Voided','Reversed') and note='' then raise exception 'A correction reason is required';end if;
    if target='Released' then dt:=(p_payload->>'date')::date;if dt is null or dt<(py->>'date')::date then raise exception 'Invalid release date';end if;py:=py||jsonb_build_object('release_date',dt);end if;
    if target='Confirmed' then dt:=(p_payload->>'date')::date;if dt is null or dt<(py->>'release_date')::date then raise exception 'Invalid payment date';end if;py:=py||jsonb_build_object('paid_date',dt);end if;
    py:=py||jsonb_build_object('status',target);ps:=jsonb_set(ps,array[idx::text],py);ev:=ev||jsonb_build_object('payment',py);
   end if;
   paid:=baseline+(select coalesce(sum((x->>'amount')::numeric),0) from jsonb_array_elements(ps) x where x->>'status'='Confirmed');
   reserved:=(select coalesce(sum((x->>'amount')::numeric),0) from jsonb_array_elements(ps) x where x->>'status' in ('Prepared','Released'));
   select max(x->>'paid_date') into lastdate from jsonb_array_elements(ps) x where x->>'status'='Confirmed';
   d:=d||jsonb_build_object('actual',paid,'paid_date',coalesce(lastdate,case when baseline>0 then d->>'paid_date' else '' end,''),'status',case when paid>=expected then 'Paid' when reserved>0 then 'For check release' else 'For processing' end);
  end if;
  d:=d||jsonb_build_object('actual',coalesce(nullif(d->>'actual','')::numeric,0),'paid_date',coalesce(d->>'paid_date',''));
  s:=s||jsonb_build_object('ledger','finance','opening_paid',baseline,'payments',ps,'protected',jsonb_build_object('actual',d->'actual','status',d->'status','paid_date',d->'paid_date')||case when d->>'status'='Liquidated' then jsonb_build_object('checklist',d->'checklist','amount',d->'amount') else '{}'::jsonb end);
 elsif p_op='stock_move' then
  if r.kind<>'supplies' or d->>'item_type'='Property' then raise exception 'Choose consumable stock';end if;
  q:=(p_payload->>'quantity')::bigint;direction:=p_payload->>'direction';dt:=(p_payload->>'date')::date;
  if q is null or q<1 or q>1000000000 or coalesce(direction,'') not in ('In','Out') or dt is null or length(trim(coalesce(p_payload->>'person','')))=0 then raise exception 'Invalid stock entry';end if;
  balance:=coalesce((s->>'stock_balance')::bigint,nullif(d->>'quantity','')::bigint,0)+case when direction='In' then q else -q end;
  if balance<0 or balance>1000000000 then raise exception 'Insufficient stock or invalid balance';end if;
  s:=s||jsonb_build_object('ledger','stock','opening_stock',coalesce((s->>'opening_stock')::bigint,nullif(d->>'quantity','')::bigint,0),'stock_balance',balance,'protected',jsonb_build_object('quantity',balance));
  d:=d||jsonb_build_object('quantity',balance,'status',case when balance<=coalesce(nullif(d->>'reorder','')::bigint,0) then 'Low stock' else 'Available' end);
  s:=jsonb_set(s,'{protected,status}',d->'status');ev:=ev||jsonb_build_object('direction',direction,'quantity',q,'balance',balance,'date',dt,'person',left(p_payload->>'person',200),'reference',left(coalesce(p_payload->>'reference',''),200));
 elsif p_op='custody' then
  dt:=(p_payload->>'date')::date;
  if r.kind<>'supplies' or coalesce(d->>'item_type','')<>'Property' or coalesce(nullif(d->>'quantity','')::bigint,0)<>1 or dt is null or length(trim(coalesce(p_payload->>'person','')))=0 or length(trim(coalesce(p_payload->>'condition','')))=0 or coalesce(p_payload->>'direction','') not in ('Assign','Transfer','Return') then raise exception 'Individual property and custodian/condition required';end if;
  d:=d||jsonb_build_object('person',left(p_payload->>'person',200),'status',case when p_payload->>'direction'='Return' then 'Available' else 'Issued' end);
  s:=s||jsonb_build_object('ledger','property','custodian',d->>'person','condition',left(p_payload->>'condition',200),'protected',jsonb_build_object('person',d->'person','quantity',1,'status',d->'status'));
  ev:=ev||jsonb_build_object('direction',p_payload->>'direction','person',d->>'person','condition',s->>'condition','date',dt);
 elsif p_op='move' then
  if r.kind<>'liaison' then raise exception 'Choose liaison record';end if;
  target:=p_payload->>'status';direction:=d->>'direction';total:=(d->>'quantity')::bigint;
  if target is null or not (coalesce(target=public.k2_next_move(direction,d->>'status'),false) or (target in ('Returned','Needs clarification') and d->>'status' not in ('Returned','Needs clarification') and (d->>'status'<>'Acknowledged' or target='Returned')) ) then raise exception 'Invalid movement stage';end if;
  prior:=case when s->>'partial_target'=target then coalesce((s->>'partial_qty')::numeric,0) else 0 end;
  q:=case when coalesce(p_payload->>'quantity','')='remaining' then total-prior else (p_payload->>'quantity')::bigint end;
  if q is null or q<=0 or q>total-prior then raise exception 'Quantity exceeds remaining documents';end if;
  if coalesce((s->>'partial_qty')::numeric,0)>0 and s->>'partial_target'<>target then raise exception 'Finish current partial stage first';end if;if target in ('Returned','Needs clarification') and (note='' or q<>total-prior) then raise exception 'Enter correction reason and move all remaining documents';end if;
  if q+prior=total or target in ('Returned','Needs clarification') then d:=d||jsonb_build_object('status',target,'event_note',note);s:=s||jsonb_build_object('partial_target','','partial_qty',0);
  else s:=s||jsonb_build_object('partial_target',target,'partial_qty',prior+q);end if;
  s:=s||jsonb_build_object('ledger','movement','protected',jsonb_build_object('status',d->'status','quantity',total,'direction',direction));
  ev:=ev||jsonb_build_object('status',target,'quantity',q,'total',total,'remaining',total-prior-q,'batch',left(coalesce(p_payload->>'batch',''),120),'recipient',left(coalesce(p_payload->>'recipient',''),200));
 elsif p_op='checklist' then
  if r.kind='liquidation' and d->>'status'='Liquidated' then raise exception 'Reopen liquidation before modifying requirements';end if;
  idx:=(p_payload->>'index')::integer;
  if idx is null or idx<0 or idx>=jsonb_array_length(coalesce(d->'checklist','[]')) or jsonb_typeof(p_payload->'done')<>'boolean' then raise exception 'Invalid checklist item';end if;
  d:=jsonb_set(d,array['checklist',idx::text,'done'],p_payload->'done');ev:=ev||jsonb_build_object('item',d->'checklist'->idx->>'text','done',p_payload->'done');
 else raise exception 'Unknown workflow';end if;
 s:=s||jsonb_build_object('events',evs||jsonb_build_array(ev));
 insert into public.k2_state(record_id,data) values(p_id,s) on conflict(record_id) do update set data=excluded.data;
 perform public.k_save_record(p_id,r.kind,d);
 return s;
end $$;
create or replace function public.k2_batch_move(p_ids uuid[],p_status text,p_note text,p_recipient text) returns uuid
language plpgsql security definer set search_path=pg_catalog,public as $$
declare id uuid;batch uuid:=gen_random_uuid();begin
 if auth.uid() is null or coalesce(cardinality(p_ids),0) not between 1 and 100 or cardinality(p_ids)<>(select count(distinct x) from unnest(p_ids) x) then raise exception 'Select 1–100 unique documents';end if;
 -- Deterministic locking order and atomic transaction: any failure rolls back all.
 for id in select x from unnest(p_ids) x order by x loop
  perform public.k2_apply(id,'move',jsonb_build_object('status',p_status,'quantity','remaining','note',p_note,'recipient',p_recipient,'batch',batch));
 end loop;return batch;end $$;
create or replace function public.k2_complete_task(p_id uuid) returns uuid language plpgsql security definer set search_path=pg_catalog,public as $$
declare r public.k_records%rowtype;d jsonb;repeat text;due date;child uuid;steps jsonb;begin
 select * into r from public.k_records where id=p_id for update;
 if not found or r.kind<>'tasks' or coalesce(public.k_access(p_id,auth.uid()),'') not in ('owner','edit') then raise exception 'Not authorized';end if;
 d:=r.data;repeat:=coalesce(d->>'repeat','None');
 if d->>'status'='Done' then return null;end if;
 perform public.k_save_record(r.id,'tasks',d||jsonb_build_object('status','Done'));
 if repeat in ('Daily','Weekly','Monthly') then
  select id into child from public.k_records where owner_id=r.owner_id and kind='tasks' and data->>'repeat_from'=r.id::text;
  if child is not null then return child;end if;
  due:=coalesce(nullif(d->>'date','')::date,(now() at time zone 'Asia/Manila')::date);
  due:=case repeat when 'Daily' then due+1 when 'Weekly' then due+7 else (due+interval '1 month')::date end;
  select coalesce(jsonb_agg(x||jsonb_build_object('done',false)),'[]') into steps from jsonb_array_elements(coalesce(d->'checklist','[]')) x;
  child:=gen_random_uuid();d:=(d-'source_key'-'workflow_source'-'repeat_from')||jsonb_build_object('date',due,'status','To do','checklist',steps,'repeat_from',r.id);
  insert into public.k_records(id,owner_id,kind,data) values(child,r.owner_id,'tasks',d);
  -- Repeat records stay private unless the owner shares them separately.
  return child;
 end if;return null;end $$;
create or replace function public.k2_convert(p_source uuid,p_kind text,p_id uuid,p_data jsonb) returns uuid
language plpgsql security definer set search_path=pg_catalog,public as $$
declare r public.k_records%rowtype;existing uuid;begin
 select * into r from public.k_records where id=p_source and owner_id=auth.uid() for update;
 if not found or not ((r.kind='requests' and p_kind='tasks') or (r.kind='procurement' and p_kind='liquidation') or (r.kind='activities' and p_kind='journal') or (r.kind='documents' and p_kind='tasks') or (r.kind='claims' and p_kind='liquidation')) then raise exception 'Conversion not authorized';end if;
 if r.kind='activities' and r.data->>'status'<>'Completed' then raise exception 'Complete activity first';end if;
 select id into existing from public.k_records where owner_id=r.owner_id and kind=p_kind and data->>'workflow_source'=r.id::text;
 if existing is not null then return existing;end if;
 perform public.k_save_record(p_id,p_kind,p_data||jsonb_build_object('workflow_source',p_source));return p_id;
end $$;
create or replace function public.k2_review(p_id uuid,p_status text,p_note text) returns void language plpgsql security definer set search_path=pg_catalog,public as $$
begin
 if coalesce(p_status,'') not in ('New','Reviewed','Accepted','Needs correction') then raise exception 'Invalid review status';end if;
 update public.k_submissions s set review_status=p_status,review_note=left(coalesce(p_note,''),2000),reviewed_at=now() where s.id=p_id and exists(select 1 from public.k_links_table l where l.id=s.link_id and l.owner_id=auth.uid());
 if not found then raise exception 'Not authorized';end if;
end $$;
create or replace function public.k2_promote_submission(p_id uuid,p_kind text) returns uuid language plpgsql security definer set search_path=pg_catalog,public as $$
declare s public.k_submissions%rowtype;l public.k_links_table%rowtype;rid uuid;d jsonb;
begin
 select s0.* into s from public.k_submissions s0 join public.k_links_table l0 on l0.id=s0.link_id where s0.id=p_id and l0.owner_id=auth.uid() for update of s0;
 if not found or coalesce(p_kind,'') not in ('requests','documents','tasks') then raise exception 'Not authorized';end if;
 if s.record_id is not null then return s.record_id;end if;
 rid:=gen_random_uuid();select * into l from public.k_links_table where id=s.link_id;
 d:=jsonb_build_object('title',left(coalesce(nullif(s.payload->>'title',''),l.title)||' — '||coalesce(s.payload->>'person','Guest'),500),'date',(now() at time zone 'Asia/Manila')::date,'person',coalesce(s.payload->>'person','Guest'),'notes',left(coalesce(s.payload->>'notes','')||E'\n'||coalesce((s.payload->'responses')::text,''),10000),'status',case p_kind when 'tasks' then 'To do' when 'requests' then 'Open' else 'Received' end);
 if p_kind='documents' then d:=d||jsonb_build_object('direction','Incoming','origin',coalesce(s.payload->>'origin','Shared link'),'destination','Office','quantity',1);end if;
 if p_kind='tasks' then d:=d||jsonb_build_object('priority','Normal','checklist','[]'::jsonb);end if;
 insert into public.k_records(id,owner_id,kind,data) values(rid,l.owner_id,p_kind,d);update public.k_submissions set record_id=rid where id=p_id;return rid;
end $$;
create or replace function public.k2_guest_receipt(p_token uuid,p_code text,p_receipt uuid) returns jsonb language plpgsql stable security definer set search_path=pg_catalog,public as $$
declare l public.k_links_table%rowtype;s public.k_submissions%rowtype;r public.k_records%rowtype;begin
 select * into l from public.k_links_table where token=p_token and active;
 if not found or (l.code_hash is not null and coalesce(encode(sha256(convert_to(l.token::text||':'||lower(trim(p_code)),'UTF8')),'hex'),'')<>l.code_hash) then raise exception 'Link unavailable or incorrect code';end if;
 select * into s from public.k_submissions where id=p_receipt and link_id=l.id;if not found then raise exception 'Receipt not found';end if;
 select * into r from public.k_records where id=s.record_id;
 return jsonb_build_object('status',coalesce(r.data->>'status',s.review_status),'submitted',s.created_at,'updated',coalesce(r.updated_at,s.reviewed_at,s.created_at),'review',s.review_status,'review_note',s.review_note);
end $$;
-- Limit grants to the actual API surfaces.
revoke all on function public.k2_guard(),public.k2_next_move(text,text),public.k2_apply(uuid,text,jsonb),public.k2_batch_move(uuid[],text,text,text),public.k2_complete_task(uuid),public.k2_convert(uuid,text,uuid,jsonb),public.k2_review(uuid,text,text),public.k2_promote_submission(uuid,text),public.k2_guest_receipt(uuid,text,uuid) from public,anon,authenticated;
grant execute on function public.k2_apply(uuid,text,jsonb),public.k2_batch_move(uuid[],text,text,text),public.k2_complete_task(uuid),public.k2_convert(uuid,text,uuid,jsonb),public.k2_review(uuid,text,text),public.k2_promote_submission(uuid,text) to authenticated;
grant execute on function public.k2_guest_receipt(uuid,text,uuid) to anon,authenticated;
create or replace function public.k_guest_link(p_token uuid,p_code text) returns jsonb language plpgsql stable security definer set search_path=pg_catalog,public as $$declare l public.k_links_table%rowtype;begin select * into l from public.k_links_table where token=p_token and active;if not found then raise exception 'Link is closed or unavailable';end if;if l.code_hash is not null and coalesce(encode(sha256(convert_to(l.token::text||':'||lower(trim(p_code)),'UTF8')),'hex'),'')<>l.code_hash then return jsonb_build_object('locked',true,'title',l.title);end if;return jsonb_build_object('locked',false,'title',l.title,'kind',l.kind,'config',l.config-'group_id'-'roster');end $$;
create or replace function public.k_guest_submit(p_token uuid,p_code text,p_payload jsonb) returns uuid language plpgsql security definer set search_path=pg_catalog,public as $$declare l public.k_links_table%rowtype; sid uuid;rid uuid;d jsonb; gid uuid;begin
 select * into l from public.k_links_table where token=p_token and active for update;if not found or l.kind='card' then raise exception 'Link unavailable';end if;
 if l.code_hash is not null and coalesce(encode(sha256(convert_to(l.token::text||':'||lower(trim(p_code)),'UTF8')),'hex'),'')<>l.code_hash then raise exception 'Incorrect code';end if;
 if coalesce(l.config->>'deadline','')<>'' and (now() at time zone 'Asia/Manila')::date>(l.config->>'deadline')::date then raise exception 'Submission deadline has passed';end if;
 if jsonb_typeof(p_payload)<>'object' or octet_length(p_payload::text)>750000 or length(trim(coalesce(p_payload->>'person',''))) not between 1 and 120 then raise exception 'Invalid submission';end if;
 if (select count(*) from public.k_submissions where link_id=l.id and created_at>now()-interval '1 hour')>=100 then raise exception 'This link has reached its hourly submission limit';end if;
 if l.kind='form' and (length(trim(coalesce(p_payload->>'title',''))) not between 1 and 500 or (coalesce(l.config->>'photo_required','false')='true' and (coalesce(p_payload->>'proof','') !~ '^data:image/jpeg;base64,[A-Za-z0-9+/]+={0,2}$' or length(p_payload->>'proof')>700000))) then raise exception 'Complete the required submission fields';end if;
 if l.kind='checklist' and (jsonb_typeof(p_payload->'items') is distinct from 'array' or jsonb_array_length(p_payload->'items')<>jsonb_array_length(l.config->'items')) then raise exception 'Invalid checklist response';end if;
 if l.kind='checklist' and exists(select 1 from jsonb_array_elements(p_payload->'items') with ordinality x(v,i) where x.v->>'text' is distinct from l.config->'items'->>((x.i-1)::integer) or jsonb_typeof(x.v->'done') is distinct from 'boolean') then raise exception 'Invalid checklist items';end if;
 if l.kind='form' and coalesce(l.config->>'variant','') in ('attendance','survey','file','monitoring') then
  if length(trim(coalesce(p_payload->>'origin',''))) not between 1 and 200 then raise exception 'School / office required';end if;
  if l.config->>'variant'='file' and (jsonb_typeof(p_payload->'attachment') is distinct from 'object' or length(coalesce(p_payload->'attachment'->>'base64','')) not between 1 and 560000 or coalesce(p_payload->'attachment'->>'base64','') !~ '^[A-Za-z0-9+/]+={0,2}$' or length(trim(coalesce(p_payload->'attachment'->>'name',''))) not between 1 and 200) then raise exception 'Upload an attachment (400 KB maximum)';end if;
  if l.config->>'variant' in ('survey','monitoring') and (jsonb_typeof(p_payload->'responses') is distinct from 'array' or jsonb_array_length(p_payload->'responses')<>jsonb_array_length(coalesce(l.config->'questions','[]')) or exists(select 1 from jsonb_array_elements(p_payload->'responses') x where length(trim(coalesce(x->>'answer',''))) not between 1 and 2000)) then raise exception 'Answer all required questions';end if;
  if l.config->>'variant' in ('survey','monitoring') and exists(select 1 from jsonb_array_elements(p_payload->'responses') with ordinality x(v,i) where x.v->>'question' is distinct from l.config->'questions'->>((x.i-1)::integer)) then raise exception 'Questions changed; reload the form';end if;
 end if;
 if l.kind='dropoff' then
 if length(trim(coalesce(p_payload->>'title',''))) not between 1 and 500 or length(trim(coalesce(p_payload->>'origin',''))) not between 1 and 200 or coalesce(nullif(p_payload->>'quantity','')::integer,0) not between 1 and 100000 or coalesce(p_payload->>'proof','') !~ '^data:image/jpeg;base64,[A-Za-z0-9+/]+={0,2}$' or length(p_payload->>'proof')>700000 then raise exception 'Name, school, document, quantity and photo proof required';end if;
 rid:=gen_random_uuid();d:=jsonb_build_object('title',p_payload->>'title','person',p_payload->>'person','origin',p_payload->>'origin','destination',coalesce(l.config->>'destination','District office'),'quantity',(p_payload->>'quantity')::integer,'proof',p_payload->>'proof','notes',left(coalesce(p_payload->>'notes',''),2000),'date',(now() at time zone 'Asia/Manila')::date,'direction','Outgoing','status','Registered','history',jsonb_build_array(jsonb_build_object('status','Registered','at',now(),'actor',p_payload->>'person','note','Guest registration')));
 insert into public.k_records(id,owner_id,kind,data) values(rid,l.owner_id,'liaison',d);
 if coalesce(l.config->>'group_id','')<>'' then gid:=(l.config->>'group_id')::uuid;if exists(select 1 from public.k_members where k_members.group_id=gid and user_id=l.owner_id) then insert into public.k_shares(record_id,group_id,permission) values(rid,gid,'view');end if;end if;
 end if;
 insert into public.k_submissions(link_id,record_id,payload) values(l.id,rid,p_payload) returning id into sid;return sid;
end $$;

commit;
