// Dedicated mobile deployment only. Do not route web sessions to this store.
const express = require('express')
const {createClient} = require('@supabase/supabase-js')
const {check} = require('../operations')
const {rateLimit} = require('express-rate-limit')

module.exports = function installDesk(app, env, staff) {
  if (!env.STAFF_ADMIN_PASSWORD || !env.STAFF_MECHANIC_PASSWORD) {
    throw Error('Configure mobile staff credentials before enabling the desk')
  }
  const db = createClient(env.SUPABASE_URL, env.SUPABASE_SERVICE_ROLE_KEY, {
    auth:{persistSession:false,autoRefreshToken:false}
  })
  const router = express.Router()
  app.use('/api/mobile-desk', rateLimit({windowMs:60000,limit:90}), router)
  router.use((req,res,next)=>{
    res.set('Cache-Control','no-store')
    const user = staff.getSession(req)
    if (!['admin','mechanic'].includes(user?.role)) return res.sendStatus(403)
    req.user=user
    next()
  },express.json({limit:'16kb'}))

  const run = async query=>{
    const {data,error}=await query
    if(error) throw error
    return data
  }
  const handle = fn=>async(req,res)=>{
    try { res.json(await fn(req)) }
    catch { res.status(409).json({error:'Check permissions, schedule, values and current status.'}) }
  }
  router.get('/',handle(async({user})=>{
    const admin=user.role==='admin'
    const machineRows=await run(db.from('machines').select('id,machine_code,name,status,last_meter_reading'))
    const attention=await run(db.from('mobile_attention').select('*').in('kind',
      admin?['callback','stock','subsidy','service','tool']:['stock','service']))
    const result={machines:machineRows,attention}
    if(admin){
      result.workers=await run(db.from('profiles').select('id,full_name,is_active').eq('role','operator'))
      result.queue=await run(db.from('mobile_waitlist').select('*').order('position'))
      result.orders=await run(db.from('bookings').select('id,booking_code,status,machine_id,attachment,reserved_operator,rate,estimate,requested_slot_start,requested_slot_end,farmers(full_name,phone),fields(village,crop,area_acres)').order('created_at',{ascending:false}))
    }
    return result
  }))
  router.get('/report',handle(async({user,query})=>{
    if(user.role!=='admin'||!(Date.parse(query.lo)<Date.parse(query.hi))) throw Error()
    return run(db.rpc('mobile_report',{lo:query.lo,hi:query.hi}))
  }))
  router.post('/:action',handle(async({user,body,params})=>{
    const k=params.action
    const admin=user.role==='admin'
    if(admin && ['approve','reject'].includes(k)){
      return run(db.rpc('rental_action',{action:k,actor:null,ref:body.booking,
        operator_choice:body.worker||null,reason:body.reason||null}))
    }
    if(admin && k==='availability'){
      return run(db.rpc('rental_slots',{mid:body.machine,begins:body.start,hours:body.hours,village_name:body.village}).limit(100))
    }
    if(admin && k==='retry'){
      const order=await run(db.from('bookings').select('requested_slot_start').eq('id',body.booking).eq('status','requested').single())
      return run(db.from('bookings').update(order).eq('id',body.booking).eq('status','requested')
        .eq('requested_slot_start',order.requested_slot_start).select('status').single())
    }
    if(admin && k==='reminders'){
      await run(db.rpc('dharti_reminders'))
      return {queued:true}
    }
    if(!['issue','return','payment','correction','service','repair','part','missed','followup','subsidy',
      'expense','rate','leave','wage','payroll','reschedule','group','units','emi'].includes(k)) throw Error()
    const payload=check(user.role,k,body)
    if(!body.token) throw Error()
    const args={who:user.role+':'+user.id,token:body.token,payload}
    return run(k==='group'?db.rpc('dharti_group',args):db.rpc('dharti_record',{...args,k}))
  }))
}
