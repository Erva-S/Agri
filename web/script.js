const form = document.querySelector('form')
const country = form.querySelector('select')
const button = form.querySelector('button')
const output = form.querySelector('[role=status]')
const names = new Intl.DisplayNames(['en'],{type:'region'})

fetch('/api/countries').then(r=>r.json()).then(rows=>{
  for(const [code,dial] of rows) {
    if(code!=='IN') country.add(new Option(code+' +'+dial+' · '+names.of(code),dial))
  }
}).catch(()=>{output.textContent='Only India is available. Reload to retry.'})

form.onsubmit = async event=>{
  event.preventDefault()
  if(button.disabled) return
  const digits = form.querySelector('#phone').value.replace(/[\s()-]/g,'')
  output.className='error'
  if(!/^\d{4,14}$/.test(digits)){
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
      body:JSON.stringify({phone,consent,whatsappConsent:form.querySelector('#whatsapp').checked,aadhaarLast4:form.querySelector('#last4').value})
    })
    const result=await response.json()
    if(!response.ok) {
      output.textContent=result.error
      return
    }
    output.className=''
    output.textContent='Twilio accepted your request. Please answer your phone.'
  } catch {
    output.textContent='Could not confirm your request. Check your connection before retrying.'
  } finally {
    button.disabled=false
    button.textContent='Call Me'
  }
}
