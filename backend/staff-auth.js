const { createHash, randomBytes, randomUUID, timingSafeEqual } = require('node:crypto')
const express = require('express')
const { rateLimit } = require('express-rate-limit')

function safeEqual(a, b) {
  if (typeof a !== 'string' || typeof b !== 'string') return false
  const ha = createHash('sha256').update(a).digest()
  const hb = createHash('sha256').update(b).digest()
  return timingSafeEqual(ha, hb)
}

module.exports = function staffAuth(app, env = process.env, store = null) {
  const sessions = new Map()
  const lifetime = 60 * 60 * 12 // 12 hours

  const credentials = {
    admin: {
      id: (env.STAFF_ADMIN_ID || 'admin').trim(),
      password: env.STAFF_ADMIN_PASSWORD || 'admin@dharti',
      redirect: '/admin.html'
    },
    operator: {
      id: (env.STAFF_OPERATOR_ID || 'operator').trim(),
      password: env.STAFF_OPERATOR_PASSWORD || 'operator@dharti',
      redirect: '/operator.html'
    },
    mechanic: {
      id: (env.STAFF_MECHANIC_ID || 'mechanic').trim(),
      password: env.STAFF_MECHANIC_PASSWORD || 'mechanic@dharti',
      redirect: '/mechanic.html'
    }
  }

  const getToken = req =>
    req.headers.cookie?.match(/(?:^|;\s*)dharti_staff_session=([a-f0-9]{64})(?:;|$)/)?.[1]

  const getSession = req => {
    const token = getToken(req)
    return token ? sessions.get(token) : undefined
  }

  app.use('/api/staff', express.json({ limit: '2kb' }), (req, res, next) => {
    res.set('Cache-Control', 'no-store')
    if (req.method === 'POST' && req.path !== '/logout' && !req.is('application/json')) {
      return res.sendStatus(415)
    }
    next()
  })

  app.post('/api/staff/login', rateLimit({
    windowMs: 60000,
    limit: 15,
    message: { error: 'Too many login attempts. Please wait one minute.' }
  }), (req, res) => {
    const { role, id, password } = req.body || {}
    if (!Object.hasOwn(credentials, role)) {
      return res.status(400).json({ error: 'Select Admin, Operator, or Mechanic.' })
    }
    const expected = credentials[role]
    if (!safeEqual(String(id || '').trim(), expected.id) || !safeEqual(String(password || ''), expected.password)) {
      return res.status(401).json({ error: 'Invalid ID or password for ' + role + '.' })
    }
    const oldToken = getToken(req)
    if (oldToken) sessions.delete(oldToken)

    const token = randomBytes(32).toString('hex')
    sessions.set(token, { role, id: expected.id })
    setTimeout(() => sessions.delete(token), lifetime * 1000).unref()
    res.cookie('dharti_staff_session', token, {
      httpOnly: true,
      sameSite: 'strict',
      secure: req.secure || env.NODE_ENV === 'production',
      maxAge: lifetime * 1000
    })
    res.json({ ok: true, role, id: expected.id, redirect: expected.redirect })
  })

  app.get('/api/staff/me', (req, res) => {
    const session = getSession(req)
    if (!session) return res.sendStatus(401)
    res.json({ role: session.role, id: session.id })
  })

  app.post('/api/staff/logout', (req, res) => {
    const token = getToken(req)
    if (token) sessions.delete(token)
    res.clearCookie('dharti_staff_session')
    res.sendStatus(204)
  })

  const uuid = x => typeof x === 'string' && /^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$/i.test(x)
  const machineStatuses = ['available', 'in_use', 'unavailable', 'maintenance']

  function requireRole(...roles) {
    return (req, res, next) => {
      res.set('Cache-Control', 'no-store')
      const session = getSession(req)
      if (!session || !roles.includes(session.role)) return res.sendStatus(401)
      req.staff = session
      next()
    }
  }

  app.get('/api/operator/overview', requireRole('operator', 'admin'), async (req, res) => {
    if (!store?.api) return res.status(503).json({ error: 'Supabase store is not configured.' })
    try {
      const bookingCols = 'id,booking_code,status,requested_slot_start,requested_slot_end,rate,estimate,payment_method,reserved_operator,decision_reason,source_channel,machines(name,category),farmers(full_name,phone,village),booking_requests(details,transcript,detected_language)'
      const jobCols = 'id,job_code,booking_id,farmer_id,operator_id,status,scheduled_start,billing_unit,paused_reason,staff_note,farmers(full_name,phone,village),bookings(booking_code,rate,estimate,payment_method,machines(id,name))'
      const [machines, bookings, operators, jobs] = await Promise.all([
        store.api('machines?select=id,machine_code,name,category,make_model,status,last_meter_reading,meter_unit&order=name'),
        store.api('bookings?select=' + bookingCols + '&order=created_at.desc&limit=100'),
        store.api('profiles?select=id,full_name&role=eq.operator&is_active=eq.true'),
        store.api('jobs?select=' + jobCols + '&order=created_at.desc&limit=50')
      ])
      const activeBookings = bookings.filter(b => ['approved', 'in_progress', 'active', 'confirmed'].includes(b.status))
      const categoryLabels = {
        tractor: 'Tractors',
        rotavator: 'Rotavators',
        seed_drill: 'Seed Drills',
        harvester: 'Combine Harvesters',
        other: 'Other Equipment'
      }
      const groups = new Map()
      for (const m of machines) {
        const key = m.category || 'other'
        if (!groups.has(key)) {
          groups.set(key, { key, label: categoryLabels[key] || key, total: 0, available: 0, inUse: 0, maintenance: 0, isDemo: true })
        }
        const g = groups.get(key)
        g.total++
        if (!/^DEMO-/i.test(m.machine_code || '')) g.isDemo = false
        if (m.status === 'available') g.available++
        else if (m.status === 'in_use') g.inUse++
        else if (m.status === 'maintenance') g.maintenance++
      }
      const fleet = [...groups.values()]
      fleet.push({
        key: 'operators',
        label: 'Operators',
        total: operators.length,
        inUse: activeBookings.length,
        maintenance: 0,
        available: Math.max(0, operators.length - activeBookings.length),
        isDemo: operators.length > 0 && operators.every(o => /^Demo /i.test(o.full_name || ''))
      })
      res.json({ machines, bookings, operators, fleet, jobs })
    } catch {
      res.status(503).json({ error: 'Unable to load equipment availability from Supabase.' })
    }
  })

  app.post('/api/operator/bookings/:id/:action', express.json({ limit: '2kb' }), requireRole('operator', 'admin'), async (req, res) => {
    if (!store?.api) return res.status(503).json({ error: 'Supabase store is not configured.' })
    const { action, id } = req.params
    const body = req.body || {}
    if (!uuid(id) || !['approve', 'reject'].includes(action)) {
      return res.status(400).json({ error: 'Invalid booking request or action.' })
    }
    if (action === 'approve' && !uuid(body.operator)) {
      return res.status(400).json({ error: 'Select an operator before approving.' })
    }
    if (action === 'reject' && (!body.reason?.trim() || body.reason.length > 300)) {
      return res.status(400).json({ error: 'Enter a rejection reason (up to 300 characters).' })
    }
    try {
      const result = await store.api('rpc/rental_action', 'POST', {
        action,
        actor: null,
        ref: id,
        operator_choice: body.operator || null,
        reason: body.reason ? body.reason.trim() : null
      })
      res.json(result)
    } catch {
      res.status(409).json({ error: 'Could not update booking. Check availability, operator, or status and refresh.' })
    }
  })

  app.post('/api/operator/machines/:id/status', express.json({ limit: '1kb' }), requireRole('operator', 'admin'), async (req, res) => {
    if (!store?.api) return res.status(503).json({ error: 'Supabase store is not configured.' })
    const { status } = req.body || {}
    if (!uuid(req.params.id) || !machineStatuses.includes(status)) {
      return res.status(400).json({ error: 'Invalid machine ID or status.' })
    }
    try {
      await store.api('machines?id=eq.' + req.params.id, 'PATCH', {
        status,
        updated_at: new Date().toISOString()
      })
      res.json({ ok: true, id: req.params.id, status })
    } catch {
      res.status(503).json({ error: 'Unable to update machine status in Supabase.' })
    }
  })

  app.post('/api/operator/jobs/:id/start', express.json({ limit: '1kb' }), requireRole('operator', 'admin'), async (req, res) => {
    if (!store?.api) return res.status(503).json({ error: 'Supabase store is not configured.' })
    const startMeter = Number(req.body?.startMeter)
    if (!uuid(req.params.id) || !Number.isFinite(startMeter) || startMeter < 0) {
      return res.status(400).json({ error: 'Enter a valid start hour meter reading.' })
    }
    try {
      await store.api('jobs?id=eq.' + req.params.id, 'PATCH', {
        status: 'in_progress',
        staff_note: JSON.stringify({ startMeter, startedAt: new Date().toISOString() }),
        updated_at: new Date().toISOString()
      })
      res.json({ ok: true })
    } catch {
      res.status(503).json({ error: 'Could not start job in Supabase.' })
    }
  })

  app.post('/api/operator/jobs/:id/complete', express.json({ limit: '4kb' }), requireRole('operator', 'admin'), async (req, res) => {
    if (!store?.api) return res.status(503).json({ error: 'Supabase store is not configured.' })
    const { startMeter, endMeter, actualAcres, workNotes = '', photoNote = '', farmerConfirmed } = req.body || {}
    const sM = Number(startMeter), eM = Number(endMeter), acres = Number(actualAcres)
    if (!uuid(req.params.id) || !Number.isFinite(sM) || !Number.isFinite(eM) || eM < sM || !Number.isFinite(acres) || acres <= 0 || farmerConfirmed !== true) {
      return res.status(400).json({ error: 'Enter valid start/end meter readings, acres covered, and farmer confirmation.' })
    }
    try {
      const [job] = await store.api('jobs?select=id,booking_id,billing_unit,bookings(id,rate,estimate)&id=eq.' + req.params.id)
      if (!job) return res.status(404).json({ error: 'Job not found.' })
      const hours = Math.max(0.5, Number((eM - sM).toFixed(2)))
      const rate = Number(job.bookings?.rate) || 0
      const finalAmount = Math.round(rate * (job.billing_unit === 'per_acre' ? acres : hours))
      const summary = {
        startMeter: sM, endMeter: eM, hours, actualAcres: acres,
        workNotes: String(workNotes).slice(0, 300),
        photoNote: String(photoNote).slice(0, 300),
        farmerConfirmed: true, gst: 0, finalAmount,
        completedAt: new Date().toISOString()
      }
      await store.api('jobs?id=eq.' + req.params.id, 'PATCH', {
        status: 'completed',
        staff_note: JSON.stringify(summary),
        updated_at: new Date().toISOString()
      })
      if (job.booking_id) {
        await store.api('bookings?id=eq.' + job.booking_id, 'PATCH', {
          status: 'completed',
          estimate: finalAmount
        })
      }
      res.json({ ok: true, hours, finalAmount, gst: 0 })
    } catch {
      res.status(503).json({ error: 'Could not complete job in Supabase.' })
    }
  })

  app.post('/api/operator/jobs/:id/breakdown', express.json({ limit: '2kb' }), requireRole('operator', 'admin'), async (req, res) => {
    if (!store?.api) return res.status(503).json({ error: 'Supabase store is not configured.' })
    const meterReading = Number(req.body?.meterReading)
    const description = String(req.body?.description || '').trim().slice(0, 300)
    if (!uuid(req.params.id) || !Number.isFinite(meterReading) || meterReading < 0 || !description) {
      return res.status(400).json({ error: 'Enter current meter reading and breakdown description.' })
    }
    try {
      const [job] = await store.api('jobs?select=id,job_code,booking_id,farmer_id,operator_id,bookings(id,booking_code,machine_id,machines(id,name))&id=eq.' + req.params.id)
      if (!job) return res.status(404).json({ error: 'Job not found.' })
      const machineId = job.bookings?.machine_id || job.bookings?.machines?.id
      const machineName = job.bookings?.machines?.name || 'Equipment'
      if (machineId && job.operator_id) {
        await store.api('machine_breakdowns', 'POST', {
          job_id: job.id,
          machine_id: machineId,
          operator_id: job.operator_id,
          meter_reading: meterReading,
          description,
          can_continue: false,
          job_paused: true,
          status: 'reported',
          client_request_id: randomUUID()
        })
        await store.api('machines?id=eq.' + machineId, 'PATCH', {
          status: 'maintenance',
          updated_at: new Date().toISOString()
        })
      }
      await store.api('jobs?id=eq.' + job.id, 'PATCH', {
        status: 'paused',
        paused_reason: description,
        updated_at: new Date().toISOString()
      })
      if (job.farmer_id) {
        await store.api('booking_notifications', 'POST', {
          id: 'breakdown-' + randomUUID(),
          farmer_id: job.farmer_id,
          booking_id: job.booking_id || null,
          body: `Alert: Breakdown reported on ${machineName} (${description}). Our mechanic has been notified and we will update your schedule shortly.`,
          status: 'sent',
          reply_language: 'en-IN'
        })
      }
      res.json({ ok: true })
    } catch {
      res.status(503).json({ error: 'Could not report breakdown.' })
    }
  })

  app.get('/api/mechanic/overview', requireRole('mechanic', 'admin'), async (req, res) => {
    if (!store?.api) return res.status(503).json({ error: 'Supabase store is not configured.' })
    try {
      const [machines, breakdowns] = await Promise.all([
        store.api('machines?select=id,machine_code,name,category,make_model,status,last_meter_reading,meter_unit&order=name'),
        store.api('machine_breakdowns?select=id,job_id,machine_id,meter_reading,description,status,reported_at,machines(name,machine_code),jobs(job_code)&order=reported_at.desc&limit=20')
      ])
      res.json({ machines, breakdowns })
    } catch {
      res.status(503).json({ error: 'Unable to load fleet status from Supabase.' })
    }
  })

  app.post('/api/mechanic/breakdowns/:id/resolve', express.json({ limit: '1kb' }), requireRole('mechanic', 'admin'), async (req, res) => {
    if (!store?.api) return res.status(503).json({ error: 'Supabase store is not configured.' })
    const note = String(req.body?.note || 'Repaired and inspected').trim().slice(0, 300)
    if (!uuid(req.params.id)) return res.status(400).json({ error: 'Invalid breakdown ID.' })
    try {
      const [bd] = await store.api('machine_breakdowns?select=id,machine_id&id=eq.' + req.params.id)
      await store.api('machine_breakdowns?id=eq.' + req.params.id, 'PATCH', {
        status: 'resolved',
        staff_resolution_note: note
      })
      if (bd?.machine_id) {
        await store.api('machines?id=eq.' + bd.machine_id, 'PATCH', {
          status: 'available',
          updated_at: new Date().toISOString()
        })
      }
      res.json({ ok: true })
    } catch {
      res.status(503).json({ error: 'Could not resolve breakdown.' })
    }
  })

  app.post('/api/mechanic/machines/:id/status', express.json({ limit: '1kb' }), requireRole('mechanic', 'admin'), async (req, res) => {
    if (!store?.api) return res.status(503).json({ error: 'Supabase store is not configured.' })
    const { status } = req.body || {}
    if (!uuid(req.params.id) || !['available', 'unavailable', 'maintenance'].includes(status)) {
      return res.status(400).json({ error: 'Invalid machine ID or status.' })
    }
    try {
      await store.api('machines?id=eq.' + req.params.id, 'PATCH', {
        status,
        updated_at: new Date().toISOString()
      })
      res.json({ ok: true, id: req.params.id, status })
    } catch {
      res.status(503).json({ error: 'Unable to update machine status in Supabase.' })
    }
  })

  return {
    getSession,
    isAdmin: req => getSession(req)?.role === 'admin'
  }
}
