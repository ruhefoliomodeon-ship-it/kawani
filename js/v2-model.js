/* KAWANI V2.0 operational rules. Server implements the same guards for cloud writes. */
const V2_VERSION='2.0';
const projectKinds=['tasks','allocations','procurement','liquidation','documents','liaison','requests','journal','partners','activities','reports','ideas','files','calendar'];
for(const k of projectKinds)M[k].fields.push(['project_id','Program / project','project']);
M.tasks.fields.push(['repeat','Repeat',['None','Daily','Weekly','Monthly']],['assignee','Assigned to (label)','text']);
M.liquidation.fields.push(['due','Liquidation deadline','date'],['checklist','Documentary requirements (one per line)','checklist']);
M.procurement.fields.push(['quantity','Quantity','integer'],['due','Delivery deadline','date']);
M.supplies.fields.push(['item_type','Item type',['Consumable','Property']],['reorder','Low stock threshold','integer'],['property_no','Property / inventory number','text']);
M.documents.fields.push(['due','Action deadline','date'],['person','Assigned recipient','text'],['checklist','Requirements','checklist']);
M.liaison.fields.push(['reference','Reference number','text'],['due','Target delivery / release','date']);
M.claims.fields.push(['checklist','Supporting requirements','checklist']);
M.requests.fields.push(['checklist','Requirements','checklist']);
M.insights={title:'Reports & Insights',icon:'growth'}; if(!universal.includes('insights'))universal.push('insights');
const V2={
 cash:n=>Math.round((Number(n)||0)*100)/100,
 dateValid:s=>typeof s==='string'&&/^\d{4}-\d{2}-\d{2}$/.test(s)&&!isNaN(Date.parse(s))&&new Date(s+'T00:00:00Z').toISOString().slice(0,10)===s,
 require(ok,msg){if(!ok)throw Error(msg)},
 payment(r){let s=r.v2||{},base=s.opening_paid??Number(r.data.actual??0),p=s.payments||[];return {base,items:p,paid:this.cash(base+p.filter(p=>p.status==='Confirmed').reduce((a,p)=>a+p.amount,0)),pending:this.cash(p.filter(p=>['Prepared','Released'].includes(p.status)).reduce((a,p)=>a+p.amount,0))}},
 nextMove(r){let d=r.data,s=d.status,seq=d.direction==='Incoming'?['Received','Ready for collection','Released','Acknowledged']:['Registered','Collected','In transit','Delivered','Acknowledged'];if(r.v2?.partial_qty&&r.v2.partial_target)return [r.v2.partial_target];if(['Returned','Needs clarification'].includes(s))return [seq[0]];let n=seq.indexOf(s);return n>=0&&n<seq.length-1?[seq[n+1],'Returned','Needs clarification']:n===seq.length-1?['Returned']:[]},
 repeatDate(date,repeat){const d=new Date((date||DATE())+'T12:00:00Z');if(repeat==='Monthly'){let day=d.getUTCDate();d.setUTCDate(1);d.setUTCMonth(d.getUTCMonth()+1);const max=new Date(Date.UTC(d.getUTCFullYear(),d.getUTCMonth()+1,0)).getUTCDate();d.setUTCDate(Math.min(day,max))}else d.setUTCDate(d.getUTCDate()+(repeat==='Weekly'?7:1));return d.toISOString().slice(0,10)},
 transition(r,op,p,actor){
  let d=structuredClone(r.data),s=structuredClone(r.v2||{}),events=s.events||[],at=now(),event={id:uid(),op,at,actor,note:String(p.note||'').trim().slice(0,2000)};
  const req=this.require.bind(this),qty=(x)=>{let q=Number(x);req(Number.isSafeInteger(q)&&q>0&&q<=1e9,'Enter a positive whole quantity.');return q};
  const amount=(x)=>{let n=Number(x);req(Number.isFinite(n)&&n>0&&n<=1e10,'Enter a valid positive amount.');req(this.cash(n)>0,'Enter at least 0.01.');return this.cash(n)};
  const date=x=>{req(this.dateValid(x),'Enter a valid date.');return x};
  req(events.length<500,'This record has reached its event history limit.');
  if(['payment_add','payment_step','liquidate','reopen_finance'].includes(op)){
   req(r.kind==='liquidation','Select a liquidation transaction.');
   const st=this.payment({...r,v2:s});s.opening_paid=st.base;s.payments=st.items;
   if(op==='reopen_finance'){req(d.status==='Liquidated'&&event.note,'Enter a reason for reopening.');d.status='For processing';delete s.liquidated_at}
   else if(op==='liquidate'){req(d.status!=='Cancelled'&&d.status!=='Liquidated'&&st.paid>0&&st.pending===0,'A confirmed payment and no pending payments are required.');req((d.checklist||[]).length>0&&(d.checklist||[]).every(x=>x.done),'Complete the documentary checklist first.');req(st.paid===Number(d.amount)||event.note,'Explain the difference from expected amount.');req(d.paid_date,'Record a payment date before liquidation.');d.status='Liquidated';s.liquidated_at=at;}
   else{
    req(!['Cancelled','Liquidated'].includes(d.status),'Reopen a liquidated transaction before changing payments.');
    if(op==='payment_add'){let a=amount(p.amount),method=String(p.method||'');req(['Check','Cash','ADA','Other'].includes(method),'Select a payment method.');req(st.paid+st.pending+a<=Number(d.amount)+0.0001,'Payment exceeds the remaining expected amount.');req(String(p.reference||'').trim(),'Enter payment reference.');let py={id:String(p.payment_id||uid()),amount:a,method,reference:String(p.reference).trim().slice(0,200),date:date(p.date),status:method==='Check'?'Prepared':'Confirmed',...(method==='Check'?{}:{paid_date:p.date})};req(!s.payments.some(x=>x.id===py.id),'Duplicate payment.');s.payments.push(py);event.payment={...py};}
    else{let py=s.payments.find(x=>x.id===p.payment_id);req(py,'Payment unavailable.');let target=String(p.status);let allowed={Prepared:['Released','Voided'],Released:['Confirmed','Voided'],Confirmed:['Reversed']}[py.status]||[];req(allowed.includes(target),'Invalid payment transition.');if(['Voided','Reversed'].includes(target))req(event.note,'Enter a correction reason.');if(target==='Released'){py.release_date=date(p.date);req(py.release_date>=py.date,'Release precedes preparation.')}if(target==='Confirmed'){py.paid_date=date(p.date);req(py.paid_date>=py.release_date,'Payment precedes release.')}py.status=target;event.payment={...py};}
    let confirmed=this.payment({...r,data:d,v2:s});d.actual=confirmed.paid;d.paid_date=s.payments.filter(x=>x.status==='Confirmed').map(x=>x.paid_date).filter(Boolean).sort().at(-1)||(st.base>0?d.paid_date||'':'');d.status=confirmed.paid>=Number(d.amount)&&Number(d.amount)>0?'Paid':confirmed.pending>0?'For check release':'For processing';
   }
   d.actual=Number(d.actual)||0;d.paid_date=d.paid_date||'';s.protected={actual:d.actual,status:d.status,paid_date:d.paid_date,...(d.status==='Liquidated'?{checklist:d.checklist,amount:Number(d.amount)}:{})};s.ledger='finance';
  }else if(op==='stock_move'){
   req(r.kind==='supplies'&&d.item_type!=='Property','Select a consumable stock item.');
   let q=qty(p.quantity),direction=p.direction;req(['In','Out'].includes(direction),'Select stock movement.');req(String(p.person||'').trim(),'Enter supplier or recipient.');date(p.date);let opening=s.opening_stock??Number(d.quantity||0),balance=s.stock_balance??Number(d.quantity||0),newBalance=balance+(direction==='In'?q:-q);req(Number.isSafeInteger(newBalance)&&newBalance>=0&&newBalance<=1e9,'Insufficient stock or invalid balance.');s.opening_stock=opening;s.stock_balance=newBalance;s.ledger='stock';d.quantity=newBalance;d.status=newBalance<=Number(d.reorder||0)?'Low stock':'Available';s.protected={quantity:newBalance,status:d.status};Object.assign(event,{direction,quantity:q,date:p.date,person:String(p.person).slice(0,200),balance:newBalance,reference:String(p.reference||'').slice(0,200)});
  }else if(op==='custody'){
   req(r.kind==='supplies'&&d.item_type==='Property'&&Number(d.quantity)===1,'Create one individual property record (quantity 1).');req(['Assign','Transfer','Return'].includes(p.direction)&&String(p.person||'').trim()&&String(p.condition||'').trim(),'Enter accountable person and condition.');date(p.date);s.ledger='property';s.custodian=String(p.person).slice(0,200);s.condition=String(p.condition).slice(0,200);d.person=s.custodian;d.status=p.direction==='Return'?'Available':'Issued';s.protected={person:d.person,quantity:1,status:d.status};Object.assign(event,{person:s.custodian,condition:s.condition,direction:p.direction,date:p.date});
  }else if(op==='move'){
   req(r.kind==='liaison','Select a liaison record.');let target=String(p.status),allowed=this.nextMove(r);req(allowed.includes(target),'Movement does not follow the current document stage.');const total=qty(d.quantity);let prior=s.partial_target===target?Number(s.partial_qty||0):0,q=qty(p.quantity);req(q<=total-prior,'Quantity exceeds the remaining bundle.');if(s.partial_qty&&s.partial_target!==target)req(false,'Complete the current partial stage before changing direction.');if(['Returned','Needs clarification'].includes(target))req(event.note&&q===total-prior,'Enter the reason and move the entire remaining bundle.');if(prior+q===total||['Returned','Needs clarification'].includes(target)){d.status=target;d.event_note=event.note;s.partial_target='';s.partial_qty=0;}else{s.partial_target=target;s.partial_qty=prior+q;}s.ledger='movement';s.protected={status:d.status,quantity:total,direction:d.direction};Object.assign(event,{status:target,quantity:q,total,remaining:total-prior-q,batch:String(p.batch||''),recipient:String(p.recipient||'').slice(0,200)});
  }else if(op==='checklist'){
   req(r.kind!=='liquidation'||d.status!=='Liquidated','Reopen liquidation before changing requirements.');let steps=d.checklist||[],i=Number(p.index);req(Number.isInteger(i)&&i>=0&&i<steps.length,'Checklist item unavailable.');steps[i]={...steps[i],done:!!p.done};d.checklist=steps;event.item=steps[i].text;event.done=steps[i].done;
  }else throw Error('Unknown workflow.');
  s.events=[...events,event];return {...r,data:d,v2:s,updated_at:at};
 }
};
