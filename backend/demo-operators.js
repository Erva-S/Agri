// Optional demo setup. Creates locked Auth identities without sending invitations.
require('./load-env')
const {randomBytes}=require('node:crypto')
const env=process.env
const store=require('./supabase')(env)
async function setup(){
 for(const n of [1,2]){
  const full_name='Demo Operator '+n
  const key=env.SUPABASE_SERVICE_ROLE_KEY
  if((await store.api('profiles?select=id&demo=eq.true&full_name=eq.'+encodeURIComponent(full_name))).length)continue
  const result=await fetch(env.SUPABASE_URL+'/auth/v1/admin/users',{method:'POST',redirect:'error',
   headers:{apikey:key,Authorization:'Bearer '+key,'Content-Type':'application/json'},
   body:JSON.stringify({email:'dharti-demo-'+n+'@example.invalid',password:randomBytes(32).toString('hex'),ban_duration:'876000h',email_confirm:true})})
  if(!result.ok)throw Error('Demo identity HTTP '+result.status)
  const {id}=await result.json()
  await store.api('profiles','POST',{id,full_name,role:'operator',demo:true})
  console.log(full_name+' ready')
 }
}
setup().catch(e=>{console.error(e.message);process.exitCode=1})
