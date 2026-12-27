const {createHash}=require('node:crypto')
const {voiceDetails,extractChoice}=require('./voice-choice')
const {speech,yes,no,timeParts,languages}=require('./booking-speech')
function optionNumber(text){
 const choice=text.trim().toLowerCase().replace(/[.!।]+$/,'')
 return [['1','one','first','पहला','एक','પહેલું','એક','पहिला'],['2','two','second','दूसरा','दो','બીજું','બે','दोन'],['3','three','third','तीसरा','तीन','ત્રીજું','ત્રણ','तिसरा']].find(row=>row.includes(choice))?.[0]
}
function spoken(text,detected,previous){
 const fallback=languages.includes(detected)?detected:undefined
 const short=text.trim().split(/\s+/).length<=3
 if(previous&&(yes(text)||no(text)||/^\s*[123]\s*$/.test(text)))return previous
 if(/[અ-હ]/u.test(text))return 'gu-IN'
 if(/[अ-ह]/u.test(text)){
  if(/मला|माझ|पाहिजे|आहे|उद्या|वाजता/.test(text))return 'mr-IN'
  if(/मुझे|मेरी|चाहिए|बजे|सुबह|शाम/.test(text))return 'hi-IN'
  return fallback==='mr-IN'||previous==='mr-IN'&&short?'mr-IN':'hi-IN'
 }
 if(/\b(mujhe|chahiye|baje|shaam|zameen|kheti)\b/i.test(text))return 'hi-IN'
 if(previous&&short)return previous
 return fallback||previous
}
function bookingLanguage(request){
 if(!request)return
 if(request.details?.replyLanguage)return request.details.replyLanguage
 // Older drafts could have their detected language overwritten by a short follow-up.
 const native=request.transcript?.split('\n').reverse().find(line=>/[अ-हઅ-હ]/u.test(line))
 return spoken(native||'',request.detected_language)
}
const message=require('./booking-text')
const hash=x=>createHash('sha256').update(x).digest('hex')
const one=x=>Array.isArray(x)?x[0]:x
const voice=m=>['voice','audio','ptt'].includes(m.type)
const verificationReminder=m=>!voice(m)&&/^पहले\s+धरती\s+ऐप\s+में\s+एआई\s+कॉल\s+से\s+अपना\s+नंबर\s+सत्यापित\s+करें/u.test((m.body||'').trim())
module.exports=function bookings(service,store,wa,env,db,ai=speech(env)){
 const {api,catalog,act,insert,update,selection}=service
 // Local cursor and deduplication only. No audio, transcript or farmer profile on disk.
 db.exec('create table if not exists rental_inbox (key text primary key, seen integer not null)')
 const get=k=>db.prepare('select seen from rental_inbox where key=?').get(k)?.seen
 const mark=(k,t=Date.now())=>db.prepare('insert into rental_inbox values(?,?) on conflict(key) do update set seen=excluded.seen').run(k,t)
 if(!get('since'))mark('since')
 const notify=(f,id,body)=>api('booking_notifications?on_conflict=id','POST',{farmer_id:f.id,id,body,reply_language:f.preferred_language},{Prefer:'resolution=ignore-duplicates'})
 async function turn(f,text,language,key,request){
  f={...f,preferred_language:language||bookingLanguage(request)||f.preferred_language}
  const reply=(status,d,opts)=>notify(f,key,message(f,status,d,opts))
  const restart=/^(?:new booking|start over|start again|नई बुकिंग|नयी बुकिंग|नई बुकिंग करनी है|ફરી શરૂ કરો|નવી બુકિંગ|नवीन बुकिंग)(?:[.!।, ]|$)/iu.test(text.trim())
  if(restart){
   if(request)await update(request.id,{state:'cancelled'})
   request=null
   if(text.trim().split(/\s+/).length<=2||/^(start again|start over|ફરી શરૂ કરો|नई बुकिंग करनी है)[.!। ]*$/iu.test(text.trim()))return reply('start')
  }
  if(no(text)){
   if(request){await update(request.id,{state:'cancelled'});await reply('cancelled')}
   return
  }
  if(!request&&yes(text))return reply('start')
  const items=await catalog()
  const previous=request?.details||{}
  let id=request?.id,result,d=previous
  if(request?.state==='review'&&yes(text)){
   // Accept only an explicit affirmative addressed to a delivered estimate.
   const [quote]=await api('booking_notifications?select=written&farmer_id=eq.'+f.id+'&id=eq.'+request.quote.notice)
   if(!quote?.written)return reply('unclear')
   result=await act('submit',f.id,id)
  }else{
   const missing=voiceDetails(previous,items).missing
   let changes
   const option=optionNumber(text)
   if(request?.state==='options'&&option)changes={option}
   else {
    let parsed
    try { parsed=await ai.extract(text,missing) }
    catch(error){
     // A recognized machine or payment can resolve a short reply even when extraction fails.
     parsed=extractChoice(text,{},items)
     if(!parsed.equipment&&!parsed.payment)throw error
    }
    changes=extractChoice(text,parsed,items)
   }
   if(previous.uncertainHour&&/^(morning|evening|pm|am|सुबह|शाम|સવારે|સાંજે|सकाळ|संध्याकाळ)[।.! ]*$/i.test(text.trim())){
     const pm=/evening|pm|शाम|સાંજે|संध्याकाळ/i.test(text)
     changes.time=String(Number(previous.uncertainHour)%12+(pm?12:0)).padStart(2,'0')+':00'
   }
   if(!Object.keys(changes).length)return missing.length?reply('missing',{},{missing}):reply('unclear')
   if(changes.option&&request?.state==='options'){
    const slot=request.alternatives[Number(changes.option)-1]
    if(!slot)return reply('options',{},request)
    ;[changes.date,changes.time]=timeParts(slot)
   }
   const combined={...previous,...changes}
   if(Object.hasOwn(changes,'equipment'))delete combined.machine
   if(changes.time)delete combined.uncertainHour
   const checked=voiceDetails(combined,items)
   d=checked.details
   d.village=f.village
   if(service.savedField){
    const plot=await service.savedField(f.id)
    if(plot?.village===f.village&&plot.district)d.district=plot.district
   }
   d.replyLanguage=f.preferred_language
   if(!d.time&&combined.uncertainHour)d.uncertainHour=combined.uncertainHour
   const data={details:d,state:'draft',detected_language:f.preferred_language,quote:null,alternatives:null}
   if(!id)id=(await insert({...data,farmer_id:f.id,channel:'whatsapp'})).id
   else await update(id,data)
   if(checked.missing.length)return reply('missing',d,checked)
   result=await act('quote',f.id,id)
  }
  if(result.creditDenied)return reply('credit')
  if(result.booked)return
  if(result.alternatives)return reply('options',d,result)
  await update(id,{quote:{...result,notice:key}})
  return reply('review',d,{...result,demo:items.find(m=>m.id===d.machine)?.demo})
 }
 async function receive(f,m,key){
   let [draft]=await api('booking_requests?select=*&channel=eq.whatsapp&state=in.(draft,review,options)&farmer_id=eq.'+f.id)
  if(!draft&&!voice(m))return
  // The farmer stays registered. Only an unfinished booking expires.
  if(draft&&Date.parse(draft.updated_at)<Date.now()-30*60*1000){
    await update(draft.id,{state:'expired'})
    draft=null
    if(!voice(m))return notify(f,key,message(f,'start'))
  }
  let text=m.body||'',lang=bookingLanguage(draft)
  const recipient={...f,preferred_language:lang||f.preferred_language}
  try{
  if(voice(m)){
   const bytes=await wa.audio(m)
   const fingerprint=hash(f.id+hash(bytes))
   if(get(fingerprint)>Date.now()-120000)return
   const result=await ai.transcribe(bytes)
   text=result.transcript;lang=spoken(text,result.language_code,lang)
   recipient.preferred_language=lang||f.preferred_language
   await turn(f,text,lang,key,draft)
   mark(fingerprint)
  }else if(['text','chat'].includes(m.type)&&text.trim()&&text.length<=500)await turn(f,text,lang,key,draft)
  }catch(error){
   error.replyLanguage=recipient.preferred_language
   throw error
  }
 }
 async function poll(){
   if(await wa.health()!=='ready')return
   const farmers=await api('farmers?select=id,phone,full_name,village,preferred_language,consent_updated_at&whatsapp_consent=eq.true&registration_status=eq.registered')
   for(const f of farmers){
    const cursor='since:'+f.id
    const since=Math.max(get(cursor)||get('since'),Date.parse(f.consent_updated_at)||0)
    const until=Date.now()
    const rows=[]
    let after
    do{
      const page=await wa.incoming(f.phone,since,after)
      rows.push(...page)
      after=page.length===50?page.at(-1).id:null
    }while(after&&rows.length<500)
    for(const m of rows.reverse()){
     if(!m.waMessageId||m.direction!=='incoming'||m.author||verificationReminder(m)||!(/@(lid|c\.us|s\.whatsapp\.net)$/.test(m.chatId)))continue
     if(!m.chatId.endsWith('@lid')&&m.chatId.split('@')[0]!==f.phone.slice(1))continue
     const key=hash(f.id+':'+m.waMessageId)
     if(get(key))continue
     if((await api('booking_notifications?select=id&id=eq.'+key)).length){mark(key);continue}
     try{await receive(f,m,key)}
     catch(e){
       if(/supabase|fetch failed/.test(e.message))throw e
       const issue=e.message==='unclear'?'unclear':e.message==='audio_too_large'?'tooLarge':
        /^(gateway_http_|missing_media)/.test(e.message)?'download':'service'
       console.warn('Booking note processing failed',issue)
       const recipient={...f,preferred_language:e.replyLanguage||f.preferred_language}
       await notify(recipient,key,message(recipient,issue))
     }
     mark(key)
    }
    mark(cursor,Math.max(since,until-60000))
   }
 }
 async function deliver(){
  const rows=await api('booking_notifications?select=*&status=in.(pending,retrying)&next_try=lte.'+encodeURIComponent(new Date().toISOString())+'&order=created_at&limit=5')
  for(const n of rows){
   const path='booking_notifications?id=eq.'+encodeURIComponent(n.id)
   const patch=data=>api(path,'PATCH',data)
   const attempts=n.attempts+1
   const [claim]=await api(path+'&attempts=eq.'+n.attempts,'PATCH',{attempts,status:'retrying',next_try:new Date(Date.now()+120000).toISOString()},{Prefer:'return=representation'})
   if(!claim)continue
   try{
    const profile=await store.farmer(n.farmer_id)
    const f={...profile,preferred_language:n.reply_language||profile.preferred_language}
    if(!n.body&&n.booking_id){
     const [b]=await api('bookings?select='+selection+'&id=eq.'+n.booking_id)
     const status=n.id.split(':')[1]
     f.preferred_language=bookingLanguage(one(b.booking_requests))||f.preferred_language
     const details={...one(b.booking_requests)?.details}
     const actual=one(b.jobs)?.work
     if(status==='completed'&&actual?.hours)Object.assign(details,{hours:actual.hours,unit:'Acre',area:actual.actualAcres})
     n.body=message(f,status,details,{code:b.booking_code,total:b.estimate,reason:status==='rejected'?b.decision_reason:null,demo:b.machines.name.startsWith('Demo ')})
     await patch({body:n.body,reply_language:f.preferred_language})
    }
    if(!f.whatsapp_consent){await patch({status:'opted_out'});continue}
    if(!wa.enabled||await wa.health()!=='ready')throw Error('disconnected')
    if(!n.written){
     await wa.send({chatId:f.phone.slice(1)+'@c.us',text:n.body},n.id+'-text')
     await patch({written:true})
    }
    const data=await wa.prepare(f,n.body)
    if(!data.ptt)throw Error('tts')
    if(!(await store.farmer(n.farmer_id)).whatsapp_consent){await patch({status:'opted_out'});continue}
    await wa.send(data,n.id+'-voice')
    await patch({status:'sent',error:null})
   }catch(e){
    await patch({status:attempts>=5?'failed':'retrying',error:['tts','disconnected'].includes(e.message)?e.message:'delivery_unconfirmed',next_try:new Date(Date.now()+15000*2**attempts).toISOString()})
   }
  }
 }
 function worker(fn){
  let running=false
  return async()=>{
   if(running)return
   running=true
   try{await fn()}catch{console.warn('Booking worker temporarily unavailable:',fn.name)}
   finally{running=false}
  }
 }
 return {turn,receive,poll:worker(poll),deliver:worker(deliver)}
}
