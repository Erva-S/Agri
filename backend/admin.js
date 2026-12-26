const {timingSafeEqual}=require('node:crypto')
const {rateLimit}=require('express-rate-limit')
module.exports=function admin(app,store,wa,env,staff){
  app.use('/api/admin',rateLimit({windowMs:60000,limit:60}),(req,res,next)=>{
    res.set('Cache-Control','no-store')
    if(staff?.isAdmin(req)) return next()
    const token=env.DHARTI_ADMIN_TOKEN
    const expected=Buffer.from('Bearer '+token)
    const actual=Buffer.from(req.get('Authorization')||'')
    if(!token || token.length<32 || actual.length!==expected.length || !timingSafeEqual(expected,actual))
      return res.sendStatus(401)
    next()
  })
  app.get('/api/admin/openwa',async(req,res)=>{
    const status=await wa.health()
    res.status(status==='ready'?200:503).json({status})
  })
  app.get('/api/admin/farmers',async(req,res)=>res.json(await store.list()))
  app.post('/api/admin/farmers/:id/opt-out',async(req,res)=>{
    if(!/^[0-9a-f-]{36}$/i.test(req.params.id)) return res.sendStatus(400)
    await store.optOut(req.params.id)
    res.sendStatus(204)
  })
}
