const {languages}=require('./booking-speech')
const words={
 start:'Please send the machine, date, time, field size and payment method in one voice note.|एक वॉइस नोट में मशीन, तारीख, समय, खेत का रकबा और भुगतान का तरीका बताइए।|એક વૉઇસ નોટમાં મશીન, તારીખ, સમય, ખેતરનું માપ અને ચુકવણીની રીત જણાવો.|एका व्हॉइस नोटमध्ये यंत्र, तारीख, वेळ, क्षेत्र आणि पेमेंटची पद्धत सांगा.',
 askTime:'What time do you need it? Please say morning or evening too.|कितने बजे चाहिए? सुबह या शाम भी बताइए।|કેટલા વાગ્યે જોઈએ છે? સવાર કે સાંજ પણ જણાવો.|किती वाजता हवे? सकाळ की संध्याकाळ तेही सांगा.',
 askDate:'Which date should I check?|किस तारीख के लिए देखूँ?|કઈ તારીખ માટે તપાસું?|कोणत्या तारखेसाठी पाहू?',
 askSize:'How big is your field? For example, two acres.|आपका खेत कितना बड़ा है? जैसे, दो एकड़।|તમારું ખેતર કેટલું મોટું છે? જેમ કે બે એકર.|तुमचे शेत किती मोठे आहे? उदाहरणार्थ दोन एकर.',
 askPayment:'How would you like to pay? Cash, UPI or Khata?|भुगतान कैसे करेंगे? नकद, यूपीआई या खाता?|ચુકવણી કેવી રીતે કરશો? રોકડ, યુપીઆઈ કે ખાતું?|पैसे कसे द्याल? रोख, यूपीआय की खाते?',
 askUnit:'Is that in acres, bigha, vigha or hectares?|यह एकड़, बीघा, वीघा या हेक्टेयर में है?|આ એકર, બીઘા, વીઘા કે હેક્ટરમાં છે?|हे एकर, बिघा, विघा की हेक्टरमध्ये आहे?',
 noSlots:'No open slots this week. Try another date or machine.|इस हफ्ते समय खाली नहीं है। दूसरी तारीख या मशीन बताइए।|આ અઠવાડિયે સમય ખાલી નથી. બીજી તારીખ અથવા મશીન જણાવો.|या आठवड्यात वेळ उपलब्ध नाही. दुसरी तारीख किंवा यंत्र सांगा.',
 'Water pump':'Water pump|पानी का पंप|પાણીનો પંપ|पाण्याचा पंप',
 'Straw reaper':'Straw reaper|स्ट्रॉ रीपर|સ્ટ્રો રીપર|स्ट्रॉ रीपर',
 Khata:'Khata|खाता|ખાતું|खाते',
 size:'field size with unit (for example, 2 acres)|खेत का रकबा इकाई सहित (जैसे 2 एकड़)|એકમ સાથે જમીનનું માપ (જેમ કે 2 એકર)|एककासह शेताचे क्षेत्र (उदा. 2 एकर)',
 slot:'1-hour slot|1 घंटे का समय|1 કલાકનો સમય|1 तासाचा वेळ',
 day:'1 day|1 दिन|1 દિવસ|1 दिवस',
 download:'I could not download the voice note. Please resend it.|वॉइस नोट डाउनलोड नहीं हुआ। कृपया दोबारा भेजें।|વૉઇસ નોટ ડાઉનલોડ થઈ નથી. ફરી મોકલો.|व्हॉइस नोट डाउनलोड झाली नाही. पुन्हा पाठवा.',
 service:'The booking service is temporarily unavailable. Please try again shortly.|बुकिंग सेवा अभी उपलब्ध नहीं है। थोड़ी देर बाद कोशिश करें।|બુકિંગ સેવા હમણાં ઉપલબ્ધ નથી. થોડી વાર પછી પ્રયત્ન કરો.|बुकिंग सेवा सध्या उपलब्ध नाही. थोड्या वेळाने प्रयत्न करा.',
 tooLarge:'Please send a voice note under 5 MB.|कृपया 5 एमबी से छोटा वॉइस नोट भेजें।|5 એમબીથી નાની વૉઇસ નોટ મોકલો.|5 एमबी पेक्षा लहान व्हॉइस नोट पाठवा.',
 equipment:'equipment|मशीन|સાધન|यंत्र',date:'date|तारीख|તારીખ|तारीख',time:'time with AM or PM|सुबह या शाम के साथ समय|સવાર કે સાંજ સાથે સમય|सकाळ किंवा संध्याकाळची वेळ',
 hours:'hours of use|कितने घंटे|કેટલા કલાક|किती तास',area:'land area|जमीन का माप|જમીનનું માપ|क्षेत्रफळ',unit:'unit of area|एकड़ या बीघा आदि|એકર કે વીઘા વગેરે|एकर किंवा बिघा',
 crop:'crop|फसल|પાક|पीक',village:'village|गाँव|ગામ|गाव',payment:'Cash, UPI or Khata|कैश, यूपीआई या खाता|રોકડ, યુપીઆઈ કે ખાતું|रोख, यूपीआय किंवा खाते',
 missing:'Please tell me|कृपया बताएं|કૃપા કરી જણાવો|कृपया सांगा',
 unclear:'Please send a clearer, short voice note.|कृपया छोटा और साफ वॉइस नोट फिर भेजें।|કૃપા કરી ટૂંકો સ્પષ્ટ અવાજ સંદેશ ફરી મોકલો.|कृपया छोटा स्पष्ट आवाज संदेश पुन्हा पाठवा.',
 options:'Unavailable. Choose a number or give another time.|उपलब्ध नहीं है। विकल्प का नंबर या दूसरा समय बताएं।|ઉપલબ્ધ નથી. વિકલ્પનો નંબર અથવા બીજો સમય જણાવો.|उपलब्ध नाही. पर्याय क्रमांक किंवा दुसरी वेळ सांगा.',
 review:'Available. Say yes to send this request for approval, or tell me what to change.|मशीन उपलब्ध है। बुकिंग का अनुरोध भेजने के लिए हाँ बोलें। कुछ बदलना हो तो बताइए।|ઉપલબ્ધ છે. વિનંતી માટે હા કહો અથવા સુધારો જણાવો.|उपलब्ध आहे. विनंतीसाठी हो म्हणा किंवा बदल सांगा.',
 pending:'Request received. Awaiting admin approval.|अनुरोध मिला। एडमिन की मंजूरी बाकी है।|વિનંતી મળી. મંજૂરી બાકી છે.|विनंती मिळाली. मंजुरी बाकी आहे.',
 approved:'Booking approved. Operator assigned.|बुकिंग मंजूर। ऑपरेटर नियुक्त।|બુકિંગ મંજૂર. ઓપરેટર ફાળવેલ છે.|बुकिंग मंजूर. ऑपरेटर नेमला आहे.',
 rejected:'Booking rejected|बुकिंग अस्वीकार|બુકિંગ નકારવામાં આવ્યું|बुकिंग नाकारले',
 cancelled:'Request cancelled.|अनुरोध रद्द किया गया।|વિનંતી રદ થઈ.|विनंती रद्द केली.',
 completed:'Work completed.|काम पूरा हुआ।|કામ પૂરું થયું.|काम पूर्ण झाले.',
 estimate:'Estimated rent|अनुमानित किराया|અંદાજિત ભાડું|अंदाजित भाडे',
 demo:'Demo|डेमो|ડેમો|डेमो',hour:'hours|घंटे|કલાક|तास',
 Acre:'acre|एकड़|એકર|एकर',Bigha:'bigha|बीघा|બીઘા|बिघा',Vigha:'vigha|वीघा|વીઘા|विघा',
 Hectare:'hectare|हेक्टेयर|હેક્ટર|हेक्टर',UPI:'UPI|यूपीआई|યુપીઆઈ|यूपीआय',
 Rice:'Rice|धान|ડાંગર|भात',Cotton:'Cotton|कपास|કપાસ|कापूस',Maize:'Maize|मक्का|મકાઈ|मका',
 Tractor:'Tractor|ट्रैक्टर|ટ્રેક્ટર|ट्रॅक्टर',Rotavator:'Rotavator|रोटावेटर|રોટાવેટર|रोटावेटर',
 Harvester:'Harvester|हार्वेस्टर|હાર્વેસ્ટર|हार्वेस्टर',Cultivator:'Cultivator|कल्टीवेटर|કલ્ટીવેટર|कल्टिव्हेटर',
 'Seed drill':'Seed drill|बीज ड्रिल|સીડ ડ્રિલ|पेरणी यंत्र',Sprayer:'Sprayer|स्प्रेयर|સ્પ્રેયર|फवारणी यंत्र',
 Potato:'Potato|आलू|બટાકા|बटाटा',Wheat:'Wheat|गेहूँ|ઘઉં|गहू',Cash:'Cash|नकद|રોકડ|रोख'
}
function message(f,status,d={},opts={}){
 const i=Math.max(0,languages.indexOf(f.preferred_language))
 const t=k=>Object.hasOwn(words,k)?words[k].split('|')[i]||k:k
 if(opts.missing){
  const keys=[...new Set(opts.missing.map(k=>k==='area'?'size':k))]
  if(keys.includes('size')&&keys.includes('unit'))keys.splice(keys.indexOf('unit'),1)
  if(keys.length===1&&keys[0]==='equipment')return ['Which machine do you need?','आपको कौन सी मशीन चाहिए?','તમારે કયું સાધન જોઈએ છે?','तुम्हाला कोणते यंत्र हवे आहे?'][i]
  if(keys.length===1)return t('ask'+keys[0][0].toUpperCase()+keys[0].slice(1))
  return t('missing')+': '+keys.map(t).join(', ')+'.'
 }
 if(status==='options'&&!opts.alternatives.length)return t('noSlots')
 if(status==='options'){
  const machine=t(d.equipment)||t('equipment')
  const intro=[
   machine+' is fully booked for the requested time. The next available slots are',
   machine+' आपके बताए समय पर बुक है। ये समय खाली हैं',
   machine+' તમે જણાવેલા સમયે બુક છે. આ સમય ઉપલબ્ધ છે',
   machine+' तुम्ही सांगितलेल्या वेळी बुक आहे. या वेळा उपलब्ध आहेत'
  ][i]
  const choice=['Reply with a number or suggest another time.','विकल्प का नंबर बोलें या कोई दूसरा समय बताइए।','વિકલ્પનો નંબર કહો અથવા બીજો સમય જણાવો.','पर्यायाचा क्रमांक सांगा किंवा दुसरी वेळ सुचवा.'][i]
  const lines=opts.alternatives.map((iso,n)=>{
   const at=new Date(iso)
   const day=at.toLocaleDateString(languages[i],{weekday:'short',day:'numeric',month:'long',timeZone:'Asia/Kolkata'})
   const time=at.toLocaleTimeString(languages[i],{hour:'2-digit',minute:'2-digit',hour12:true,timeZone:'Asia/Kolkata'})
   return (n+1)+') '+day+', '+time
  })
  return [intro,...lines,choice].join('\n')
 }
 if(status==='credit')return ['Credit limit exceeded. Choose cash or UPI.','खाता सीमा पूरी है। नकद या यूपीआई चुनें।','ખાતાની મર્યાદા પૂરી છે. રોકડ અથવા યુપીઆઈ પસંદ કરો.','खाते मर्यादा संपली. रोख किंवा यूपीआय निवडा.'][i]
 if(!d.date)return t(status)
 const when=new Date(d.date+'T'+d.time+':00+05:30')
 const date=when.toLocaleDateString(languages[i],{day:'numeric',month:'long',timeZone:'Asia/Kolkata'})
 const hour=when.toLocaleTimeString(languages[i],{hour:'numeric',minute:'2-digit',hour12:true,timeZone:'Asia/Kolkata'})
 const bill=[opts.demo?t('demo'):'',t(d.equipment),d.area+' '+t(d.unit),date,hour,t(d.payment),status==='review'?(d.days?t('day'):t('slot')):'',(status==='completed'?['Final bill','अंतिम बिल','અંતિમ બિલ','अंतिम बिल'][i]:t('estimate'))+' ₹'+opts.total].filter(Boolean)
 const summary=bill.join(', ')+'. '
 const outcome=t(status)+(opts.reason?' — '+opts.reason:'')
 return (status==='review'?summary+outcome:outcome+' '+(opts.code||'')+'. '+summary)
}
module.exports=message
