const test = require('node:test')
const assert = require('node:assert/strict')
const {randomUUID} = require('node:crypto')

test('mobile desk is role scoped and reads the local fleet and reports', {
  skip: process.env.TEST_MOBILE_DESK !== '1'
}, async t=>{
  assert.equal(process.env.SUPABASE_URL,'http://127.0.0.1:54321')
  const env={REGISTRATION_STORE:'mobile', MOBILE_STAFF_ENABLED:'true',
    SUPABASE_URL:process.env.SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY:process.env.SUPABASE_SERVICE_ROLE_KEY,
    STAFF_ADMIN_PASSWORD:randomUUID(), STAFF_MECHANIC_PASSWORD:randomUUID()}
  const server=require('../server')(env).listen(0,'127.0.0.1')
  t.after(()=>server.close())
  await new Promise(resolve=>server.once('listening',resolve))
  const url='http://127.0.0.1:'+server.address().port+'/api/'
  const report='mobile-desk/report?lo=2026-01-01&hi=2027-01-01'
  assert.equal((await fetch(url+'mobile-desk')).status,403)
  for(const role of ['mechanic','admin']){
    const login=await fetch(url+'staff/login',{method:'POST',headers:{'Content-Type':'application/json'},
      body:JSON.stringify({role,id:role,password:env['STAFF_'+role.toUpperCase()+'_PASSWORD']})})
    const headers={cookie:login.headers.get('set-cookie').split(';')[0]}
    const desk=await (await fetch(url+'mobile-desk',{headers})).json()
    assert.ok(desk.machines?.length>=21,JSON.stringify(desk.error))
    assert.equal(!!desk.orders,role==='admin')
    assert.equal((await fetch(url+report,{headers})).status,role==='admin'?200:409)
  }
})
