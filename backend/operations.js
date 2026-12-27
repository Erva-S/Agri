const express=require('express')
const {randomUUID}=require('node:crypto')
const {rateLimit}=require('express-rate-limit')
const uuid=/^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/
const actions={
 farmer:{farm:'district name village area unit crop pin?',wait:'request',withdraw:'request'},
 operator:{start:'booking meter',pause:'booking reason',resume:'booking',invoice:'booking endMeter actualAcres idle photo farmerConfirmed',diesel:'booking litres price meter',payment:'booking amount method reference verified',issue:'booking condition verified',return:'booking condition damage verified'},
 mechanic:{service:'machine meter interval amount reason',part:'name quantity minimum amount',repair:'machine reason amount'},
 admin:{credit:'farmer amount',correction:'booking original reason verified',units:'district bigha vigha',rate:'machine amount travel',leave:'worker start end',operator:'worker name phone active',hire:'name phone',equipment:'code name category model basis amount travel',missed:'phone reason',followup:'original reason',wage:'worker amount',payroll:'worker amount reference',emi:'machine amount due status reference',subsidy:'machine amount status reference',group:'name village phone machine crop members amount',expense:'machine amount reason',status:'machine status',reschedule:'booking start reason'}
}
const numbers='amount meter endMeter actualAcres idle litres price damage interval quantity minimum area bigha vigha travel'.split(' ')
function check(role,k,input){
 const schema=(role==='admin'?{...actions.operator,...actions.mechanic,...actions.admin}:actions[role])
 if(!schema||!Object.hasOwn(schema,k))throw Error()
 const p={}
 for(const field of schema[k].split(' ')){
  const key=field.replace('?','')
  const v=String(input[key]??'').trim()
  if(!v&&field.endsWith('?'))continue
  if(!v||v.length>(key==='photo'?1500000:key==='members'?2500:250))throw Error()
  if(['machine','worker','farmer','request','original','booking'].includes(key)&&!uuid.test(v))throw Error()
  if(numbers.includes(key)){
   if(!/^\d{1,8}(\.\d{1,5})?$/.test(v)||(+v===0&&!['meter','damage','idle','minimum','travel','quantity','amount'].includes(key))||key==='amount'&&(!/^\d+(\.\d\d?)?$/.test(v)||+v===0&&!['credit','part','service'].includes(k)))throw Error()
   p[key]=Number(v)
  }else if(['verified','farmerConfirmed'].includes(key)){
   if(input[key]!==true)throw Error()
   p[key]=true
  }else if(['start','end','due'].includes(key))p[key]=new Date(v).toISOString()
  else p[key]=v
 }
 if(k==='invoice'&&!/^data:image\/jpeg;base64,\/9j\/[A-Za-z0-9+/=]+$/.test(p.photo))throw Error()
 if(p.method&&!['Cash','UPI'].includes(p.method))throw Error()
 if(p.phone&&!/^\+?[0-9]{10,15}$/.test(p.phone))throw Error()
 if(k==='subsidy')p.claim=Math.round(p.amount*40)/100
 if(k==='group'){
  p.families=p.members.split('\n').map(line=>{
   let [phone,area,date,time,hours]=line.trim().split(/[ ,]+/)
   if(!/^\+?\d{10,15}$/.test(phone)||!/^\d{4}-\d{2}-\d{2}$/.test(date)||!/^\d{2}:\d{2}$/.test(time)||!(+area>0&&+hours>0))throw Error()
   if(phone.length===10)phone='+91'+phone
   return {phone,area,date,time,hours}
  })
  if(p.families.length>20)throw Error()
 }
 if(k==='farm'&&!['Bigha','Acre','Vigha','Hectare'].includes(p.unit))throw Error()
 if(k==='status'&&!['maintenance','available','unavailable'].includes(p.status))throw Error()
 return p
}
function install(app,store,auth,staff,env){
 const api=store.api
 async function rows(path){
  const result=[]
  for(let offset=0;;offset+=500){
   const page=await api(path+'&limit=500&offset='+offset)
   result.push(...page)
   if(page.length<500)return result
  }
 }
 const router=express.Router()
 app.use('/api/operations',rateLimit({windowMs:60000,limit:90}),router)
 router.use((req,res,next)=>{
  res.set('Cache-Control','no-store')
  const user=req.query.view==='farmer'?null:staff.getSession(req)
  const farmer=auth.farmerId(req)
  if(!user&&!farmer)return res.sendStatus(401)
  req.person=user||{role:'farmer',id:farmer}
  if(req.method==='POST'&&!req.is('application/json'))return res.sendStatus(415)
  next()
 })
 router.use(express.json({limit:'2mb'}))
 router.get('/',async(req,res)=>{
  try{
   const {role,id}=req.person
   const personal=role==='farmer',admin=role==='admin',tech=role==='mechanic'
   const filter=personal?'&farmer_id=eq.'+id:''
   const [orders,events,fleet,people,workers,limits,fields,units,queue,jobs]=await Promise.all([
    tech?[]:rows('bookings?select=id,booking_code,farmer_id,machine_id,attachment,reserved_operator,status,billing_unit,rate,estimate,payment_method,requested_slot_start,requested_slot_end,created_at,fields(village,crop,area_acres)&machine_id=not.is.null&order=created_at.desc,id'+filter),
    rows('dharti_events?select=*&order=created_at.desc,id'+(personal?'&farmer=eq.'+id+'&kind=in.(payment,correction,invoice,issue,return)':tech?'&kind=in.(service,repair,part)':admin?'':'&kind=in.(invoice,issue,return,start,payment,correction,diesel,leave)')),
    rows('rental_rates?select=*,machines(name,status,category,last_meter_reading,machine_code)&order=machine_id'),
    admin||role==='operator'?rows('farmers?select=id,full_name,phone,village&order=id'):[],
    personal||tech?[]:rows('profiles?select=id,full_name,phone,is_active&role=eq.operator&order=id'),
    admin||personal?rows('dharti_limits?select=*&order=farmer'+(personal?'&farmer=eq.'+id:'')):[],
    personal?rows('fields?select=*&order=created_at.desc,id'+filter):[],
    await api('dharti_units?select=*'),
    admin||personal?rows('dharti_queue?select=*&order=created_at,id'+filter):[],
    tech?[]:rows('jobs?select=id,operator_id,booking_id,status,work,scheduled_start,scheduled_end&order=id'+filter)
   ])
   res.json({role,orders,events,fleet,people,workers,limits,fields,units,queue,jobs})
  }catch{res.status(503).json({error:'Cannot load operations. Check Supabase and refresh.'})}
 })
 router.get('/photo/:id',async(req,res)=>{
  if(!uuid.test(req.params.id)||!['admin','operator'].includes(req.person.role))return res.sendStatus(403)
  const [row]=await api('dharti_photos?select=image&id=eq.'+req.params.id)
  if(!row)return res.sendStatus(404)
  res.type('jpeg').send(Buffer.from(row.image.split(',')[1],'base64'))
 })
 router.post('/:action',async(req,res)=>{
  const {role,id}=req.person,k=req.params.action
  try{
   const payload=check(role,k,req.body)
   if(role==='farmer')payload.farmer=id
   if(!uuid.test(req.body.token))throw Error()
   if(k==='group')return res.json({count:await api('rpc/dharti_group','POST',{payload,token:req.body.token,who:role+':'+id})})
   if(k==='equipment')await api('rpc/dharti_add_machine','POST',{payload})
   else if(k==='status')await api('machines?id=eq.'+payload.machine,'PATCH',{status:payload.status})
   else if(k==='hire'){
    const key=env.SUPABASE_SERVICE_ROLE_KEY
    const result=await fetch(env.SUPABASE_URL+'/auth/v1/admin/users',{method:'POST',redirect:'error',
     headers:{apikey:key,Authorization:'Bearer '+key,'Content-Type':'application/json'},
     body:JSON.stringify({email:'operator-'+req.body.token+'@example.invalid',password:randomUUID(),ban_duration:'876000h',email_confirm:true})})
    if(!result.ok)throw Error()
    const user=await result.json()
    await api('profiles','POST',{id:user.id,role:'operator',full_name:payload.name,phone:payload.phone,demo:true})
   }else return res.json(await api('rpc/dharti_record','POST',{k,payload,who:role+':'+id,token:req.body.token}))
   res.json({ok:true})
  }catch{res.status(409).json({error:'Could not save. Check permissions, values, schedule and balance. Refresh before retrying.'})}
 })
}
module.exports={install,check}
