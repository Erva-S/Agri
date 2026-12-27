const express=require('express')
const {rateLimit}=require('express-rate-limit')
const {validate}=require('./booking-speech')
const uuid=x=>typeof x==='string'&&/^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$/i.test(x)
const selection='id,booking_code,farmer_id,requested_slot_start,requested_slot_end,source_channel,status,decision_reason,rate,estimate,payment_method,reserved_operator,jobs(work),machines(name),booking_requests(details,transcript,detected_language)'
function rentals(app,store,auth,wa,env,db){
 const {api}=store
 async function catalog(){
  const rows=await api('rental_rates?select=machine_id,hourly,tariff,basis,attachment,demo,machines(name,status,machine_code,category),services(name,billing_unit)&order=hourly')
  return rows.map(x=>{
    const name=x.services.name||''
    const cat=(x.machines.category||'').toLowerCase()
    const billingUnit=x.basis||x.services.billing_unit||'hourly'
    const price=Number(x.tariff||x.hourly)
    const unitLabel=billingUnit==='per_acre'?'acre':billingUnit==='per_day'?'day':'hr'
    return {
      id:x.machine_id,name,label:x.attachment?'Tractor + Rotavator · '+x.machines.name:x.machines.name,price,demo:x.demo,
      status:x.machines.status,category:x.machines.category,billingUnit,unitLabel,
      isDemo:/^DEMO-/i.test(x.machines.machine_code||'')||Boolean(x.demo)
    }
  })
 }
 const act=(action,actor,ref,extra={})=>api('rpc/rental_action','POST',{action,actor,ref,...extra})
 const insert=async data=>(await api('booking_requests','POST',data,{Prefer:'return=representation'}))[0]
 const update=async(id,data)=>api('booking_requests?id=eq.'+id+'&booking_id=is.null','PATCH',{...data,updated_at:new Date().toISOString()})
 const savedField=async id=>(await api('fields?select=village,area_acres,original_area,original_unit,district&farmer_id=eq.'+id+'&order=created_at.desc&limit=1'))[0]
 const service={catalog,act,insert,update,api,selection,savedField}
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
   const fields=await api('fields?select=*&farmer_id=eq.'+actor+'&order=created_at.desc')
   const units=await api('dharti_units?select=*')
   return {items,orders,history,whatsapp,fields,units}
 }))
 app.post('/api/rentals/quote',route(async({actor,body})=>{
   const items=await catalog()
   const {details,missing}=validate(body,items)
   if(missing.length)return {missing}
   details.district=String(body.district||'demo').slice(0,100)
   const draft=await insert({farmer_id:actor,channel:'web',details})
   const quote=await act('quote',actor,draft.id)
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
