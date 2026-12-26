const table=document.querySelector('table')
const message=document.querySelector('[role=status]')
const form=document.querySelector('form')
let timer
async function startWithHeaders(headers){
  clearInterval(timer)
  async function refresh(){
    try{
      const response=await fetch('/api/admin/farmers',{headers})
      if(!response.ok) throw Error()
      const rows=await response.json()
      const body=table.tBodies[0]
      body.replaceChildren()
      for(const f of rows){
        const row=body.insertRow()
        const status=f.whatsapp_onboarding?.status || f.whatsapp_onboarding?.[0]?.status || 'No welcome'
        for(const value of [f.full_name,f.phone,f.preferred_language,f.village,
          f.registered_at && new Date(f.registered_at).toLocaleString(),f.registration_status,status])
          row.insertCell().textContent=value || '—'
        const cell=row.insertCell()
        if(!f.whatsapp_consent) cell.textContent='Off'
        else{
          const button=document.createElement('button')
          button.textContent='Opt out'
          cell.append(button)
          button.onclick=async()=>{
            if(!confirm('Stop WhatsApp messages for this farmer?')) return
            const result=await fetch('/api/admin/farmers/'+f.id+'/opt-out',{method:'POST',headers})
            if(result.ok) await refresh()
            else alert('Unable to save opt-out. Please retry.')
          }
        }
      }
      table.hidden=false
      await adminBookings(headers)
      message.textContent=rows.length+' farmers · refreshes every 20 seconds'
      return true
    }catch{
      table.hidden=true
      document.querySelector('#orders').hidden=true
      table.tBodies[0].replaceChildren()
      message.textContent='Check the admin token, Supabase mode and database connection.'
      clearInterval(timer)
    }
  }
  if(await refresh()) timer=setInterval(refresh,20000)
}
form.onsubmit=async event=>{
  event.preventDefault()
  const input=document.querySelector('input')
  const headers={Authorization:'Bearer '+input.value}
  input.value=''
  await startWithHeaders(headers)
}
fetch('/api/staff/me').then(r=>r.ok?r.json():null).then(s=>{
  if(s?.role==='admin'){
    form.hidden=true
    startWithHeaders({})
  }
}).catch(()=>{})
