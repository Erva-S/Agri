// Local Windows demo launcher. Keep the temporary URL in this process only.
const {spawn}=require('node:child_process')
const fs=require('node:fs')
const net=require('node:net')
require('./load-env')

function checkPort(port){
  return new Promise((resolve,reject)=>{
    const server=net.createServer()
    server.once('error',()=>reject(Error('Port '+port+' is in use. Check the running Dharti server first.')))
    server.listen(Number(port),'127.0.0.1',()=>server.close(resolve))
  })
}

async function launch(){
  const port=process.env.WEBHOOK_PORT || '3001'
  await checkPort(process.env.PORT || '3000')
  await checkPort(port)
  const local='C:\\Program Files (x86)\\cloudflared\\cloudflared.exe'
  const tunnel=spawn(fs.existsSync(local)?local:'cloudflared',
    ['tunnel','--url','http://127.0.0.1:'+port,'--no-autoupdate'],{windowsHide:true,stdio:['ignore','ignore','pipe']})
  let backend,buffer='',stopping=false
  function stop(message){
    if(stopping) return
    stopping=true
    clearTimeout(timer)
    if(message){ console.error(message); process.exitCode=1 }
    backend?.kill()
    tunnel.kill()
  }
  const timer=setTimeout(()=>stop('Tunnel connection timed out. Check your network.'),60000)
  process.on('SIGINT',()=>stop())
  process.on('SIGTERM',()=>stop())
  tunnel.on('error',()=>stop('Could not start cloudflared.'))
  tunnel.on('exit',()=>stop('Tunnel stopped. Run npm run voice again.'))
  tunnel.stderr.on('data',chunk=>{
    if(backend || stopping) return
    buffer+=chunk.toString()
    const url=buffer.match(/https:\/\/[a-z0-9-]+\.trycloudflare\.com/)
    if(!url || !buffer.includes('Registered tunnel connection')) return
    clearTimeout(timer)
    backend=spawn(process.execPath,['server.js'],{cwd:__dirname,stdio:'inherit',
      env:{...process.env,PUBLIC_BASE_URL:url[0]}})
    backend.on('exit',()=>stop('Backend stopped.'))
    backend.on('error',()=>stop('Unable to start Node.'))
    console.log('Voice tunnel ready. Keep this terminal open during calls.')
  })
}
launch().catch(error=>{console.error(error.message);process.exitCode=1})
