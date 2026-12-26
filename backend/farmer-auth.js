const {randomBytes,randomInt}=require('node:crypto')
const {twiml}=require('twilio')
const express=require('express')
const {parsePhoneNumberFromString}=require('libphonenumber-js/max')

function validPhone(number){
  return typeof number==='string' && /^\+[1-9]\d{6,14}$/.test(number)
    && Boolean(parsePhoneNumberFromString(number)?.isValid())
}

function validProfile({name,village,language,consent}){
  return typeof name==='string' && /^\p{L}[\p{L}\p{M} .’'-]{1,89}$/u.test(name.trim()) &&
    typeof village==='string' && village.trim().length>0 && village.length<=120 &&
    ['en-IN','hi-IN','gu-IN','mr-IN'].includes(language) && typeof consent==='boolean'
}

// Only opaque cookies cross the browser boundary. Attempts expire on restart.
module.exports=function farmerAuth(app,store,env){
  const clients=new Map(), calls=new Map()
  const ttl=600, lifetime=604800
  const get=req=>req.headers.cookie?.match(/(?:^|;\s*)dharti_session=([a-f0-9]{64})(?:;|$)/)?.[1]
  function remove(key){
    const entry=clients.get(key)
    if(entry?.sid) calls.delete(entry.sid)
    clients.delete(key)
  }
  function issue(req,res,entry,seconds){
    remove(get(req))
    const key=randomBytes(32).toString('hex')
    clients.set(key,entry)
    setTimeout(()=>remove(key),seconds*1000).unref()
    res.cookie('dharti_session',key,{httpOnly:true,sameSite:'strict',secure:req.secure||env.NODE_ENV==='production',maxAge:seconds*1000})
    res.set('Cache-Control','no-store')
  }
  function login(req,res,f){
    issue(req,res,{id:f.id},lifetime)
    res.json({state:'signed-in'})
  }
  app.use('/api/auth',express.json({limit:'3kb'}),(req,res,next)=>{
    res.set('Cache-Control','no-store')
    if(req.method==='POST' && !req.is('application/json')) return res.sendStatus(415)
    next()
  })
  app.post('/api/auth/logout',(req,res)=>{
    remove(get(req))
    res.clearCookie('dharti_session')
    res.sendStatus(204)
  })
  app.get('/api/auth/me',async(req,res)=>{
    const id=clients.get(get(req))?.id
    if(!id)return res.sendStatus(401)
    const f=await store.farmer(id)
    if(!f)return res.sendStatus(401)
    res.json({id,name:f.full_name,phone:f.phone,village:f.village,language:f.preferred_language,
      demoOperator:/^\+[1-9]\d{6,14}$/.test(env.DEMO_OPERATOR_PHONE||'')?env.DEMO_OPERATOR_PHONE:null,
      support:/^\+[1-9]\d{6,14}$/.test(env.SUPPORT_PHONE||'')?env.SUPPORT_PHONE:null})
  })
  app.post('/api/auth/status',async(req,res)=>{
    const a=clients.get(get(req))
    if(!a)return res.status(401).json({error:'Sign-in expired. Please call again.'})
    if(a.id)return res.json({state:'signed-in'})
    if(a.state==='ready'){
      const farmer=await store.find(a.phone)
      if(clients.get(get(req))!==a)return res.sendStatus(409)
      if(farmer)return login(req,res,farmer)
      if(a.mode==='manual')a.state='form'
    }
    res.json({state:a.state})
  })
  app.post('/api/auth/register',async(req,res)=>{
    const a=clients.get(get(req))
    if(a?.state!=='form'||a.mode!=='manual')return res.sendStatus(403)
    const {name,village,language,consent}=req.body
    if(!validProfile({name,village,language,consent}))
      return res.status(400).json({error:'Check your full name, address and language.'})
    a.state='saving'
    try{
      const f=await store.register({phone:a.phone,full_name:name.trim(),village:village.trim(),preferred_language:language,whatsapp_consent:consent})
      if(clients.get(get(req))!==a)return res.sendStatus(409)
      login(req,res,f)
    }catch{a.state='form';res.status(503).json({error:'Could not confirm registration. Please retry.'})}
  })
  app.post('/api/auth/manual',async(req,res)=>{
    const {name,village,phone,language,consent=false}=req.body||{}
    if(!validPhone(phone))
      return res.status(400).json({error:'Enter a valid phone number with country code.'})
    if(!validProfile({name,village,language,consent}))
      return res.status(400).json({error:'Check your full name, address and language.'})
    try{
      const f=await store.register({phone,full_name:name.trim(),village:village.trim(),preferred_language:language,whatsapp_consent:consent})
      login(req,res,f)
    }catch{res.status(503).json({error:'Could not confirm registration. Please retry.'})}
  })
  return {
    farmerId:req=>clients.get(get(req))?.id,
    start(req,res,sid,phone,mode){
      // Only the local single-number trial demo can sign in by completing the interview.
      const direct=mode==='voice' && env.TWILIO_MODE==='trial' && phone===env.TWILIO_VERIFIED_TO &&
        env.NODE_ENV!=='production' && ['localhost','127.0.0.1'].includes(req.hostname) &&
        ['127.0.0.1','::1','::ffff:127.0.0.1'].includes(req.socket.remoteAddress) && !req.get('x-forwarded-for')
      const code=direct?undefined:String(randomInt(100000,1000000))
      const a={sid,phone,mode,code,tries:0,state:direct?'direct':'waiting'}
      calls.set(sid,a)
      issue(req,res,a,ttl)
      return code
    },
    saved(sid){
      const a=calls.get(sid)
      if(a?.state==='registering')a.state='ready'
    },
    verify(body,initial,origin,session){
      const a=calls.get(body.CallSid)
      if(!a)return
      const response=new twiml.VoiceResponse()
      if(a.state==='direct'){
        if(!initial)return response.hangup().toString()
        a.state='registering'
        return 'verified'
      }
      if(a.state!=='waiting')return initial?response.hangup().toString():undefined
      if(!initial && body.Digits===a.code){
        delete a.code
        if(a.mode==='voice'){a.state='registering';return 'verified'}
        a.state='ready'
        response.say('Verified. Please return to the Dharti website.')
        response.hangup()
      }else if(!initial && ++a.tries>=3){
        a.state='failed'
        response.say('Verification failed. Please start again.')
        response.hangup()
      }else{
        const action=origin+'/api/handle-keypress?turn=verify'+(session?'&session='+session:'')
        response.gather({input:'dtmf',numDigits:6,timeout:15,action,actionOnEmptyResult:true})
          .say({language:'en-IN',voice:'Google.en-IN-Standard-A'},(initial?'Welcome to Dharti Rental. ':'Try again. ')+'Only if you requested sign in, enter the six digits on your screen. Otherwise hang up.')
      }
      return response.toString()
    }
  }
}

