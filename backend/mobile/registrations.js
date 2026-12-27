const { createHash, randomBytes, randomUUID } = require('node:crypto')
const { createClient } = require('@supabase/supabase-js')

function sha256(value) {
  return createHash('sha256').update(String(value)).digest('hex')
}

function resolveSupabaseUrl(env) {
  if (env.SUPABASE_URL && env.SUPABASE_URL.trim()) {
    return env.SUPABASE_URL.trim().replace(/\/$/, '')
  }
  const key = env.SUPABASE_SERVICE_ROLE_KEY || ''
  const parts = key.split('.')
  if (parts.length === 3) {
    try {
      const payload = JSON.parse(Buffer.from(parts[1], 'base64url').toString('utf8'))
      if (payload.ref) return `https://${payload.ref}.supabase.co`
    } catch (_) {
      // ignore malformed JWT
    }
  }
  return ''
}

function openSupabaseRegistrations(env = process.env) {
  const url = resolveSupabaseUrl(env)
  const key = env.SUPABASE_SERVICE_ROLE_KEY
  if (!url || !key) {
    throw new Error('SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY are required in backend/.env')
  }
  const supabase = createClient(url, key, {
    auth: { persistSession: false, autoRefreshToken: false },
  })

  async function upsertVerifiedFarmer({ phone, name, village, language, last4 }) {
    const { data: existing, error: selErr } = await supabase
      .from('farmers')
      .select('*')
      .eq('phone', phone)
      .eq('phone_verified', true)
      .maybeSingle()
    if (selErr) throw selErr

    if (existing) {
      const { data: updated, error: updErr } = await supabase
        .from('farmers')
        .update({
          full_name: name,
          village,
          language,
          aadhaar_last4: last4 || existing.aadhaar_last4,
          signup_method: 'ai_call',
          phone_verified: true,
        })
        .eq('id', existing.id)
        .select('*')
        .single()
      if (updErr) throw updErr
      return updated
    }

    const { data: inserted, error: insErr } = await supabase
      .from('farmers')
      .insert({
        full_name: name,
        phone,
        village,
        language,
        aadhaar_last4: last4 || null,
        signup_method: 'ai_call',
        phone_verified: true,
      })
      .select('*')
      .single()
    if (insErr) throw insErr
    return inserted
  }

  async function createSession(farmerId, verified, ttlMs = 30 * 24 * 60 * 60 * 1000) {
    const rawToken = randomBytes(32).toString('hex')
    const tokenHash = sha256(rawToken)
    const expiresAt = new Date(Date.now() + ttlMs).toISOString()
    const { data, error } = await supabase
      .from('farmer_sessions')
      .insert({
        token_hash: tokenHash,
        farmer_id: farmerId,
        verified: Boolean(verified),
        expires_at: expiresAt,
      })
      .select('id, farmer_id, verified, expires_at')
      .single()
    if (error) throw error
    return { sessionId: data.id, sessionToken: rawToken, expiresAt: data.expires_at }
  }

  return {
    supabase,
    async save(callSid, phone, name, village, language, last4, whatsappConsent = false) {
      const farmer = await upsertVerifiedFarmer({ phone, name, village, language, last4 })
      const { error } = await supabase
        .from('call_registrations')
        .upsert(
          {
            call_sid: callSid,
            whatsapp_consent: whatsappConsent,
            phone,
            name,
            village,
            language,
            aadhaar_last4: last4 || null,
            farmer_id: farmer.id,
          },
          { onConflict: 'call_sid', ignoreDuplicates: true },
        )
      if (error) throw error
      return { farmer }
    },

    createSession,

    async getSession(rawToken) {
      if (!rawToken || typeof rawToken !== 'string') return null
      const tokenHash = sha256(rawToken)
      const { data, error } = await supabase
        .from('farmer_sessions')
        .select('id, farmer_id, verified, expires_at, farmers ( id, full_name, phone, village, language, phone_verified, signup_method )')
        .eq('token_hash', tokenHash)
        .maybeSingle()
      if (error) throw error
      if (!data) return null
      if (new Date(data.expires_at).getTime() <= Date.now()) return null
      return {
        sessionId: data.id,
        farmerId: data.farmer_id,
        verified: Boolean(data.verified),
        farmer: data.farmers,
      }
    },

    async manualSignIn({ name, village, phone, language = 'en' }) {
      const { data: verifiedFarmer, error: chkErr } = await supabase
        .from('farmers')
        .select('id')
        .eq('phone', phone)
        .eq('phone_verified', true)
        .maybeSingle()
      if (chkErr) throw chkErr
      if (verifiedFarmer) {
        const err = new Error('This mobile number is already verified. Use your enrolled biometrics or contact staff for recovery.')
        err.code = 'VERIFIED_EXISTS'
        throw err
      }
      const { data: farmer, error: insErr } = await supabase
        .from('farmers')
        .insert({
          full_name: name,
          phone,
          village,
          language,
          signup_method: 'manual',
          phone_verified: false,
        })
        .select('id, full_name, phone, village, language, phone_verified, signup_method')
        .single()
      if (insErr) throw insErr
      const session = await createSession(farmer.id, false)
      return { sessionToken: session.sessionToken, farmer }
    },

    async fleet() {
      const {data,error}=await supabase.rpc('mobile_fleet')
      if(error) throw error
      return data
    },

    async listServices() {
      const { data, error } = await supabase
        .from('services')
        .select('id, code, name, name_hi, billing_unit, category, hourly_rate_inr, daily_rate_inr, delivery_fee_inr')
        .not('code','like','DEMO-web-%').order('code', { ascending: true })
      if (error) throw error
      return data || []
    },

    async listFields(session) {
      let query = supabase
        .from('fields')
        .select('id, farmer_id, name, village, area_acres, crop, landmark, created_at')
        .order('created_at', { ascending: false })
      if (session.verified) {
        query = query.eq('farmer_id', session.farmerId)
      } else {
        query = query.eq('created_by_session_id', session.sessionId)
      }
      const { data, error } = await query
      if (error) throw error
      return data || []
    },

    async createField(session, { name, village, areaAcres, crop, landmark = null }) {
      const { data, error } = await supabase
        .from('fields')
        .insert({
          farmer_id: session.farmerId,
          name,
          village,
          area_acres: areaAcres,
          crop,
          landmark,
          created_by_session_id: session.verified ? null : session.sessionId,
        })
        .select('id, farmer_id, name, village, area_acres, crop, landmark, created_at')
        .single()
      if (error) throw error
      return data
    },

    async listBookings(session) {
      let query = supabase
        .from('bookings')
        .select(`
          id, booking_code, farmer_id, field_id, service_id, billing_unit,
          requested_slot_start, requested_slot_end, source_channel, status,
          payment_method, total_payable_inr, notes, created_at, rate, estimate,
          dharti_events(kind,amount,info), booking_notifications(body),
          fields ( id, name, village, area_acres, crop ),
          services ( id, code, name, name_hi, billing_unit, hourly_rate_inr, daily_rate_inr )
        `)
        .order('created_at', { ascending: false })
      if (session.verified) {
        query = query.eq('farmer_id', session.farmerId)
      } else {
        query = query.eq('created_by_session_id', session.sessionId)
      }
      const { data, error } = await query
      if (error) throw error
      const ids = data.filter(b=>b.status==='requested').map(b=>b.id)
      if(ids.length){
        const queue=await supabase.from('mobile_waitlist').select('id,position').in('id',ids)
        if(queue.error) throw queue.error
        for(const b of data) b.position=queue.data.find(q=>q.id===b.id)?.position
      }
      return data.map(b=>({...b,dharti_events:b.dharti_events.filter(e=>['issue','return','invoice','correction','payment'].includes(e.kind))}))
    },

    async createBooking(session, {
      fieldId,
      fieldInput,
      serviceCode,
      requestedSlotStart,
      requestedSlotEnd,
      paymentMethod,
      totalPayableInr,
      notes,
      whatsappRequestId,
    }) {
      const { data: service, error: svcErr } = await supabase
        .from('services')
        .select('*')
        .eq('code', serviceCode)
        .maybeSingle()
      if (svcErr) throw svcErr
      if (!service) {
        const err = new Error('Selected service was not found.')
        err.code = 'INVALID_SERVICE'
        throw err
      }

      let resolvedFieldId = fieldId
      if (resolvedFieldId) {
        let fQuery = supabase.from('fields').select('id').eq('id', resolvedFieldId)
        if (session.verified) {
          fQuery = fQuery.eq('farmer_id', session.farmerId)
        } else {
          fQuery = fQuery.eq('created_by_session_id', session.sessionId)
        }
        const { data: ownedField, error: fErr } = await fQuery.maybeSingle()
        if (fErr) throw fErr
        if (!ownedField) {
          const err = new Error('Field not found for your session.')
          err.code = 'INVALID_FIELD'
          throw err
        }
      } else if (fieldInput) {
        const created = await this.createField(session, fieldInput)
        resolvedFieldId = created.id
      } else {
        const err = new Error('Provide a saved field or field details.')
        err.code = 'INVALID_FIELD'
        throw err
      }

      const bookingCode = 'DR-' + randomBytes(3).toString('hex').toUpperCase()
      const { data, error } = await supabase
        .from('bookings')
        .insert({
          booking_code: bookingCode,
          farmer_id: session.farmerId,
          field_id: resolvedFieldId,
          service_id: service.id,
          billing_unit: service.billing_unit,
          requested_slot_start: requestedSlotStart,
          requested_slot_end: requestedSlotEnd,
          source_channel: whatsappRequestId ? 'whatsapp' : 'app',
          ...(whatsappRequestId && { whatsapp_request_id: whatsappRequestId }),
          status: 'requested',
          payment_method: paymentMethod || 'Cash on Delivery',
          total_payable_inr: totalPayableInr ?? null,
          notes: notes || null,
          created_by_session_id: session.verified ? null : session.sessionId,
        })
        .select(`
          id, booking_code, farmer_id, field_id, service_id, billing_unit,
          requested_slot_start, requested_slot_end, source_channel, status,
          payment_method, total_payable_inr, notes, created_at,
          fields ( id, name, village, area_acres, crop ),
          services ( id, code, name, name_hi, billing_unit, hourly_rate_inr, daily_rate_inr )
        `)
        .single()
      if (error) throw error
      return data
    },

    async list() {
      const { data, error } = await supabase
        .from('call_registrations')
        .select('registered_utc, name, village, language, phone, aadhaar_last4')
        .order('registered_utc', { ascending: false })
      if (error) throw error
      return data || []
    },

    async close() {},
  }
}

function createMemoryRegistrations() {
  const callRows = new Map()
  const farmers = new Map()
  const sessions = new Map()
  const fields = new Map()
  const bookings = new Map()
  const services = [
    { id: '11111111-1111-1111-1111-111111111101', code: 'ROTAVATOR', name: 'Tractor + Rotavator', name_hi: 'ट्रैक्टर + रोटावेटर', billing_unit: 'hourly', category: 'rotavators', hourly_rate_inr: 450, daily_rate_inr: 3500, delivery_fee_inr: 500 },
    { id: '11111111-1111-1111-1111-111111111102', code: 'SEED_DRILL', name: 'Seed Drill', name_hi: 'सीड ड्रिल', billing_unit: 'per_acre', category: 'seed_drills', hourly_rate_inr: 380, daily_rate_inr: 2900, delivery_fee_inr: 500 },
    { id: '11111111-1111-1111-1111-111111111103', code: 'HARVESTER', name: 'Combine Harvester', name_hi: 'कंबाइन हार्वेस्टर', billing_unit: 'per_acre', category: 'harvesters', hourly_rate_inr: 1200, daily_rate_inr: 9500, delivery_fee_inr: 500 },
    { id: '11111111-1111-1111-1111-111111111104', code: 'TRACTOR_ONLY', name: 'Tractor Rental (50 HP)', name_hi: 'ट्रैक्टर किराया (50 HP)', billing_unit: 'hourly', category: 'tractors', hourly_rate_inr: 450, daily_rate_inr: 3500, delivery_fee_inr: 500 },
  ]

  async function createSession(farmerId, verified, ttlMs = 30 * 24 * 60 * 60 * 1000) {
    const rawToken = randomBytes(32).toString('hex')
    const id = randomUUID()
    sessions.set(sha256(rawToken), {
      sessionId: id,
      farmerId,
      verified: Boolean(verified),
      expiresAt: Date.now() + ttlMs,
    })
    return { sessionId: id, sessionToken: rawToken, expiresAt: new Date(Date.now() + ttlMs).toISOString() }
  }

  return {
    async save(callSid, phone, name, village, language, last4) {
      let farmer = [...farmers.values()].find((f) => f.phone === phone && f.phone_verified)
      if (!farmer) {
        farmer = {
          id: randomUUID(),
          full_name: name,
          phone,
          village,
          language,
          aadhaar_last4: last4 || null,
          signup_method: 'ai_call',
          phone_verified: true,
        }
        farmers.set(farmer.id, farmer)
      } else {
        farmer.full_name = name
        farmer.village = village
        farmer.language = language
      }
      if (!callRows.has(callSid)) {
        callRows.set(callSid, {
          call_sid: callSid,
          phone,
          name,
          village,
          language,
          aadhaar_last4: last4 || null,
          farmer_id: farmer.id,
          registered_utc: new Date().toISOString(),
        })
      }
      return { farmer }
    },
    createSession,
    async getSession(rawToken) {
      if (!rawToken) return null
      const s = sessions.get(sha256(rawToken))
      if (!s || s.expiresAt <= Date.now()) return null
      return {
        sessionId: s.sessionId,
        farmerId: s.farmerId,
        verified: s.verified,
        farmer: farmers.get(s.farmerId),
      }
    },
    async manualSignIn({ name, village, phone, language = 'en' }) {
      const verified = [...farmers.values()].find((f) => f.phone === phone && f.phone_verified)
      if (verified) {
        const err = new Error('This mobile number is already verified. Use your enrolled biometrics or contact staff for recovery.')
        err.code = 'VERIFIED_EXISTS'
        throw err
      }
      const farmer = {
        id: randomUUID(),
        full_name: name,
        phone,
        village,
        language,
        signup_method: 'manual',
        phone_verified: false,
      }
      farmers.set(farmer.id, farmer)
      const session = await createSession(farmer.id, false)
      return { sessionToken: session.sessionToken, farmer }
    },
    async listServices() { return services },
    async listFields(session) {
      return [...fields.values()].filter((f) =>
        session.verified ? f.farmer_id === session.farmerId : f.created_by_session_id === session.sessionId,
      )
    },
    async createField(session, { name, village, areaAcres, crop, landmark = null }) {
      const row = {
        id: randomUUID(),
        farmer_id: session.farmerId,
        name,
        village,
        area_acres: areaAcres,
        crop,
        landmark,
        created_by_session_id: session.verified ? null : session.sessionId,
        created_at: new Date().toISOString(),
      }
      fields.set(row.id, row)
      return row
    },
    async listBookings(session) {
      return [...bookings.values()].filter((b) =>
        session.verified ? b.farmer_id === session.farmerId : b.created_by_session_id === session.sessionId,
      )
    },
    async createBooking(session, { fieldId, fieldInput, serviceCode, requestedSlotStart, requestedSlotEnd, paymentMethod, totalPayableInr, notes }) {
      const service = services.find((s) => s.code === serviceCode)
      if (!service) {
        const err = new Error('Selected service was not found.')
        err.code = 'INVALID_SERVICE'
        throw err
      }
      let resolvedFieldId = fieldId
      if (!resolvedFieldId && fieldInput) {
        const f = await this.createField(session, fieldInput)
        resolvedFieldId = f.id
      }
      const row = {
        id: randomUUID(),
        booking_code: 'DR-' + randomBytes(3).toString('hex').toUpperCase(),
        farmer_id: session.farmerId,
        field_id: resolvedFieldId,
        service_id: service.id,
        billing_unit: service.billing_unit,
        requested_slot_start: requestedSlotStart,
        requested_slot_end: requestedSlotEnd,
        source_channel: 'app',
        status: 'requested',
        payment_method: paymentMethod || 'Cash on Delivery',
        total_payable_inr: totalPayableInr ?? null,
        notes: notes || null,
        created_by_session_id: session.verified ? null : session.sessionId,
        created_at: new Date().toISOString(),
        fields: fields.get(resolvedFieldId),
        services: service,
      }
      bookings.set(row.id, row)
      return row
    },
    list() {
      return [...callRows.values()].reverse().map(({ registered_utc, name, village, language, phone, aadhaar_last4 }) => ({
        registered_utc, name, village, language, phone, aadhaar_last4,
      }))
    },
    async close() {},
  }
}

function openRegistrations(modeOrEnv) {
  if (modeOrEnv === ':memory:') return createMemoryRegistrations()
  return openSupabaseRegistrations(typeof modeOrEnv === 'object' ? modeOrEnv : process.env)
}

module.exports = openRegistrations
