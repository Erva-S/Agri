async function adminBookings(headers,force=false){
 const box=document.querySelector('#orders'),queue=document.querySelector('#queue'),feedback=document.querySelector('#feedback')
 if(!force&&(queue.contains(document.activeElement)||queue.querySelector('[data-dirty]')))return
 box.hidden=false
 try{
  const response=await fetch('/api/admin/bookings',{headers,cache:'no-store'})
  if(!response.ok)throw Error()
  const {orders,operators}=await response.json()
  const finBox=document.querySelector('#finance'),finCards=document.querySelector('#finance-cards')
  if(finBox&&finCards){
   let approvedRev=0,pendingRev=0,approvedCount=0,pendingCount=0
   const methods={}
   for(const b of orders){
    const amt=Number(b.estimate)||0
    if(b.status==='approved'||b.status==='completed'){
     approvedRev+=amt;approvedCount++
     const pm=b.payment_method||'Other'
     methods[pm]=(methods[pm]||0)+amt
    }else if(b.status==='pending'){pendingRev+=amt;pendingCount++}
   }
   finCards.replaceChildren()
   const addStat=(label,val)=>{
    const c=document.createElement('div');c.className='stat-card'
    const s=document.createElement('small');s.textContent=label
    const st=document.createElement('strong');st.textContent=val
    c.append(s,st);finCards.append(c)
   }
   addStat('Approved + completed value','₹'+approvedRev.toLocaleString('en-IN'))
   addStat('Pending Pipeline','₹'+pendingRev.toLocaleString('en-IN'))
   addStat('Bookings (Approved / Pending)',approvedCount+' / '+pendingCount)
   const pmText=Object.entries(methods).map(([k,v])=>k+': ₹'+v.toLocaleString('en-IN')).join(' · ')||'No approved payments yet'
   addStat('Booking method · not collections',pmText)
   finBox.hidden=false
  }
  queue.replaceChildren()
  if(!orders.length)queue.textContent='No requests yet.'
  for(const b of orders){
   const req=b.booking_requests?.[0]||b.booking_requests||{},d=req.details||{}
   const card=document.createElement('article')
   queue.append(card)
   const add=(type,text)=>{
    const el=document.createElement(type)
    el.textContent=text;card.append(el);return el
   }
   add('strong',[b.booking_code,b.status,b.source_channel].join(' · '))
   add('p',b.farmers.full_name+' · '+b.farmers.phone)
   add('p',[equipmentName(b.machines?.name),d.area+' '+d.unit,d.crop,d.village,d.notes].filter(Boolean).join(' · '))
   add('p',new Date(b.requested_slot_start).toLocaleString('en-IN',{timeZone:'Asia/Kolkata'})+' IST · '+d.hours+' hr × ₹'+b.rate+' · '+b.payment_method)
   add('strong','Estimate ₹'+b.estimate)
   if(req.transcript)add('p',(req.detected_language||'Voice')+' · '+req.transcript)
   if(b.decision_reason)add('p',b.decision_reason)
   if(b.status!=='pending'){
    if(b.status==='approved')add('p',operators.find(o=>o.id===b.reserved_operator)?.full_name||'Assigned')
    continue
   }
   add('p','Slot held · Availability rechecked on approval')
   const select=add('select','')
   select.ariaLabel='Assign operator'
   for(const op of operators)select.add(new Option(op.full_name,op.id))
   select.value=b.reserved_operator
   const approve=add('button','Assign and approve')
   const reason=add('input','')
   reason.placeholder='Rejection reason in farmer language'
   reason.maxLength=300
   const reject=add('button','Reject')
   card.oninput=()=>card.dataset.dirty='1'
   async function decide(action,body){
    approve.disabled=reject.disabled=true
    try{
     const r=await fetch('/api/admin/bookings/'+b.id+'/'+action,{method:'POST',headers:{...headers,'Content-Type':'application/json'},body:JSON.stringify(body)})
     if(!r.ok)throw Error()
     feedback.textContent=b.booking_code+' updated'
     await adminBookings(headers,true)
    }catch{feedback.textContent='Check availability, operator or status. Refresh before retrying.'}
    finally{approve.disabled=reject.disabled=false}
   }
   approve.onclick=()=>decide('approve',{operator:select.value})
   reject.onclick=()=>reason.value.trim()?decide('reject',{reason:reason.value.trim()}):reason.focus()
  }
 }catch{feedback.textContent='Could not refresh booking requests.'}
}
