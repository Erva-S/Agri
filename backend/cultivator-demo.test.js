const test=require('node:test')
const assert=require('node:assert/strict')
const fs=require('node:fs')
test('cultivator demo blocks one day and offers real later days without booking',{skip:!process.env.TEST_RENTAL_DB},async t=>{
 const {PGlite}=require('@electric-sql/pglite')
 const db=new PGlite()
 t.after(()=>db.close())
 const one=async(s,p)=>(await db.query(s,p)).rows[0]
 await db.exec(`create role anon; create role authenticated; create role service_role; create schema auth; create table auth.users(id uuid primary key);
 create table farmers(phone text unique,preferred_language text,whatsapp_consent boolean,id uuid primary key default gen_random_uuid());`)
 for(const file of ['operator-core','rental-booking','demo-rentals','operations','voice-no-crop','cultivator-demo']){
  await db.exec(fs.readFileSync(__dirname+'/sql/'+file+'.sql','utf8').replaceAll('2026-12-28','2099-12-28'))
 }
 const op=(await one('insert into auth.users values(gen_random_uuid()) returning id')).id
 await one("insert into profiles(id,role,full_name,demo) values($1,'operator','Demo',true)",[op])
 const farmer=(await one('insert into farmers default values returning id')).id
 const machine=(await one("select id from machines where machine_code='DEMO-cultivator'")).id
 const d={machine,date:'2099-12-28',time:'08:00',hours:1,area:3,unit:'Acre',payment:'Cash',village:'Rau'}
 const id=(await one("insert into booking_requests(farmer_id,channel,details) values($1,'whatsapp',$2) returning id",[farmer,JSON.stringify(d)])).id
 const act=async a=>(await one('select rental_action($1,$2,$3) result',[a,farmer,id])).result
 for(const a of ['quote','submit']){
  const result=await act(a)
  assert.deepEqual(result.alternatives.map(x=>new Date(x).toISOString()),[29,30,31].map(day=>'2099-12-'+day+'T02:30:00.000Z'))
 }
 assert.equal((await one("select count(*)::int n from bookings")).n,0)
 d.date='2099-12-29'
 await one("update booking_requests set details=$1,state='draft' where id=$2",[JSON.stringify(d),id])
 assert.equal((await act('quote')).total,550)
 assert.ok((await act('submit')).booked)
})