const form = document.querySelector('form')
const country = form.querySelector('select')
const button = form.querySelector('button')
const output = document.querySelector('[role=status]')
const names = new Intl.DisplayNames(['en'],{type:'region'})
const mode=new URLSearchParams(location.search).get('method')==='manual'?'manual':'voice'
const pair=document.querySelector('#pair'), manual=document.querySelector('#manual')
document.querySelector('#title').textContent=mode==='manual'?tr('Sign In Manually|खुद साइन इन करें|જાતે સાઇન ઇન કરો|स्वतः साइन इन करा'):tr('Sign In Through AI Call|एआई कॉल से साइन इन|AI કૉલથી સાઇન ઇન|AI कॉलने साइन इन')
locales.forEach((v,i)=>manual.elements.language.add(new Option(langs[i],v)))
manual.elements.language.selectedIndex=Number(localStorage.dhartiLang)||0
const manualSubmit=manual.querySelector('button')
let useCloud
button.disabled=true
manualSubmit.disabled=true
if(mode==='manual'){
  form.hidden=true
  manual.hidden=false
}
fetch('/api/registration-mode').then(r=>r.json()).then(({cloud})=>{
  useCloud=cloud
  if(mode==='manual'){
    manualSubmit.disabled=!cloud
    if(!cloud)output.textContent='Manual registration requires Supabase.'
  }else{
    button.disabled=false
  }
  document.querySelector('#local-fields').hidden=cloud!==false
}).catch(()=>{output.textContent='Unable to load registration settings. Please reload.'})

fetch('/api/countries').then(r=>r.json()).then(rows=>{
  for(const [code,dial] of rows) {
    if(code!=='IN'){
      const label=code+' +'+dial+' · '+names.of(code)
      country.add(new Option(label,dial))
      manual.elements.country.add(new Option(label,dial))
    }
  }
}).catch(()=>{output.textContent='Only India is available. Reload to retry.'})

form.onsubmit = async event=>{
  event.preventDefault()
  if(button.disabled) return
  let digits = form.querySelector('#phone').value.replace(/[\s()-]/g,'')
  output.className='error'
  if(country.value==='91') digits=digits.replace(/^\+?91(?=\d{10}$)/,'')
  if(!/^\d{4,14}$/.test(digits) || (country.value==='91' && digits.length!==10)){
    output.textContent='Enter the national number without the country code.'
    return
  }
  const phone='+'+country.value+digits
  const consent=form.querySelector('[type=checkbox]').checked
  output.textContent=''
  button.disabled=true
  button.textContent='Requesting call…'
  try {
    const response=await fetch('/api/call',{
      method:'POST',headers:{'Content-Type':'application/json'},
      body:JSON.stringify({phone,consent,signIn:useCloud?mode:undefined,aadhaarLast4:form.querySelector('#last4').value})
    })
    const result=await response.json()
    if(!response.ok) {
      output.textContent=result.error
      return
    }
    output.className=''
    if(result.direct){
      form.hidden=true
      pair.hidden=false
      document.querySelector('#digits').hidden=true
      document.querySelector('#directions').textContent=tr('Please answer the call and choose your language. Keep this page open.|कॉल उठाकर भाषा चुनें। पेज खुला रखें।|કૉલ ઉપાડી ભાષા પસંદ કરો. પેજ ખુલ્લું રાખો.|कॉल घेऊन भाषा निवडा. पान उघडे ठेवा.')
      poll()
      return
    }
    if(result.code){
      form.hidden=true
      pair.hidden=false
      document.querySelector('#digits').textContent=result.code
      document.querySelector('#directions').textContent=tr('Answer the call and enter these digits on your phone keypad. Keep this page open.|कॉल उठाएँ और ये अंक फोन पर दबाएँ। पेज खुला रखें।|કૉલ ઉપાડી આ અંક દબાવો. પેજ ખુલ્લું રાખો.|कॉल घेऊन हे अंक दाबा. पान उघडे ठेवा.')
      poll()
      return
    }
    output.textContent='Twilio accepted your request. Please answer your phone.'
  } catch {
    output.textContent='Could not confirm your request. Check your connection before retrying.'
  } finally {
    button.disabled=false
    button.textContent='Call Me'
  }
}


async function auth(path,body={}){
  const r=await fetch('/api/auth/'+path,{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify(body)})
  const data=await r.json().catch(()=>({}))
  if(!r.ok)throw Error(data.error||'Unable to continue. Please start again.')
  if(data.state==='signed-in'){
    sessionStorage.setItem('dharti:select-profile-farm','1')
    location.replace('/farmer-dashboard.html')
  }
  return data.state
}
async function poll(){
  try{
    const state=await auth('status')
    if(state==='signed-in')return
    if(state==='failed')throw Error('Verification failed. Please start again.')
    if(state==='form'){
      pair.hidden=true
      manual.hidden=false
      document.querySelector('#title').textContent='Your farm profile'
      return
    }
    if(state==='registering'){
      document.querySelector('#digits').textContent='✓'
      document.querySelector('#directions').textContent='Follow the call instructions and confirm your details. Saving may take a minute after hangup.'
    }
    setTimeout(poll,2000)
  }catch(e){output.textContent=e.message}
}
manual.onsubmit=async event=>{
  event.preventDefault()
  const submit=manual.querySelector('button')
  if(submit.disabled)return
  const digits=manual.elements.phone.value.replace(/[\s()-]/g,'')
  output.className='error'
  if(!/^\d{4,14}$/.test(digits)){
    output.textContent='Enter the national number without the country code.'
    return
  }
  const phone='+'+manual.elements.country.value+digits
  output.textContent=''
  submit.disabled=true
  try{
    await auth('manual',{
      name:manual.elements.name.value,
      village:manual.elements.village.value,
      phone,
      language:manual.elements.language.value,
      consent:manual.elements.consent.checked
    })
  }catch(e){output.textContent=e.message;submit.disabled=false}
}

