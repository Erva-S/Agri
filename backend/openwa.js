const {parsePhoneNumberFromString}=require('libphonenumber-js/max')
const greetings={
 'en-IN':'Welcome to Dharti Rental, @! To rent farm equipment, call the AI assistant again to check availability and request a booking. Share your village, land area and the equipment you need. If unavailable, we will suggest the next available date. Bookings need admin approval. Updates will arrive on WhatsApp.',
 'hi-IN':'@, धरती रेंटल में आपका स्वागत है। खेती के उपकरण किराए पर लेने के लिए एआई सहायक को फिर कॉल करें। उपलब्धता जाँचने और बुकिंग का अनुरोध करने के लिए अपना गाँव, ज़मीन का क्षेत्रफल और ज़रूरी उपकरण बताएं। उपकरण उपलब्ध न होने पर हम अगली उपलब्ध तारीख बताएंगे। बुकिंग के लिए व्यवस्थापक की मंज़ूरी ज़रूरी है। अपडेट व्हाट्सऐप पर मिलेंगे।',
 'gu-IN':'@, ધરતી રેન્ટલમાં આપનું સ્વાગત છે. ખેતીનાં સાધનો ભાડે લેવા માટે એઆઈ સહાયકને ફરી ફોન કરો. ઉપલબ્ધતા તપાસવા અને બુકિંગની વિનંતી કરવા તમારું ગામ, જમીનનું ક્ષેત્રફળ અને જરૂરી સાધન જણાવો. સાધન ઉપલબ્ધ ન હોય તો અમે આગામી ઉપલબ્ધ તારીખ સૂચવીશું. બુકિંગ માટે સંચાલકની મંજૂરી જરૂરી છે. માહિતી વોટ્સએપ પર મળશે.',
 'mr-IN':'@, धरती रेंटलमध्ये आपले स्वागत आहे. शेतीची उपकरणे भाड्याने घेण्यासाठी एआय सहाय्यकाला पुन्हा फोन करा. उपलब्धता तपासण्यासाठी आणि बुकिंगची विनंती करण्यासाठी गाव, जमिनीचे क्षेत्रफळ आणि हवे असलेले उपकरण सांगा. उपकरण उपलब्ध नसल्यास पुढची उपलब्ध तारीख सुचवू. बुकिंगसाठी प्रशासकाची मंजुरी आवश्यक आहे. माहिती व्हॉट्सॲपवर मिळेल.'
}
function gateway(env,request=fetch){
  async function api(path='',data,key){
    const {OPENWA_BASE_URL:base,OPENWA_API_KEY:secret,OPENWA_SESSION_ID:id}=env
    if(env.OPENWA_ENABLED!=='true') throw Error('disabled')
    if(!base||!secret||!id) throw Error('missing_configuration')
    const url=new URL(base)
    if(url.protocol!=='https:' && !(url.protocol==='http:' && ['localhost','127.0.0.1'].includes(url.hostname))) throw Error('https_required')
    const r=await request(url.origin+'/api/sessions/'+encodeURIComponent(id)+path,{
      headers:{'X-API-Key':secret,'Content-Type':'application/json',...(key?{'Idempotency-Key':key}:{})},
      method:data?'POST':'GET',body:JSON.stringify(data),redirect:'error',signal:AbortSignal.timeout(15000)
    })
    if(!r.ok) throw Error('gateway_http_'+r.status)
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
  async function prepare(f){
    const phone=parsePhoneNumberFromString(f.phone)
    if(!phone?.isValid() || phone.number!==f.phone) throw Error('invalid_phone')
    const chatId=f.phone.slice(1)+'@c.us'
    const text=greetings[f.preferred_language].replace('@',()=>f.full_name)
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
  return {health,prepare,send}
}
module.exports=gateway
