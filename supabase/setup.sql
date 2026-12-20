-- KAWANI v1.0: run ONLY in a dedicated new Supabase project.
begin;
create table if not exists public.k_profiles(id uuid primary key references auth.users(id) on delete cascade, data jsonb not null default '{}');
create table if not exists public.k_records(id uuid primary key, owner_id uuid not null references auth.users(id) on delete cascade, kind text not null, data jsonb not null, created_at timestamptz not null default now(), updated_at timestamptz not null default now());
create index if not exists k_records_owner_kind on public.k_records(owner_id,kind);
create unique index if not exists k_records_import_key on public.k_records(owner_id,(data->>'source_key')) where data ? 'source_key';
create table if not exists public.k_groups_table(id uuid primary key default gen_random_uuid(),owner_id uuid not null references auth.users(id) on delete cascade,name text not null,type text not null check(type in ('School','District')),created_at timestamptz default now());
create table if not exists public.k_members(group_id uuid references public.k_groups_table(id) on delete cascade,user_id uuid references auth.users(id) on delete cascade,primary key(group_id,user_id));
create table if not exists public.k_shares(id uuid primary key default gen_random_uuid(),record_id uuid not null references public.k_records(id) on delete cascade,user_id uuid references auth.users(id) on delete cascade,group_id uuid references public.k_groups_table(id) on delete cascade,permission text not null check(permission in ('view','comment','edit')),check((user_id is null)<>(group_id is null)));
create unique index if not exists k_shares_person on public.k_shares(record_id,user_id) where user_id is not null;
create unique index if not exists k_shares_group on public.k_shares(record_id,group_id) where group_id is not null;
create table if not exists public.k_comments(id uuid primary key default gen_random_uuid(),record_id uuid not null references public.k_records(id) on delete cascade,author_id uuid references auth.users(id) on delete set null,body text not null,created_at timestamptz not null default now());
create table if not exists public.k_audit(id bigint generated always as identity primary key,record_id uuid,owner_id uuid not null,actor_id uuid,action text not null,created_at timestamptz not null default now());
create table if not exists public.k_links_table(id uuid primary key,owner_id uuid not null references auth.users(id) on delete cascade,token uuid not null unique default gen_random_uuid(),title text not null,kind text not null check(kind in ('dropoff','checklist','form','card')),code_hash text,config jsonb not null default '{}',active boolean not null default true,created_at timestamptz not null default now());
create table if not exists public.k_submissions(id uuid primary key default gen_random_uuid(),link_id uuid not null references public.k_links_table(id) on delete cascade,record_id uuid references public.k_records(id) on delete set null,payload jsonb not null,created_at timestamptz not null default now());
create table if not exists public.k_import_admins(user_id uuid primary key references auth.users(id) on delete cascade);
-- No tenant data is directly accessible, apart from the user's own profile.
do $$ declare t text; begin foreach t in array array['k_profiles','k_records','k_groups_table','k_members','k_shares','k_comments','k_audit','k_links_table','k_submissions','k_import_admins'] loop execute format('alter table public.%I enable row level security',t);execute format('revoke all on public.%I from anon, authenticated',t);end loop;end $$;
grant select,insert,update on public.k_profiles to authenticated;
drop policy if exists k_profile_self on public.k_profiles;
create policy k_profile_self on public.k_profiles for all to authenticated using(id=auth.uid()) with check(id=auth.uid() and octet_length(data::text)<800000);
-- Functions use fixed search paths and explicit auth checks. No self-assigned job title grants access.
create or replace function public.k_access(p_id uuid,p_user uuid) returns text language sql stable security definer set search_path=pg_catalog,public as $$
 select case when r.owner_id=p_user then 'owner' else
 (select s.permission from public.k_shares s where s.record_id=r.id and (s.user_id=p_user or exists(select 1 from public.k_members m where m.group_id=s.group_id and m.user_id=p_user)) order by case s.permission when 'edit' then 3 when 'comment' then 2 else 1 end desc limit 1) end
 from public.k_records r where r.id=p_id and p_user is not null
$$;
create or replace function public.k_is_kind(k text) returns boolean language sql immutable set search_path=pg_catalog as $$
 select k=any(array['tasks','calendar','funds','allocations','liquidation','procurement','checks','claims','documents','liaison','requests','personnel','supplies','projects','journal','partners','activities','reports','ideas','notes','files','templates'])
$$;
create or replace function public.k_list_records() returns jsonb language sql stable security definer set search_path=pg_catalog,public as $$
 select coalesce(jsonb_agg(to_jsonb(r)||jsonb_build_object('access',public.k_access(r.id,auth.uid()),'owner_name',coalesce(p.data->>'name','Colleague')) order by r.updated_at desc),'[]'::jsonb) from public.k_records r left join public.k_profiles p on p.id=r.owner_id where public.k_access(r.id,auth.uid()) is not null
$$;
create or replace function public.k_check_budget(p_id uuid,p_owner uuid,p_kind text,p_data jsonb) returns void language plpgsql security definer set search_path=pg_catalog,public as $$
declare a numeric; b numeric; c numeric; f public.k_records%rowtype; prev public.k_records%rowtype;
begin
 if p_kind not in ('funds','allocations','liquidation') then return;end if;
 if coalesce(p_data->>'status','')='' then raise exception 'Status is required';end if;
 a:=coalesce(nullif(p_data->>'amount','')::numeric,0);b:=coalesce(nullif(p_data->>'actual','')::numeric,0);
 if a<=0 or a>10000000000 or b<0 or b>10000000000 then raise exception 'Invalid amount';end if;
 perform pg_advisory_xact_lock(hashtextextended(p_owner::text,0));
 select * into prev from public.k_records where id=p_id;
 if p_kind='funds' then
 select coalesce(sum((data->>'amount')::numeric),0) into c from public.k_records where owner_id=p_owner and kind='allocations' and data->>'fund_id'=p_id::text;
 if c>a then raise exception 'Fund would be smaller than its allocations';end if;
 elsif p_kind='allocations' then
 select * into f from public.k_records where id=(p_data->>'fund_id')::uuid and owner_id=p_owner and kind='funds';
 if not found then raise exception 'Fund does not belong to record owner';end if;
 select coalesce(sum((data->>'amount')::numeric),0) into c from public.k_records where owner_id=p_owner and kind='allocations' and data->>'fund_id'=f.id::text and id<>p_id;
 if c+a>(f.data->>'amount')::numeric then raise exception 'Allocation exceeds fund';end if;
 select coalesce(sum(greatest((data->>'amount')::numeric,coalesce(nullif(data->>'actual','')::numeric,0))),0) into c from public.k_records where owner_id=p_owner and kind='liquidation' and data->>'allocation_id'=p_id::text and data->>'status'<>'Cancelled';
 if c>a then raise exception 'Allocation is below commitments';end if;
 elsif p_kind='liquidation' then
 select * into f from public.k_records where id=(p_data->>'allocation_id')::uuid and owner_id=p_owner and kind='allocations';
 if not found then raise exception 'Allocation does not belong to record owner';end if;
 select coalesce(sum(greatest((data->>'amount')::numeric,coalesce(nullif(data->>'actual','')::numeric,0))),0) into c from public.k_records where owner_id=p_owner and kind='liquidation' and data->>'allocation_id'=f.id::text and id<>p_id and data->>'status'<>'Cancelled';
 if p_data->>'status'='Cancelled' and b>0 then raise exception 'Correct the recorded payment before cancelling';end if;
 if p_data->>'status'<>'Cancelled' and c+greatest(a,b)>(f.data->>'amount')::numeric then raise exception 'Transaction exceeds allocation';end if;
 if p_data->>'status' in ('Paid','Liquidated') and (b<=0 or coalesce(p_data->>'paid_date','')='') then raise exception 'Payment amount and date are required';end if;
 if p_data->>'status'='Released' and (coalesce(p_data->>'check_no','')='' or coalesce(p_data->>'release_date','')='') then raise exception 'Enter release date and check reference';end if;
 end if;
end $$;
create or replace function public.k_save_record(p_id uuid,p_kind text,p_data jsonb) returns jsonb language plpgsql security definer set search_path=pg_catalog,public as $$
declare r public.k_records%rowtype; u uuid:=auth.uid(); owner uuid; rights text; history jsonb; actor text; old_status text;
begin
 if u is null or not public.k_is_kind(p_kind) or jsonb_typeof(p_data)<>'object' or octet_length(p_data::text)>1600000 or length(trim(coalesce(p_data->>'title','')))=0 or length(p_data->>'title')>500 then raise exception 'Invalid record';end if;
 select * into r from public.k_records where id=p_id for update;
 if found then rights:=public.k_access(p_id,u);if rights is null or rights not in ('owner','edit') or r.kind<>p_kind then raise exception 'Not authorized';end if;owner:=r.owner_id;old_status:=r.data->>'status';if r.data ? 'source_key' then p_data:=jsonb_set(p_data,'{source_key}',r.data->'source_key');else p_data:=p_data-'source_key';end if;
 else owner:=u;p_data:=p_data-'source_key';end if;
 if p_kind='liaison' then
  if coalesce(p_data->>'direction','') not in ('Incoming','Outgoing') or coalesce(p_data->>'status','') not in ('Registered','Collected','In transit','Delivered','Received','Ready for collection','Released','Acknowledged','Returned','Needs clarification') then raise exception 'Invalid document state';end if;
  if coalesce(nullif(p_data->>'quantity','')::integer,0)<1 then raise exception 'Enter the document quantity';end if;
  if p_data->>'direction'='Outgoing' and p_data->>'status'='Registered' and coalesce(p_data->>'proof','') !~ '^data:image/jpeg;base64,[A-Za-z0-9+/]+={0,2}$' then raise exception 'Photo proof is required';end if;
  if length(coalesce(p_data->>'proof',''))>700000 then raise exception 'Photo too large';end if;
  history:=coalesce(r.data->'history','[]'::jsonb);
  if old_status is distinct from p_data->>'status' then select coalesce(data->>'name','Colleague') into actor from public.k_profiles where id=u; history:=history||jsonb_build_array(jsonb_build_object('status',p_data->>'status','at',now(),'actor',coalesce(actor,'Colleague'),'note',left(coalesce(p_data->>'event_note',''),500)));end if;
  p_data:=jsonb_set(p_data-'event_note','{history}',history);
 end if;
 perform public.k_check_budget(p_id,owner,p_kind,p_data);
 insert into public.k_records(id,owner_id,kind,data) values(p_id,owner,p_kind,p_data) on conflict(id) do update set data=excluded.data,updated_at=now() where k_records.owner_id=owner and k_records.kind=p_kind returning * into r;
 if not found then raise exception 'Not authorized';end if;
 insert into public.k_audit(record_id,owner_id,actor_id,action) values(p_id,owner,u,'save');
 return to_jsonb(r)||jsonb_build_object('access',case when owner=u then 'owner' else 'edit' end);
end $$;
create or replace function public.k_delete_record(p_id uuid) returns void language plpgsql security definer set search_path=pg_catalog,public as $$
declare r public.k_records%rowtype;begin select * into r from public.k_records where id=p_id and owner_id=auth.uid() for update;if not found then raise exception 'Not authorized';end if;perform pg_advisory_xact_lock(hashtextextended(r.owner_id::text,0));if exists(select 1 from public.k_records where owner_id=r.owner_id and (data->>'fund_id'=p_id::text or data->>'allocation_id'=p_id::text)) then raise exception 'Remove or move linked records first';end if;insert into public.k_audit(record_id,owner_id,actor_id,action) values(p_id,r.owner_id,auth.uid(),'delete');delete from public.k_records where id=p_id;end $$;
create or replace function public.k_list_comments(p_id uuid) returns jsonb language sql stable security definer set search_path=pg_catalog,public as $$
 select coalesce(jsonb_agg(jsonb_build_object('id',c.id,'body',c.body,'author',coalesce(p.data->>'name','Colleague'),'created_at',c.created_at) order by c.created_at),'[]'::jsonb) from public.k_comments c left join public.k_profiles p on p.id=c.author_id where c.record_id=p_id and public.k_access(p_id,auth.uid()) is not null
$$;
create or replace function public.k_comment(p_id uuid,p_body text) returns void language plpgsql security definer set search_path=pg_catalog,public as $$begin if coalesce(public.k_access(p_id,auth.uid()),'') not in ('owner','comment','edit') or length(trim(coalesce(p_body,''))) not between 1 and 2000 then raise exception 'Not authorized or invalid comment';end if;insert into public.k_comments(record_id,author_id,body) values(p_id,auth.uid(),p_body);end $$;
create or replace function public.k_groups() returns jsonb language sql stable security definer set search_path=pg_catalog,public as $$select coalesce(jsonb_agg(jsonb_build_object('id',g.id,'name',g.name,'type',g.type,'role',case when g.owner_id=auth.uid() then 'owner' else 'member' end) order by g.created_at),'[]'::jsonb) from public.k_groups_table g join public.k_members m on m.group_id=g.id and m.user_id=auth.uid()$$;
create or replace function public.k_create_group(p_name text,p_type text) returns uuid language plpgsql security definer set search_path=pg_catalog,public as $$declare gid uuid;begin if auth.uid() is null or length(trim(coalesce(p_name,''))) not between 1 and 120 or p_type not in ('School','District') then raise exception 'Invalid workspace';end if;insert into public.k_groups_table(owner_id,name,type) values(auth.uid(),p_name,p_type) returning id into gid;insert into public.k_members values(gid,auth.uid());return gid;end $$;
create or replace function public.k_invite_group(p_id uuid,p_email text) returns void language plpgsql security definer set search_path=pg_catalog,public as $$declare target uuid;begin if not exists(select 1 from public.k_groups_table where id=p_id and owner_id=auth.uid()) then raise exception 'Not authorized';end if;select id into target from auth.users where lower(email)=lower(trim(p_email)) and email_confirmed_at is not null;if target is null then raise exception 'No verified account exists for that email';end if;insert into public.k_members values(p_id,target) on conflict do nothing;end $$;
create or replace function public.k_group_members(p_id uuid) returns jsonb language sql stable security definer set search_path=pg_catalog,public as $$select coalesce(jsonb_agg(jsonb_build_object('id',m.user_id,'name',coalesce(p.data->>'name','Colleague'),'role',case when g.owner_id=m.user_id then 'owner' else 'member' end,'email',case when g.owner_id=auth.uid() then u.email else null end)),'[]'::jsonb) from public.k_members m join public.k_groups_table g on g.id=m.group_id left join public.k_profiles p on p.id=m.user_id left join auth.users u on u.id=m.user_id where m.group_id=p_id and exists(select 1 from public.k_members x where x.group_id=p_id and x.user_id=auth.uid())$$;
create or replace function public.k_remove_member(p_group uuid,p_member uuid) returns void language plpgsql security definer set search_path=pg_catalog,public as $$declare owner uuid;begin select owner_id into owner from public.k_groups_table where id=p_group;if owner is null or p_member=owner or (auth.uid()<>owner and auth.uid()<>p_member) or auth.uid() is null then raise exception 'Not authorized';end if;delete from public.k_members where group_id=p_group and user_id=p_member;end $$;
create or replace function public.k_share_record(p_id uuid,p_email text,p_perm text,p_group uuid) returns void language plpgsql security definer set search_path=pg_catalog,public as $$declare target uuid;begin if coalesce(public.k_access(p_id,auth.uid()),'')<>'owner' or p_perm not in ('view','comment','edit') then raise exception 'Not authorized';end if;
 if p_group is not null then if not exists(select 1 from public.k_members where group_id=p_group and user_id=auth.uid()) then raise exception 'Not a workspace member';end if;insert into public.k_shares(record_id,group_id,permission) values(p_id,p_group,p_perm) on conflict(record_id,group_id) where group_id is not null do update set permission=excluded.permission;
 else select id into target from auth.users where lower(email)=lower(trim(p_email)) and email_confirmed_at is not null;if target is null or target=auth.uid() then raise exception 'Enter another verified user email';end if;insert into public.k_shares(record_id,user_id,permission) values(p_id,target,p_perm) on conflict(record_id,user_id) where user_id is not null do update set permission=excluded.permission;end if;
 insert into public.k_audit(record_id,owner_id,actor_id,action) values(p_id,auth.uid(),auth.uid(),'share');end $$;
create or replace function public.k_record_shares(p_id uuid) returns jsonb language sql stable security definer set search_path=pg_catalog,public as $$select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'label',coalesce(g.name,u.email,'Colleague'),'permission',s.permission)),'[]'::jsonb) from public.k_shares s left join public.k_groups_table g on g.id=s.group_id left join auth.users u on u.id=s.user_id where s.record_id=p_id and public.k_access(p_id,auth.uid())='owner'$$;
create or replace function public.k_revoke_share(p_record uuid,p_share uuid) returns void language plpgsql security definer set search_path=pg_catalog,public as $$begin if coalesce(public.k_access(p_record,auth.uid()),'')<>'owner' then raise exception 'Not authorized';end if;delete from public.k_shares where id=p_share and record_id=p_record;end $$;
create or replace function public.k_links() returns jsonb language sql stable security definer set search_path=pg_catalog,public as $$select coalesce(jsonb_agg(jsonb_build_object('id',l.id,'title',l.title,'kind',l.kind,'token',l.token,'active',l.active,'config',l.config,'has_code',l.code_hash is not null,'count',(select count(*) from public.k_submissions s where s.link_id=l.id)) order by l.created_at desc),'[]'::jsonb) from public.k_links_table l where l.owner_id=auth.uid()$$;
create or replace function public.k_save_link(p_id uuid,p_title text,p_kind text,p_code text,p_config jsonb,p_active boolean) returns uuid language plpgsql security definer set search_path=pg_catalog,public as $$declare existing public.k_links_table%rowtype;h text;vtoken uuid;begin
 if auth.uid() is null or length(trim(coalesce(p_title,''))) not between 1 and 160 or p_kind not in ('dropoff','checklist','form','card') or jsonb_typeof(p_config)<>'object' or octet_length(p_config::text)>750000 then raise exception 'Invalid link';end if;
 select * into existing from public.k_links_table where id=p_id;
 if found and (existing.owner_id<>auth.uid() or existing.kind<>p_kind) then raise exception 'Not authorized';end if;
 if p_code is not null and length(p_code) not between 6 and 64 then raise exception 'Access code must be 6–64 characters';end if;
 vtoken:=coalesce(existing.token,gen_random_uuid());h:=case when p_code is null then existing.code_hash else encode(sha256(convert_to(vtoken::text||':'||lower(trim(p_code)),'UTF8')),'hex') end;
 insert into public.k_links_table(id,owner_id,title,kind,token,code_hash,config,active) values(p_id,auth.uid(),p_title,p_kind,vtoken,h,p_config,p_active) on conflict(id) do update set title=excluded.title,code_hash=excluded.code_hash,config=excluded.config,active=excluded.active where k_links_table.owner_id=auth.uid() and k_links_table.kind=p_kind;if not found then raise exception 'Not authorized';end if;return p_id;
end $$;
create or replace function public.k_guest_link(p_token uuid,p_code text) returns jsonb language plpgsql stable security definer set search_path=pg_catalog,public as $$declare l public.k_links_table%rowtype;begin select * into l from public.k_links_table where token=p_token and active;if not found then raise exception 'Link is closed or unavailable';end if;if l.code_hash is not null and coalesce(encode(sha256(convert_to(l.token::text||':'||lower(trim(p_code)),'UTF8')),'hex'),'')<>l.code_hash then return jsonb_build_object('locked',true,'title',l.title);end if;return jsonb_build_object('locked',false,'title',l.title,'kind',l.kind,'config',l.config-'group_id');end $$;
create or replace function public.k_guest_submit(p_token uuid,p_code text,p_payload jsonb) returns uuid language plpgsql security definer set search_path=pg_catalog,public as $$declare l public.k_links_table%rowtype; sid uuid;rid uuid;d jsonb; gid uuid;begin
 select * into l from public.k_links_table where token=p_token and active for update;if not found or l.kind='card' then raise exception 'Link unavailable';end if;
 if l.code_hash is not null and coalesce(encode(sha256(convert_to(l.token::text||':'||lower(trim(p_code)),'UTF8')),'hex'),'')<>l.code_hash then raise exception 'Incorrect code';end if;
 if jsonb_typeof(p_payload)<>'object' or octet_length(p_payload::text)>750000 or length(trim(coalesce(p_payload->>'person',''))) not between 1 and 120 then raise exception 'Invalid submission';end if;
 if (select count(*) from public.k_submissions where link_id=l.id and created_at>now()-interval '1 hour')>=100 then raise exception 'This link has reached its hourly submission limit';end if;
 if l.kind='form' and (length(trim(coalesce(p_payload->>'title',''))) not between 1 and 500 or (coalesce(l.config->>'photo_required','false')='true' and (coalesce(p_payload->>'proof','') !~ '^data:image/jpeg;base64,[A-Za-z0-9+/]+={0,2}$' or length(p_payload->>'proof')>700000))) then raise exception 'Complete the required submission fields';end if;
 if l.kind='checklist' and (jsonb_typeof(p_payload->'items') is distinct from 'array' or jsonb_array_length(p_payload->'items')<>jsonb_array_length(l.config->'items')) then raise exception 'Invalid checklist response';end if;
 if l.kind='dropoff' then
 if length(trim(coalesce(p_payload->>'title',''))) not between 1 and 500 or length(trim(coalesce(p_payload->>'origin',''))) not between 1 and 200 or coalesce(nullif(p_payload->>'quantity','')::integer,0) not between 1 and 100000 or coalesce(p_payload->>'proof','') !~ '^data:image/jpeg;base64,[A-Za-z0-9+/]+={0,2}$' or length(p_payload->>'proof')>700000 then raise exception 'Name, school, document, quantity and photo proof required';end if;
 rid:=gen_random_uuid();d:=jsonb_build_object('title',p_payload->>'title','person',p_payload->>'person','origin',p_payload->>'origin','destination',coalesce(l.config->>'destination','District office'),'quantity',(p_payload->>'quantity')::integer,'proof',p_payload->>'proof','notes',left(coalesce(p_payload->>'notes',''),2000),'date',(now() at time zone 'Asia/Manila')::date,'direction','Outgoing','status','Registered','history',jsonb_build_array(jsonb_build_object('status','Registered','at',now(),'actor',p_payload->>'person','note','Guest registration')));
 insert into public.k_records(id,owner_id,kind,data) values(rid,l.owner_id,'liaison',d);
 if coalesce(l.config->>'group_id','')<>'' then gid:=(l.config->>'group_id')::uuid;if exists(select 1 from public.k_members where k_members.group_id=gid and user_id=l.owner_id) then insert into public.k_shares(record_id,group_id,permission) values(rid,gid,'view');end if;end if;
 end if;
 insert into public.k_submissions(link_id,record_id,payload) values(l.id,rid,p_payload) returning id into sid;return sid;
end $$;
create or replace function public.k_link_results(p_id uuid) returns jsonb language sql stable security definer set search_path=pg_catalog,public as $$select coalesce(jsonb_agg(to_jsonb(s) order by created_at desc),'[]'::jsonb) from public.k_submissions s where s.link_id=p_id and exists(select 1 from public.k_links_table l where l.id=p_id and l.owner_id=auth.uid())$$;
create or replace function public.k_can_import() returns boolean language sql stable security definer set search_path=pg_catalog,public as $$select exists(select 1 from public.k_import_admins where user_id=auth.uid())$$;
create or replace function public.k_import_flow(p_records jsonb) returns integer language plpgsql security definer set search_path=pg_catalog,public as $$declare x jsonb;d jsonb;k text;rid uuid;existing uuid;map jsonb:='{}';n integer:=0;u uuid:=auth.uid();begin
 if not public.k_can_import() or jsonb_typeof(p_records)<>'array' or jsonb_array_length(p_records)>1500 then raise exception 'Import not authorized or too large';end if;
 perform pg_advisory_xact_lock(hashtextextended(u::text,0));
 for x in select value from jsonb_array_elements(p_records) loop
 k:=x->>'kind';d:=x->'data';rid:=(x->>'id')::uuid;if not public.k_is_kind(k) or coalesce(d->>'source_key','') not like 'FLOW:%' or length(trim(coalesce(d->>'title','')))=0 or octet_length(d::text)>1600000 then raise exception 'Invalid import record';end if;
 select id into existing from public.k_records where owner_id=u and data->>'source_key'=d->>'source_key';
 if existing is not null then map:=map||jsonb_build_object(rid::text,existing::text);continue;end if;
 if d ? 'fund_id' then d:=jsonb_set(d,'{fund_id}',to_jsonb(coalesce(map->>(d->>'fund_id'),d->>'fund_id')));end if;
 if d ? 'allocation_id' then d:=jsonb_set(d,'{allocation_id}',to_jsonb(coalesce(map->>(d->>'allocation_id'),d->>'allocation_id')));end if;
 perform public.k_check_budget(rid,u,k,d);insert into public.k_records(id,owner_id,kind,data) values(rid,u,k,d);map:=map||jsonb_build_object(rid::text,rid::text);n:=n+1;
 end loop;return n;end $$;
-- Revoke all implicit execution including helper functions, then grant only public API.
do $$ declare f record;begin for f in select p.oid::regprocedure as signature from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and left(p.proname,2)='k_' loop execute 'revoke execute on function '||f.signature||' from public, anon, authenticated';end loop;end $$;
grant execute on function public.k_list_records(),public.k_save_record(uuid,text,jsonb),public.k_delete_record(uuid),public.k_list_comments(uuid),public.k_comment(uuid,text),public.k_groups(),public.k_create_group(text,text),public.k_invite_group(uuid,text),public.k_group_members(uuid),public.k_remove_member(uuid,uuid),public.k_share_record(uuid,text,text,uuid),public.k_record_shares(uuid),public.k_revoke_share(uuid,uuid),public.k_links(),public.k_save_link(uuid,text,text,text,jsonb,boolean),public.k_link_results(uuid),public.k_can_import(),public.k_import_flow(jsonb) to authenticated;
grant execute on function public.k_guest_link(uuid,text),public.k_guest_submit(uuid,text,jsonb) to anon,authenticated;
commit;
-- Optional: after Jesrel creates and verifies his account, grant only that account import access:
-- insert into public.k_import_admins(user_id) select id from auth.users where lower(email)=lower('YOUR_VERIFIED_EMAIL');
