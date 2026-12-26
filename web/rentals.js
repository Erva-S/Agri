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
 for(const m of machines){
  const item=rentals.items.find(x=>x.name.toLowerCase()===categories[m.i].split('|')[0].slice(0,-1).toLowerCase())
  m.rental=item
  m.available=item?.status==='available'
  m.rate=item?Number(item.price):0
 }
}
function rentalBanner(){
 const label=tr('Book on WhatsApp|व्हाट्सऐप से बुक करें|વોટ્સએપ પર બુક કરો|व्हॉट्सॲपवर बुक करा')
 const url=rentals.whatsapp?'https://wa.me/'+rentals.whatsapp:''
 return `<aside class="voiceInvite">${icon('mic')}<div><strong>${label}</strong><div>${tr('Send a voice note with the machine, crop, land size and time. Confirm the estimate in chat.|मशीन, फसल, जमीन और समय का वॉइस नोट भेजें। चैट में किराया जांचें।|સાધન, પાક, જમીન અને સમયનો અવાજ સંદેશ મોકલો. ચેટમાં ખાતરી કરો.|यंत्र, पीक, जमीन आणि वेळेचा आवाज संदेश पाठवा. चॅटमध्ये पुष्टी करा.')}</div></div>
 ${url?`<a class="primary" href="${url}" target="_blank" rel="noopener">WhatsApp ${icon('arrow')}</a>`:'<small>WhatsApp consent or sender setup required</small>'}
 ${btn('manualRental',tr('Book manually|खुद बुक करें|જાતે બુક કરો|स्वतः बुक करा'),'link')}</aside>`
}
function rentalHistory(){
 return `<div class="line"><small>Shared bookings · IST · Demo inventory</small>${btn('refreshRentals','Refresh','link')}</div>
 ${rentals.orders.map(b=>{
 const d=b.booking_requests?.[0]?.details||b.booking_requests?.details||{}
 return `<article class="panel"><div class="line"><strong>${esc(b.machines?.name)} · ${esc(b.booking_code)}</strong><b>${b.status==='pending'?'Awaiting admin approval':esc(b.status)}</b></div>
 <p>${esc(farmer.name)} · ${esc(b.source_channel)} · ${rentalTime(b.requested_slot_start)}</p>
 <p>${esc([d.area,d.unit,d.crop,d.village,d.notes].filter(Boolean).join(' · '))}</p>
 <strong>${esc(d.hours)} hr × ${fmt(b.rate)} /hr · Estimate ${fmt(b.estimate)}</strong> · ${esc(b.payment_method)}
 <p>${esc(b.decision_reason)}</p>
 ${btn('bill:'+b.id,'View estimate','link')}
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
 popup('Estimate · '+b.booking_code,`<strong>${esc(b.machines?.name)}</strong><p>${esc(farmer.name)} · ${esc(d.village)}</p>
 <p>${rentalTime(b.requested_slot_start)} · ${esc(d.area)} ${esc(d.unit)} · ${esc(d.crop)}</p>
 <p>${esc(d.hours)} hr × ${fmt(b.rate)} · ${esc(b.payment_method)}</p>
 <h2>${fmt(b.estimate)}</h2><p>${esc(b.status)} · Estimate only. No payment collected.</p>${btn('print','Print / PDF','primary')}`)
}
function manualRental(i,repeatId){
 const f=farm()
 if(!rentals.items.length)return toast('Inventory unavailable. Reload to retry.')
 const initial=machines[i]?.rental
 popup('Request equipment',`<form id="rentalForm">
 <label>Machine · Hourly rate<select name="machine">${rentals.items.map(x=>option(x.id,x.label+' · '+fmt(x.price)+'/hr',initial?.id)).join('')}</select></label>
 <label>Village / farm address<input name="village" required maxlength="120" value="${esc(f.name)}"></label>
 <div class="row"><label>Area<input name="area" type="number" min=".01" max="999999" step=".01" value="${esc(f.area)}" required></label>
 <label>Unit<select name="unit">${['Acre','Bigha','Vigha','Hectare'].map(u=>option(u,u,f.unit)).join('')}</select></label></div>
 <label>Crop<input name="crop" maxlength="90" required></label>
 <div class="row"><label>Date<input name="date" type="date" required></label><label>Time (IST)<input name="time" type="time" required></label></div>
 <div class="row"><label>Hours<input name="hours" required type="number" min=".5" step=".5" max="24"></label>
 <label>Payment<select name="payment">${['Cash','UPI'].map(x=>option(x,x,data.pay)).join('')}</select></label></div>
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
   if(r.alternatives){
    output.textContent='Unavailable. Choose another time.'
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
    output.innerHTML=`<p>Available · ${fmt(r.price)} /hr</p><h2>Estimate ${fmt(r.total)}</h2><button class="primary">Confirm and request approval</button>`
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
