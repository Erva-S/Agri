import { test } from 'node:test';
import { strict as assert } from 'node:assert';
import { createServer } from 'node:http';
import { once } from 'node:events';
import { sendBatch } from '../mechanic-worker.mjs';

test('webhook retry reuses the event key, competing claims and accepted rows are skipped', async t => {
  const deliveries = [];
  const server = createServer(async (req, res) => {
    let body = '';
    for await (const chunk of req) body += chunk;
    deliveries.push({ key:req.headers['idempotency-key'], auth:req.headers.authorization, data:JSON.parse(body) });
    res.writeHead(deliveries.length === 1 ? 503 : 202).end();
  });
  server.listen(0,'127.0.0.1');
  await once(server,'listening');
  t.after(() => server.close());
  const env = { SUPABASE_URL:'https://db.invalid',SUPABASE_SERVICE_ROLE_KEY:'test-service',
    MECHANIC_WEBHOOK_URL:'http://127.0.0.1:'+server.address().port,MECHANIC_WEBHOOK_TOKEN:'receiver' };
  const row = {breakdown_id:'report-1',attempts:0,delivery_status:'pending',payload:{issue:'Belt snapped',work_stopped:true}};
  // Fake only PostgREST. Exercise real HTTP and request headers on loopback.
  const request = async (url, options) => {
    if (url.hostname !== 'db.invalid') return fetch(url,options);
    const q = url.searchParams;
    if (options.method === 'GET') {
      assert.equal(q.get('delivery_status'),'neq.accepted');
      return Response.json(row.delivery_status==='accepted' ? [] : [row]);
    }
    if (q.get('attempts') !== 'eq.'+row.attempts) return Response.json([]);
    Object.assign(row,JSON.parse(options.body));
    return Response.json([row]);
  };
  await Promise.all([sendBatch(env,request),sendBatch(env,request)]);
  assert.equal(row.delivery_status,'failed');
  assert.equal(deliveries.length,1);
  await sendBatch(env,request);
  await sendBatch(env,request);
  assert.equal(row.delivery_status,'accepted');
  assert.equal(deliveries.length,2);
  assert.deepEqual(deliveries[0],deliveries[1]);
  assert.deepEqual(deliveries[1],{key:row.breakdown_id,auth:'Bearer receiver',data:row.payload});
});
