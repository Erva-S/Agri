const test=require('node:test')
const assert=require('node:assert/strict')
const fs=require('node:fs')
test('Agri billing, equipment, credit, work and settlement',{skip:!process.env.TEST_RENTAL_DB},async t=>{
 const {PGlite}=require('@electric-sql/pglite')
 const db=new PGlite()
 t.after(()=>db.close())
 const one=async(s,p)=>(await db.query(s,p)).rows[0]
 await db.exec(`create role anon; create role authenticated; create role service_role; create schema auth; create table auth.users(id uuid primary key);
 create table farmers(phone text unique,preferred_language text,whatsapp_consent boolean,id uuid primary key default gen_random_uuid());`)
 for(const file of ['operator-core','rental-booking','demo-rentals','operations','group-bookings','voice-no-crop'])await db.exec(fs.readFileSync(__dirname+'/sql/'+file+'.sql','utf8'))
 await one("select dharti_add_machine($1)",[JSON.stringify({code:'test',name:'Test',model:'A',category:'other',basis:'per_day',travel:5,amount:300})])
 const op=(await one('insert into auth.users values(gen_random_uuid()) returning id')).id
 await one("insert into profiles(id,role,full_name,demo) values($1,'operator','Demo',true)",[op])
 const farmer=(await one('insert into farmers default values returning id')).id
 const record=async(k,data)=> (await one("select dharti_record($1,'admin',$2,gen_random_uuid()) r",[k,JSON.stringify(data)])).r
 const mid=(await one("select id from machines where category='seed_drill'")).id
 const voice={machine:mid,date:'2099-06-01',time:'08:00',hours:1,area:3,unit:'Acre',payment:'Cash',village:'Rau'}
 const draft=async(channel,details)=> (await one("insert into booking_requests(farmer_id,channel,details) values($1,$2,$3) returning id",[farmer,channel,JSON.stringify(details)])).id
 const getQuote=id=>one("select rental_action('quote',$1,$2) result",[farmer,id])
 await assert.rejects(draft('web',voice).then(getQuote))
 const id=await draft('whatsapp',voice)
 assert.equal((await getQuote(id)).result.total,2700)
 const booked=(await one("select rental_action('submit',$1,$2) result",[farmer,id])).result.booked
 assert.equal((await one("select crop from fields join bookings on bookings.field_id=fields.id where bookings.id=$1",[booked])).crop,'')
 await assert.rejects(draft('whatsapp',{...voice,area:null}).then(getQuote))
 let i=0
 async function book(code,payment='Cash'){
  const machine=(await one("select id from machines where machine_code=$1",['DEMO-'+code])).id
  const d={machine,date:'2099-05-'+(10+ ++i),time:'08:00',hours:3,days:2,unit:'Acre',area:5,crop:'Wheat',village:'Rau',payment}
  const id=(await one("insert into booking_requests(farmer_id,channel,details) values($1,'web',$2) returning id",[farmer,JSON.stringify(d)])).id
  const act=async a=>(await one('select rental_action($1,$2,$3) result',[a,farmer,id])).result
  const quote=await act('quote')
  if(quote.creditDenied)return null
  const {booked}=await act('submit')
  await one("select rental_action('approve',null,$1,$2)",[booked,op])
  return {booking:booked,quote}
 }
 assert.equal(await book('seed_drill','Khata'),null)
 await record('credit',{farmer,amount:5000})
 const {booking,quote}=await book('seed_drill','Khata')
 assert.equal(quote.total,4500)
 await record('start',{booking,meter:10})
 await record('pause',{booking,reason:'soil'})
 await record('resume',{booking})
 assert.equal((await record('invoice',{booking,endMeter:14,idle:1,actualAcres:5,photo:'test',farmerConfirmed:true})).amount,4500)
 await record('payment',{booking,amount:2000,method:'Cash'})
 await assert.rejects(record('payment',{booking,amount:3000,method:'UPI'}))
 assert.equal((await one('select dharti_due(b) due from bookings b where id=$1',[booking])).due*1,2500)
 await one("select dharti_reminders()")
 await one("update farmers set phone='demo-test', whatsapp_consent=true where id=$1",[farmer])
 await one("update dharti_events set created_at=now()-interval '2 days' where kind='invoice'")
 await one("select dharti_reminders()")
 await one("select dharti_reminders()")
 assert.equal((await one("select count(*)::int n from booking_notifications where id like 'due-%'")).n,1)
 await record('units',{district:'Rau',bigha:0.5,vigha:0.6})
 await record('farm',{farmer,village:'Rau',district:'rau',area:4,unit:'Bigha',crop:'Soybean',name:'North'})
 assert.equal(Number((await one("select area_acres from fields where name='North'")).area_acres),2)
 const group={machine:(await one("select id from machines where category='tractor'")).id,amount:800,village:'Rau',crop:'Wheat',families:[{phone:'demo-test',hours:2,date:'2099-09-11',time:'08:00',area:2}]}
 assert.equal((await one("select dharti_group($1,gen_random_uuid(),'admin') n",[JSON.stringify(group)])).n,1)
 await assert.rejects(one("select dharti_group($1,gen_random_uuid(),'admin')",[JSON.stringify(group)]))
 await record('payment',{booking,amount:2500,method:'Cash'})
 assert.equal((await one("select status from booking_notifications where id like 'due-%'")).status,'superseded')
 const original=(await one("select id from dharti_events where kind='payment' and amount=2500")).id
 await record('correction',{original,booking,reason:'test'})
 await assert.rejects(record('correction',{original,booking,reason:'test'}))
 const tool=await book('sprayer')
 assert.equal(tool.quote.total,600)
 await record('issue',tool)
 await one("update dharti_events set info=jsonb_set(info,'{due}',to_jsonb(now()-interval '47 hours')) where kind='issue'")
 const returned=await record('return',{...tool,damage:200})
 assert.equal(returned.info.refund,800)
 assert.equal(returned.info.lateFee,600)
 assert.equal(returned.amount,1200)
 await assert.rejects(record('return',{...tool,damage:200}))
 const tractor=await book('tractor')
 assert.equal(tractor.quote.total,3000)
 const harvester=await book('harvester')
 assert.equal(harvester.quote.total,10000)
 await record('start',{booking:harvester.booking,meter:10})
 await record('invoice',{booking:harvester.booking,endMeter:12,actualAcres:4,photo:'test',farmerConfirmed:true})
 assert.equal((await one("select count(*)::int n from booking_notifications where id like 'straw-%'")).n,1)
 await record('reschedule',{booking:tractor.booking,start:'2099-07-14T08:00:00+05:30'})
 await assert.rejects(record('leave',{worker:op,start:'2099-07-14T08:00:00+05:30',end:'2099-07-14T09:00:00+05:30'}))
 await record('diesel',{booking:tractor.booking,litres:20,price:90,meter:10})
 assert.equal(Number((await one("select amount from dharti_events where kind='diesel'")).amount),1800)
 await record('start',{booking:tractor.booking,meter:10})
 assert.equal((await record('invoice',{booking:tractor.booking,endMeter:15,idle:1,actualAcres:3,photo:'test',farmerConfirmed:true})).amount,4000)
})
test('staff permissions, proof and domain validation',()=>{
 const {check}=require('./operations')
 const booking=crypto.randomUUID()
 assert.throws(()=>check('farmer','payment',{}))
 assert.throws(()=>check('operator','credit',{farmer:booking,amount:5}))
 assert.throws(()=>check('operator','payment',{booking,amount:10,method:'Cash',reference:'A'}))
 assert.throws(()=>check('operator','invoice',{booking,endMeter:2,actualAcres:2,idle:0,farmerConfirmed:true,photo:'text'}))
 assert.equal(check('admin','subsidy',{machine:booking,amount:500000,due:'2027-01-01',status:'Applied',reference:'test'}).claim,200000)
 assert.equal(check('operator','payment',{booking,amount:100,method:'UPI',reference:'test',verified:true}).amount,100)
})