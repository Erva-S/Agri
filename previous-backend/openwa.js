const { createHmac, timingSafeEqual, createHash } = require('node:crypto')
const { readFile } = require('node:fs/promises')
const path = require('node:path')
const { plan, transcribe, slot } = require('./wa-booking')
const hash = (value) => createHash('sha256').update(value).digest('hex')
const e164 = /^\+[1-9]\d{6,14}$/
const limit = 5 * 1024 * 1024

function decode(raw, signature, secret, session) {
  if (!Buffer.isBuffer(raw) || !/^sha256=[a-f0-9]{64}$/.test(signature)) throw Error('signature')
  const mac = createHmac('sha256', secret).update(raw).digest()
  if (!timingSafeEqual(mac, Buffer.from(signature.slice(7), 'hex'))) throw Error('signature')
  const { event, sessionId, data: m, idempotencyKey } = JSON.parse(raw)
  if (
    event !== 'message.received' ||
    sessionId !== session ||
    !m ||
    m.fromMe !== false ||
    m.isGroup !== false ||
    m.kind !== 'individual' ||
    m.isStatusBroadcast ||
    !/^\d+@(c\.us|lid|s\.whatsapp\.net)$/.test(m.chatId) ||
    !idempotencyKey ||
    typeof m.id !== 'string' ||
    !m.id ||
    m.id.length > 512 ||
    /^\.{1,2}$/.test(m.id)
  )
    return
  const voice = ['ptt', 'audio', 'voice'].includes(m.type)
  if (!voice && (!['chat', 'text'].includes(m.type) || !m.body?.trim())) return
  const number = m.chatId.endsWith('@lid') ? m.senderPhone : m.chatId
  const phone =
    '+' +
    String(number || '')
      .split('@')[0]
      .replace(/^\+/, '')
  return {
    session_id: session,
    event_key: hash(session + ':' + idempotencyKey),
    kind: voice ? 'voice' : 'text',
    chat_id: m.chatId,
    phone: e164.test(phone) ? phone : null,
    message_id: m.id,
    input_text: voice ? null : m.body.slice(0, 1500),
  }
}

async function result(query) {
  const { data, error } = await query
  if (error) throw error
  return data
}
// The call server can share the worker's queue without holding its gateway key.
function welcomeQueue(session, db) {
  if (!session || !/^[a-zA-Z0-9-]{1,128}$/.test(session)) throw Error('Missing OpenWA session')
  return {
    completed(sid) {
      return result(
        db.supabase
          .from('whatsapp_events')
          .upsert(
            { session_id: session, event_key: hash('call:' + sid), call_sid: sid, kind: 'welcome' },
            { onConflict: 'event_key', ignoreDuplicates: true },
          ),
      )
    },
  }
}
function createGateway(env, db, ports = {}) {
  const {
    OPENWA_URL: url,
    OPENWA_API_KEY: apiKey,
    OPENWA_SESSION_ID: session,
    OPENWA_WEBHOOK_SECRET: secret,
    DHARTI_BOOKING_PHONE: bookingPhone,
  } = env
  if (
    !apiKey ||
    !session ||
    !/^[a-zA-Z0-9-]{1,128}$/.test(session) ||
    !secret ||
    secret.length < 32 ||
    !e164.test(bookingPhone) ||
    !/^https:\/\/|^http:\/\/(localhost|127\.0\.0\.1)(:\d+)?$/.test(url)
  )
    throw Error('Check OpenWA server configuration')
  const sql = db.supabase
  const events = () => sql.from('whatsapp_events')
  const enqueue = (row) => result(events().upsert(row, { onConflict: 'event_key', ignoreDuplicates: true }))
  async function receive(req, res) {
    let row
    try {
      row = decode(req.body, req.get('X-OpenWA-Signature'), secret, session)
    } catch {
      return res.sendStatus(403)
    }
    if (!row) return res.sendStatus(204)
    try {
      await enqueue(row)
    } catch (e) {
      if (e.code !== '23505') return res.sendStatus(503)
    }
    res.sendStatus(202)
  }
  const { completed } = welcomeQueue(session, db)
  async function gateway(route, body, key) {
    const response = await (ports.fetch || fetch)(
      url.replace(/\/$/, '') + '/api/sessions/' + session + '/messages/' + route,
      {
        headers: {
          'X-API-Key': apiKey,
          ...(body && { 'Content-Type': 'application/json', 'Idempotency-Key': key }),
        },
        method: body ? 'POST' : 'GET',
        redirect: 'error',
        signal: AbortSignal.timeout(20000),
        body: body && JSON.stringify(body),
      },
    )
    if (!response.ok) throw Error('gateway')
    if (body) {
      const receipt = await response.json()
      if (receipt.success === false || (!receipt.messageId && !receipt.id)) throw Error('gateway')
      return
    }
    const chunks = []
    let size = 0
    for await (const chunk of response.body) {
      size += chunk.length
      if (size > limit) throw Error('media')
      chunks.push(chunk)
    }
    if (!size) throw Error('media')
    return Buffer.concat(chunks)
  }
  async function requestBooking(farmerId, r) {
    const existing = () =>
      result(
        sql
          .from('bookings')
          .select('booking_code')
          .eq('farmer_id', farmerId)
          .eq('whatsapp_request_id', r.key)
          .maybeSingle(),
      )
    const saved = await existing()
    if (saved) return saved
    try {
      return await db.createBooking(
        { farmerId, verified: true },
        {
          fieldId: r.fieldId,
          serviceCode: r.serviceCode,
          whatsappRequestId: r.key,
          requestedSlotStart: r.start,
          requestedSlotEnd: r.end,
          notes: 'WhatsApp · ' + r.acres + ' acres · ' + r.crop,
        },
      )
    } catch (e) {
      if (e.code !== '23505') throw e
      return existing()
    }
  }
  async function work(row) {
    const key = row.event_key
    async function patch(data) {
      await result(
        events()
          .update(data)
          .eq('event_key', key)
          .eq('attempts', row.attempts)
          .eq('status', 'processing')
          .select('event_key')
          .single(),
      )
      Object.assign(row, data)
    }
    try {
      if (Date.now() - Date.parse(row.created_at) > 23 * 3600000)
        return await patch({ status: 'review', input_text: null })
      if (row.kind === 'welcome') {
        const call = await result(
          sql
            .from('call_registrations')
            .select('farmer_id,phone,whatsapp_consent')
            .eq('call_sid', row.call_sid)
            .maybeSingle(),
        )
        if (!call?.farmer_id) throw Error('registration')
        if (!call.whatsapp_consent) return await patch({ status: 'ignored' })
        const farmer = await result(
          sql
            .from('farmers')
            .select('id')
            .eq('id', call.farmer_id)
            .eq('phone', call.phone)
            .eq('phone_verified', true)
            .maybeSingle(),
        )
        if (!farmer) return await patch({ status: 'ignored' })
        const chatId = call.phone.slice(1) + '@c.us'
        await patch({ chat_id: chatId, farmer_id: farmer.id, reply: bookingPhone })
        if (!row.audio_sent) {
          const ogg = await (ports.welcome || readFile)(
            env.DHARTI_WELCOME_OGG || path.join(__dirname, 'welcome-hi-dev.ogg'),
          )
          await gateway(
            'send-audio',
            { chatId, base64: ogg.toString('base64'), mimetype: 'audio/ogg; codecs=opus', ptt: true },
            key + '-audio',
          )
          await patch({ audio_sent: true })
        }
      } else if (!row.reply) {
        const farmer =
          row.phone &&
          (await result(
            sql.from('farmers').select('id').eq('phone', row.phone).eq('phone_verified', true).maybeSingle(),
          ))
        if (!farmer) {
          await patch({
            reply: 'पहले धरती ऐप में एआई कॉल से अपना नंबर सत्यापित करें। मदद के लिए ' + bookingPhone,
            input_text: null,
          })
        } else {
          const farmerId = farmer.id
          if (row.farmer_id && row.farmer_id !== farmerId)
            return await patch({ status: 'ignored', input_text: null })
          if (!row.request) {
            const prior = await result(
              events()
                .select('request')
                .eq('session_id', session)
                .eq('farmer_id', farmerId)
                .eq('chat_id', row.chat_id)
                .eq('status', 'sent')
                .neq('kind', 'welcome')
                .gt('created_at', new Date(Date.now() - 1800000).toISOString())
                .order('created_at', { ascending: false })
                .limit(1)
                .maybeSingle(),
            )
            let text = row.input_text
            if (row.kind === 'voice') {
              const media = await gateway(
                encodeURIComponent(row.chat_id) + '/' + encodeURIComponent(row.message_id) + '/media',
              )
              try {
                text = await (ports.transcribe || transcribe)(env, media)
              } catch (error) {
                if (row.attempts < 3) throw error
                await patch({
                  reply: 'आवाज़ समझ नहीं आई। कृपया ३० सेकंड से छोटा संदेश या लिखकर भेजें।',
                  farmer_id: farmerId,
                })
              }
            }
            if (!row.reply) {
              const next = await plan({
                env,
                farmerId,
                key,
                text,
                previous: prior?.request,
                fields: await db.listFields({ verified: true, farmerId }),
                services: await db.listServices(),
                parse: ports.parse,
                availability: ports.availability,
              })
              await patch({ ...next, farmer_id: farmerId, input_text: null })
            }
          }
          if (row.request?.state === 'submit') {
            const booking = await requestBooking(farmerId, row.request)
            await patch({
              request: { ...row.request, state: 'requested', code: booking.booking_code },
              reply:
                'अनुरोध ' +
                booking.booking_code +
                ' दर्ज हुआ। ' +
                slot(row.request.start) +
                '। समय की पुष्टि बाकी है।',
            })
          }
        }
      }
      await gateway('send-text', { chatId: row.chat_id, text: row.reply }, key + '-text')
      await patch({ status: 'sent', last_error: null })
    } catch (e) {
      const last_error = ['gateway', 'registration', 'media'].includes(e.message) ? e.message : 'processing'
      await patch({
        last_error,
        status: row.attempts >= 6 ? 'review' : 'failed',
        ...(row.attempts >= 6 && { input_text: null }),
        next_attempt: new Date(Date.now() + 5000 * 2 ** row.attempts).toISOString(),
      })
    }
  }
  async function tick() {
    const [row] = await result(sql.rpc('claim_whatsapp_event', { p_session: session }))
    if (row) await work(row)
    return !!row
  }
  async function start() {
    let delay = 2000
    try {
      if (await tick()) delay = 50
    } catch {
      console.warn('WhatsApp queue unavailable')
    }
    setTimeout(start, delay).unref()
  }
  return { receive, completed, start, tick }
}
module.exports = { createGateway, decode, welcomeQueue }
