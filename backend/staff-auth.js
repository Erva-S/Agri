const { createHash, randomBytes, timingSafeEqual } = require('node:crypto')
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

  const fleetCapacity = [
    { key: 'tractor', label: 'Tractors (Tractor + Rotavator)', total: 8, match: /tractor|rotavator|cultivator/i },
    { key: 'seed_drill', label: 'Seed Drills', total: 5, match: /seed/i },
    { key: 'harvester', label: 'Combine Harvesters', total: 2, match: /harvester/i },
    { key: 'straw_reaper', label: 'Straw Reapers', total: 2, match: /reaper|straw/i }
  ]

  app.get('/api/operator/overview', requireRole('operator', 'admin'), async (req, res) => {
    if (!store?.api) return res.status(503).json({ error: 'Supabase store is not configured.' })
    try {
      const bookingCols = 'id,booking_code,status,requested_slot_start,requested_slot_end,rate,estimate,payment_method,reserved_operator,decision_reason,source_channel,machines(name,category),farmers(full_name,phone,village),booking_requests(details,transcript,detected_language)'
      const [machines, bookings, operators] = await Promise.all([
        store.api('machines?select=id,machine_code,name,category,make_model,status,last_meter_reading,meter_unit&order=name'),
        store.api('bookings?select=' + bookingCols + '&order=created_at.desc&limit=100'),
        store.api('profiles?select=id,full_name&role=eq.operator&is_active=eq.true')
      ])
      const activeBookings = bookings.filter(b => ['approved', 'in_progress', 'active', 'confirmed'].includes(b.status))
      const fleet = fleetCapacity.map(item => {
        const booked = activeBookings.filter(b => item.match.test(b.machines?.name || '') || item.match.test(b.machines?.category || '')).length
        const down = machines.filter(m => (item.match.test(m.name) || item.match.test(m.category)) && m.status === 'maintenance').length
        return {
          key: item.key,
          label: item.label,
          total: item.total,
          inUse: booked,
          maintenance: down,
          available: Math.max(0, item.total - booked - down)
        }
      })
      fleet.push({ key: 'small_tools', label: 'Small Tools Store', total: null, inUse: 0, maintenance: 0, available: null })
      fleet.push({ key: 'operators', label: 'Operators', total: 10, inUse: activeBookings.length, maintenance: 0, available: Math.max(0, 10 - activeBookings.length) })
      res.json({ machines, bookings, operators, fleet })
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

  app.get('/api/mechanic/overview', requireRole('mechanic', 'admin'), async (req, res) => {
    if (!store?.api) return res.status(503).json({ error: 'Supabase store is not configured.' })
    try {
      const machines = await store.api('machines?select=id,machine_code,name,category,make_model,status,last_meter_reading,meter_unit&order=name')
      res.json({ machines })
    } catch {
      res.status(503).json({ error: 'Unable to load fleet status from Supabase.' })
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
