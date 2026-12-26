// Only transient delivery work is kept in the existing local SQLite file.
// Supabase owns completed registrations and the onboarding outbox.
function workflow(db,store,wa,callStatus,onSaved=()=>{}){
  db.exec('CREATE TABLE IF NOT EXISTS voice_queue(sid TEXT PRIMARY KEY, payload TEXT, ended INTEGER DEFAULT 0, created INTEGER, due INTEGER, attempts INTEGER DEFAULT 0); CREATE TABLE IF NOT EXISTS voice_media(event TEXT PRIMARY KEY, payload TEXT, created INTEGER)')
  const run=(sql,...args)=>db.prepare(sql).run(...args)
  const first=(sql,...args)=>db.prepare(sql).get(...args)
  function confirm(sid,phone,name,village,locale,consent){
    if(!name?.trim()||!village?.trim()||typeof consent!=='boolean'||!phone) throw Error('Incomplete')
    const payload=JSON.stringify({p_sid:sid,p_phone:phone,p_name:name,p_village:village,p_locale:locale,p_consent:consent,p_time:new Date().toISOString()})
    run('INSERT INTO voice_queue(sid,payload,created,due) VALUES(?,?,?,?) ON CONFLICT(sid) DO UPDATE SET payload=excluded.payload,due=0 WHERE voice_queue.payload IS NULL',sid,payload,Date.now(),Date.now()+30000)
  }
  function ended(sid,status){
    if(!['completed','failed','busy','canceled','no-answer'].includes(status)) return
    run('INSERT INTO voice_queue(sid,ended,created,due) VALUES(?,?,?,0) ON CONFLICT(sid) DO UPDATE SET ended=excluded.ended,due=0 WHERE voice_queue.ended=0',sid,status==='completed'?1:-1,Date.now())
  }
  async function flush(){
    const now=Date.now()
    run('DELETE FROM voice_queue WHERE (payload IS NULL AND created<?) OR ended=-1',now-86400000)
    const job=first('SELECT * FROM voice_queue WHERE payload IS NOT NULL AND due<=? ORDER BY due LIMIT 1',now)
    if(!job) return
    try {
      if(!job.ended){
        ended(job.sid,await callStatus(job.sid))
        if(first('SELECT ended FROM voice_queue WHERE sid=?',job.sid)?.ended!==1) throw Error()
      }
      await store.complete(JSON.parse(job.payload))
      onSaved(job.sid)
      run('DELETE FROM voice_queue WHERE sid=?',job.sid)
    } catch {
      console.warn('Registration pending verification or database retry')
      run('UPDATE voice_queue SET attempts=attempts+1,due=? WHERE sid=?',now+Math.min(300000,5000*2**job.attempts),job.sid)
    }
  }
  async function deliver(){
    run('DELETE FROM voice_media WHERE created<?',Date.now()-86400000)
    const event=await store.claim()
    if(!event) return
    const key=event.event_id
    const update=data=>store.update(event,data)
    try {
      if(event.attempt_count>5 || Date.now()-Date.parse(event.first_attempt_at)>23*3600000) throw Error('retry_limit')
      const health=await wa.health()
      if(health!=='ready') throw Error(health)
      const farmer=await store.farmer(event.farmer_id)
      if(!farmer?.whatsapp_consent) return update({status:'opted_out'})
      const cached=first('SELECT payload FROM voice_media WHERE event=?',key)
      const data=cached?JSON.parse(cached.payload):await wa.prepare(farmer)
      if(!cached) run('INSERT INTO voice_media VALUES(?,?,?)',key,JSON.stringify(data),Date.now())
      const latest=await store.farmer(event.farmer_id)
      if(!latest?.whatsapp_consent) return update({status:'opted_out'})
      if(latest.phone!==farmer.phone || latest.preferred_language!==farmer.preferred_language ||
          data.chatId!==latest.phone.slice(1)+'@c.us') throw Error('recipient_changed')
      const messageId=await wa.send(data,key)
      await update({status:'sent',gateway_message_id:messageId,sent_at:new Date().toISOString(),
        message_type:data.ptt?'voice':'text',error_code:data.ptt?null:'tts_fallback'})
      run('DELETE FROM voice_media WHERE event=?',key)
    } catch(e){
      const code=/^(recipient_changed|retry_limit|invalid_phone|wrong_sender|disconnected|unreachable|missing_configuration|https_required|gateway_http_\d{3})$/.test(e.message)?e.message:'delivery_unconfirmed'
      const failed=event.attempt_count>=5 || /^(retry_limit|invalid_phone|recipient_changed|gateway_http_(400|401|403|404|422))$/.test(code)
      console.warn('Onboarding',code)
      await update({status:failed?'failed':'retrying',error_code:code,
        next_attempt_at:new Date(Date.now()+30000*2**event.attempt_count).toISOString()})
    }
  }
  let busy=false
  async function tick(){
    if(busy) return
    busy=true
    try{await flush();if(wa.enabled) await deliver()}
    catch{console.warn('Background processing unavailable. Retrying.')}
    finally{busy=false}
  }
  return {confirm,ended,flush,deliver,tick}
}
module.exports=workflow
