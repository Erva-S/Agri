const path = require('node:path')
require('./load-env')
const express = require('express')
const { rateLimit } = require('express-rate-limit')
const twilio = require('twilio')
const { parsePhoneNumberFromString, getCountries, getCountryCallingCode } = require('libphonenumber-js/max')
const { randomBytes } = require('node:crypto')

function valid(number) {
  return typeof number === 'string' && /^\+[1-9]\d{6,14}$/.test(number)
    && parsePhoneNumberFromString(number)?.isValid()
}

function publicOrigin(value) {
  if (!URL.canParse(value)) return
  const url = new URL(value)
  if (url.protocol === 'https:' && !url.username && !url.password &&
    url.href === url.origin + '/' && !['localhost', '127.0.0.1', '[::1]'].includes(url.hostname))
    return url.origin
}

const { createConversation } = require('./conversation')

function createApp(env = process.env, connect = twilio, understand, db, services = {}) {
  const app = express()
  const registrations = new Map()
  if (env.REGISTRATION_STORE && !['sqlite', 'supabase', 'mobile'].includes(env.REGISTRATION_STORE))
    throw Error('Invalid REGISTRATION_STORE')
  const cloud = env.REGISTRATION_STORE === 'supabase'
  const mobileOnly = !cloud && (env.REGISTRATION_STORE === 'mobile' || env.OPENWA_QUEUE_ONLY === 'true')
  db ||= mobileOnly ? require('./mobile/registrations')(env) : require('./registrations')()
  // Web uses its own database and cookie sessions. Never point it at mobile tables.
  const mobileDb = mobileOnly ? db : services.mobileDb || (env.MOBILE_SUPABASE_URL &&
    require('./mobile/registrations')({
      SUPABASE_URL: env.MOBILE_SUPABASE_URL,
      SUPABASE_SERVICE_ROLE_KEY: env.MOBILE_SUPABASE_SERVICE_ROLE_KEY,
    }))
  const store = cloud && (services.store || require('./supabase')(env))
  const auth = cloud && require('./farmer-auth')(app, store, env)
  const wa = services.wa || require('./openwa')(env)
  // Only configured gateways may claim messages from the shared Supabase queue.
  wa.enabled = env.OPENWA_ENABLED === 'true' && Boolean(services.wa ||
    [env.OPENWA_BASE_URL, env.OPENWA_API_KEY, env.OPENWA_SESSION_ID, env.OPENWA_SENDER_NUMBER]
      .every(value => value?.trim()))
  app.locals.deliveryEnabled = wa.enabled
  const jobs = cloud && require('./workflow')(db.connection, store, wa, async id =>
    (await connect(sid, token, { timeout: 5000 }).calls(id).fetch()).status, auth.saved)
  app.jobs = jobs
  const respond = createConversation(env.SARVAM_API_KEY, understand, (id, name, village, locale, consent, booking) => {
    const entry = registrations.get(id)
    if (!entry) throw Error('Registration session expired')
    if (entry.mobile) return mobile.save(id, entry, name, village, locale, booking)
    if (cloud) jobs.confirm(id, entry.phone, name, village, locale, consent)
    else db.save(id, entry.phone, name, village, locale, entry.last4)
  })
  const pending = new Set()
  const trialSessions = new Map()
  const { TWILIO_ACCOUNT_SID: sid, TWILIO_AUTH_TOKEN: token, TWILIO_FROM_NUMBER: from,
    TWILIO_MODE: mode = 'trial', TWILIO_VERIFIED_TO: verified } = env
  const origin = publicOrigin(env.PUBLIC_BASE_URL)
  // Local allowlist only. Twilio still verifies the recipient on each trial call.
  const trialRecipients = (verified || '').split(',').map(number => number.trim())

  // Only this sub-app is exposed by the development tunnel.
  app.webhooks = express()
  const mobile = mobileDb && require('./mobile/api')(app, env, mobileDb, valid, origin)
  // A stale Quick Tunnel can still resolve but point at a different process.
  const instanceId = randomBytes(16).toString('hex')
  app.webhooks.post('/api/voice-health', (req, res) => {
    res.set('Cache-Control', 'no-store').type('text/plain').send(instanceId)
  })
  async function reachable() {
    try {
      const response = await (services.probe || fetch)(origin + '/api/voice-health', {
        method: 'POST', redirect: 'error', signal: AbortSignal.timeout(5000)
      })
      return response.ok && await response.text() === instanceId
    } catch { return false }
  }
  app.webhooks.use((req, res, next) => {
    if (!['/api/voice', '/api/handle-keypress'].includes(req.path)) return next()
    res.on('finish', () => console.info('Voice webhook', JSON.stringify({
      route: req.path,
      method: req.method, status: res.statusCode, form: !!req.is('application/x-www-form-urlencoded'),
      signed: !!req.get('X-Twilio-Signature'), accountMatch: req.body?.AccountSid === sid,
      callIdPresent: !!req.body?.CallSid
    })))
    next()
  })
  app.webhooks.post(['/api/voice', '/api/handle-keypress', '/api/call-status', '/api/missed-call'], express.urlencoded({ extended: false, limit: '16kb' }), async (req, res) => {
    if (!origin || !token || !sid) return res.sendStatus(503)
    if (req.body?.AccountSid !== sid || !req.body.CallSid) return res.sendStatus(403)
    const signature = req.get('X-Twilio-Signature')
    const session = trialSessions.get(req.body.CallSid)
    if (signature) {
      if (!twilio.validateRequest(token, signature, origin + req.originalUrl, req.body))
        return res.sendStatus(403)
    } else if (mode !== 'trial' || !session || session !== req.query.session) {
      return res.sendStatus(403)
    }
    const id = req.body.CallSid
    if(req.path==='/api/missed-call'){
      if(!signature||!cloud||!valid(req.body.From)||!/^CA[a-f0-9]{32}$/i.test(id))return res.sendStatus(403)
      const key=id.slice(2).replace(/(.{8})(.{4})(.{4})(.{4})(.{12})/,'$1-$2-$3-$4-$5')
      try{
        await store.api('rpc/dharti_record','POST',{k:'missed',token:key,who:'twilio',payload:{phone:req.body.From,reason:'Incoming call · callback requested'}})
        return res.type('text/xml').send('<Response><Reject/></Response>')
      }catch{return res.sendStatus(503)}
    }
    if (req.path === '/api/call-status') {
      if (!cloud || !signature) return res.sendStatus(403)
      jobs.ended(id, req.body.CallStatus)
      res.sendStatus(204)
      setImmediate(jobs.tick)
      return
    }
    let initial = req.path === '/api/voice'
    const webCall = cloud && !registrations.get(id)?.mobile
    if (webCall) {
      const result = auth.verify(req.body, initial, origin, session)
      if (result === 'verified') initial = true
      else if (result) return res.type('text/xml').send(result)
    }
    let profile
    if (webCall && initial) {
      let phone = registrations.get(id)?.phone
      if (!phone && signature && req.body.Direction === 'inbound') {
        phone = req.body.From
        if (mode === 'trial' && !trialRecipients.includes(phone)) return res.sendStatus(403)
      }
      if (!valid(phone)) return res.sendStatus(403)
      registrations.set(id, { phone })
      setTimeout(() => registrations.delete(id), 12 * 60 * 1000).unref()
      // Always interview the verified demo number from the beginning.
      try { profile = { phone, farmer: trialRecipients.includes(phone) ? null : await store.find(phone) } }
      catch {
        const error = new twilio.twiml.VoiceResponse()
        error.say('Registration is temporarily unavailable. Please call again later.')
        error.hangup()
        return res.type('text/xml').send(error.toString())
      }
    }
    const bookingCatalog = registrations.get(id)?.bookEquipment ? () => mobileDb.listServices() : null
    const xml = await respond(origin, initial, req.body, req.query.turn, session, profile, bookingCatalog)
    if (xml.includes('<Hangup') && xml.includes('<Say')) {
      trialSessions.delete(req.body.CallSid)
      registrations.delete(req.body.CallSid)
    }
    res.type('text/xml').send(xml)
  })
  app.webhooks.all(['/api/health', '/api/call', '/api/call/status'], (req, res) =>
    res.status(404).json({ error: 'Webhook listener only. Point BACKEND_URL at the Dharti app server.' }))
  app.use((req, res, next) => {
    if (['/api/health', '/api/call', '/api/call/status'].includes(req.path)) return next()
    return app.webhooks(req, res, next)
  })
  const staff = require('./staff-auth')(app, env, store || null)
  if (mobileOnly && env.MOBILE_STAFF_ENABLED === 'true') require('./mobile/desk')(app,env,staff)
  if (cloud) require('./admin')(app, store, wa, env, staff)
  if (cloud && store.api) require('./operations').install(app,store,auth,staff,env)
  if (cloud && store.api) app.rentals = require('./rentals')(app, store, auth, wa, env, db.connection)
  app.use(express.static(path.join(__dirname, '..', 'web')))
  app.get('/api/health', (req, res) => res.json({ ok: true }))
  app.get('/api/registration-mode', (req, res) => res.json({ cloud }))
  app.get('/api/countries', (req, res) => res.json(getCountries().map(c => [c, getCountryCallingCode(c)])))
  app.post('/api/call', rateLimit({
    windowMs: 60000, limit: 5, message: { error: 'Too many requests. Wait one minute and try again.' }
  }), express.json({ limit: '2kb' }), async (req, res) => {
    const { phone: to, consent, aadhaarLast4 = '' } = req.body || {}
    const fail = (status, error) => res.status(status).json({ error })
    const mobileCall = mobileOnly || req.body?.mobileSignIn === true
    if (mobileCall && req.body?.signIn) return fail(400, 'Choose one sign-in method.')
    if (mobileCall && !mobile)
      return fail(503, 'This server does not have mobile sign-in enabled. Check the backend configuration.')
    if (req.body?.signIn && (!cloud || !['manual', 'voice'].includes(req.body.signIn)))
      return fail(400, 'Farmer sign-in requires the Supabase backend.')
    if (!valid(to)) return fail(400, 'Enter a valid phone number with country code.')
    if (consent !== true) return fail(400, 'Please agree to receive the automated call.')
    if (cloud && !mobileCall && aadhaarLast4) return fail(400, 'Refresh the page. Supabase registration does not collect Aadhaar digits.')
    if (typeof aadhaarLast4 !== 'string' || (aadhaarLast4 !== '' && !/^\d{4}$/.test(aadhaarLast4)))
      return fail(400, 'Enter only the last four digits or leave the field blank.')
    if (!sid || !token || !valid(from) || !['trial', 'paid'].includes(mode)
      || (mode === 'trial' && !trialRecipients.every(valid)))
      return fail(503, 'Check Twilio credentials, mode and phone numbers in .env, then restart.')
    if (mode === 'trial' && !trialRecipients.includes(to))
      return fail(403, 'This number is not on the Dharti trial list. Ask the administrator to add it and verify it in Twilio.')
    if (!origin) return fail(503, 'Set PUBLIC_BASE_URL to your public HTTPS origin in .env and restart.')
    if (pending.has(to)) return fail(429, 'A call was already requested. Wait one minute.')
    pending.add(to)
    if (!await reachable()) {
      pending.delete(to)
      return fail(503, 'The voice tunnel is offline or outdated. No call was placed. Restart with npm run voice from backend and retry.')
    }
    try {
      // Twilio defaults to POST. Trial accounts restrict explicit parameters.
      const options = { from, to, url: origin + '/api/voice' }
      const whatsappConsent = mobileCall && !!app.whatsapp && req.body.whatsappConsent === true
      if (whatsappConsent) Object.assign(options, {
        statusCallback: origin + '/api/call/ended', statusCallbackEvent: ['completed'], statusCallbackMethod: 'POST'
      })
      if (cloud && !mobileCall) options.statusCallback = origin + '/api/call-status'
      // The trial proxy can omit X-Twilio-Signature. Bind a random callback secret
      // to the CallSid returned by the authenticated outbound request.
      const session = mode === 'trial' ? randomBytes(32).toString('hex') : null
      if (session) options.url += '?session=' + session
      if (mode === 'paid') options.method = 'POST'
      const call = await connect(sid, token, { timeout: 15000 }).calls.create(options)
      if (!call.sid) return fail(502, 'Twilio did not confirm the call. Wait before retrying.')
      registrations.set(call.sid, { phone: to, last4: aadhaarLast4 || null, whatsappConsent, mobile: mobileCall,
        bookEquipment: mobileCall && req.body.bookEquipment === true })
      const loginToken = mobileCall ? mobile.start(call.sid) : undefined
      setTimeout(() => registrations.delete(call.sid), 12 * 60 * 1000).unref()
      if (session && call.sid) {
        trialSessions.set(call.sid, session)
        setTimeout(() => trialSessions.delete(call.sid), 12 * 60 * 1000).unref()
      }
      const code = req.body.signIn ? auth.start(req, res, call.sid, to, req.body.signIn) : undefined
      res.status(202).json({ sid: call.sid, status: call.status, loginToken, code, direct: req.body.signIn === 'voice' && !code || undefined })
    } catch (err) {
      console.warn('Call request failed', { status: Number(err.status) || null, code: Number(err.code) || null })
      if (mode === 'trial' && Number(err.code) === 573002)
        return fail(403, 'Twilio rejected the trial caller ID. Match the Voice From and To pair in Try out Voice (573002).')
      if (mode === 'trial' && Number(err.code) === 21219)
        return fail(403, 'Twilio requires verification. Add this number in Try out Voice and enter the verification code there.')
      if (mode === 'trial' && err.status === 400 && /trial accounts|disallowed parameters/i.test(err.message))
        return fail(400, 'Twilio rejected the custom call on this trial account. Check Try out Voice for supported templates and custom webhook access.')
      const messages = {
        20003: 'Check your Twilio credentials.',
        21211: 'Invalid destination number.',
        21219: 'Verify this number in Twilio first.',
        21215: 'Check country permissions and trial calling restrictions.',
        21212: 'Check the From number in Twilio.',
        21210: 'Use the caller ID shown for this recipient in Try out Voice.'
      }
      const code = Number(err.code)
      if (!code && err.status >= 400 && err.status < 500)
        return fail(err.status, 'Twilio rejected this request (HTTP ' + err.status + '). Check your account permissions and call settings.')
      fail(err.status === 429 ? 429 : 502, messages[code] || (code ?
        'Twilio rejected the call. Check Twilio logs for error ' + code + '.' :
        'Could not confirm the call. Check Twilio logs before retrying.'))
    } finally {
      setTimeout(() => pending.delete(to), 60000).unref()
    }
  })
  app.all(['/api/call', '/api/call/status'], (req, res) => res.status(405).json({ error: 'Check the method and mobile sign-in configuration.' }))
  app.use('/api/api/call', (req, res) => res.status(404).json({ error: 'Remove the duplicate /api prefix from BACKEND_URL.' }))
  app.use((err, req, res, next) => res.status(err.status || 500).json({ error: 'Unable to process the request.' }))
  return app
}
module.exports = createApp
if (require.main === module) {
  const port = Number(process.env.PORT || 3000)
  const webhookPort = Number(process.env.WEBHOOK_PORT || 3001)
  if (port === webhookPort) throw new Error('PORT and WEBHOOK_PORT must differ')
  const app = createApp()
  app.whatsapp?.start?.()
  if (app.rentals) setInterval(()=>require('./supabase')(process.env).api('rpc/dharti_reminders','POST',{}).catch(()=>console.warn('Reminder check failed')),3600000).unref()
  if (app.rentals && app.locals.deliveryEnabled) {
    setInterval(app.rentals.deliver, 4000).unref()
    setInterval(app.rentals.poll, 7000).unref()
  }
  if (app.jobs) {
    app.jobs.tick()
    setInterval(app.jobs.tick, 10000).unref()
  }
  app.listen(port, '127.0.0.1', () => console.log('Website http://127.0.0.1:' + port))
  app.webhooks.listen(webhookPort, '127.0.0.1', () => console.log('Webhook tunnel target http://127.0.0.1:' + webhookPort))
}

