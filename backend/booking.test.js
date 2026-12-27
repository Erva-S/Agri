const test=require('node:test')
const assert=require('node:assert/strict')
const {DatabaseSync}=require('node:sqlite')
const {normalize,validate,yes}=require('./booking-speech')
const message=require('./booking-text')
const worker=require('./whatsapp-booking')
const now=new Date('2026-12-27T18:40:00Z')
const f={id:'test',full_name:'Demo',phone:'+14155552671',preferred_language:'hi-IN',whatsapp_consent:true,village:'Anand'}
const items=[{id:'m',name:'Tractor',demo:true}]
test('Hindi date rollover, Bigha, crop and ambiguous 5 baje',()=>{
 const text='Meri paanch bigha zameen hai, hum aloo ugate hain. Uske liye tractor chahiye kal shaam 5 baje.'
 const got=normalize(text,{equipment:'tractor',unit:'bigha',area:5,crop:'Aloo',cropEvidence:'aloo',time:'05:00'},now)
 assert.deepEqual(got,{date:'2026-12-29',unit:'Bigha',area:'5',crop:'Potato',equipment:'tractor',time:'17:00'})
 assert.equal(normalize('कल शाम पाँच बजे',{ambiguous:true},now).time,'17:00')
 assert.equal(normalize('kal 5 baje',{time:'17:00'},now).time,'')
 assert.ok(!yes('yes but not tomorrow'))
})
test('Gujarati original unit wins, fabricated crop ignored, alternatives localized',()=>{
 const result=normalize('કાલે સવારે આઠ વાગ્યે ત્રણ વીઘા માટે રોટાવેટર જોઈએ',{unit:'Bigha',time:'08:00',equipment:'Rotavator',crop:'potato'},now)
 assert.equal(result.unit,'Vigha')
 assert.equal(result.crop,undefined)
 assert.equal(result.time,'08:00')
 assert.match(message({...f,preferred_language:'gu-IN'},'options',{}, {alternatives:['2026-12-29T02:30:00Z']}),/ઉપલબ્ધ[\s\S]*08:00/)
})
test('English estimate needs explicit duration and supported payment',()=>{
 const d=normalize('3 acres of land, tractor for wheat cultivation tomorrow at 8 AM',{equipment:'tractor',area:3,unit:'acres',crop:'wheat',cropEvidence:'wheat',time:'08:00'},now)
 assert.deepEqual(validate({...d,village:'Anand',payment:'Khata'},items,+now).missing,['hours'])
 assert.deepEqual(validate({...d,village:'Anand',payment:'Card'},items,+now).missing,['hours','payment'])
 assert.ok(validate({equipment:'tractor'},items).missing.includes('date'))
})
test('voice draft, clarification, quote delivery, explicit confirmation and duplicate audio',async t=>{
 const db=new DatabaseSync(':memory:')
 t.after(()=>db.close())
 const notes=[],actions=[]
 let draft,transcriptions=0
 const svc={
   catalog:async()=>items,
   insert:async data=>draft={...data,id:'req'},
   update:async(id,patch)=>Object.assign(draft,patch),
   api:async(path,method,data)=>{
    if(path.startsWith('booking_requests'))return draft?[draft]:[]
    if(method==='POST')notes.push(data)
    return [{written:true}]
   },
   act:async cmd=>{actions.push(cmd);return cmd==='quote'?{price:800,total:2400}:{booked:'id'}}
 }
 const ai={transcribe:async()=>{transcriptions++;return {language_code:'hi-IN',transcript:'tractor'}},
  extract:async text=>text==='tractor'?{equipment:'tractor'}:{area:'5',crop:'Potato',unit:'Bigha',hours:'3',payment:'Cash',date:'2099-01-01',time:'17:00'}}
 const w=worker(svc,{}, {audio:async()=>Buffer.from('fake')},{},db,ai)
 await w.receive(f,{type:'voice'},'first')
 await w.receive(f,{type:'voice'},'repeat')
 assert.equal(transcriptions,1)
 assert.equal(notes.length,1)
 assert.doesNotMatch(notes[0].body,/फसल|समझ रहे|Demo,|कितने घंटे/)
 assert.match(notes.at(-1).body,/तारीख/)
 assert.equal(actions.length,0)
 await w.turn(f,'remaining details','hi-IN','second',draft)
 assert.deepEqual(actions,['quote'])
 assert.match(notes.at(-1).body,/2400/)
 draft.state='review'
 await w.turn(f,'हाँ।','hi-IN','third',draft)
 assert.deepEqual(actions,['quote','submit'])
})
test('admin decision notifications include approval or rejection reason',()=>{
 const d={date:'2027-01-01',time:'10:00',equipment:'Tractor',area:2,unit:'Acre',hours:3,payment:'Cash'}
 assert.match(message(f,'approved',d,{total:2400}),/मंजूर/)
 assert.match(message(f,'rejected',d,{reason:'बारिश',total:2400}),/बारिश/)
})

test('OpenWA polling ignores unrelated chats, repeated IDs, and outgoing messages',async t=>{
 const db=new DatabaseSync(':memory:')
 t.after(()=>db.close())
 const row={direction:'incoming',type:'voice',chatId:'14155552671@c.us',waMessageId:'a'}
 let downloads=0
 const wa={health:async()=>'ready',incoming:async()=>[row,{...row,waMessageId:'b',direction:'outgoing'},{...row,waMessageId:'c',chatId:'group@g.us'},{...row,waMessageId:'d',chatId:'14155552672@c.us'}],
 audio:async()=>{downloads++;throw Error('missing_media')}}
 const notices=[]
 const api=async(path,method,body)=>{
  if(method==='POST')notices.push(body)
  return path.startsWith('farmers?')?[f]:[]
 }
 const w=worker({api},{},wa,{},db)
 await w.poll();await w.poll()
 assert.equal(downloads,1)
 assert.equal(notices.length,1)
 assert.match(notices[0].body,/डाउनलोड/)
})
test('WhatsApp delivery retries voice without repeating delivered text',async t=>{
 const db=new DatabaseSync(':memory:')
 t.after(()=>db.close())
 const n={id:'notice',attempts:0,farmer_id:f.id,body:'Test'}
 const api=async(path,method,data)=>{
  if(method==='PATCH')Object.assign(n,data)
  return [{...n}]
 }
 const sent=[]
 const wa={enabled:true,health:async()=>'ready',prepare:async()=>({ptt:sent.length>0&&n.attempts===2}),send:async(data,key)=>sent.push(key)}
 const w=worker({api},{farmer:async()=>f},wa,{},db)
 await w.deliver()
 assert.equal(n.error,'tts')
 await w.deliver()
 assert.equal(n.status,'sent')
 assert.deepEqual(sent,['notice-text','notice-voice'])
})

test('gateway downloads a voice note using a bodyless GET',async()=>{
 const gateway=require('./openwa')({OPENWA_BASE_URL:'http://127.0.0.1:2785',OPENWA_ENABLED:'true',OPENWA_API_KEY:'test',OPENWA_SESSION_ID:'demo'},async(url,options)=>{
  const request=new Request(url,options)
  assert.equal(request.method,'GET')
  assert.equal(request.body,null)
  assert.ok(url.endsWith('/messages/test%40c.us/audio-id/media'))
  return new Response(Buffer.from('OggS'))
 })
 assert.equal((await gateway.audio({chatId:'test@c.us',waMessageId:'audio-id'})).toString(),'OggS')
})
test('farmer-side bot reminder never reaches the booking conversation',async t=>{
 const db=new DatabaseSync(':memory:')
 t.after(()=>db.close())
 let reads=0
 const api=async path=>{
   if(path.startsWith('farmers?'))return [f]
   reads++
   return []
 }
 const wa={health:async()=>'ready',incoming:async()=>[{waMessageId:'test',chatId:'14155552671@c.us',direction:'incoming',type:'text',body:'पहले धरती ऐप में एआई कॉल से अपना नंबर सत्यापित करें। मदद के लिए ...'}]}
 await worker({api},{},wa,{},db).poll()
 assert.equal(reads,0)
})

for(const [locale,text,word] of [['hi-IN','मुझे ट्रैक्टर चाहिए','मंजूर'],['gu-IN','મારે ટ્રેક્ટર જોઈએ','મંજૂર'],['mr-IN','मला ट्रॅक्टर पाहिजे','मंजूर'],['en-IN','I need a tractor','approved']]){
 test('booking language survives short follow-ups, Yes and approval '+locale,async t=>{
  const db=new DatabaseSync(':memory:')
  t.after(()=>db.close())
  const farmer={...f,preferred_language:locale==='en-IN'?'hi-IN':'en-IN'}
  const notes=[],voices=[]
  let draft
  const svc={
   catalog:async()=>items,
   insert:async data=>draft={...data,id:'req'},
   update:async(id,data)=>Object.assign(draft,data),
   act:async action=>{
    if(action==='quote'){draft.state='review';return {price:800,total:2400}}
    notes.push({id:'book:approved',body:'',booking_id:'book',attempts:0})
    return {booked:'book'}
   },
   api:async(path,method,data)=>{
    if(path.startsWith('booking_requests'))return draft?[draft]:[]
    if(path.startsWith('bookings?'))return [{booking_requests:draft,machines:{name:'Demo Tractor'},estimate:2400}]
    if(path.includes('select=written'))return [{written:true}]
    if(method==='POST')notes.push({...data,attempts:0})
    if(method==='PATCH')return [data]
    return notes
   }
  }
  const wa={enabled:true,health:async()=>'ready',send:async()=>{},prepare:async user=>{voices.push(user.preferred_language);return {ptt:true}},audio:async m=>Buffer.from(m.body)}
  const ai={transcribe:async bytes=>({language_code:bytes.toString()===text?locale:'en-IN',transcript:bytes.toString()}),
    extract:async s=>s===text?{equipment:'tractor'}:{area:4,unit:'Bigha',crop:'Potato',hours:3,date:'2099-02-01',time:'06:00',payment:'Cash'}}
  const w=worker(svc,{farmer:async()=>farmer},wa,{},db,ai)
  await w.receive(farmer,{type:'voice',body:text},'a')
  await w.receive(farmer,{type:'voice',body:'Cash'},'b')
  await w.receive(farmer,{type:'text',body:'Yes'},'c')
  await w.deliver()
  assert.equal(notes.length,3)
  assert.ok(notes.slice(0,2).every(n=>n.reply_language===locale))
  assert.match(notes.at(-1).body,new RegExp(word))
  assert.deepEqual(voices,Array(3).fill(locale))
  assert.notEqual(farmer.preferred_language,locale)
 })
}

const {voiceDetails,extractChoice}=require('./voice-choice')
const names=['Water pump','Sprayer','Cultivator','Seed drill','Tractor','Harvester','Rotavator','Straw reaper']
const inventory=names.map((name,i)=>({name,id:String(i),billingUnit:i<2?'per_day':'hourly'}))
test('all WhatsApp equipment names in English, Hindi and Gujarati',()=>{
 for(const list of [names,['पानी का पंप','स्प्रेयर','कल्टीवेटर','सीड ड्रिल','ट्रैक्टर','हार्वेस्टर','रोटावेटर','स्ट्रॉ रीपर'],['પાણીનો પંપ','સ્પ્રેયર','કલ્ટીવેટર','સીડ ડ્રિલ','ટ્રેક્ટર','હાર્વેસ્ટર','રોટાવેટર','સ્ટ્રો રીપર']]){
  list.forEach((name,i)=>assert.equal(extractChoice('मुझे '+name+' चाहिए।',{},inventory).equipment,names[i],name))
 }
 assert.equal(extractChoice('Tractor + Rotavator',{},inventory).equipment,'Tractor')
 assert.equal(extractChoice('कल्टीवेटर नकद',{},inventory).payment,'Cash')
 assert.equal(normalize('कल्टीवेटर',{},now).date,undefined)
})
test('WhatsApp requires size and unit but ignores crop, duration, name and notes',()=>{
 const input={equipment:'Tractor',payment:'Cash',time:'08:00',date:'2099-01-01',crop:'Wheat',hours:7,notes:'unrelated'}
 assert.deepEqual(voiceDetails(input,inventory).missing,['area','unit'])
 const {details,missing}=voiceDetails({...input,area:2,unit:'Acre'},inventory)
 assert.deepEqual(missing,[])
 assert.equal(details.crop,undefined)
 assert.equal(details.hours,1)
 const reply=message({...f,full_name:'It was a really'},'review',details,{total:1000})
 assert.doesNotMatch(reply,/It was|undefined|Wheat|unrelated|समझ रहे/)
 assert.match(reply,/ट्रैक्टर/)
})
