const test=require('node:test')
const assert=require('node:assert/strict')
const twilio=require('twilio')
const createApp=require('./server')
const gateway=require('./openwa')
const workflow=require('./workflow')
const open=require('./registrations')

test('imported profile starts with language and keeps the entire confirmed farm address',async()=>{
  let saved
  const respond=require('./conversation').createConversation('',async(key,field,text)=>({
    value:text.split(' ')[0],reply:'I heard @.'
  }),(...args)=>{saved=args})
  const body={CallSid:'test-import'}
  const initial=await respond(origin,true,body,null,null,{phone,farmer:{
    preferred_language:'en-IN',full_name:'Demo',village:'Anand',consent_updated_at:null
  }})
  assert.match(initial,/preferred language/)
  let turn=0
  const next=value=>respond(origin,false,{...body,...(value.length===1?{Digits:value}:{SpeechResult:value})},String(++turn))
  for(const v of ['1','Mira','1']) await next(v)
  const address='Anand near gate 2'
  assert.match(await next(address),/Anand near gate 2/)
  await next('1')
  assert.match(await next('1'),/WhatsApp/)
  assert.equal(saved,undefined)
  await next('1')
  assert.deepEqual(saved,['test-import','Mira',address,'en-IN',true])
})

test('only the first confirmed opt-in can enqueue a missing welcome',async()=>{
  let count=0
  const time=new Date().toISOString()
  const store=require('./supabase')({SUPABASE_URL:'https://kahlarlltjkxfakxnacw.supabase.co',SUPABASE_SERVICE_ROLE_KEY:'test'},async(url,opts)=>{
    if(url.includes('/rpc/')) return new Response(null,{status:204})
    if(opts.method==='GET') return Response.json([{id:'test',preferred_language:'en-IN',whatsapp_consent:true,
      consent_updated_at:time,whatsapp_onboarding:count?{status:'sent'}:null}])
    assert.match(opts.headers.Prefer,/ignore-duplicates/)
    count++
    return new Response(null,{status:201})
  })
  const params={p_phone:phone,p_time:time,p_consent:true}
  await store.complete({...params,p_consent:false})
  assert.equal(count,0)
  await store.complete(params)
  await store.complete(params)
  assert.equal(count,1)
})
const phone='+14155552671',origin='https://test.example.com'
const key='test'.repeat(10)
const env={TWILIO_ACCOUNT_SID:'mock',TWILIO_AUTH_TOKEN:'mock',TWILIO_MODE:'paid',
  TWILIO_FROM_NUMBER:'+14155552672',PUBLIC_BASE_URL:origin,REGISTRATION_STORE:'supabase',
  DHARTI_ADMIN_TOKEN:key,OPENWA_ENABLED:'true',OPENWA_BASE_URL:'http://127.0.0.1:2785',OPENWA_SESSION_ID:'demo',OPENWA_API_KEY:'mock'}

function fixture(t){
  const db=open(':memory:')
  t.after(()=>db.close())
  const calls=new Set(),sent=[]
  let farmer,event
  const store={
    find:()=>farmer,farmer:()=>farmer,list:()=>farmer?[{...farmer,whatsapp_onboarding:event}]:[],
    complete(p){
      if(calls.has(p.p_sid)) return
      calls.add(p.p_sid)
      if(!farmer && p.p_consent) event={event_id:'event',status:'pending',attempt_count:0}
      farmer={full_name:p.p_name,phone:p.p_phone,village:p.p_village,preferred_language:p.p_locale,whatsapp_consent:p.p_consent}
    },
    claim(){if(['pending','retrying'].includes(event?.status)){event.attempt_count++;return event}},
    update(e,values){Object.assign(e,values)}
  }
  const wa={health:async()=>'ready',prepare:async()=>({ptt:true,chatId:phone.slice(1)+'@c.us'}),
    send:async(data,id)=>{sent.push(id);return 'msg'}}
  return {db,store,wa,sent,calls}
}

test('signed incoming call, consent, completion, duplicate, returning correction and dashboard',async t=>{
  const {db,store,wa,sent,calls}=fixture(t)
  const app=createApp(env,undefined,async()=>null,db,{store,wa})
  const server=app.listen(0,'127.0.0.1')
  t.after(()=>server.close())
  await require('events').once(server,'listening')
  const base='http://127.0.0.1:'+server.address().port
  let id='one',turn=0
  async function post(path,params={}){
    const form={AccountSid:'mock',CallSid:id,From:phone,Direction:'inbound',...params}
    const signature=twilio.getExpectedTwilioSignature('mock',origin+path,form)
    const r=await fetch(base+path,{method:'POST',headers:{'X-Twilio-Signature':signature},body:new URLSearchParams(form)})
    assert.ok(r.ok)
    return r.text()
  }
  const end=async()=>{await post('/api/call-status',{CallStatus:'completed'});await new Promise(r=>setTimeout(r,15))}
  const next=value=>post('/api/handle-keypress?turn='+(++turn),value.length===1?{Digits:value}:{SpeechResult:value})
  await post('/api/voice')
  await next('1')
  await end()
  assert.equal(calls.size,0)
  id='two';turn=0
  await post('/api/voice')
  for(const v of ['1','Mira','1','Anand','1']) await next(v)
  assert.match(await next('1'),/WhatsApp/)
  await next('1')
  assert.equal(calls.size,0)
  await end();await end()
  assert.equal(calls.size,1)
  assert.deepEqual(sent,['event'])
  id='three';turn=0
  assert.match(await post('/api/voice'),/Welcome back.*Mira/)
  for(const v of ['3','Surat','1','1','1']) await next(v)
  await end()
  assert.equal(store.find().village,'Surat')
  assert.equal(sent.length,1)
  const url=base+'/api/admin/farmers'
  assert.equal((await fetch(url)).status,401)
  const rows=await (await fetch(url,{headers:{Authorization:'Bearer '+key}})).json()
  assert.equal(rows.length,1)
  assert.equal(rows[0].whatsapp_onboarding.status,'sent')
})

for(const locale of ['hi-IN','gu-IN','en-IN','mr-IN']) test('localized audio '+locale,async()=>{
  const wa=gateway(env,async(url,options)=>{
    const data=JSON.parse(options.body)
    if(url.includes('sarvam')){
      assert.equal(data.target_language_code,locale)
      assert.match(data.text,/voice note|वॉइस नोट|વૉઇસ નોટ|व्हॉइस नोट/)
      if(locale==='en-IN')assert.equal(data.text,'Welcome to Dharti Rental Equipment. Send a voice note to book the equipment.')
      return Response.json({audios:['T2dnUw==']})
    }
    assert.equal(options.headers['Idempotency-Key'],'event')
    assert.ok(url.endsWith('/messages/send-audio'))
    assert.equal(data.ptt,true)
    return Response.json({messageId:'ok'})
  })
  const audio=await wa.prepare({phone,preferred_language:locale,full_name:'Mira'})
  assert.equal(await wa.send(audio,'event'),'ok')
})

test('failed TTS sends Gujarati text, invalid phone rejected',async()=>{
  const wa=gateway(env,async(url,options)=>{
    if(url.includes('sarvam')) throw Error()
    assert.match(JSON.parse(options.body).text,/સ્વાગત/)
    assert.ok(url.endsWith('/send-text'))
    return Response.json({messageId:'ok'})
  })
  await assert.rejects(wa.prepare({phone:'123'}))
  assert.equal(await wa.send(await wa.prepare({phone,preferred_language:'gu-IN',full_name:'Mira'}),'event'),'ok')
})

test('database retry, offline gateway, disconnected session, ambiguous upload and retry',async t=>{
  const {db,store,wa,sent}=fixture(t)
  const jobs=workflow(db.connection,store,wa)
  const complete=store.complete
  store.complete=()=>{throw Error()}
  jobs.confirm('test',phone,'Mira','Anand','en-IN',true)
  jobs.ended('test','completed')
  await jobs.flush()
  assert.equal(store.find(),undefined)
  store.complete=complete
  db.connection.exec('update voice_queue set due=0')
  await jobs.flush()
  for(const status of ['unreachable','disconnected']){
    wa.health=async()=>status
    await jobs.deliver()
    assert.equal(store.list()[0].whatsapp_onboarding.error_code,status)
    assert.equal(store.find().full_name,'Mira')
  }
  wa.health=async()=>'ready'
  wa.send=async(data,id)=>{sent.push(id);if(sent.length===1) throw Error();return 'ok'}
  await jobs.deliver()
  wa.prepare=()=>assert.fail('must reuse same payload')
  await jobs.deliver()
  assert.deepEqual(sent,['event','event'])
  assert.equal(store.list()[0].whatsapp_onboarding.status,'sent')
})

test('no consent means no onboarding',async t=>{
  const {db,store,wa,sent}=fixture(t)
  const jobs=workflow(db.connection,store,wa)
  jobs.confirm('test',phone,'Mira','Anand','hi-IN',false)
  jobs.ended('test','completed')
  await jobs.flush()
  await jobs.deliver()
  assert.equal(store.find().whatsapp_consent,false)
  assert.equal(sent.length,0)
})

test('gateway verifies actual session status and restricts HTTP transport',async()=>{
  const configured={...env,OPENWA_SENDER_NUMBER:phone}
  const session=number=>gateway(configured,async()=>Response.json({status:'ready',phone:number}))
  assert.equal(await session(phone.slice(1)).health(),'ready')
  assert.equal(await session('14155552672').health(),'wrong_sender')
  for(const status of ['ready','qr_ready','disconnected']){
    const wa=gateway(env,async(url,options)=>{
      assert.equal(url,'http://127.0.0.1:2785/api/sessions/demo')
      assert.equal(options.headers['X-API-Key'],'mock')
      return Response.json({status})
    })
    assert.equal(await wa.health(),status==='ready'?'ready':'disconnected')
  }
  assert.equal(await gateway({...env,OPENWA_BASE_URL:'http://example.org'}).health(),'https_required')
  assert.equal(await gateway(env,async()=>{throw Error()}).health(),'unreachable')
})

test('confirmed work survives restart and missing callbacks require provider verification',async t=>{
  const {db,store,wa,calls}=fixture(t)
  workflow(db.connection,store,wa).confirm('one',phone,'Mira','Anand','hi-IN',true)
  db.connection.exec('update voice_queue set due=0')
  const jobs=workflow(db.connection,store,wa,async()=> 'completed')
  await jobs.flush()
  assert.equal(calls.size,1)
  jobs.confirm('two',phone,'Mira','Another','hi-IN',true)
  jobs.ended('two','failed')
  await jobs.flush()
  assert.equal(calls.size,1)
})

for(const scenario of ['manual','voice','demo']) test('verified browser session via '+scenario,async t=>{
  const signIn=scenario==='demo'?'voice':scenario
  const {db,store,wa}=fixture(t)
  let manual
  store.register=details=>manual={...details,id:'new'}
  const find=store.find
  store.farmer=store.find=()=>manual||(find()?{...find(),id:'new'}:null)
  const mobileDb=require('./mobile/registrations')(':memory:')
  t.after(()=>mobileDb.close())
  const connect=()=>({calls:{create:async options=>({
    sid:options.statusCallback?'out':'mobile',status:'queued'
  })}})
  let base
  if(signIn==='voice') store.complete({p_sid:'previous',p_name:'Previous Farmer',p_phone:phone,p_village:'Surat',p_locale:'en-IN',p_consent:false})
  const app=createApp({...env,TWILIO_MODE:scenario==='demo'?'trial':'paid',TWILIO_VERIFIED_TO:phone},connect,async()=>null,db,{store,wa,mobileDb,probe:()=>fetch(base+'/api/voice-health',{method:'POST'})})
  const server=app.listen(0,'127.0.0.1')
  t.after(()=>server.close())
  await require('events').once(server,'listening')
  base='http://127.0.0.1:'+server.address().port
  let cookie=''
  async function send(path,data){
    const r=await fetch(base+'/api/'+path,{method:data?'POST':'GET',headers:{cookie,'Content-Type':'application/json'},body:JSON.stringify(data)})
    if(r.headers.has('set-cookie'))cookie=r.headers.get('set-cookie').split(';')[0]
    return r
  }
  async function hook(path,values={},id='out'){
    const form={AccountSid:'mock',CallSid:id,...values}
    const signature=twilio.getExpectedTwilioSignature('mock',origin+path,form)
    const r=await fetch(base+path,{method:'POST',headers:{'X-Twilio-Signature':signature},body:new URLSearchParams(form)})
    assert.ok(r.ok)
    return r.text()
  }
  if(scenario==='voice'){
    const target=phone.slice(0,-1)+(phone.endsWith('1')?'2':'1')
    const request=await send('call',{phone:target,mobileSignIn:true,consent:true})
    assert.equal(request.status,202)
    const {loginToken}=await request.json()
    assert.ok(loginToken)
    const status=async()=> (await fetch(base+'/api/call/status',{headers:{'x-login-token':loginToken}})).json()
    assert.equal((await status()).status,'pending')
    await hook('/api/voice',{},'mobile')
    let turn=0
    for(const v of ['2','Mira','1','Anand','1'])
      await hook('/api/handle-keypress?turn='+(++turn),v.length===1?{Digits:v}:{SpeechResult:v},'mobile')
    const saved=await status()
    assert.ok(saved.status==='verified' && saved.sessionToken && saved.phone===target)
    assert.equal((await send('auth/me')).status,401)
  }
  const {code,direct,loginToken}=await (await send('call',{phone,signIn,consent:true})).json()
  assert.equal(loginToken,undefined)
  const original=cookie
  let first=await hook('/api/voice')
  if(scenario==='demo'){
    assert.equal(code,undefined)
    assert.equal(direct,true)
    assert.doesNotMatch(first,/numDigits="6"/)
  }else{
    assert.match(code,/^\d{6}$/)
    assert.match(first,/numDigits="6"/)
    await hook('/api/handle-keypress?turn=verify',{Digits:'000000'})
    first=await hook('/api/handle-keypress?turn=verify',{Digits:code})
  }
  assert.equal((await send('auth/me')).status,401)
  assert.equal((await send('auth/register',{})).status,403)
  if(signIn==='manual'){
    assert.equal((await (await send('auth/status',{})).json()).state,'form')
    assert.ok((await send('auth/register',{name:'Mira',language:'en-IN',village:'Anand',consent:false})).ok)
  }else{
    assert.match(first,/preferred language/)
    assert.doesNotMatch(first,/Previous Farmer|Surat/)
    let turn=0
    for(const v of ['1','Mira','1','Anand','1','1','2'])
      await hook('/api/handle-keypress?turn='+(++turn),v.length===1?{Digits:v}:{SpeechResult:v})
    await hook('/api/call-status',{CallStatus:'completed'})
    await app.jobs.tick()
    await send('auth/status',{})
  }
  assert.notEqual(cookie,original)
  assert.equal((await (await send('auth/me')).json()).name,'Mira')
  await send('auth/logout',{})
  assert.equal((await send('auth/me')).status,401)
})

test('consented demo requeues a prior welcome once per call',async()=>{
  const time=new Date().toISOString()
  let patches=0
  const event={status:'sent',event_id:'old',sent_at:'2020-01-01'}
  const store=require('./supabase')({SUPABASE_URL:'https://kahlarlltjkxfakxnacw.supabase.co',SUPABASE_SERVICE_ROLE_KEY:'test',TWILIO_MODE:'trial',TWILIO_VERIFIED_TO:phone},async(url,opts)=>{
    if(opts.method==='GET')return Response.json([{whatsapp_consent:true,consent_updated_at:time,whatsapp_onboarding:event}])
    if(opts.method==='PATCH'){
      patches++
      const change=JSON.parse(opts.body)
      assert.equal(change.status,'pending')
      event.event_id=change.event_id
    }
    return new Response(null,{status:204})
  })
  const p={p_sid:'demo',p_consent:true,p_time:time,p_phone:phone}
  await store.complete({...p,p_consent:false})
  assert.equal(patches,0)
  await store.complete(p)
  await store.complete(p)
  assert.equal(patches,1)
})

for(const [digit,intro,name,address,place] of [
 ['1','My name is Shyam.','Shyam','I am from Gomti Nagar, Lucknow.','Gomti Nagar Lucknow'],
 ['1','My full name is Shyam Ganesh','Shyam Ganesh','I live at Plot 42, near gate 3, Anand','Plot 42 near gate 3 Anand'],
 ['2','मेरा नाम श्याम है।','श्याम','मैं लखनऊ से हूँ।','लखनऊ'],
 ['3','મારું નામ શ્યામ છે','શ્યામ','મારું ગામ આણંદ છે','આણંદ'],
 ['4','माझे नाव श्याम आहे','श्याम','माझे गाव सातारा आहे','सातारा']
])test('clean registration readback and saved fields '+intro,async()=>{
 let saved
 const respond=require('./conversation').createConversation('',async(k,field,text)=>({value:text.split(' ')[0]}),(...args)=>{saved=args})
 const body={CallSid:'spoken'}
 await respond(origin,true,body,null,null,{phone})
 let turn=0
 const next=v=>respond(origin,false,{...body,...(v.length===1?{Digits:v}:{SpeechResult:v})},String(++turn))
 await next(digit)
 const readName=await next(intro)
 assert.ok(readName.includes(name))
 assert.doesNotMatch(readName,/my (full )?name is/i)
 await next('1')
 const readAddress=await next(address)
 assert.ok(readAddress.includes(place))
 assert.doesNotMatch(readAddress,/I am from|I live at/i)
 for(const v of ['1','1','1'])await next(v)
 assert.deepEqual(saved.slice(1,3),[name,place])
})
