// Shared Supabase bookings for signed-in farmers. The preview stays local.
let rentals={items:[],orders:[],history:[]}
const rentalTime=s=>new Date(s).toLocaleString(document.documentElement.lang,{timeZone:'Asia/Kolkata',dateStyle:'medium',timeStyle:'short'})+' IST'
async function rentalAPI(path='',body){
 const r=await fetch('/api/rentals'+path,{method:body?'POST':'GET',cache:'no-store',headers:{'Content-Type':'application/json'},body:JSON.stringify(body)})
 if(r.status===401){location.replace('/');throw Error('Sign in again')}
 const result=await r.json()
 if(!r.ok)throw Error(result.error||'Check your connection and retry.')
 return result
}
async function reloadRentals(){
 rentals=await rentalAPI()
 for(const item of rentals.items)item.label=equipmentName(item.label)
 for(const order of rentals.orders)if(order.machines)order.machines.name=equipmentName(order.machines.name)
 const catIndex=item=>{
  const text=[item.category,item.name].join(' ').toLowerCase()
  if(text.includes('harvester'))return 1
  if(text.includes('rotavator'))return 2
  if(text.includes('cultivator'))return 3
  if(text.includes('seed'))return 4
  if(text.includes('sprayer'))return 5
  return 0
 }
 const catTasks=[ [0,1], [2], [1], [1], [0], [] ]
 machines=rentals.items.map(item=>{
  const i=catIndex(item)
  return {
   name:item.label||item.name,
   hp:0,
   km:null,
   rating:null,
   tasks:catTasks[i]||[],
   i,
   rental:item,
   available:item.status==='available',
   rate:Number(item.price)||0,
   billingUnit:item.billingUnit||'hourly',
   unitLabel:item.unitLabel||'hr',
   isDemo:Boolean(item.isDemo)
  }
 })
}
function rentalBanner(){
 const label=tr('Book on WhatsApp|व्हाट्सऐप से बुक करें|વોટ્સએપ પર બુક કરો|व्हॉट्सॲपवर बुक करा')
 const url=rentals.whatsapp?'https://wa.me/'+rentals.whatsapp:''
 return `<aside class="voiceInvite">${icon('mic')}<div><strong>${label}</strong><div>${tr('Say the machine, date, time, field size with unit and payment method. Confirm the estimate in chat.|मशीन, तारीख, समय, खेत का रकबा इकाई सहित और भुगतान का तरीका बताएं। चैट में किराया जांचें।|મશીન, તારીખ, સમય, એકમ સાથે જમીનનું માપ અને ચુકવણીની રીત જણાવો. ચેટમાં ભાડું તપાસો.|यंत्र, तारीख, वेळ, एककासह शेताचे क्षेत्र आणि पैसे देण्याची पद्धत सांगा. चॅटमध्ये भाडे तपासा.')}</div></div>
 ${url?`<a class="primary" href="${url}" target="_blank" rel="noopener">WhatsApp ${icon('arrow')}</a>`:'<small>WhatsApp consent or sender setup required</small>'}
 ${btn('manualRental',tr('Book manually|खुद बुक करें|જાતે બુક કરો|स्वतः बुक करा'),'link')}</aside>`
}
function rentalHistory(){
 return `<div class="line"><small>Shared bookings · IST · Demo inventory</small>${btn('refreshRentals','Refresh','link')}</div>
 ${rentals.orders.map(b=>{
 const d=b.booking_requests?.[0]?.details||b.booking_requests?.details||{}
 return `<article class="panel"><div class="line"><strong>${esc(b.machines?.name)} · ${esc(b.booking_code)}</strong><b>${b.status==='pending'?'Awaiting admin approval':esc(b.status)}</b></div>
 <p>${esc(farmer.name)} · ${esc(b.source_channel)} · ${rentalTime(b.requested_slot_start)}</p>
 <p>${esc([d.area,d.unit,d.acres?`(${d.acres} acres)`:'',d.crop,d.village,d.notes].filter(Boolean).join(' · '))}</p>
 <strong>${d.billingUnit==='per_acre'?`${esc(d.acres||d.area)} acre × ${fmt(b.rate)} /acre`:d.billingUnit==='per_day'?`${esc(d.days||1)} day × ${fmt(b.rate)} /day`:`${esc(d.hours)} hr × ${fmt(b.rate)} /hr`} · ${b.status==='completed'?'Final bill':'Estimate'} ${fmt(b.estimate)}</strong> · ${esc(b.payment_method)}
 <p>${esc(b.decision_reason)}</p>
 ${btn('bill:'+b.id,b.status==='completed'?'View final bill':'View estimate','link')}
 ${['completed','cancelled','rejected'].includes(b.status)?btn('repeatRental:'+b.id,'Re-book','link'):''}
 ${['pending','approved'].includes(b.status)&&Date.parse(b.requested_slot_start)>Date.now()?btn('cancelRental:'+b.id,'Cancel request','link'):''}</article>`
 }).join('')||'<p>No requests yet.</p>'}
 <h2>WhatsApp updates</h2>${rentals.history.map(n=>`<div class="panel"><small>${rentalTime(n.created_at)} · ${esc(n.status)}</small><p>${esc(n.body||'Preparing update…')}</p></div>`).join('')||'<p>No messages yet.</p>'}`
}
async function refreshRentalPage(){
 try{await reloadRentals();if(page===2&&!modal.open)render()}catch{toast('Unable to refresh bookings.')}
}
function showBill(id){
 const b=rentals.orders.find(x=>x.id===id)
 if(!b)return
 const d=b.booking_requests?.[0]?.details||b.booking_requests?.details||{}
 const w=b.jobs?.[0]?.work||b.jobs?.work
 if(b.status==='completed'&&w){
  d.hours=w.hours??d.hours
  d.acres=w.actualAcres??d.acres
 }
 popup((b.status==='completed'?'Final bill · ':'Estimate · ')+b.booking_code,`<strong>${esc(b.machines?.name)}</strong><p>${esc(farmer.name)} · ${esc(d.village)}</p>
 <p>${rentalTime(b.requested_slot_start)} · ${esc(d.area)} ${esc(d.unit)} · ${esc(d.crop)}</p>
 <p>${d.billingUnit==='per_acre'?`${esc(d.acres||d.area)} acre × ${fmt(b.rate)} /acre`:d.billingUnit==='per_day'?`${esc(d.days||1)} day × ${fmt(b.rate)} /day`:`${esc(d.hours)} hr × ${fmt(b.rate)}`} · ${esc(b.payment_method)}</p>
 ${w?.lateDays?"Late days: "+esc(w.lateDays)+" · "+fmt(w.lateFee):""} ${w?.hours?"Meter "+esc(w.startMeter)+" – "+esc(w.endMeter)+" · Idle "+esc(w.idle)+" h · "+esc(w.actualAcres)+" ac":""}<h2>${fmt(b.estimate)}</h2><p>GST: ₹0 (Exempt — Farm Machinery Hire)</p><p>${esc(b.status)}${b.status==='completed'?' · Final Bill':' · Estimate only. No payment collected.'}</p>${btn('print','Print / PDF','primary')}`)
}
function manualRental(i,repeatId){
 const f=farm()
 if(!rentals.items.length)return toast('Inventory unavailable. Reload to retry.')
 const initial=machines[i]?.rental
 popup('Request equipment',`<form id="rentalForm">
 <label>Machine · Rate<select name="machine">${rentals.items.map(x=>option(x.id,x.label+' · '+fmt(x.price)+'/'+(x.unitLabel||'hr'),initial?.id)).join('')}</select></label>
 <label>Saved plot<select name="plot"><option value="">Enter a field</option>${(rentals.fields||[]).map(x=>option(x.id,x.name+' · '+x.crop+' · '+x.original_area+' '+x.original_unit,'')).join('')}</select></label>
 <label>Conversion district<select name="district">${(rentals.units||[]).map(x=>option(x.district,x.district,'demo')).join('')}</select></label>
 <label>Village / farm address<input name="village" required maxlength="120" value="${esc(f.name)}"></label>
 <div class="row"><label>Area<input name="area" type="number" min=".01" max="999999" step=".01" value="${esc(f.area)}" required></label>
 <label>Unit<select name="unit">${['Acre','Bigha','Vigha','Hectare'].map(u=>option(u,u,f.unit)).join('')}</select></label></div>
 <small id="acrePreview" style="display:block;margin:-4px 0 8px;color:var(--muted)"></small>
 <label>Crop<input name="crop" maxlength="90" required></label>
 <div class="row"><label>Date<input name="date" type="date" required></label><label>Time (IST)<input name="time" type="time" required></label></div>
 <div class="row"><label id="durationLabel">Hours<input name="hours" required type="number" min=".5" step=".5" max="24"></label>
 <label id="daysWrap" hidden>Days<input name="days" type="number" min="1" step="1" max="30" value="1"></label>
 <label>Payment<select name="payment">${['Cash','UPI','Khata'].map(x=>option(x,x,data.pay)).join('')}</select></label></div>
 <label>Additional needs<input name="notes" maxlength="120"></label>
 <small>Demo inventory · Requests are saved to Supabase. No money will be charged.</small>
 <button class="primary">Check availability</button></form><div id="quote" role="status"></div>`)
 const form=$('#rentalForm'),output=$('#quote')
 const old=rentals.orders.find(b=>b.id===repeatId)?.booking_requests
 const details=old?.[0]?.details||old?.details
 if(details)for(const k of ['machine','area','unit','village','crop','hours','payment','notes']){
   if(details[k])form.elements[k].value=details[k]
 }
 let revision=0
 const syncUnitUI=()=>{
  const selected=rentals.items.find(x=>x.id===form.elements.machine.value)
  const isDay=selected?.billingUnit==='per_day'
  $('#daysWrap').hidden=!isDay
  $('#durationLabel').hidden=isDay
  form.elements.hours.required=!isDay
  if(isDay)form.elements.hours.value='1'
  const a=Number(form.elements.area.value)||0,u=form.elements.unit.value
  const factor=rentals.units.find(x=>x.district===form.elements.district.value)
  const ac=a*({Acre:1,Hectare:2.47105,Bigha:factor?.bigha,Vigha:factor?.vigha}[u]||1)
  $('#acrePreview').textContent=(a>0?'Standardized size: '+ac.toFixed(2)+' acres':'')+(isDay?' · ₹1,000 refundable deposit':'')
 }
 syncUnitUI()
 form.elements.district.onchange=syncUnitUI
 form.elements.plot.onchange=()=>{
  const p=rentals.fields.find(x=>x.id===form.elements.plot.value)
  if(!p)return
  form.elements.area.value=p.original_area||p.area_acres
  form.elements.unit.value=p.original_unit||'Acre'
  form.elements.crop.value=p.crop
  form.elements.village.value=p.village
  form.elements.district.value=p.district||'demo'
  syncUnitUI()
 }
 form.elements.machine.onchange=syncUnitUI
 form.elements.area.oninput=syncUnitUI
 form.elements.unit.onchange=syncUnitUI
 form.oninput=()=>{revision++;output.replaceChildren()}
 async function check(path,details){
  const version=++revision
  form.querySelector('button').disabled=true
  output.textContent='Checking schedule…'
  try{
   const r=await rentalAPI(path,details)
   if(r.booked){modal.close();go(2);await refreshRentalPage();return}
   if(version!==revision)return
   if(r.missing){output.textContent='Check '+r.missing.join(', ');return}
   if(r.creditDenied){output.textContent='Insufficient Khata credit. Choose Cash or UPI.';return}
   if(r.alternatives){
    output.textContent='Unavailable. Choose another time.'
    if(r.ref){
     const wait=document.createElement('button')
     wait.textContent='Join waiting list'
     wait.onclick=async()=>{
      wait.disabled=true
      const res=await fetch('/api/operations/wait?view=farmer',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({request:r.ref,token:crypto.randomUUID()})})
      output.textContent=res.ok?'Added. Check My Khata → Waiting list.':'Could not join. Refresh and try again.'
     }
     output.append(wait)
    }
    for(const slot of r.alternatives){
     const button=document.createElement('button')
     button.className='link';button.textContent=rentalTime(slot)
     button.onclick=()=>{
      const parts=new Date(slot).toLocaleString('sv-SE',{timeZone:'Asia/Kolkata'}).slice(0,16).split(' ')
      form.elements.date.value=parts[0];form.elements.time.value=parts[1];form.requestSubmit()
     }
     output.append(button)
    }
   }else{
    output.innerHTML=`<p>Available · ${fmt(r.price)} /${r.unit==="per_day"?"day":r.unit==="per_acre"?"acre":"hr"}</p><h2>Estimate ${fmt(r.total)}</h2><button class="primary">Confirm and request approval</button>`
    const submit=r.ref?'/'+r.ref+'/submit':path
    output.querySelector('button').onclick=()=>check(submit,{})
   }
   output.scrollIntoView({block:'nearest'})
  }catch(e){output.textContent=e.message+' Review My Bookings before retrying.'}
  finally{form.querySelector('button').disabled=false}
 }
 form.onsubmit=e=>{e.preventDefault();check('/quote',Object.fromEntries(new FormData(form)))}
}
setInterval(()=>{if(!demo&&farmer&&page===2&&!document.hidden&&!modal.open)refreshRentalPage()},20000)