// Match a transcript against real catalog entries. Keep these rules out of the web form.
const aliases = {
 'Water pump': /(?:water\s*)?pumps?|pani\s*(?:ki\s*)?motor|पानी\s*(?:की\s*)?मोटर|पंप|पम्प|वाटर पंप|वॉटर पंप|પંપ|પાણીની મોટર/u,
 'Straw reaper': /(?:straw\s*)?reapers?|स्ट्रॉ\s*रीपर|रीपर|रिपर|રીપર|રિપર/u,
 'Seed drill': /seed\s*drills?|seed\s*dril|सीडड्रिल|સીડડ્રીલ|સીડ ડ્રીલ|seeder|सीड\s*ड्रि?ल|सीड\s*ड्रिल मशीन|बीज\s*ड्रिल|बुवाई मशीन|पेरणी यंत्र|સીડ\s*ડ્રિલ|બીજ વાવવાનું યંત્ર/u,
 Sprayer: /sprayers?|स्प्रेयर मशीन|સ્પ્રેયર મશીન|spray\s*(?:pump|machine)|स्प्रेयर|स्प्रेअर|स्प्रे\s*(?:पंप|मशीन)|छिड़काव मशीन|फवारणी यंत्र|સ્પ્રેયર|સ્પ્રે પંપ|છંટકાવ મશીન/u,
 Cultivator: /cultivators?|कल्टीवेटर|कल्टिवेटर|कल्टिव्हेटर|કલ્ટીવેટર|કલ્ટિવેટર/u,
 Harvester: /(?:combine\s*)?harvesters?|combine|हार्वेस्टर|हारवेस्टर|हार्वेस्‍टर|कंबाइन|હાર્વેસ્ટર|હારવેસ્ટર|કમ્બાઇન/u,
 Rotavator: /rot[ao]v[ae]t[oe]rs?|rotary tiller|रोटावेटर|रोटावेटर मशीन|रोटोवेटर|રોટાવેટર|રોટોવેટર/u,
 Tractor: /tractors?|ट्रैक्टर|ट्रेक्टर|ट्रॅक्टर|ટ્રેક્ટર|ટ્રેકટર/u
}
const clean=s=>String(s||'').normalize('NFC').toLowerCase().replace(/[^\p{L}\p{M}\p{N}]+/gu,' ').trim()
const has=(s,re)=>new RegExp('(?:^| )(?:'+re.source+')(?: |$)','u').test(s)
function recognize(text,items){
 const s=clean(text)
 if(!s)return
 const found=[]
 for(const [name,re] of Object.entries(aliases)){
  if(!has(s,re))continue
  const item=items.find(m=>clean(m.name)===clean(name))
  if(item)found.push(item)
 }
 // An attachment and its tractor are a single rental. A spray pump is a sprayer.
 if(found.length===2&&found.some(m=>m.name==='Tractor')&&found.some(m=>m.name==='Rotavator'))return found.find(m=>m.name==='Tractor')
 if(found.length===2&&/spray pump|स्प्रे पंप|સ્પ્રે પંપ/.test(s))return found.find(m=>m.name==='Sprayer')
 if(found.length>1)return null
 return found[0]||items.find(m=>[m.name,m.label].some(n=>n&&(' '+s+' ').includes(' '+clean(n)+' ')))
}
function voiceDetails(raw,items,now=Date.now()){
 const item=items.find(m=>m.id===raw.machine)||recognize(raw.equipment,items)
 const {validate}=require('./booking-speech')
 const {details:v}=validate({...raw,machine:item?.id},items,now)
 const details={equipment:item?.name||'',date:v.date,time:v.time,area:v.area,unit:v.unit,payment:v.payment}
 const missing=Object.keys(details).filter(k=>!details[k])
 // The existing scheduler reserves one slot. Final charges use recorded work.
 details.hours=1
 if(item){
  details.machine=item.id
  details.billingUnit=item.billingUnit||'hourly'
  if(item.billingUnit==='per_day')details.days=1
 }
 return {details,missing}
}
function extractChoice(text,parsed,items){
 const v={}
 for(const k of ['date','time','area','unit','payment','uncertainHour','option'])if(parsed[k]!=null)v[k]=parsed[k]
 if(!Number(v.area))delete v.area
 if(!v.unit)delete v.unit
 if(!v.payment)delete v.payment
 const spoken=recognize(text,items)
 const item=spoken===undefined?recognize(parsed.equipment,items):spoken
 if(item)v.equipment=item.name
 else if(spoken===null)v.equipment=''
 const s=clean(text)
 if(has(s,/cash|नकद|नगद|कैश|कॅश|રોકડ|કેશ|रोख/))v.payment='Cash'
 else if(has(s,/u\s*p\s*i|यूपीआई|यू पी आई|યુપીઆઈ|યુ પિ આઈ/))v.payment='UPI'
 else if(has(s,/khata|खाता|खाते|उधार|ખાતું|ખાતા|ઉધાર/))v.payment='Khata'
 return v
}
module.exports={recognize,voiceDetails,extractChoice}
