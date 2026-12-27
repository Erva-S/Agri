const test=require('node:test')
const assert=require('node:assert/strict')
const createApp=require('./server')
const twilio=require('twilio')
const origin='https://voice.example.com'
test('stale tunnel prevents dialing and permits immediate retry',async t=>{
  const phone='+919876543210'
  let dialed=false
  const db=require('./registrations')(':memory:')
  t.after(()=>db.close())
  const app=createApp({PUBLIC_BASE_URL:origin,TWILIO_ACCOUNT_SID:'mock',TWILIO_AUTH_TOKEN:'mock',
    TWILIO_FROM_NUMBER:'+14155552671',TWILIO_VERIFIED_TO:phone},
    ()=>{dialed=true},undefined,db,{probe:async()=>new Response('another server')})
  const server=app.listen(0,'127.0.0.1')
  t.after(()=>server.close())
  await require('node:events').once(server,'listening')
  for(let i=0;i<2;i++){
    const r=await fetch('http://127.0.0.1:'+server.address().port+'/api/call',{
      method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({phone,consent:true})})
    assert.equal(r.status,503)
    assert.match((await r.json()).error,/tunnel/)
  }
  assert.equal(dialed,false)
})
const localProbe=server=>({probe:(url,options)=>fetch('http://127.0.0.1:'+server().address().port+new URL(url).pathname,options)})

for(const mode of ['trial','paid']) test(mode,async t=>{
  const phone='+919876543210'
  const requests=[]
  const db=require('./registrations')(':memory:')
  t.after(()=>db.close())
  const app=createApp({
    PUBLIC_BASE_URL:origin+'/',
    TWILIO_ACCOUNT_SID:'mock',TWILIO_AUTH_TOKEN:'mock',
    TWILIO_FROM_NUMBER:'+14155552671',TWILIO_VERIFIED_TO:phone,TWILIO_MODE:mode
  },()=>({calls:{create:async options=>{
    requests.push(options)
    if(options.to!==phone) throw {code:21219}
    return {sid:'mock',status:'queued'}
  }}}),async (model,field,text,lang)=>field==='name'?null:({value:text,reply:lang.confirm[1]}),db,localProbe(()=>server))
  const server=app.listen(0,'127.0.0.1')
  t.after(()=>server.close())
  await require('node:events').once(server,'listening')
  const url='http://127.0.0.1:'+server.address().port
  for(const path of ['/','/signin.html','/api/health','/api/countries','/script.js','/style.css'])
    assert.equal((await fetch(url+path)).status,200)
  const post=(phone,consent=true)=>fetch(url+'/api/call',{method:'POST',
    headers:{'Content-Type':'application/json'},body:JSON.stringify({phone,consent,aadhaarLast4:'0123'})})
  assert.equal((await post('123')).status,400)
  assert.equal((await post(phone,false)).status,400)
  assert.deepEqual(await (await post(phone)).json(),{sid:'mock',status:'queued'})
  const voiceUrl=new URL(requests[0].url)
  assert.equal(voiceUrl.origin+voiceUrl.pathname,origin+'/api/voice')
  assert.equal(voiceUrl.searchParams.has('session'),mode==='trial')
  assert.equal(requests[0].method,mode==='trial'?undefined:'POST')
  assert.equal((await post(phone)).status,429)
  assert.equal(requests.length,1)
  assert.equal((await post('+14155552672')).status,mode==='trial'?403:502)
  assert.equal((await post('')).status,429)

  const tunnel=app.webhooks.listen(0,'127.0.0.1')
  t.after(()=>tunnel.close())
  await require('node:events').once(tunnel,'listening')
  const publicUrl='http://127.0.0.1:'+tunnel.address().port
  assert.equal((await fetch(publicUrl+'/api/call',{method:'POST'})).status,404)
  if(mode==='trial'){
    const callback=(url,params={},headers={})=>fetch(publicUrl+url.pathname+url.search,{
      method:'POST',headers,body:new URLSearchParams({AccountSid:'mock',CallSid:'mock',...params})
    })
    assert.equal((await callback(voiceUrl,{CallSid:'another'})).status,403)
    assert.equal((await callback(voiceUrl,{}, {'X-Twilio-Signature':'invalid'})).status,403)
    assert.equal((await callback(new URL(origin+'/api/voice?session=wrong'))).status,403)
    let url=voiceUrl
    for(const params of [{},{Digits:'1'},{SpeechResult:'Mira Shah'},{Digits:'1'},{SpeechResult:'Anand'}]){
      const r=await callback(url,params)
      assert.equal(r.status,200)
      const xml=await r.text()
      url=new URL(xml.match(/action="([^"]+)"/)[1].replaceAll('&amp;','&'))
      assert.equal(url.searchParams.get('session'),voiceUrl.searchParams.get('session'))
    }
    assert.equal(db.list().length,0)
    assert.match(await (await callback(url,{Digits:'1'})).text(),/Have a nice day/)
    assert.deepEqual({...db.list()[0],registered_utc:null},{registered_utc:null,name:'Mira Shah',village:'Anand',language:'en-IN',phone,aadhaar_last4:'0123'})
    assert.equal((await callback(voiceUrl)).status,403)
  }
  async function webhook(path,params,signed=true,base=publicUrl) {
    const body={AccountSid:'mock',CallSid:'CA0',...params}
    const signature=twilio.getExpectedTwilioSignature('mock',origin+path,body)
    const response=await fetch(base+path,{method:'POST',body:new URLSearchParams(body),
      headers:signed?{'X-Twilio-Signature':signature}:{}})
    if(!signed) return assert.equal(response.status,403)
    assert.equal(response.status,200)
    assert.match(response.headers.get('content-type'),/^text\/xml/)
    return response.text()
  }
  const action='/api/handle-keypress'
  await webhook('/api/voice',{},false)
  await webhook(action,{Digits:'1'},false)
  for(const [id,choice,locale,name,village,thanks] of [
    ['1','English','en-IN','Priya Shah','Anand','Have a nice day!'],
    ['2','Hindi','hi-IN','रीना सिंह','रामपुर','दिन शुभ'],
    ['3','Gujarati','gu-IN','મીરા પટેલ','નડિયાદ','દિવસ શુભ'],
    ['4','Marathi','mr-IN','मीरा देशमुख','सातारा','दिवस चांगला']
  ]) {
    const CallSid='CA'+id
    const instance=createApp({
      TWILIO_ACCOUNT_SID:'mock',TWILIO_AUTH_TOKEN:'mock',TWILIO_FROM_NUMBER:'+14155552671',
      TWILIO_VERIFIED_TO:phone,TWILIO_MODE:mode,PUBLIC_BASE_URL:origin
    },()=>({calls:{create:async()=>({sid:CallSid,status:'queued'})}}),async()=>null,db,localProbe(()=>local))
    const local=instance.listen(0,'127.0.0.1')
    t.after(()=>local.close())
    await require('node:events').once(local,'listening')
    const base='http://127.0.0.1:'+local.address().port
    const register=aadhaarLast4=>fetch(base+'/api/call',{method:'POST',headers:{'Content-Type':'application/json'},
      body:JSON.stringify({phone,consent:true,aadhaarLast4})})
    assert.equal((await register('123456789012')).status,400)
    assert.equal((await register('')).status,202)
    let turn=0
    const next=params=>webhook(action+'?turn='+(++turn),{CallSid,...params},true,base)
    const initial=await webhook('/api/voice',{CallSid},true,base)
    assert.match(initial,/dtmf speech.*numDigits="1".*preferred language/)
    assert.match(initial,/actionOnEmptyResult="true"/)
    assert.match(await next({Digits:'9'}),/repeat/)
    const prompt=await next(mode==='trial'?{Digits:id}:{SpeechResult:choice})
    assert.ok(prompt.includes('Google.'+locale+'-Standard-A'))
    assert.ok((await next({SpeechResult:name,Confidence:'0.1'})).includes(name))
    await next({Digits:'2'})
    assert.ok((await next({SpeechResult:name})).includes(name))
    await next({Digits:'1'})
    assert.ok((await next({})).includes('<Gather'))
    assert.ok((await next({SpeechResult:village})).includes(village))
    const end=await next({Digits:'1'})
    assert.ok(end.includes(thanks))
    assert.equal(db.list()[0].name,name)
    assert.equal(db.list()[0].village,village)
    assert.match(end,/<Hangup\/>/)
    assert.doesNotMatch(end,/<Gather/)
  }
  await webhook('/api/voice',{})
  for(let i=1;i<=3;i++) {
    const xml=await webhook(action+'?turn='+i,{})
    assert.ok(xml.includes(i===3?'<Hangup':'<Gather'))
  }
})

test('AI response and offline fallback',async t=>{
  const {interpret}=require('./conversation')
  const lang={confirm:['Your name is @.'],heard:'I heard @.',locale:'en-IN'}
  const mock=t.mock.method(global,'fetch',async()=>Response.json({
    choices:[{message:{content:JSON.stringify({value:'Mira',reply:lang.heard})}}]
  }))
  const result=await interpret('test','name','My name is Mira',lang)
  assert.deepEqual(result,{value:'Mira',reply:lang.heard})
  mock.mock.mockImplementation(async()=>{throw Error()})
  assert.equal((await interpret('test','name','My name is Mira',lang)).value,'Mira')
})

test('trial rejection with code zero is surfaced without leaking details',async t=>{
  const phone='+919876543210'
  const app=createApp({TWILIO_ACCOUNT_SID:'mock',TWILIO_AUTH_TOKEN:'mock',TWILIO_FROM_NUMBER:'+14155552671',
    TWILIO_VERIFIED_TO:phone,PUBLIC_BASE_URL:origin},()=>({calls:{create:async options=>{
      assert.deepEqual(Object.keys(options).sort(),['from','to','url'])
      throw {status:400,code:0,message:'Invalid or disallowed parameters provided - trial accounts secret'}
    }}}),undefined,require('./registrations')(':memory:'),localProbe(()=>server))
  const server=app.listen(0,'127.0.0.1')
  t.after(()=>server.close())
  await require('node:events').once(server,'listening')
  const r=await fetch('http://127.0.0.1:'+server.address().port+'/api/call',{method:'POST',
    headers:{'Content-Type':'application/json'},body:JSON.stringify({phone,consent:true})})
  assert.equal(r.status,400)
  const {error}=await r.json()
  assert.match(error,/trial account/)
  assert.doesNotMatch(error,/secret/)
})

test('loginToken status transitions: pending -> verified, wrong token, and expiry',async t=>{
  const phone='+919876543210'
  const db=require('./mobile/registrations')(':memory:')
  t.after(()=>db.close())
  const app=createApp({
    PUBLIC_BASE_URL:origin, TWILIO_ACCOUNT_SID:'mock', TWILIO_AUTH_TOKEN:'mock',
    TWILIO_FROM_NUMBER:'+14155552671', TWILIO_VERIFIED_TO:phone, TWILIO_MODE:'paid',
    REGISTRATION_STORE:'mobile', LOGIN_TOKEN_TTL_MS:'60000'
  },()=>({calls:{create:async()=>({sid:'CA_STATUS_1',status:'queued'})}}),
  async(_m,field,text,lang)=>({value:text,reply:lang.confirm[field==='name'?0:1]}),db,localProbe(()=>server))
  const server=app.listen(0,'127.0.0.1')
  t.after(()=>server.close())
  await require('node:events').once(server,'listening')
  const url='http://127.0.0.1:'+server.address().port

  const callRes=await fetch(url+'/api/call',{method:'POST',headers:{'Content-Type':'application/json'},
    body:JSON.stringify({phone,consent:true,mobileSignIn:true,bookEquipment:true})})
  assert.equal(callRes.status,202)
  const {loginToken}=await callRes.json()
  assert.match(loginToken,/^[a-f0-9]{64}$/)

  // Wrong or missing token returns expired (CallSid alone cannot be used)
  assert.deepEqual(await (await fetch(url+'/api/call/status',{headers:{'x-login-token':'wrong'}})).json(),{status:'expired'})
  assert.deepEqual(await (await fetch(url+'/api/call/status',{headers:{'x-login-token':'CA_STATUS_1'}})).json(),{status:'expired'})
  assert.deepEqual(await (await fetch(url+'/api/call/status')).json(),{status:'expired'})

  // Valid token starts as pending
  assert.deepEqual(await (await fetch(url+'/api/call/status',{headers:{'x-login-token':loginToken}})).json(),{status:'pending'})

  // Drive voice webhook through to save
  const tunnel=app.webhooks.listen(0,'127.0.0.1')
  t.after(()=>tunnel.close())
  await require('node:events').once(tunnel,'listening')
  const hookBase='http://127.0.0.1:'+tunnel.address().port
  const sendHook=async(p,params)=>{
    const body={AccountSid:'mock',CallSid:'CA_STATUS_1',...params}
    const sig=twilio.getExpectedTwilioSignature('mock',origin+p,body)
    const r=await fetch(hookBase+p,{method:'POST',body:new URLSearchParams(body),headers:{'X-Twilio-Signature':sig}})
    assert.equal(r.status,200)
    return r.text()
  }
  await sendHook('/api/voice',{})
  await sendHook('/api/handle-keypress?turn=1',{Digits:'1'})
  await sendHook('/api/handle-keypress?turn=2',{SpeechResult:'Kiran Patel'})
  await sendHook('/api/handle-keypress?turn=3',{Digits:'1'})
  await sendHook('/api/handle-keypress?turn=4',{SpeechResult:'Anand'})
  assert.match(await sendHook('/api/handle-keypress?turn=5',{Digits:'1'}),/How many acres/)
  assert.match(await sendHook('/api/handle-keypress?turn=6',{SpeechResult:'4.5 acres'}),/Which equipment/)
  await sendHook('/api/handle-keypress?turn=7',{SpeechResult:'Seed Drill'})
  await sendHook('/api/handle-keypress?turn=8',{Digits:'12012040'})
  await sendHook('/api/handle-keypress?turn=9',{SpeechResult:'9 AM'})
  const review=await sendHook('/api/handle-keypress?turn=10',{Digits:'2'})
  assert.match(review,/Seed Drill.*4.5 acres.*2 hours.*Press 1/)
  assert.equal((await (await fetch(url+'/api/call/status',{headers:{'x-login-token':loginToken}})).json()).status,'pending')
  assert.match(await sendHook('/api/handle-keypress?turn=11',{Digits:'1'}),/Request submitted/)
  await sendHook('/api/handle-keypress?turn=11',{Digits:'1'})

  const verifiedPayload = await (await fetch(url+'/api/call/status',{headers:{'x-login-token':loginToken}})).json()
  assert.equal(verifiedPayload.status,'verified')
  assert.equal(verifiedPayload.name,'Kiran Patel')
  assert.equal(verifiedPayload.village,'Anand')
  assert.equal(verifiedPayload.language,'en-IN')
  assert.equal(verifiedPayload.phone,phone)
  assert.match(verifiedPayload.sessionToken,/^[a-f0-9]{64}$/)
  const {bookings}=await (await fetch(url+'/api/farmer/bookings',{headers:{'x-farmer-session':verifiedPayload.sessionToken}})).json()
  assert.equal(bookings.length,1)
  assert.equal(bookings[0].services.code,'SEED_DRILL')
  assert.equal(bookings[0].fields.area_acres,4.5)
  assert.equal(bookings[0].requested_slot_start,'2040-01-12T03:30:00.000Z')
  assert.equal(bookings[0].requested_slot_end,'2040-01-12T05:30:00.000Z')

  // Manual sign-in must NOT overwrite or expose verified farmer's data
  const manualBlocked = await fetch(url+'/api/farmer/manual-signin',{
    method:'POST',headers:{'Content-Type':'application/json'},
    body:JSON.stringify({name:'Fake',village:'Other',phone})
  })
  assert.equal(manualBlocked.status,409)

  // Verified farmer creates a field + booking (status=requested, source_channel=app)
  const verifiedBook = await fetch(url+'/api/farmer/bookings',{
    method:'POST',
    headers:{'Content-Type':'application/json','x-farmer-session':verifiedPayload.sessionToken},
    body:JSON.stringify({
      serviceCode:'ROTAVATOR',
      requestedSlotStart:'2026-10-12T03:30:00.000Z',
      requestedSlotEnd:'2026-10-14T11:30:00.000Z',
      paymentMethod:'Cash on Delivery',
      totalPayableInr:11000,
      field:{name:'East Plot',village:'Anand',areaAcres:4.5,crop:'Wheat'}
    })
  })
  assert.equal(verifiedBook.status,201)
  const vbJson = await verifiedBook.json()
  assert.equal(vbJson.booking.status,'requested')
  assert.equal(vbJson.booking.source_channel,'app')

  // Unverified manual sign-in with another phone sees ONLY its own created records
  const unverifiedRes = await fetch(url+'/api/farmer/manual-signin',{
    method:'POST',headers:{'Content-Type':'application/json'},
    body:JSON.stringify({name:'Manu',village:'Pipariya',phone:'+919876540001'})
  })
  assert.equal(unverifiedRes.status,201)
  const {sessionToken:unvToken} = await unverifiedRes.json()
  const unvList = await (await fetch(url+'/api/farmer/bookings',{headers:{'x-farmer-session':unvToken}})).json()
  assert.equal(unvList.bookings.length,0)

  // Expiry check with short TTL
  const expApp=createApp({
    PUBLIC_BASE_URL:origin, TWILIO_ACCOUNT_SID:'mock', TWILIO_AUTH_TOKEN:'mock',
    TWILIO_FROM_NUMBER:'+14155552671', TWILIO_VERIFIED_TO:phone, TWILIO_MODE:'paid',
    REGISTRATION_STORE:'mobile', LOGIN_TOKEN_TTL_MS:'30'
  },()=>({calls:{create:async()=>({sid:'CA_EXP_1',status:'queued'})}}),undefined,db,localProbe(()=>expServer))
  const expServer=expApp.listen(0,'127.0.0.1')
  t.after(()=>expServer.close())
  await require('node:events').once(expServer,'listening')
  const expUrl='http://127.0.0.1:'+expServer.address().port
  const expCall=await fetch(expUrl+'/api/call',{method:'POST',headers:{'Content-Type':'application/json'},
    body:JSON.stringify({phone,consent:true})})
  const {loginToken:expToken}=await expCall.json()
  await new Promise(r=>setTimeout(r,60))
  assert.deepEqual(await (await fetch(expUrl+'/api/call/status',{headers:{'x-login-token':expToken}})).json(),{status:'expired'})
})

test('trial supports multiple allowed recipients and preserves provider verification', async t => {
  const calls = []
  const db = require('./registrations')(':memory:')
  const app = createApp({
    PUBLIC_BASE_URL: origin, TWILIO_ACCOUNT_SID:'mock', TWILIO_AUTH_TOKEN:'mock',
    TWILIO_FROM_NUMBER:'+14155552671', TWILIO_MODE:'trial',
    TWILIO_VERIFIED_TO:'+919876543210, +919876543211, +919876543213'
  }, () => ({ calls: { create: async ({to}) => {
    calls.push(to)
    if (to.endsWith('3')) throw {status:422,code:573002}
    if (to.endsWith('1')) throw {status:400,code:21219,message:'trial accounts'}
    return {sid:'test',status:'queued'}
  } } }), undefined, db, localProbe(()=>server))
  const server = app.listen(0,'127.0.0.1')
  t.after(() => { server.close(); db.close() })
  await require('node:events').once(server,'listening')
  const send = phone => fetch('http://127.0.0.1:'+server.address().port+'/api/call',{
    method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({phone,consent:true})
  })
  assert.equal((await send('+919876543210')).status,202)
  const denied = await send('+919876543211')
  assert.equal(denied.status,403)
  assert.match((await denied.json()).error,/Twilio requires verification/)
  assert.equal((await send('+919876543212')).status,403)
  const mismatch = await send('+919876543213')
  assert.equal(mismatch.status,403)
  assert.match((await mismatch.json()).error,/573002/)
  assert.deepEqual(calls,['+919876543210','+919876543211','+919876543213'])
})

test('app and webhook listeners return distinct JSON call errors without placing calls',async t=>{
  const db=require('./registrations')(':memory:')
  const app=createApp({},()=>assert.fail('unexpected provider call'),undefined,db)
  for(const [handler,status] of [[app,400],[app.webhooks,404]]) {
    const server=handler.listen(0,'127.0.0.1')
    t.after(()=>server.close())
    await require('node:events').once(server,'listening')
    const base='http://127.0.0.1:'+server.address().port
    const response=await fetch(base+'/api/call',{method:'POST',headers:{'content-type':'application/json'},body:'{}'})
    assert.equal(response.status,status)
    assert.match(response.headers.get('content-type'),/application\/json/)
    assert.ok((await response.json()).error)
    const health=await fetch(base+'/api/health')
    assert.equal(health.status,handler===app?200:404)
    assert.match(health.headers.get('content-type'),/application\/json/)
  }
  db.close()
})
