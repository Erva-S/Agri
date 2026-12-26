const path = require('node:path')
require('dotenv').config({quiet:true,path:path.join(__dirname,'.env')})
const express = require('express')
const { rateLimit } = require('express-rate-limit')
const twilio = require('twilio')
const {parsePhoneNumberFromString, getCountries, getCountryCallingCode} = require('libphonenumber-js/max')
const {randomBytes} = require('node:crypto')

function valid(number) {
  return typeof number === 'string' && /^\+[1-9]\d{6,14}$/.test(number)
    && parsePhoneNumberFromString(number)?.isValid()
}

function publicOrigin(value) {
  if (!URL.canParse(value)) return
  const url = new URL(value)
  if (url.protocol === 'https:' && !url.username && !url.password &&
      url.href === url.origin + '/' && !['localhost','127.0.0.1','[::1]'].includes(url.hostname))
    return url.origin
}

const {createConversation} = require('./conversation')

function createApp(env = process.env, connect = twilio, understand, db=require('./registrations')()) {
  const app = express()
  const registrations=new Map()
  const loginTokens=new Map()
  const callToToken=new Map()
  const tokenTtlMs = Number(env.LOGIN_TOKEN_TTL_MS) > 0 ? Number(env.LOGIN_TOKEN_TTL_MS) : 12*60*1000
  const respond=createConversation(env.SARVAM_API_KEY, understand,(id,name,village,locale)=>{
    const entry=registrations.get(id)
    if(!entry) throw Error('Registration session expired')
    db.save(id,entry.phone,name,village,locale,entry.last4)
    const loginToken = callToToken.get(id)
    const tokenEntry = loginToken ? loginTokens.get(loginToken) : null
    if (tokenEntry && Date.now() <= tokenEntry.expiresAt) {
      tokenEntry.status = 'verified'
      tokenEntry.farmer = {name, village, language:locale, phone:entry.phone}
    }
  })
  const pending = new Set()
  const trialSessions = new Map()
  const {TWILIO_ACCOUNT_SID:sid, TWILIO_AUTH_TOKEN:token, TWILIO_FROM_NUMBER:from,
    TWILIO_MODE:mode='trial', TWILIO_VERIFIED_TO:verified} = env
  const origin = publicOrigin(env.PUBLIC_BASE_URL)
  // Only this sub-app is exposed by the development tunnel.
  app.webhooks = express()
  app.webhooks.use((req,res,next)=>{
    if(!['/api/voice','/api/handle-keypress'].includes(req.path)) return next()
    res.on('finish',()=>console.info('Voice webhook',JSON.stringify({
      route:req.path,
      method:req.method,status:res.statusCode,form:!!req.is('application/x-www-form-urlencoded'),
      signed:!!req.get('X-Twilio-Signature'),accountMatch:req.body?.AccountSid===sid,
      callIdPresent:!!req.body?.CallSid
    })))
    next()
  })
  app.webhooks.post(['/api/voice','/api/handle-keypress'], express.urlencoded({extended:false,limit:'16kb'}), async (req,res)=>{
    if (!origin || !token || !sid) return res.sendStatus(503)
    if (req.body?.AccountSid !== sid || !req.body.CallSid) return res.sendStatus(403)
    const signature = req.get('X-Twilio-Signature')
    const session = trialSessions.get(req.body.CallSid)
    if (signature) {
      if (!twilio.validateRequest(token,signature,origin + req.originalUrl,req.body))
        return res.sendStatus(403)
    } else if (mode!=='trial' || !session || session!==req.query.session) {
      return res.sendStatus(403)
    }
    const xml=await respond(origin,req.path==='/api/voice',req.body,req.query.turn,session)
    if (xml.includes('<Hangup') && xml.includes('<Say')) {
      trialSessions.delete(req.body.CallSid)
      registrations.delete(req.body.CallSid)
    }
    res.type('text/xml').send(xml)
  })
  app.use(app.webhooks)
  app.use(express.static(path.join(__dirname,'..','web')))
  app.get('/api/health', (req,res)=>res.json({ok:true}))
  app.get('/api/countries', (req,res)=>res.json(getCountries().map(c=>[c,getCountryCallingCode(c)])))
  app.get('/api/call/status', rateLimit({
    windowMs:60000, limit:40, message:{error:'Too many status checks. Wait a moment.'}
  }), (req,res)=>{
    const loginToken = req.get('x-login-token')
    if (typeof loginToken !== 'string' || !loginToken) {
      return res.json({status:'expired'})
    }
    const entry = loginTokens.get(loginToken)
    if (!entry || Date.now() > entry.expiresAt) {
      if (entry) {
        loginTokens.delete(loginToken)
        callToToken.delete(entry.callSid)
      }
      return res.json({status:'expired'})
    }
    if (entry.status === 'verified' && entry.farmer) {
      return res.json({status:'verified', ...entry.farmer})
    }
    return res.json({status:'pending'})
  })
  app.post('/api/call', rateLimit({
    windowMs:60000, limit:5, message:{error:'Too many requests. Wait one minute and try again.'}
  }), express.json({limit:'2kb'}), async (req,res)=>{
    const {phone:to,consent,aadhaarLast4=''} = req.body || {}
    const fail = (status,error)=>res.status(status).json({error})
    if (!valid(to)) return fail(400,'Enter a valid phone number with country code.')
    if (consent !== true) return fail(400,'Please agree to receive the automated call.')
    if(typeof aadhaarLast4!=='string' || (aadhaarLast4!=='' && !/^\d{4}$/.test(aadhaarLast4)))
      return fail(400,'Enter only the last four digits or leave the field blank.')
    if (!sid || !token || !valid(from) || !['trial','paid'].includes(mode)
      || (mode==='trial' && !valid(verified)))
      return fail(503,'Check Twilio credentials, mode and phone numbers in .env, then restart.')
    if (mode==='trial' && to!==verified)
      return fail(403,'Use the verified recipient configured for this trial.')
    if (!origin) return fail(503,'Set PUBLIC_BASE_URL to your public HTTPS origin in .env and restart.')
    if (pending.has(to)) return fail(429,'A call was already requested. Wait one minute.')
    pending.add(to)
    try {
      // Twilio defaults to POST. Trial accounts restrict explicit parameters.
      const options = {from,to,url:origin + '/api/voice'}
      // The trial proxy can omit X-Twilio-Signature. Bind a random callback secret
      // to the CallSid returned by the authenticated outbound request.
      const session = mode==='trial' ? randomBytes(32).toString('hex') : null
      if (session) options.url+='?session='+session
      if (mode==='paid') options.method='POST'
      const call = await connect(sid,token,{timeout:15000}).calls.create(options)
      const loginToken = randomBytes(32).toString('hex')
      registrations.set(call.sid,{phone:to,last4:aadhaarLast4 || null})
      loginTokens.set(loginToken, {callSid:call.sid, status:'pending', expiresAt:Date.now()+tokenTtlMs})
      callToToken.set(call.sid, loginToken)
      setTimeout(()=>{
        registrations.delete(call.sid)
        loginTokens.delete(loginToken)
        callToToken.delete(call.sid)
      }, tokenTtlMs).unref()
      if (session && call.sid) {
        trialSessions.set(call.sid,session)
        setTimeout(()=>trialSessions.delete(call.sid), 12*60*1000).unref()
      }
      res.status(202).json({sid:call.sid,status:call.status,loginToken})
    } catch (err) {
      console.warn('Call request failed', {status:err.status, code:err.code})
      if (mode==='trial' && err.status===400 && /trial accounts|disallowed parameters/i.test(err.message))
        return fail(400,'Twilio rejected the custom call on this trial account. Check Try out Voice for supported templates and custom webhook access.')
      const messages = {
        20003:'Check your Twilio credentials.',
        21211:'Invalid destination number.',
        21219:'Verify this number in Twilio first.',
        21215:'Check country permissions and trial calling restrictions.',
        21212:'Check the From number in Twilio.',
        21210:'Use the caller ID shown for this recipient in Try out Voice.'
      }
      const code = Number(err.code)
      if (!code && err.status>=400 && err.status<500)
        return fail(err.status,'Twilio rejected this request (HTTP '+err.status+'). Check your account permissions and call settings.')
      fail(err.status===429?429:502, messages[code] || (code ?
        'Twilio rejected the call. Check Twilio logs for error '+code+'.' :
        'Could not confirm the call. Check Twilio logs before retrying.'))
    } finally {
      setTimeout(()=>pending.delete(to),60000).unref()
    }
  })
  app.use((err,req,res,next)=>res.status(err.status || 500).json({error:'Unable to process the request.'}))
  return app
}
module.exports=createApp
if (require.main===module) {
  const port=Number(process.env.PORT || 3000)
  const webhookPort=Number(process.env.WEBHOOK_PORT || 3001)
  if(port===webhookPort) throw new Error('PORT and WEBHOOK_PORT must differ')
  const app=createApp()
  app.listen(port,'127.0.0.1',()=>console.log('Website http://127.0.0.1:'+port))
  app.webhooks.listen(webhookPort,'127.0.0.1',()=>console.log('Webhook tunnel target http://127.0.0.1:'+webhookPort))
}

