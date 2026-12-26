const {parsePhoneNumberFromString}=require('libphonenumber-js/max')
const greetings={
 'en-IN':'Welcome to Dharti Rental Equipment. Send a voice note to book the equipment.',
 'hi-IN':'धरती रेंटल इक्विपमेंट में आपका स्वागत है। उपकरण बुक करने के लिए वॉइस नोट भेजें।',
 'gu-IN':'ધરતી રેન્ટલ ઇક્વિપમેન્ટમાં આપનું સ્વાગત છે. સાધન બુક કરવા માટે વૉઇસ નોટ મોકલો.',
 'mr-IN':'धरती रेंटल इक्विपमेंटमध्ये आपले स्वागत आहे. उपकरण बुक करण्यासाठी व्हॉइस नोट पाठवा.'
}
function gateway(env,request=fetch){
  async function api(path='',data,key,binary=false){
    const {OPENWA_BASE_URL:base,OPENWA_API_KEY:secret,OPENWA_SESSION_ID:id}=env
    if(env.OPENWA_ENABLED!=='true') throw Error('disabled')
    if(!base||!secret||!id) throw Error('missing_configuration')
    const url=new URL(base)
    if(url.protocol!=='https:' && !(url.protocol==='http:' && ['localhost','127.0.0.1'].includes(url.hostname))) throw Error('https_required')
    const r=await request(url.origin+'/api/sessions/'+encodeURIComponent(id)+path,{
      headers:{'X-API-Key':secret,'Content-Type':'application/json',...(key?{'Idempotency-Key':key}:{})},
      method:data?'POST':'GET',body:data ? JSON.stringify(data) : undefined,redirect:'error',signal:AbortSignal.timeout(15000)
    })
    if(!r.ok) throw Error('gateway_http_'+r.status)
    if(binary){
      let size=0
      const chunks=[]
      for await(const chunk of r.body){
        size+=chunk.length
        if(size>5*1024*1024) throw Error('audio_too_large')
        chunks.push(chunk)
      }
      return Buffer.concat(chunks)
    }
    return r.json()
  }
  async function health(){
    try{
      const session=await api()
      if(session.status!=='ready') return 'disconnected'
      const expected=env.OPENWA_SENDER_NUMBER
      if(expected && '+'+String(session.phone||'').replace(/^\+/,'')!==expected)
        return 'wrong_sender'
      return 'ready'
    }
    catch(e){return /^(disabled|missing_configuration|https_required|gateway_http_\d{3})$/.test(e.message)?e.message:'unreachable'}
  }
  async function prepare(f,message){
    const phone=parsePhoneNumberFromString(f.phone)
    if(!phone?.isValid() || phone.number!==f.phone) throw Error('invalid_phone')
    const chatId=f.phone.slice(1)+'@c.us'
    const text=message || greetings[f.preferred_language] || greetings['en-IN']
    try{
      const r=await request('https://api.sarvam.ai/text-to-speech',{
        method:'POST',headers:{'api-subscription-key':env.SARVAM_API_KEY,'Content-Type':'application/json'},
        body:JSON.stringify({text,target_language_code:f.preferred_language,model:'bulbul:v3',speaker:'shubh',
          output_audio_codec:'opus',speech_sample_rate:24000}),signal:AbortSignal.timeout(20000)
      })
      if(!r.ok) throw Error()
      const base64=(await r.json()).audios[0]
      if(!base64 || Buffer.from(base64,'base64').toString('ascii',0,4)!=='OggS') throw Error()
      return {chatId,base64,mimetype:'audio/ogg; codecs=opus',ptt:true}
    }catch{
      console.warn('Voice synthesis unavailable. Using localized text.')
      return {chatId,text}
    }
  }
  async function send(data,key){
    const answer=await api('/messages/send-'+(data.ptt?'audio':'text'),data,key)
    if(!answer.messageId) throw Error('unknown_result')
    return answer.messageId
  }
  async function incoming(phone,since,after){
    const params=new URLSearchParams({chatId:phone.slice(1)+'@c.us',since:String(since),direction:'incoming',inlineMedia:'false',limit:'50'})
    if(after)params.set('after',after)
    return (await api('/messages?'+params)).messages
  }
  async function audio(m){
    const path='/messages/'+encodeURIComponent(m.chatId)+'/'+encodeURIComponent(m.waMessageId)+'/media'
    return api(path,null,null,true)
  }
  return {health,prepare,send,incoming,audio}
}
module.exports=gateway
