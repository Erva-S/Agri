const { test } = require('node:test')
const assert = require('node:assert/strict')
const { createHmac, randomUUID } = require('node:crypto')
const { once } = require('node:events')
const { createGateway, decode } = require('./openwa')
const { plan } = require('./wa-booking')
const secret = 'test'.repeat(10)
const session = randomUUID()
const phone = '+919876543211'
const chat = phone.slice(1) + '@c.us'
const message = { chatId: chat, id: 'note', type: 'audio', kind: 'individual', isGroup: false, fromMe: false }
function signed(data = message, overrides = {}) {
  const raw = Buffer.from(
    JSON.stringify({
      event: 'message.received',
      sessionId: session,
      idempotencyKey: data.id,
      data,
      ...overrides,
    }),
  )
  return [raw, 'sha256=' + createHmac('sha256', secret).update(raw).digest('hex')]
}
test('signed raw envelope, session, groups, echoes, contacts and LIDs', () => {
  const read = (m, o) => decode(...signed(m, o), secret, session)
  assert.equal(read(message).phone, phone)
  assert.equal(read({ ...message, chatId: '123@lid' }).phone, null)
  assert.equal(read({ ...message, chatId: '123@lid', senderPhone: phone }).phone, phone)
  for (const delta of [
    { fromMe: true },
    { isGroup: true },
    { kind: 'broadcast' },
    { chatId: '12@g.us' },
    { type: 'image' },
  ])
    assert.equal(read({ ...message, ...delta }), undefined)
  assert.equal(read(message, { sessionId: 'other' }), undefined)
  assert.equal(read(message, { event: 'message.sent' }), undefined)
  const [raw, sig] = signed()
  assert.throws(() => decode(Buffer.concat([raw, Buffer.from(' ')]), sig, secret, session))
})
const details = {
  serviceCode: 'SEED_DRILL',
  village: 'Pipariya',
  date: '2099-06-01',
  time: '09:00',
  area: 4,
  unit: 'bigha',
}
const args = {
  text: 'आवाज़',
  key: 'stable',
  env: { ACRES_PER_BIGHA: '0.5' },
  farmerId: 'f',
  fields: [{ id: 'field', name: 'East', village: 'Pipariya', area_acres: 5, crop: 'गेहूँ' }],
  services: [{ code: 'SEED_DRILL', name: 'Seed Drill' }],
  parse: async () => details,
}
test('speech service labels resolve to the stored code', async () => {
  const response = await plan({ ...args, parse: async () => ({ ...details, serviceCode: 'Seed Drill' }) })
  assert.equal(response.request.serviceCode, 'SEED_DRILL')
  assert.equal(response.request.state, 'offer')
})

test('ambiguous fields, missing units and vague notes need clarification', async () => {
  assert.match((await plan({ ...args, parse: async () => ({}) })).reply, /मशीन/)
  assert.match((await plan({ ...args, fields: args.fields.concat(args.fields) })).reply, /खेत/)
  assert.match((await plan({ ...args, env: {} })).reply, /एकड़/)
})
test('dispatch fixture rechecks, offers another slot and commits a single resource bundle', async () => {
  const records = new Map()
  const availability = {
    propose: async ({ start, end }) => ({ start, end, offerId: 'gone' }),
    reserve: async ({ offerId, requestId, farmerId }) => {
      assert.equal(farmerId, 'f')
      if (offerId === 'gone')
        return { alternative: { offerId: 'new', start: '2099-06-03T03:30:00Z', end: '2099-06-03T04:30:00Z' } }
      if (!records.has(requestId)) records.set(requestId, ['tractor', 'seed drill', 'operator'])
      return { bookingCode: 'TEST-1', start: '2099-06-03T03:30:00Z', status: 'confirmed' }
    },
  }
  const offer = await plan({ ...args, availability })
  assert.equal(offer.request.acres, 2)
  const accept = (previous) => plan({ ...args, key: 'accept', text: 'हाँ', availability, previous })
  const alternate = await accept(offer.request)
  assert.match(alternate.reply, /दूसरा/)
  assert.equal(records.size, 0)
  assert.match((await accept(alternate.request)).reply, /TEST-1/)
  await accept(alternate.request)
  assert.equal(records.size, 1)
})

test(
  'local Supabase: completed callback, failure recovery, media and booking replay',
  { skip: process.env.WA_LOCAL_TEST !== '1' },
  async (t) => {
    assert.equal(process.env.SUPABASE_URL, 'http://127.0.0.1:54321')
    const db = require('./registrations')(process.env)
    const sql = db.supabase
    const env = {
      ...process.env,
      REGISTRATION_STORE:'mobile', OPENWA_URL: 'http://127.0.0.1:2785',
      OPENWA_API_KEY: 'fixture',
      OPENWA_SESSION_ID: session,
      OPENWA_WEBHOOK_SECRET: secret,
      DHARTI_BOOKING_PHONE: '+919876543210',
      ACRES_PER_BIGHA: '0.5',
      PUBLIC_BASE_URL: 'https://fixture.example',
      TWILIO_AUTH_TOKEN: 'test',
      TWILIO_ACCOUNT_SID: 'ACtest',
    }
    const sid = 'CA' + session
    const testPhone = '+919' + String(Date.now()).slice(-9)
    const { farmer } = await db.save(sid, testPhone, 'QA', 'Pipariya', 'hi-IN', null, true)
    assert.ok(farmer.id)
    const user = { farmerId: farmer.id, verified: true }
    await db.createField(user, { name: 'East', village: 'Pipariya', areaAcres: 5, crop: 'Wheat' })
    const sent = []
    let disconnected = true
    const wa = createGateway(env, db, {
      async fetch(url, opts) {
        assert.equal(opts.headers['X-API-Key'], 'fixture')
        if (disconnected) return new Response('', { status: 409 })
        if (url.endsWith('/media')) {
          assert.ok(url.endsWith(encodeURIComponent(testPhone.slice(1) + '@c.us') + '/note/media'))
          return new Response('ogg')
        }
        const body = JSON.parse(opts.body)
        if (body.ptt) assert.ok(Buffer.from(body.base64, 'base64').includes('OpusHead'))
        sent.push(body.text || 'audio')
        return Response.json({ messageId: 'receipt' }, { status: 201 })
      },
      async transcribe(env, buf) {
        assert.equal(buf.toString(), 'ogg')
        return 'सीड ड्रिल'
      },
      parse: args.parse,
    })
    const app = require('../server')(env, undefined, undefined, db)
    const server = app.webhooks.listen(0, '127.0.0.1')
    t.after(() => server.close())
    await once(server, 'listening')
    const url = 'http://127.0.0.1:' + server.address().port
    assert.equal(await wa.tick(), false, 'saving the profile alone must not send the welcome')
    const callback = { AccountSid: 'ACtest', CallSid: sid, CallStatus: 'completed' }
    const signature = require('twilio').getExpectedTwilioSignature(
      'test',
      env.PUBLIC_BASE_URL + '/api/call/ended',
      callback,
    )
    for (const sign of ['bad', signature, signature])
      assert.equal(
        (
          await fetch(url + '/api/call/ended', {
            method: 'POST',
            headers: { 'X-Twilio-Signature': sign },
            body: new URLSearchParams(callback),
          })
        ).status,
        sign === 'bad' ? 403 : 204,
      )
    const events = () => sql.from('whatsapp_events').select('*').eq('session_id', session).order('created_at')
    await wa.tick()
    assert.equal((await events()).data[0].status, 'failed')
    disconnected = false
    await sql
      .from('whatsapp_events')
      .update({ next_attempt: new Date(0) })
      .eq('session_id', session)
    await wa.tick()
    assert.deepEqual(sent, ['audio', env.DHARTI_BOOKING_PHONE])
    for (const msg of [message, { ...message, type: 'text', id: 'yes', body: 'हाँ' }]) {
      const [body, sig] = signed({ ...msg, chatId: testPhone.slice(1) + '@c.us' })
      for (let n = 0; n < 2; n++)
        assert.equal(
          (
            await fetch(url + '/api/openwa', {
              method: 'POST',
              headers: { 'Content-Type': 'application/json', 'X-OpenWA-Signature': sig },
              body,
            })
          ).status,
          202,
        )
      disconnected = msg.id === 'yes'
      await wa.tick()
      if (disconnected) {
        assert.equal((await events()).data.at(-1).status, 'failed')
        disconnected = false
        await sql
          .from('whatsapp_events')
          .update({ next_attempt: new Date(0) })
          .eq('session_id', session)
        await wa.tick()
      }
    }
    assert.equal((await events()).data.length, 3)
    assert.match(sent[2], /2 एकड़/)
    assert.match(sent[3], /पुष्टि बाकी/)
    const { data } = await sql.from('bookings').select('status,source_channel').eq('farmer_id', farmer.id)
    assert.deepEqual(data, [{ status: 'requested', source_channel: 'whatsapp' }])
    assert.equal(await wa.tick(), false)
    await db.save(sid + 'no', testPhone, 'QA', 'Pipariya', 'hi-IN', null, false)
    await wa.completed(sid + 'no')
    await wa.tick()
    assert.equal((await events()).data.at(-1).status, 'ignored')
    assert.equal(sent.length, 4)
  },
)

test('AI registration targets the verified number only after a signed completed call', async (t) => {
  const origin = 'https://voice.example.com'
  const account = 'ACfixture'
  const token = 'fixture'
  const callSid = 'CAfixture'
  const db = require('./registrations')(':memory:')
  const saved = []
  const queued = new Set()
  const save = db.save.bind(db)
  db.save = async (...values) => {
    const result = await save(...values)
    saved.push(values)
    return result
  }
  db.supabase = {
    from(table) {
      assert.equal(table, 'whatsapp_events')
      return {
        upsert(row) {
          queued.add(row.call_sid)
          return { error: null }
        },
      }
    },
  }
  let options
  const app = require('../server')(
    {
      PUBLIC_BASE_URL: origin,
      TWILIO_ACCOUNT_SID: account,
      TWILIO_AUTH_TOKEN: token,
      TWILIO_FROM_NUMBER: '+14155552671',
      TWILIO_MODE: 'trial',
      TWILIO_VERIFIED_TO: phone,
      OPENWA_QUEUE_ONLY: 'true',
      OPENWA_SESSION_ID: session,
    },
    () => ({
      calls: {
        create: async (request) => {
          options = request
          return { sid: callSid, status: 'queued' }
        },
      },
    }),
    async () => null,
    db,
    {probe:()=>fetch(local+'/api/voice-health',{method:'POST'})},
  )
  const server = app.listen(0, '127.0.0.1')
  t.after(() => {
    server.close()
    db.close()
  })
  await once(server, 'listening')
  const local = 'http://127.0.0.1:' + server.address().port
  const start = await fetch(local + '/api/call', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ phone, consent: true, whatsappConsent: true }),
  })
  assert.equal(start.status, 202)
  assert.equal(options.statusCallback, origin + '/api/call/ended')
  assert.deepEqual(options.statusCallbackEvent, ['completed'])
  let action = options.url
  for (const turn of [
    {},
    { Digits: '1' },
    { SpeechResult: 'Mira Shah' },
    { Digits: '1' },
    { SpeechResult: 'Anand' },
    { Digits: '1' },
  ]) {
    const xml = await (
      await fetch(action.replace(origin, local), {
        method: 'POST',
        body: new URLSearchParams({ AccountSid: account, CallSid: callSid, ...turn }),
      })
    ).text()
    action = xml.match(/action="([^"]+)"/)?.[1].replaceAll('&amp;', '&')
  }
  assert.equal(saved.length, 1)
  assert.equal(saved[0][1], phone)
  assert.equal(saved[0][6], true)
  assert.equal(queued.size, 0)
  for (const status of ['in-progress', 'completed', 'completed']) {
    const body = { AccountSid: account, CallSid: callSid, CallStatus: status }
    const signature = require('twilio').getExpectedTwilioSignature(token, options.statusCallback, body)
    const result = await fetch(local + '/api/call/ended', {
      method: 'POST',
      body: new URLSearchParams(body),
      headers: { 'X-Twilio-Signature': signature },
    })
    assert.equal(result.status, 204)
    assert.equal(queued.size, status === 'completed' ? 1 : 0)
  }
})
