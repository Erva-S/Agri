const fs=require('node:fs')
const path=require('node:path')
const dotenv=require('dotenv')

function report(label,env){
  console.log(label,{
    SUPABASE_URL:Boolean(env.SUPABASE_URL?.trim()),
    SUPABASE_SECRET_KEY:Boolean(env.SUPABASE_SECRET_KEY?.trim()),
    SUPABASE_SERVICE_ROLE_KEY:Boolean(env.SUPABASE_SERVICE_ROLE_KEY?.trim()),
    supabaseSelected:env.REGISTRATION_STORE==='supabase'
  })
}

async function main(){
  report('Inherited environment',process.env)
  for(const name of ['.env','.env.local']){
    const file=path.join(__dirname,name)
    if(fs.existsSync(file)) report(name,dotenv.parse(fs.readFileSync(file)))
    else console.log(name,'absent')
  }
  require('./load-env')
  report('Backend after dotenv',process.env)
  const client=require('./supabase')(process.env)
  const result=await client.check()
  if(!Array.isArray(result)||result.length) throw Error('Unexpected check response')
  console.log('Supabase read-only access verified.')
  if(process.env.REGISTRATION_STORE!=='supabase'){
    console.error('To use Supabase for registration, set REGISTRATION_STORE=supabase.')
    process.exitCode=1
  }
}
main().catch(error=>{
  const safe=/^(Check SUPABASE_URL|Missing SUPABASE_SECRET_KEY|supabase_http_\d{3}$)/
  console.error(safe.test(error.message)?error.message:'Connection unverified. Check network and project availability.')
  process.exitCode=1
})
