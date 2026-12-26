const test=require('node:test')
const assert=require('node:assert/strict')
const fs=require('node:fs')
test('Postgres booking, conflicts, recheck, decisions and notifications',{skip:!process.env.TEST_RENTAL_DB},async t=>{
 const {PGlite}=require('@electric-sql/pglite')
 const db=new PGlite()
 t.after(()=>db.close())
 const one=async(s,p)=>(await db.query(s,p)).rows[0]
 await db.exec(`create role anon; create role authenticated; create role service_role; create schema auth; create table auth.users(id uuid primary key);
 create table farmers(id uuid primary key default gen_random_uuid());`)
 for(const file of ['operator-core','rental-booking','demo-rentals'])await db.exec(fs.readFileSync(__dirname+'/sql/'+file+'.sql','utf8'))
 const op=(await one('insert into auth.users values(gen_random_uuid()) returning id')).id
 await one("insert into profiles(id,role,full_name,demo) values($1,'operator','Demo',true)",[op])
 const machine=(await one("select id from machines where category='tractor'")).id
 const draft=async time=>{
   const actor=(await one('insert into farmers default values returning id')).id
   const details={machine,date:'2099-05-15',time,hours:2,unit:'Bigha',area:5,crop:'Potato',village:'Anand',payment:'Cash'}
   const id=(await one("insert into booking_requests(farmer_id,channel,details) values($1,'whatsapp',$2) returning id",[actor,JSON.stringify(details)])).id
   return action=>one('select rental_action($1,$2,$3) result',[action,actor,id]).then(r=>r.result)
 }
 const a=await draft('08:00'),b=await draft('09:00')
 assert.equal((await a('quote')).total,1700)
 assert.equal((await b('quote')).total,1700)
 await one('update rental_rates set hourly=900 where machine_id=$1',[machine])
 assert.equal((await a('submit')).total,1800)
 const {booked}=await a('submit')
 assert.ok(booked)
 assert.equal((await a('submit')).booked,booked)
 assert.equal((await b('submit')).alternatives.length,3)
 await one("select rental_action('approve',null,$1,$2)",[booked,op])
 assert.equal((await one('select count(*) n from jobs')).n,1)
 await one("update jobs set status='completed'")
 assert.equal((await one('select status from bookings')).status,'completed')
 await b('quote')
 const second=await b('submit')
 await one("select rental_action('reject',null,$1,null,'Weather')",[second.booked])
 assert.equal((await one('select count(*) n from booking_notifications')).n,5)
})
