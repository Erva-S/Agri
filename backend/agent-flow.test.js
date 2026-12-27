const {test}=require('node:test')
const assert=require('node:assert/strict')
const {DatabaseSync}=require('node:sqlite')
const {createConversation}=require('./conversation')
const worker=require('./whatsapp-booking')
const message=require('./booking-text')
for(const [language,yes,no,locale] of [
 ['English','yes','no','en-IN'],['Hindi','हाँ','नहीं','hi-IN'],
 ['Gujarati','હા','ના','gu-IN'],['Marathi','हो','नाही','mr-IN']
]){
 test('spoken corrections and explicit consent in '+language,async()=>{
  let saved
  const respond=createConversation('',async()=>{throw Error('offline')},(...args)=>{saved=args})
  const origin='https://example.invalid',body={CallSid:'test'}
  await respond(origin,true,body,null,null,{phone:'+12345678901'})
  let turn=0
  const say=(text,confidence=.95)=>respond(origin,false,{...body,SpeechResult:text,Confidence:confidence},String(++turn))
  await say(language)
  assert.match(await say('Hello, my name is Mira'),/dtmf speech.*Mira/)
  await say(no)
  await say('My name is Meera')
  await say(yes)
  await say('I live in Anand')
  assert.match(await say(yes),/Meera.*Anand/)
  await say(yes)
  await say(yes,.12)
  assert.equal(saved,undefined)
  assert.match(await say(no),/Hangup/)
  assert.deepEqual(saved,['test','Meera','Anand',locale,false])
 })
}
test('after ten hours a voice request cannot inherit an old quote',async t=>{
 const db=new DatabaseSync(':memory:')
 t.after(()=>db.close())
 let fresh,expired
 const notices=[]
 const draft={id:'old',updated_at:new Date(Date.now()-36000000).toISOString(),state:'review',details:{payment:'UPI',area:4,unit:'Acre',time:'09:00'}}
 const service={catalog:async()=>[{id:'m',name:'Tractor'}],insert:async data=>{fresh=data;return {id:'new'}},
  update:async(id,p)=>{expired=p.state},api:async(path,method,data)=>{
   if(method==='POST')notices.push(data)
   return [draft]
 }}
 const w=worker(service,{}, {audio:async()=>Buffer.from('sample')},{},db,{
  transcribe:async()=>({transcript:'मुझे ट्रैक्टर चाहिए',language_code:'hi-IN'}),extract:async()=>({})
 })
 await w.receive({id:'demo',village:'Rau',preferred_language:'en-IN'},{type:'voice'},'msg')
 assert.equal(expired,'expired')
 assert.equal(fresh.details.equipment,'Tractor')
 assert.ok(!fresh.details.payment&&!fresh.details.time&&!fresh.details.area)
 assert.equal(notices.length,1)
 assert.match(notices[0].body,/तारीख/)
})
test('localized followups and estimate',()=>{
 const f={preferred_language:'hi-IN'}
 assert.match(message(f,'missing',{}, {missing:['payment']}),/भुगतान/)
 assert.match(message(f,'missing',{}, {missing:['area','unit']}),/खेत/)
 const reply=message(f,'review',{date:'2099-01-20',time:'08:00',equipment:'Tractor',payment:'Cash',area:2,unit:'Acre'},{total:1000})
 assert.match(reply,/जनवरी/)
 assert.doesNotMatch(reply,/undefined|Invalid Date|2099-01/)
})
