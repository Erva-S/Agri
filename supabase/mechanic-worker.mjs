// Server only. The receiver must deduplicate by Idempotency-Key.
import { pathToFileURL } from 'node:url';
import { setTimeout as sleep } from 'node:timers/promises';

function endpoint(raw) {
  const url = new URL(raw);
  if (url.protocol !== 'https:' &&
      !(url.protocol === 'http:' && ['127.0.0.1','localhost','[::1]'].includes(url.hostname))) {
    throw new Error('Use HTTPS or a loopback test receiver');
  }
  return url;
}

export async function sendBatch(env = process.env, request = fetch) {
  const { SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY: key,
    MECHANIC_WEBHOOK_URL, MECHANIC_WEBHOOK_TOKEN: token } = env;
  if (!key || !token || !MECHANIC_WEBHOOK_URL || !SUPABASE_URL) {
    throw new Error('Set SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY, MECHANIC_WEBHOOK_URL and MECHANIC_WEBHOOK_TOKEN');
  }
  const receiver = endpoint(MECHANIC_WEBHOOK_URL);
  const table = new URL('/rest/v1/mechanic_alerts', endpoint(SUPABASE_URL));
  async function db(query, body) {
    const url = new URL(table);
    url.search = new URLSearchParams(query);
    const result = await request(url, {
      method: body ? 'PATCH' : 'GET', redirect: 'error',
      headers: { apikey: key, Authorization: 'Bearer ' + key,
        'Content-Type': 'application/json', Prefer: 'return=representation' },
      body: body && JSON.stringify(body), signal: AbortSignal.timeout(10000),
    });
    if (!result.ok) throw new Error('Queue request failed: HTTP ' + result.status);
    return result.json();
  }
  const due = await db({ select:'breakdown_id,attempts', delivery_status:'neq.accepted',
    next_attempt_at:'lte.' + new Date().toISOString(), order:'next_attempt_at.asc', limit:'20' });
  for (const row of due) {
    const id = row.breakdown_id;
    const attempts = row.attempts + 1;
    // Compare-and-set lease. A crashed sender can be retried after a minute.
    const [claimed] = await db({ breakdown_id:'eq.'+id, attempts:'eq.'+row.attempts,
      delivery_status:'neq.accepted', next_attempt_at:'lte.'+new Date().toISOString() },
      { attempts, delivery_status:'sending', next_attempt_at:new Date(Date.now()+60000).toISOString() });
    if (!claimed) continue;
    let ok = false;
    try {
      const response = await request(receiver, {
        method:'POST', redirect:'error', signal:AbortSignal.timeout(10000),
        headers:{ Authorization:'Bearer '+token, 'Idempotency-Key':id, 'Content-Type':'application/json' },
        body: JSON.stringify(claimed.payload),
      });
      ok = response.ok;
      await response.body?.cancel();
    } catch { /* Network failure or unknown outcome. Reuse the same key. */ }
    const delay = Math.min(3600, 10 * 2 ** Math.min(9, attempts-1));
    await db({ breakdown_id:'eq.'+id, attempts:'eq.'+attempts, delivery_status:'eq.sending' },
      ok ? { delivery_status:'accepted', accepted_at:new Date().toISOString() }
         : { delivery_status:'failed', next_attempt_at:new Date(Date.now()+delay*1000).toISOString() });
    console.log(id, ok ? 'accepted' : 'retry scheduled');
  }
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const once = process.argv.includes('--once');
  do {
    try { await sendBatch(); }
    catch (err) {
      console.error(err.message);
      if (once) process.exitCode = 1;
    }
    if (!once) await sleep(5000);
  } while (!once);
}
