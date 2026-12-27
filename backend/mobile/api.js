// Flutter uses a login token while the web application uses cookie sessions.
const express = require('express')
const {rateLimit}=require('express-rate-limit')
const {randomBytes}=require('node:crypto')
const twilio=require('twilio')

module.exports = function mobileApi(app, env, db, valid, origin) {
  const {TWILIO_ACCOUNT_SID:sid, TWILIO_AUTH_TOKEN:token}=env
  const loginTokens = new Map()
  const callToToken = new Map()
  const tokenTtlMs = Number(env.LOGIN_TOKEN_TTL_MS) > 0 ? Number(env.LOGIN_TOKEN_TTL_MS) : 12 * 60 * 1000

  if (env.OPENWA_URL || env.OPENWA_QUEUE_ONLY === 'true') {
    const { createGateway, welcomeQueue } = require('./openwa')
    const wa = env.OPENWA_QUEUE_ONLY === 'true'
      ? welcomeQueue(env.OPENWA_SESSION_ID, db)
      : createGateway(env, db)
    app.whatsapp = wa
    if (wa.receive) app.webhooks.post('/api/openwa', express.raw({ type: 'application/json', limit: '8mb', inflate: false }), wa.receive)
    app.webhooks.post('/api/call/ended', express.urlencoded({ extended: false, limit: '16kb' }), async (req,res) => {
      if (!origin || !sid || !token || req.body?.AccountSid !== sid || !req.body.CallSid ||
          !twilio.validateRequest(token, req.get('X-Twilio-Signature') || '', origin + req.originalUrl, req.body))
        return res.sendStatus(403)
      if (req.body.CallStatus === 'completed') await wa.completed(req.body.CallSid)
      res.sendStatus(204)
    })
  }

  app.get('/api/call/status', rateLimit({
    windowMs: 60000, limit: 40, message: { error: 'Too many status checks. Wait a moment.' }
  }), (req, res) => {
    const loginToken = req.get('x-login-token')
    if (typeof loginToken !== 'string' || !loginToken) {
      return res.json({ status: 'expired' })
    }
    const entry = loginTokens.get(loginToken)
    if (!entry || Date.now() > entry.expiresAt) {
      if (entry) {
        loginTokens.delete(loginToken)
        callToToken.delete(entry.callSid)
      }
      return res.json({ status: 'expired' })
    }
    if (entry.status === 'verified' && entry.farmer) {
      return res.json({ status: 'verified', ...entry.farmer })
    }
    return res.json({ status: 'pending' })
  })


  // Farmer Manual Sign In (unverified)
  app.post('/api/farmer/manual-signin', express.json({ limit: '4kb' }), async (req, res, next) => {
    try {
      const { name, village, phone, language = 'en' } = req.body || {}
      if (typeof name !== 'string' || !name.trim() || typeof village !== 'string' || !village.trim()) {
        return res.status(400).json({ error: 'Name and village are required.' })
      }
      if (!valid(phone)) {
        return res.status(400).json({ error: 'Enter a valid phone number with country code.' })
      }
      const result = await db.manualSignIn({
        name: name.trim(),
        village: village.trim(),
        phone: phone.trim(),
        language: language === 'hi' ? 'hi' : 'en',
      })
      res.status(201).json(result)
    } catch (err) {
      if (err.code === 'VERIFIED_EXISTS') {
        return res.status(409).json({ error: err.message })
      }
      next(err)
    }
  })

  async function requireFarmerSession(req, res, next) {
    try {
      const tokenHeader = req.get('x-farmer-session')
      const session = await db.getSession(tokenHeader)
      if (!session) {
        return res.status(401).json({ error: 'Sign in required or session expired.' })
      }
      req.farmerSession = session
      next()
    } catch (err) {
      next(err)
    }
  }

  app.get('/api/farmer/capacity',rateLimit({windowMs:60000,limit:30}),requireFarmerSession,async(req,res,next)=>{
    try {
      const {code,start,village}=req.query
      const hours=Number(req.query.hours)
      if(!/^[A-Z_]{1,40}$/.test(code)||typeof village!=='string'||!village.trim()||village.length>100||
         !Number.isFinite(Date.parse(start))||!Number.isInteger(hours)||hours<1||hours>720) return res.sendStatus(400)
      const {data,error}=await db.supabase.rpc('mobile_capacity',{
        service_code:code,begin_at:start,duration_hours:hours,place:village.trim()
      })
      if(error) throw error
      res.json({free:data})
    } catch(err){next(err)}
  })

  app.get('/api/farmer/fleet', requireFarmerSession, async (req,res,next) => {
    try {
      const fleet = await db.fleet()
      res.json({...fleet, acresPerBigha:Number(env.ACRES_PER_BIGHA)||null})
    } catch(err) { next(err) }
  })

  app.get('/api/farmer/services', async (req, res, next) => {
    try {
      res.json({ services: await db.listServices() })
    } catch (err) {
      next(err)
    }
  })

  app.get('/api/farmer/me', requireFarmerSession, (req, res) => {
    res.json({
      verified: req.farmerSession.verified,
      farmer: req.farmerSession.farmer,
    })
  })

  app.get('/api/farmer/fields', requireFarmerSession, async (req, res, next) => {
    try {
      res.json({ fields: await db.listFields(req.farmerSession) })
    } catch (err) {
      next(err)
    }
  })

  app.post('/api/farmer/fields', requireFarmerSession, express.json({ limit: '4kb' }), async (req, res, next) => {
    try {
      const { name, village, areaAcres, crop, landmark } = req.body || {}
      const area = Number(areaAcres)
      if (!name?.trim() || !village?.trim() || !crop?.trim() || !Number.isFinite(area) || area <= 0) {
        return res.status(400).json({ error: 'Enter field name, village, crop, and positive area in acres.' })
      }
      const field = await db.createField(req.farmerSession, {
        name: name.trim(),
        village: village.trim(),
        areaAcres: Number(area.toFixed(2)),
        crop: crop.trim(),
        landmark: landmark?.trim() || null,
      })
      res.status(201).json({ field })
    } catch (err) {
      next(err)
    }
  })

  app.get('/api/farmer/bookings', requireFarmerSession, async (req, res, next) => {
    try {
      res.json({ bookings: await db.listBookings(req.farmerSession) })
    } catch (err) {
      next(err)
    }
  })

  app.post('/api/farmer/bookings', requireFarmerSession, express.json({ limit: '8kb' }), async (req, res, next) => {
    try {
      const {
        fieldId, field, serviceCode, requestedSlotStart, requestedSlotEnd,
        paymentMethod, totalPayableInr, notes
      } = req.body || {}
      if (!serviceCode || !requestedSlotStart || !requestedSlotEnd) {
        return res.status(400).json({ error: 'Service and rental dates are required.' })
      }
      let fieldInput = null
      if (!fieldId) {
        const area = Number(field?.areaAcres)
        if (!field?.name?.trim() || !field?.village?.trim() || !field?.crop?.trim() || !Number.isFinite(area) || area <= 0) {
          return res.status(400).json({ error: 'Enter village, field name, area in acres, and crop.' })
        }
        fieldInput = {
          name: field.name.trim(),
          village: field.village.trim(),
          areaAcres: Number(area.toFixed(2)),
          crop: field.crop.trim(),
          landmark: field.landmark?.trim() || null,
        }
      }
      const booking = await db.createBooking(req.farmerSession, {
        fieldId,
        fieldInput,
        serviceCode,
        requestedSlotStart,
        requestedSlotEnd,
        paymentMethod,
        totalPayableInr,
        notes,
      })
      res.status(201).json({ booking })
    } catch (err) {
      if (err.code === 'INVALID_SERVICE' || err.code === 'INVALID_FIELD') {
        return res.status(400).json({ error: err.message })
      }
      next(err)
    }
  })


  return {
    start(callSid) {
      const key = randomBytes(32).toString('hex')
      loginTokens.set(key, {callSid, status:'pending', expiresAt: Date.now()+tokenTtlMs})
      callToToken.set(callSid,key)
      setTimeout(()=>{
        loginTokens.delete(key)
        callToToken.delete(callSid)
      },tokenTtlMs).unref()
      return key
    },
    async save(id, entry, name, village, locale, booking) {
      const saved = await db.save(id, entry.phone, name, village, locale, entry.last4, entry.whatsappConsent)
      const login=loginTokens.get(callToToken.get(id))
      if (!login || Date.now()>login.expiresAt || login.status!=='pending') throw Error('Inactive sign-in')
      if (!saved?.farmer?.id) throw Error('Farmer save failed')
      const {sessionToken,sessionId}=await db.createSession(saved.farmer.id,true)
      if (!sessionToken) throw Error('Session save failed')
      let result
      if (booking) {
        try {
          result = await db.createBooking({farmerId:saved.farmer.id, sessionId, verified:true}, {
            ...booking,
            fieldInput:{name:village, village, areaAcres:booking.areaAcres, crop:'Unspecified'},
            notes:'Requested during farmer sign-in call'
          })
        } catch {
          // A failed rental must not lock the caller out of their account.
          console.warn('Voice booking could not be confirmed')
        }
      }
      login.status='verified'
      login.sessionToken=sessionToken
      login.farmer={name,village,language:locale,phone:entry.phone,sessionToken}
      return result
    }
  }
}
