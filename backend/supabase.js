function supabase(env,request=fetch){
  const base=env.SUPABASE_URL?.trim().replace(/\/+$/,'')
  const key=env.SUPABASE_SECRET_KEY?.trim() || env.SUPABASE_SERVICE_ROLE_KEY?.trim()
  if(base!=='https://igcyvhkodhkvsmggraxi.supabase.co') throw Error('Check SUPABASE_URL for the Dharti project')
  if(!key) throw Error('Missing SUPABASE_SECRET_KEY or SUPABASE_SERVICE_ROLE_KEY in backend environment')
  async function api(path,method='GET',data,headers={}){
    const r=await request(base+'/rest/v1/'+path,{method,body:JSON.stringify(data),
      headers:{apikey:key,...(key.startsWith('sb_secret_')?{}:{Authorization:'Bearer '+key}),
        'Content-Type':'application/json',...headers},redirect:'error',signal:AbortSignal.timeout(4500)})
    if(!r.ok) throw Error('supabase_http_'+r.status)
    const body=await r.text()
    return body?JSON.parse(body):null
  }
  const fields='id,full_name,phone,village,preferred_language,registration_status,registered_at,whatsapp_consent'
  return {
    api,
    // Verify access to a backend-only table without downloading farmer records.
    check:()=>api('voice_completions?select=call_sid&limit=0'),
    find:async phone=>(await api('farmers?select='+fields+',consent_updated_at&phone=eq.'+encodeURIComponent(phone)))[0],
    async register(details){
      const now=new Date().toISOString()
      const [farmer]=await api('farmers?on_conflict=phone&select=id','POST',
        {...details,registration_status:'registered',registered_at:now,consent_updated_at:now},
        {Prefer:'resolution=ignore-duplicates,return=representation'})
      if(!farmer)return this.find(details.phone)
      if(details.whatsapp_consent){
        try{
          await api('whatsapp_onboarding?on_conflict=farmer_id','POST',
            {farmer_id:farmer.id,preferred_language:details.preferred_language},
            {Prefer:'resolution=ignore-duplicates,return=minimal'})
        }catch{console.warn('Manual welcome could not be queued. Review onboarding status.')}
      }
      return farmer
    },
    async complete(p){
      await api('rpc/complete_voice','POST',p)
      if(!p.p_consent) return
      const [f]=await api('farmers?select=id,preferred_language,whatsapp_consent,consent_updated_at,whatsapp_onboarding(status,event_id,sent_at)&phone=eq.'+encodeURIComponent(p.p_phone))
      if(!f?.whatsapp_consent || Date.parse(f.consent_updated_at)!==Date.parse(p.p_time)) return
      const event=Array.isArray(f.whatsapp_onboarding)?f.whatsapp_onboarding[0]:f.whatsapp_onboarding
      if(event){
        // Reuse the single welcome slot only for a new consented trial demo.
        if(env.TWILIO_MODE!=='trial'||env.TWILIO_VERIFIED_TO!==p.p_phone||
           !['sent','failed','opted_out'].includes(event.status)||Date.parse(event.sent_at)>=Date.parse(p.p_time))return
        const id=require('node:crypto').createHash('sha256').update(p.p_sid).digest('hex').slice(0,32)
        if(event.event_id.replaceAll('-','')===id)return
        await api('whatsapp_onboarding?event_id=eq.'+event.event_id+'&status=eq.'+event.status,'PATCH',{
          event_id:id,preferred_language:f.preferred_language,status:'pending',message_type:'voice',
          attempt_count:0,first_attempt_at:null,last_attempt_at:null,next_attempt_at:new Date().toISOString(),
          sent_at:null,delivered_at:null,gateway_message_id:null,error_code:null
        })
        return
      }
      await api('whatsapp_onboarding?on_conflict=farmer_id','POST',
        {farmer_id:f.id,preferred_language:f.preferred_language},
        {Prefer:'resolution=ignore-duplicates,return=minimal'})
    },
    claim:async()=> (await api('rpc/claim_welcome','POST',{}))[0],
    farmer:async id=>(await api('farmers?select='+fields+'&id=eq.'+encodeURIComponent(id)))[0],
    update:(event,data)=>api('whatsapp_onboarding?event_id=eq.'+event.event_id+'&attempt_count=eq.'+event.attempt_count+'&status=eq.retrying','PATCH',data),
    list:()=>api('farmers?select='+fields+',whatsapp_onboarding(status,message_type,attempt_count,error_code)&order=registered_at.desc.nullslast'),
    async optOut(id){
      await api('farmers?id=eq.'+id,'PATCH',{whatsapp_consent:false,consent_updated_at:new Date().toISOString()})
      await api('whatsapp_onboarding?farmer_id=eq.'+id+'&status=in.(pending,retrying)','PATCH',{status:'opted_out'})
    }
  }
}
module.exports=supabase
