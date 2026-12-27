// The caller chooses a service from the live catalog. Only a keypad confirmation writes a request.
const prompts = {
  en: [
    'How many acres? Say the number or enter it followed by hash. Press zero to sign in without booking.',
    'Which equipment? Say its name or press its number.',
    'What date? Say today or tomorrow, or enter day, month and four digit year.',
    'What start time in India? Say the time with AM or PM, or enter four digits in 24 hour time.',
    'How many hours?', 'How many days?', 'acres', 'hours', 'days',
    'Press 1 to submit this request, 2 to change it, or 0 to skip.',
    'Signed in. No booking was requested.', 'Request submitted. Check your dashboard for its status.',
    'Signed in. We could not confirm a booking. Check My Bookings before retrying.'
  ],
  hi: [
    'कितने एकड़ हैं? संख्या बोलें या अंक डालकर हैश दबाएँ। बिना बुकिंग लॉगिन के लिए शून्य दबाएँ।',
    'कौन सा उपकरण चाहिए? नाम बोलें या नंबर दबाएँ।',
    'किस तारीख को? आज या कल बोलें, या दो अंक दिन, दो अंक महीना और चार अंक साल डालें।',
    'कितने बजे शुरू करना है? सुबह या शाम के साथ समय बोलें या चौबीस घंटे के हिसाब से चार अंक डालें।',
    'कितने घंटे?', 'कितने दिन?', 'एकड़', 'घंटे', 'दिन',
    'अनुरोध भेजने के लिए एक, बदलने के लिए दो, या छोड़ने के लिए शून्य दबाएँ।',
    'लॉगिन हो गया। कोई बुकिंग नहीं की गई।','अनुरोध भेज दिया गया है। स्थिति डैशबोर्ड पर देखें।',
    'लॉगिन हो गया। बुकिंग की पुष्टि नहीं हुई। दोबारा कोशिश से पहले मेरी बुकिंग देखें।'
  ],
  gu: [
    'કેટલા એકર? સંખ્યા બોલો અથવા અંક નાખીને હેશ દબાવો. બુકિંગ વગર પ્રવેશ માટે શૂન્ય દબાવો.',
    'કયું સાધન જોઈએ? નામ બોલો અથવા નંબર દબાવો.',
    'કઈ તારીખે? આજે કે કાલે બોલો અથવા બે અંક દિવસ, બે અંક મહિનો અને ચાર અંક વર્ષ નાખો.',
    'કેટલા વાગ્યે? ચોવીસ કલાક મુજબ ચાર અંક નાખો.',
    'કેટલા કલાક?', 'કેટલા દિવસ?', 'એકર','કલાક','દિવસ',
    'વિનંતી મોકલવા એક, બદલવા બે અથવા છોડવા શૂન્ય દબાવો.',
    'પ્રવેશ થયો. બુકિંગ કર્યું નથી.', 'વિનંતી મોકલી છે. ડેશબોર્ડ જુઓ.',
    'પ્રવેશ થયો. બુકિંગની ખાતરી થઈ નથી. ફરી પ્રયાસ પહેલાં બુકિંગ તપાસો.'
  ],
  mr: [
    'किती एकर? संख्या सांगा किंवा अंक टाकून हॅश दाबा. बुकिंग शिवाय प्रवेशासाठी शून्य दाबा.',
    'कोणते उपकरण हवे? नाव सांगा किंवा क्रमांक दाबा.',
    'कोणत्या तारखेला? आज किंवा उद्या सांगा किंवा दोन अंक दिवस, दोन अंक महिना आणि चार अंक वर्ष टाका.',
    'किती वाजता? चोवीस तासांप्रमाणे चार अंक टाका.',
    'किती तास?', 'किती दिवस?', 'एकर','तास','दिवस',
    'विनंती पाठवण्यासाठी एक, बदलण्यासाठी दोन किंवा वगळण्यासाठी शून्य दाबा.',
    'प्रवेश झाला. बुकिंग केले नाही.', 'विनंती पाठवली आहे. डॅशबोर्ड पहा.',
    'प्रवेश झाला. बुकिंगची खात्री झाली नाही. पुन्हा प्रयत्न करण्यापूर्वी बुकिंग तपासा.'
  ]
}

function dateInIndia(value, now, locale) {
  const days = /^(today|आज|આજે)$/.test(value) ? 0 : /^(tomorrow|कल|કાલે|उद्या)$/.test(value) ? 1 : null
  if(days !== null) return new Date(now+19800000+days*86400000).toISOString().slice(0,10)
  const today=new Date(now+19800000).toISOString().slice(0,10)
  const spoken=value.replace(/,/g,'').replace(/(\d)(st|nd|rd|th)\b/g,'$1')
    .match(/^(?:(\d{1,2}) ([\p{L}\p{M}]+)|([\p{L}\p{M}]+) (\d{1,2}))(?: (\d{4}))?$/u)
  if(spoken){
    const month=spoken[2]||spoken[3]
    const formatter=new Intl.DateTimeFormat(locale,{month:'long',timeZone:'UTC'})
    for(let i=0;i<12;i++){
      if(formatter.format(Date.UTC(2026,i,1)).toLowerCase()!==month) continue
      const day=(spoken[1]||spoken[4]).padStart(2,'0')
      const mm=String(i+1).padStart(2,'0')
      const year=spoken[5] || Number(today.slice(0,4)) + Number(mm+'-'+day < today.slice(5))
      value=day+mm+year
      break
    }
  }
  const m=value.match(/^(\d{2})[ /-]?(\d{2})[ /-]?(\d{4})$/)
  if(!m) return
  const date=m[3]+'-'+m[2]+'-'+m[1]
  const stamp=Date.parse(date+'T00:00:00Z')
  if(Number.isFinite(stamp) && new Date(stamp).toISOString().startsWith(date) &&
      date>=today) return date
}

function clock(value) {
  const m=value.replaceAll('.','').match(/^(सुबह|शाम|दोपहर)?\s*(\d{1,2})(?::?(\d{2}))?\s*(am|pm|बजे)?$/)
  if(!m) return
  let hour=Number(m[2])
  const minute=Number(m[3]||0)
  if(m[1] || ['am','pm'].includes(m[4])) {
    if(hour<1 || hour>12) return
    hour=hour%12 + (m[4]==='pm'||['शाम','दोपहर'].includes(m[1]) ? 12 : 0)
  } else if(!m[3]) return
  if(hour<24 && minute<60) return String(hour).padStart(2,'0')+':'+String(minute).padStart(2,'0')
}

function number(text) {
  const raw=text.replace(/\s*(acres?|hours?|days?|एकड़|एकर|घंटे|दिन|एकड|એકર|કલાક|દિવસ|तास|दिवस)$/u,'').trim()
  for(const words of ['one two three four five six seven eight nine ten','एक दो तीन चार पाँच छह सात आठ नौ दस','એક બે ત્રણ ચાર પાંચ છ સાત આઠ નવ દસ','एक दोन तीन चार पाच सहा सात आठ नऊ दहा']){
    const i=words.split(' ').indexOf(raw)
    if(i>=0) return i+1
  }
  return /^\d{1,5}(\.\d{1,2})?$/.test(raw) ? Number(raw) : NaN
}

async function advance(state,locale,body,catalog,now=Date.now()) {
  const p=prompts[locale.slice(0,2)]
  const finish=index=>({done:true,message:()=>p[index]})
  if(!state.rental){
    let services
    try { services=await catalog() } catch { return finish(12) }
    if(!services.length) return finish(12)
    state.rental={step:0,services,retries:0}
  }
  const r=state.rental
  const name=s=>locale==='hi-IN' && s.name_hi ? s.name_hi : s.name
  if(body){
    const value=String(body.Digits||body.SpeechResult||'').trim().toLowerCase()
      .replace(/[।.!?]+$/u,'').replace(/[०-९૦-૯]/g,d=>String(d.charCodeAt(0)%16-6))
    if(value==='0' || /^(skip|cancel|छोड़ें|रद्द)$/.test(value)) return finish(10)
    const before=r.step
    const n=number(value)
    switch(r.step){
      case 0:
        if(n>0 && n<=9999) { r.area=n; r.step=1 }
        break
      case 1: {
        const matches=r.services.filter(s=>[s.name,s.name_hi,s.code.replaceAll('_',' ')].some(v=>v && v.toLowerCase()===value))
        const chosen=Number.isInteger(n)?r.services[n-1]:matches.length===1?matches[0]:null
        if(chosen){ r.service=chosen; r.step=2 }
        break
      }
      case 2:
        r.date=dateInIndia(value,now,locale)
        if(r.date) r.step=3
        break
      case 3: {
        const time=clock(value)
        if(time){
          r.start=Date.parse(r.date+'T'+time+':00+05:30')
          r.step=r.start>now?4:2
        }
        break
      }
      case 4:
        if(Number.isInteger(n) && n>=1 && n<=(r.daily?30:24)){ r.duration=n; r.step=5 }
        break
      case 5:
        if(body.Digits==='2') r.step=0
        if(body.Digits==='1'){
          if(r.start<=now){r.step=2; break}
          return {done:true,booking:{
            areaAcres:r.area,serviceCode:r.service.code,
            requestedSlotStart:new Date(r.start).toISOString(),
            requestedSlotEnd:new Date(r.start+r.duration*(r.daily?24:1)*3600000).toISOString()
          },message:row=>p[row?.id?11:12]}
        }
    }
    if(before!==r.step) r.retries=0
    else if(++r.retries>=3) return finish(10)
  }
  r.daily=['daily','per_day'].includes(r.service?.billing_unit)
  let prompt=p[r.step]
  if(r.step===1) prompt+=' '+r.services.map((s,i)=>(i+1)+', '+name(s)).join('. ')
  if(r.step===4 && r.daily) prompt=p[5]
  if(r.step===5){
    const when=new Date(r.start).toLocaleString(locale,{timeZone:'Asia/Kolkata',dateStyle:'long',timeStyle:'short'})
    prompt=[name(r.service),state.village,r.area+' '+p[6],when,r.duration+' '+p[r.daily?8:7],p[9]].join('. ')
  }
  const input=r.step===5 ? {input:'dtmf',numDigits:1} :
    {input:'dtmf speech',language:locale,speechModel:'googlev2_chirp_3',speechTimeout:2,
      numDigits:[5,String(r.services.length).length,8,4,2][r.step],finishOnKey:'#'}
  return {prompt,input}
}
module.exports={advance}
