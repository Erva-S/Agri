const express=require('express')
const {rateLimit}=require('express-rate-limit')
const {validate}=require('./booking-speech')
const uuid=x=>typeof x==='string'&&/^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$/i.test(x)
const selection='id,booking_code,farmer_id,requested_slot_start,requested_slot_end,source_channel,status,decision_reason,rate,estimate,payment_method,reserved_operator,machines(name),booking_requests(details,transcript,detected_language)'
function rentals(app,store,auth,wa,env,db){
 const {api}=store
 async function catalog(){
  const rows=await api('rental_rates?select=machine_id,hourly,demo,machines(name,status,machine_code,category),services(name,billing_unit)&order=hourly')
  return rows.map(x=>{
    const name=x.services.name||''
    const cat=(x.machines.category||'').toLowerCase()
    let billingUnit=x.services.billing_unit||'hourly'
    let price=Number(x.hourly)||0
    if(cat==='seed_drill'||/seed/i.test(name)){billingUnit='per_acre';price=900}
    else if(cat==='harvester'||/harvester/i.test(name)){billingUnit='per_acre';price=2000}
    else if(/sprayer|pump|tool/i.test(name)){billingUnit='per_day';price=300}
    else if(cat==='tractor'||cat==='rotavator'||/tractor|rotavator/i.test(name)){billingUnit='hourly';price=1000}
    const unitLabel=billingUnit==='per_acre'?'acre':billingUnit==='per_day'?'day':'hr'
    return {
      id:x.machine_id,name,label:x.machines.name,price,demo:x.demo,
      status:x.machines.status,category:x.machines.category,billingUnit,unitLabel,
      isDemo:/^DEMO-/i.test(x.machines.machine_code||'')||Boolean(x.demo)
    }
  })
 }
 const act=(action,actor,ref,extra={})=>api('rpc/rental_action','POST',{action,actor,ref,...extra})
 const insert=async data=>(await api('booking_requests','POST',data,{Prefer:'return=representation'}))[0]
 const update=async(id,data)=>api('booking_requests?id=eq.'+id+'&booking_id=is.null','PATCH',{...data,updated_at:new Date().toISOString()})
 const service={catalog,act,insert,update,api,selection}
 const route=fn=>async(req,res)=>{
   try{res.json(await fn(req))}
   catch(e){res.status(409).json({error:'Could not confirm. Refresh the bookings and check the time, rate or operator before retrying.'})}
 }
 const json=express.json({limit:'6kb'})
 app.use('/api/rentals',rateLimit({windowMs:60000,limit:60}),json,(req,res,next)=>{
   res.set('Cache-Control','no-store')
   req.actor=auth.farmerId(req)
   if(!req.actor)return res.sendStatus(401)
   if(req.method==='POST'&&!req.is('application/json'))return res.sendStatus(415)
   next()
 })
 app.get('/api/rentals',route(async({actor})=>{
   const [items,orders,history]=await Promise.all([catalog(),
    api('bookings?select='+selection+'&farmer_id=eq.'+actor+'&order=created_at.desc&limit=100'),
    api('booking_notifications?select=created_at,body,status&farmer_id=eq.'+actor+'&order=created_at.desc&limit=30')])
   const f=await store.farmer(actor)
   const whatsapp=f?.whatsapp_consent&&/^\+\d{7,15}$/.test(env.OPENWA_SENDER_NUMBER)?env.OPENWA_SENDER_NUMBER.slice(1):null
   return {items,orders,history,whatsapp}
 }))
 app.post('/api/rentals/quote',route(async({actor,body})=>{
   const items=await catalog()
   const {details,missing}=validate(body,items)
   if(missing.length)return {missing}
   const item=items.find(x=>x.id===details.machine)
   const unitFactor={Acre:1,Bigha:0.625,Vigha:0.59,Hectare:2.47105}
   const acres=Number(((details.area||0)*(unitFactor[details.unit]||1)).toFixed(2))
   details.acres=acres
   details.billingUnit=item?.billingUnit||'hourly'
   details.unitLabel=item?.unitLabel||'hr'
   if(details.billingUnit==='per_day')details.days=Math.max(1,Number(body.days)||1)
   const draft=await insert({farmer_id:actor,channel:'web',details})
   const quote=await act('quote',actor,draft.id)
   if(item&&quote&&!quote.alternatives){
     const qty=item.billingUnit==='per_acre'?acres:item.billingUnit==='per_day'?details.days:details.hours
     const estimate=Math.round(item.price*qty)
     quote.rate=item.price
     quote.estimate=estimate
     quote.billingUnit=item.billingUnit
     quote.unitLabel=item.unitLabel
     if(quote.booking_id){
       await api('bookings?id=eq.'+quote.booking_id,'PATCH',{rate:item.price,estimate})
     }
   }
   return {ref:draft.id,details,...quote}
 }))
 app.post('/api/rentals/:id/:action',route(async({actor,params})=>{
   if(!uuid(params.id)||!['submit','cancel'].includes(params.action))throw Error()
   return act(params.action,actor,params.id)
 }))
 // Mounted after admin.js so every request passes the existing bearer check.
 app.get('/api/admin/bookings',route(async()=>{
   const [orders,operators]=await Promise.all([
    api('bookings?select='+selection+',farmers(full_name,phone)&order=created_at.desc&limit=100'),
    api('profiles?select=id,full_name&role=eq.operator&is_active=eq.true')])
   return {orders,operators}
 }))
 app.post('/api/admin/bookings/:id/:action',json,route(async({params,body})=>{
   if(!uuid(params.id)||!['approve','reject'].includes(params.action))throw Error()
   if(params.action==='approve'&&!uuid(body.operator))throw Error()
   if(params.action==='reject'&&(!body.reason?.trim()||body.reason.length>300))throw Error()
   return act(params.action,null,params.id,{operator_choice:body.operator||null,reason:body.reason||null})
 }))
 return require('./whatsapp-booking')(service,store,wa,env,db)
}
module.exports=rentals
