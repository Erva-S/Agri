'use strict'
const $=s=>document.querySelector(s)
const esc=x=>String(x??'').replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('>','&gt;').replaceAll('"','&quot;')
const money=x=>'₹'+Number(x||0).toLocaleString('en-IN',{maximumFractionDigits:2})
const date=x=>x?new Date(x).toLocaleString('en-IN',{timeZone:'Asia/Kolkata',dateStyle:'medium',timeStyle:'short'}):'—'
const sum=(a,fn=x=>x.amount)=>a.reduce((n,x)=>n+Number(fn(x)||0),0)
const url=new URL(location.href)
const root='/api/operations'
let d,tab,period='Season',day=new Date(Date.now()+19800000).toISOString().slice(0,10)
const definitions={
 farm:['Save a farm','name village district area unit crop pin?'],
 credit:['Set credit limit','farmer amount'],payment:['Collect payment','booking amount method reference verified'],
 correction:['Approve payment reversal','original reason verified'],
 units:['District conversion','district bigha vigha'],leave:['Operator leave','worker start end'],
 rate:['Edit tariff','machine amount travel'],status:['Machine status','machine status'],
 equipment:['Add equipment','name code model category basis amount travel'],
 operator:['Edit operator','worker name phone active'],hire:['Add operator','name phone'],
 start:['Start job','booking meter'],pause:['Pause work','booking reason'],resume:['Resume job','booking'],
 invoice:['Finish & bill','booking endMeter actualAcres idle photo farmerConfirmed'],
 diesel:['Diesel fill','booking litres price meter'],issue:['Issue tool','booking condition verified'],return:['Return tool','booking condition damage verified'],
 service:['Record service','machine meter interval amount reason'],repair:['Record repair','machine amount reason'],
 part:['Stock count','name quantity minimum amount'],expense:['Running cost','machine reason amount'],
 missed:['Log missed call','phone reason'],followup:['Close callback','original reason'],
 group:['Group booking · Cash','name village phone machine crop members amount'],reschedule:['Reschedule','booking start reason'],
 wage:['Set hourly wage','worker amount'],payroll:['Record wages paid','worker amount reference'],
 emi:['Loan installment','machine amount due status reference'],subsidy:['Harvester subsidy','machine amount status reference']
}
const allowed={
 admin:['Overview','Schedule','Requests','Equipment','Operators','Work','Tools','Payments','Expenses','Maintenance','Payroll','Loans','Reports'],
 mechanic:['Maintenance'],operator:['Schedule','Work','Tools','Payments','Expenses'],
 farmer:['My Khata','My farms','Tools','Waiting list']
}
const actions=(...names)=>'<div class="tools">'+names.map(k=>'<button class="solid" data-form="'+k+'">+ '+definitions[k][0]+'</button>').join('')+'</div>'
const cards=stats=>'<div class="cards">'+Object.entries(stats).map(([k,v])=>'<article class="card">'+esc(k)+'<strong>'+esc(v)+'</strong></article>').join('')+'</div>'
const table=(name,cols,rows)=>'<h2>'+esc(name)+'</h2><div class="sheet">'+(rows.length?'<table><thead><tr>'+cols.split('|').map(c=>'<th>'+esc(c)+'</th>').join('')+'</tr></thead><tbody>'+rows.map(r=>'<tr>'+r.map(c=>'<td>'+(c?.node||esc(c??'—'))+'</td>').join('')+'</tr>').join('')+'</tbody></table>':'<p style="padding:0 20px">No entries yet</p>')+'</div>'
const events=k=>d.events.filter(e=>e.kind===k)
const machine=id=>d.fleet.find(x=>x.machine_id===id)?.machines.name||'—'
const worker=id=>d.workers.find(x=>x.id===id)?.full_name||'—'
const person=id=>d.people.find(x=>x.id===id)?.full_name||'My account'
const order=id=>d.orders.find(x=>x.id===id)
const job=b=>d.jobs.find(j=>j.booking_id===b.id)
const paid=b=>sum(d.events.filter(x=>x.booking===b.id&&['payment','correction'].includes(x.kind)))
const due=b=>b.status==='completed'?Math.max(0,Math.round((b.estimate-paid(b))*100)/100):0
const open=b=>['approved','pending'].includes(b.status)
const code=id=>order(id)?.booking_code||'—'
const isAdmin=()=>d.role==='admin'
const log=(name,k,keys)=>table(name,'Time (IST)|Equipment|Job|Operator|'+keys.join('|')+'|Amount',events(k).map(e=>[date(e.created_at),machine(e.machine),code(e.booking),worker(e.worker),...keys.map(key=>e.info[key]),money(e.amount)]))
const select=(name,opts,value)=>'<select required name="'+name+'">'+opts.map(o=>{const [id,label]=Array.isArray(o)?o:[o,o];return '<option value="'+esc(id)+'" '+(id===value?'selected':'')+'>'+esc(label)+'</option>'}).join('')+'</select>'
function report(){
 const anchor=Date.parse(day+'T00:00:00+05:30')
 const dt=new Date(anchor+19800000),month=dt.getUTCMonth(),year=dt.getUTCFullYear()
 const offset=period==='Week'?(dt.getUTCDay()+6)%7:period==='Month'?dt.getUTCDate()-1:0
 const from=period==='Season'?Date.UTC(year-(month<5?1:0),month>=5&&month<10?5:10,1)-19800000:anchor-offset*86400000
 const until=period==='Season'?Date.UTC(year+(month>=10?1:0),month>=5&&month<10?10:5,1)-19800000:period==='Month'?Date.UTC(year,month+1,1)-19800000:from+(period==='Week'?7:1)*86400000
 const recent=d.events.filter(e=>Date.parse(e.created_at)>=from&&Date.parse(e.created_at)<until)
 const revenue=recent.filter(x=>['invoice','return'].includes(x.kind)),cash=recent.filter(x=>['payment','correction'].includes(x.kind))
 const costs=recent.filter(x=>['repair','expense','service','diesel','part','payroll'].includes(x.kind))
 const village=new Map()
 for(const b of d.orders.filter(due)){const v=b.fields?.village||'Unknown';village.set(v,(village.get(v)||0)+due(b))}
 return '<div class="tools">'+select('period',['Day','Week','Month','Season'],period)+'<input aria-label="Report date" type="date" name="day" value="'+day+'"></div><small>'+date(from)+' – '+date(until-1)+' IST · Seasons used here are Jun–Oct and Nov–May.</small>'+
 cards({'Billed':money(sum(revenue)),Collected:money(sum(cash)),'Costs logged':money(sum(costs)),'Operating result':money(sum(revenue)-sum(costs)),'All dues':money(sum(d.orders,due))})+
 table('Machine performance','Equipment|Billed|Collected|Direct costs|Margin|Hours in use|Utilization',d.fleet.map(m=>{
 const by=e=>e.machine===m.machine_id
 const sales=sum(revenue.filter(by)),cost=sum(costs.filter(by))
 const hrs=sum(revenue.filter(by),e=>e.info.hours||24*(e.info.days+e.info.lateDays))
 return [m.machines.name,money(sales),money(sum(cash.filter(by))),money(cost),money(sales-cost),hrs.toFixed(2),(hrs*360000000/(until-from)).toFixed(1)+'%']
 }))+'<small>Completed use / total calendar hours. Shared costs appear in the overall result only. Totals start with the new ledger.</small>'+
 table('Open dues by village','Village|Outstanding',[...village].map(([v,a])=>[v,money(a)]))+
 table('Booking pipeline · all dates','Status|Count|Value',['pending','approved','rejected','completed','cancelled'].map(s=>{const a=d.orders.filter(b=>b.status===s);return [s,a.length,money(sum(a,b=>b.estimate))]}))+
 table('Payment methods','Method|Total',['Cash','UPI','Khata'].map(k=>[k,money(k==='Khata'?sum(revenue.filter(e=>order(e.booking)?.payment_method===k)):sum(cash.filter(e=>(e.info.method||d.events.find(x=>x.id===e.info.original)?.info.method)===k)))]))
}
function ongoingKhata(){
 const bills=d.orders.filter(b=>b.payment_method==='Khata'&&due(b)>0)
 const sample=!bills.length
 const example=[
  ['15 Dec 2026','Tractor + Rotavator · 5 hours',5000],
  ['18 Dec 2026','Cash payment',-2000],
  ['22 Dec 2026','Seed drill · 2 acres',1800],
  ['26 Dec 2026','UPI payment',-1000]
 ]
 const billed=sample?sum(example,x=>Math.max(x[2],0)):sum(bills,b=>b.estimate)
 const received=sample?sum(example,x=>Math.max(-x[2],0)):sum(bills,paid)
 const percent=Math.round(received/billed*100)
 let balance=0
 const entries=sample?example.map(([day,label,amount])=>{
  balance+=amount
  return [day,label,(amount<0?'−':'+')+money(Math.abs(amount)),money(balance)]
 }):bills.map(b=>[b.booking_code,machine(b.machine_id),money(paid(b)),money(due(b))])
 return `<article class="khata-progress ${sample?'example':''}">
 <div class="khata-top"><b>● Ongoing Khata</b><span>${sample?'Illustrative example · No payment due on this example':bills.length+' open '+(bills.length===1?'bill':'bills')}</span></div>
 <div class="khata-amount">${money(billed-received)} <span>remaining</span></div>
 <progress aria-label="Share of bills paid" value="${received}" max="${billed}"></progress>
 <div class="khata-top"><span>${money(received)} paid of ${money(billed)}</span><b>${percent}% paid</b></div>
 <details><summary>${sample?'View example transactions':'View open bills'}</summary>
 <div class="sheet"><table><thead><tr>${(sample?['Date','Activity','Change','Balance']:['Booking','Equipment','Paid','Due']).map(x=>'<th>'+x+'</th>').join('')}</tr></thead>
 <tbody>${entries.map(row=>'<tr>'+row.map(x=>'<td>'+esc(x)+'</td>').join('')+'</tr>').join('')}</tbody></table></div></details>
 </article>${sample?'<h2>Your account</h2>':''}`
}
function render(){
 $('#title').textContent=tab
 $('#nav').innerHTML=allowed[d.role].map(x=>'<button data-tab="'+x+'" class="'+(tab===x?'active':'')+'">'+x+'</button>').join('')
 const mine=d.role==='farmer'
 const balances=(id)=>{const a=d.orders.filter(b=>!id||b.farmer_id===id),limit=Number(d.limits.find(l=>!id||l.farmer===id)?.credit||0)
 const khata=a.filter(b=>b.payment_method==='Khata')
 return [sum(a,due),limit,Math.max(0,limit-sum(khata,b=>open(b)?b.estimate:due(b)))]}
 const queue=table('Waiting list · first request first','Machine|Requested by|Joined|Position|Action',d.queue.map(e=>[machine(e.machine),person(e.farmer_id),date(e.created_at),e.position,mine?{node:'<button data-withdraw="'+esc(e.id)+'">Leave</button>'}:'Waiting']))
 let h=''
 switch(tab){
 case 'Overview':case 'Reports':
 h=report()
 if(tab==='Reports')h+=table('Registered farmers','Name|Phone|Village',d.people.map(p=>[p.full_name,p.phone,p.village]))+table('Bookings','Reference|Farmer|Machine|Start|Amount|Status',d.orders.map(b=>[b.booking_code,person(b.farmer_id),machine(b.machine_id),date(b.requested_slot_start),money(b.estimate),b.status]))
 break
 case 'Waiting list':h=queue+'<p>Priority applies to the requested slot for up to 7 days. Recheck availability to confirm.</p>';break
 case 'My farms':h=actions('farm')+table('Saved plots','Name|Village|District|Crop|Area|Acres|GPS pin',d.fields.map(f=>[f.name,f.village,f.district,f.crop,f.original_area+' '+f.original_unit,f.area_acres,f.pin]));break
 case 'Payments':case 'My Khata':{
 const [total,limit,left]=balances()
 h=(mine?ongoingKhata()+cards({Outstanding:money(total),'Credit limit':money(limit),Available:money(left),Paid:money(sum(d.orders,paid))}):isAdmin()?actions('payment','credit','correction')+table('Farmer balances','Name|Phone|Due|Limit|Available',d.people.map(f=>[f.full_name,f.phone,...balances(f.id).map(money)])):actions('payment'))+
 table('Bills · GST ₹0','Booking|Farmer|Equipment|Work|Rate|Method|Bill|Paid|Pending',d.orders.filter(b=>b.status==='completed').map(b=>{
 const w=job(b)?.work||{}
 return [b.booking_code,person(b.farmer_id),machine(b.machine_id),w.days?w.days+' days + '+w.lateDays+' late':(w.hours??'—')+' h / '+(w.actualAcres??'—')+' ac',money(b.rate)+' '+b.billing_unit,b.payment_method,money(b.estimate),money(paid(b)),money(due(b))]}))+
 table('Transaction history','Receipt|Booking|Time|Action|Method / notes|Amount',d.events.filter(e=>['payment','correction','invoice','return'].includes(e.kind)).map(e=>[e.id.slice(0,8),code(e.booking),date(e.created_at),e.kind,e.info.method||e.info.reason||order(e.booking)?.payment_method,money(e.amount)]))
 break}
 case 'Tools':{
 const loans=events('issue')
 h=(mine?'':actions('issue','return'))+'<p>₹1,000 deposit · Damage is deducted from the deposit. Late days are billed separately at the booked daily rate.</p>'+table('Tool register','Tool|Farmer|Booking|Checkout|Condition|Due|Status|Return condition|Late fee|Damage|Refund',loans.map(e=>{
 const r=events('return').find(x=>x.booking===e.booking)
 return [machine(e.machine),person(e.farmer),code(e.booking),date(e.created_at),e.info.condition,date(e.info.due),r?'Returned':Date.parse(e.info.due)<Date.now()?'Overdue':'Issued',r?.info.condition,money(r?.info.lateFee),money(r?.info.damage),r?money(r.info.refund):'Held']}))
 break}
 case 'Schedule':{
 const busy=d.orders.filter(open).sort((a,b)=>a.requested_slot_start.localeCompare(b.requested_slot_start))
 const start=Date.parse(day+'T00:00:00+05:30')
 const times=Array.from({length:15},(_,i)=>start+(6+i)*3600000)
 const overlap=(t,a,b)=>t<Date.parse(b)&&t+3600000>Date.parse(a)
 const schedule=(title,rows)=>table(title,'Resource|'+times.map((t,i)=>(i+6)+':00').join('|'),rows.map(([label,id,status])=>[label,...times.map(t=>{
 const b=busy.find(b=>[b.machine_id,b.attachment,b.reserved_operator].includes(id)&&overlap(t,b.requested_slot_start,b.requested_slot_end))
 if(b)return b.booking_code
 if(events('leave').some(e=>e.worker===id&&overlap(t,e.info.start,e.info.end)))return 'Leave'
 return status||'Free'
 })]))
 h=(isAdmin()?actions('reschedule','leave'):'')+'<input type="date" name="day" aria-label="Schedule date" value="'+day+'"><small>IST · Hourly overview. Checkout rechecks travel buffers and opening hours.</small>'+
 schedule('Machines',d.fleet.map(x=>[x.machines.name,x.machine_id,x.machines.status==='available'?'':x.machines.status]))+
 schedule('Operators',d.workers.map(x=>[x.full_name,x.id,x.is_active?'':'Inactive']))+
 table('Upcoming assignments','ID|Farmer|Machine|Operator|Start|End|Status',busy.map(b=>[b.booking_code,person(b.farmer_id),machine(b.machine_id),worker(b.reserved_operator),date(b.requested_slot_start),date(b.requested_slot_end),b.status]))+queue
 break}
 case 'Work':
 h=actions('start','pause','resume','invoice','diesel')+table('Field work','Booking|Farmer|Machine|Operator|Status|Start meter|Idle h|Billable h|Acres|Photo',d.jobs.filter(j=>order(j.booking_id)).map(j=>{
 const b=order(j.booking_id),w=j.work||{}
 return [code(b.id),person(b.farmer_id),machine(b.machine_id),worker(j.operator_id),j.status,w.startMeter,Number(w.idle||0).toFixed(2),w.hours,w.actualAcres,w.photoId?{node:'<a target="_blank" rel="noopener" href="/api/operations/photo/'+esc(w.photoId)+'">View field</a>'}:'—']}))
 break
 case 'Equipment':
 h=actions('equipment','status','rate','units')+table('Inventory','Code|Machine|Status|Unit|Price|Travel minutes',d.fleet.map(x=>[x.machines.machine_code,x.machines.name,x.machines.status,x.basis,money(x.tariff||x.hourly),x.travel_minutes]))+
 table('Acres per local unit','District|Bigha|Vigha',d.units.map(x=>[x.district,x.bigha,x.vigha]));break
 case 'Operators':
 h=actions('hire','operator','leave')+table('Operator roster','Name|Phone|Status|Jobs completed|Hours',d.workers.map(o=>[o.full_name,o.phone,o.is_active?'Active':'Inactive',events('invoice').filter(e=>e.worker===o.id).length,sum(events('invoice').filter(e=>e.worker===o.id),e=>e.info.hours)]))+log('Leave','leave',['start','end']);break
 case 'Maintenance':{
 const parts=new Map()
 events('part').forEach(e=>{if(!parts.has(e.info.name))parts.set(e.info.name,e.info)})
 h=actions('service','repair','part')+table('Service by engine hours','Machine|Meter|Due at|Status',d.fleet.map(x=>{
 const last=events('service').find(e=>e.machine===x.machine_id)?.info,next=last?last.meter+last.interval:null
 const left=next-x.machines.last_meter_reading
 return [x.machines.name,x.machines.last_meter_reading,next,!last?'Set interval':left<=0?'Overdue':left<=25?'Due soon':'On track']}))+
 table('Spare parts','Name|Stock|Minimum|Alert',[...parts.values()].map(p=>[p.name,p.quantity,p.minimum,p.quantity<=p.minimum?'Reorder':'OK']))+log('Service history','service',['meter','reason'])+log('Repair history','repair',['reason']);break}
 case 'Expenses':h=actions('diesel',...isAdmin()?['expense']:[])+log('Diesel register','diesel',['litres','price','meter'])+log('Other costs','expense',['reason']);break
 case 'Requests':h=actions('missed','followup','group')+
 table('Callbacks','Phone|Received|Notes|Status',events('missed').map(e=>[e.info.phone,date(e.created_at),e.info.reason,events('followup').find(x=>x.info.original===e.id)?.info.reason||'Pending']))+
 table('Group reservations · agreed rates','Leader|Village|Phone|Members|Rate',events('group').map(e=>[e.info.name,e.info.village,e.info.phone,e.info.members,money(e.amount)]))+queue;break
 case 'Payroll':h=actions('wage','payroll')+table('Operator wages','Operator|Hours|Current rate|Earned|Paid|Due',d.workers.map(o=>{
 const wages=events('wage').filter(e=>e.worker===o.id)
 const invoices=events('invoice').filter(e=>e.worker===o.id)
 const earned=sum(invoices,e=>e.info.hours*(wages.find(w=>w.created_at<=e.created_at)?.amount||0))
 const settled=sum(events('payroll').filter(e=>e.worker===o.id))
 return [o.full_name,sum(invoices,e=>e.info.hours),money(wages[0]?.amount),money(earned),money(settled),money(earned-settled)]}))+log('Payments','payroll',['reference']);break
 case 'Loans':h=actions('emi','subsidy')+log('Loan installments','emi',['due','status','reference'])+log('Harvester subsidy · 40%','subsidy',['claim','status','reference']);break
 }
 $('#content').innerHTML=h
}
const labels={bigha:'Acres per Bigha',vigha:'Acres per Vigha',pin:'GPS coordinates (optional)',amount:'Amount (₹)',idle:'Non-billable meter hours',actualAcres:'Actual acres',endMeter:'End meter',photo:'Finished field photo',farmerConfirmed:'I am the farmer and confirm these readings and the work',verified:'I verified this transaction',interval:'Service interval (hours)',travel:'Travel buffer (minutes)',price:'₹ per litre',damage:'Damage deducted (₹)',members:'Up to 20 lines. Registered phone, acres, YYYY-MM-DD, HH:mm IST, hours. Use separate slots.',reference:'Reference / receipt',worker:'Operator',meter:'Hour meter',phone:'Phone with country code'}
function form(k,booking){
 const [title,fields]=definitions[k]
 const eligible=b=>{
 const status=job(b)?.status
 if(k==='payment')return due(b)>0
 if(k==='reschedule')return open(b)&&(!status||status==='assigned')
 if(k==='diesel')return b.billing_unit!=='per_day'&&['approved','completed'].includes(b.status)
 return (b.billing_unit==='per_day')===['issue','return'].includes(k)&&status===({issue:'assigned',start:'assigned',resume:'paused'}[k]||'in_progress')
 }
 const opts={machine:d.fleet.map(x=>[x.machine_id,x.machines.name]),farmer:d.people.map(x=>[x.id,x.full_name+' · '+x.phone]),worker:d.workers.map(x=>[x.id,x.full_name]),booking:d.orders.filter(eligible).map(b=>[b.id,b.booking_code+' · '+machine(b.machine_id)+' · '+person(b.farmer_id)+(k==='payment'?' · due '+money(due(b)):'')]),
 original:events(k==='correction'?'payment':'missed').filter(x=>!events(k).some(e=>e.info.original===x.id)).map(e=>[e.id,(e.info.phone||code(e.booking)+' '+money(e.amount))+' · '+date(e.created_at)]),
 method:['Cash','UPI'],unit:['Acre','Bigha','Vigha','Hectare'],category:['tractor','rotavator','seed_drill','harvester','other'],basis:['hourly','per_acre','per_day'],active:[['true','Active'],['false','Inactive']],
 status:k==='emi'?['Pending','Paid']:k==='subsidy'?['Applied','Approved','Received','Rejected']:['available','unavailable','maintenance']}
 if(k==='farm')opts.district=d.units.map(x=>x.district)
 const f=$('form')
 f.reset()
 f.dataset.action=k;f.dataset.token=crypto.randomUUID()
 $('dialog h2').textContent=title
 $('#feedback').textContent=''
 const amounts={credit:'Credit limit (₹)',rate:'New rate (₹)',wage:'Hourly wage (₹)',subsidy:'Purchase price (₹)',group:'Agreed rate (₹)',part:'Purchase cost (₹, 0 for stock count)'}
 $('#inputs').innerHTML=fields.split(' ').map(field=>{
 const n=field.replace('?','')
 const label=n==='amount'&&amounts[k]||labels[n]||n[0].toUpperCase()+n.slice(1)
 const type=['verified','farmerConfirmed'].includes(n)?'checkbox':['start','end','due'].includes(n)?'datetime-local':n==='photo'?'file':'amount area idle actualAcres endMeter meter bigha vigha quantity minimum litres price interval damage travel'.split(' ').includes(n)?'number':'text'
 if(opts[n]&&!opts[n].length)return '<p>No eligible '+esc(label)+' available.</p>'
 const widget=opts[n]?select(n,opts[n],booking):n==='members'?'<textarea name="members" required></textarea>':'<input name="'+n+'" type="'+type+'" '+(field.endsWith('?')?'':'required ')+(type==='file'?'accept="image/*"':type==='number'?'min="0" step="any"':'')+'>'
 return '<label>'+label+widget+'</label>'
 }).join('')
 f.querySelector('.solid').disabled=fields.split(' ').some(n=>opts[n]&&!opts[n].length)
 const sync=()=>{
 const b=order(f.elements.booking?.value)
 if(k==='invoice'&&b)f.elements.idle.value=Number(job(b).work.idle||0).toFixed(2)
 if(k==='operator'){const w=d.workers.find(o=>o.id===f.elements.worker.value);if(w){f.elements.name.value=w.full_name;f.elements.phone.value=w.phone||'';f.elements.active.value=String(w.is_active)}}
 }
 f.elements.booking?.addEventListener('change',sync)
 f.elements.worker?.addEventListener('change',sync)
 sync()
 $('dialog').showModal()
}
async function request(path='',body){
 const r=await fetch(root+path+'?view='+encodeURIComponent(url.searchParams.get('view')||''),{method:body?'POST':'GET',headers:{'Content-Type':'application/json'},body:body?JSON.stringify(body):undefined})
 if(!r.ok)throw Error(r.status===401?'Sign in again to view this page.':(await r.json().catch(()=>null))?.error||'Refresh and try again.')
 return r.json()
}
async function load(){
 try{
 d=await request()
 for(const item of d.fleet)if(item.machines)item.machines.name=equipmentName(item.machines.name)
 const role=d.role
 $('#role').textContent=role
 $('#back').href='/'+(role==='farmer'?'farmer-dashboard':role)+'.html'
 tab=tab||url.searchParams.get('tab')
 if(!allowed[role].includes(tab))tab=allowed[role][0]
 render()
 $('#alert').textContent=''
 }catch(e){$('#alert').textContent=e.message}
}
$('form').onsubmit=async e=>{
 e.preventDefault()
 const f=e.target,k=f.dataset.action
 const body=Object.fromEntries(new FormData(f))
 body.token=f.dataset.token
 const submit=f.querySelector('.solid')
 submit.disabled=true
 try{
 if(body.original&&k==='correction')body.booking=d.events.find(x=>x.id===body.original).booking
 if(body.verified)body.verified=true
 if(body.farmerConfirmed)body.farmerConfirmed=true
 for(const n of ['start','end','due'])if(body[n])body[n]+=':00+05:30'
 if(body.photo){
 const img=await createImageBitmap(body.photo),canvas=document.createElement('canvas')
 const scale=Math.min(1,1200/Math.max(img.width,img.height))
 canvas.width=img.width*scale;canvas.height=img.height*scale
 canvas.getContext('2d').drawImage(img,0,0,canvas.width,canvas.height)
 img.close();body.photo=canvas.toDataURL('image/jpeg',.72)
 }
 const r=await request('/'+k,body)
 $('dialog').close()
 await load()
 $('#alert').textContent=r.duplicate?'Already recorded.':k==='return'?'Deposit refund '+money(r.info.refund)+' · Bill '+money(r.amount):k==='invoice'?'Final bill '+money(r.amount):'Saved.'
 }catch(err){$('#feedback').textContent=err.message}
 finally{submit.disabled=false}
}
document.onclick=async e=>{
 const x=e.target.dataset
 if(x.form)form(x.form)
 if(x.tab){tab=x.tab;render();$('#alert').textContent=''}
 if(x.withdraw)try{await request('/withdraw',{request:x.withdraw,token:crypto.randomUUID()});await load()}catch(err){$('#alert').textContent=err.message}
}
$('#content').onchange=e=>{
 if(e.target.name==='day'&&e.target.value)day=e.target.value
 if(e.target.name==='period')period=e.target.value
 render()
}
$('#cancel').onclick=()=>$('dialog').close()
$('#refresh').onclick=load
$('#print').onclick=()=>window.print()
$('#csv').onclick=()=>{
 const data=[...document.querySelectorAll('h2,tr:not(.example tr)')].map(r=>[...(r.cells||[r])].map(c=>'"'+c.textContent.replace(/^([=+@-])/,"'$1").replaceAll('"','""')+'"').join(',')).join('\r\n')
 const a=document.createElement('a')
 a.href=URL.createObjectURL(new Blob(['\ufeff',data],{type:'text/csv;charset=utf-8'}))
 a.download='Dharti-'+tab+'.csv';a.click();setTimeout(()=>URL.revokeObjectURL(a.href),1000)
}
load()
