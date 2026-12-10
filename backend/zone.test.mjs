import assert from 'node:assert/strict';
import { randomBytes } from 'node:crypto';
import { once } from 'node:events';
import { setTimeout } from 'node:timers/promises';
import test from 'node:test';

import { changes,telemetry } from './protocol.mjs';
import { createApi } from './server.mjs';
import { openStore } from './store.mjs';

const read=randomBytes(32).toString('hex');
const write=randomBytes(32).toString('hex');
const live=process.env.ZONE_LIVE_TEST==='1';
const outside=[28.954,41.001];
const edge=[28.958,41.004];
const overlap=[28.9645,41.0075];
const north=[28.967,41.009];

async function start(t,store) {
  const api=createApi(store,{read,write});
  api.listen(0,'127.0.0.1');
  await once(api,'listening');
  t.after(()=>new Promise((resolve)=>api.close(resolve)));
  return async(path,data,key=read)=>{
    const response=await fetch('http://127.0.0.1:'+api.address().port+path,{
      method:data===undefined?'GET':'POST',headers:{authorization:'Bearer '+key,'content-type':'application/json'},
      body:JSON.stringify(data),
    });
    return {status:response.status,...await response.json()};
  };
}

function fix(vehicleId,sequence,[longitude,latitude],time=Date.now()) {
  return {vehicleId,sequence,longitude,latitude,observedAt:new Date(time).toISOString()};
}

test('validates coordinates, monotonic sequence type and timestamp bounds',()=>{
  const now=Date.now();
  const sample=fix('van-07',1,[28.95800019,41.004],now);
  assert.equal(telemetry(sample,now).longitude,28.958);
  for(const changed of [{longitude:180.1},{latitude:-90.1},{sequence:0},{sequence:'1'},
    {sequence:2147483648},{vehicleId:'../van'},{observedAt:new Date(now-172800001).toISOString()}]) {
    assert.throws(()=>telemetry({...sample,...changed},now),{status:400});
  }
  assert.deepEqual(changes(null,['harbor-yard']),[]);
  assert.deepEqual(changes(['harbor-yard'],['north-dock']),[
    {zoneId:'harbor-yard',direction:'exit'},{zoneId:'north-dock',direction:'enter'},
  ]);
});

test('separates telemetry credentials from fleet readers',async(t)=>{
  const call=await start(t,{
    overview:async()=>({vehicles:[]}),
    ingest:async(input)=>({fix:input}),
  });
  assert.equal((await call('/health',undefined,'none')).status,200);
  assert.equal((await call('/v1/overview')).status,200);
  assert.equal((await call('/v1/overview',undefined,write)).status,401);
  assert.equal((await call('/v1/fixes',fix('van-07',1,outside))).status,401);
  assert.equal((await call('/v1/fixes',fix('van-07',1,outside),write)).status,200);
});

test('records boundary and overlap transitions once and falls back after Redis expiration',
  {skip:!live,timeout:45000},async(t)=>{
    const suffix=randomBytes(6).toString('hex');
    const vehicleId='test-'+suffix;
    const env={...process.env,ZONE_CACHE_TTL:'2',ZONE_CACHE_PREFIX:'test:'+suffix};
    const store=openStore(env);
    const call=await start(t,store);
    t.after(async()=>{
      try {
        await store.pool.query('DELETE FROM delivery_crossing WHERE vehicle_id=$1',[vehicleId]);
        await store.pool.query('DELETE FROM delivery_fix WHERE vehicle_id=$1',[vehicleId]);
        await store.pool.query('DELETE FROM delivery_vehicle WHERE id=$1',[vehicleId]);
      } finally { await store.close(); }
    });
    await store.cache.ready();
    await store.pool.query('INSERT INTO delivery_vehicle(id,label) VALUES($1,$2)',[vehicleId,'Fixture van']);
    const now=Date.now()-15000;
    const sample=(sequence,point)=>fix(vehicleId,sequence,point,now+sequence*250);
    const send=(value)=>call('/v1/fixes',value,write);

    assert.deepEqual((await send(sample(1,outside))).events,[]);
    const boundary=sample(2,edge);
    const repeated=await Promise.all(Array.from({length:5},()=>send(boundary)));
    const [first]=repeated;
    assert.equal(first.status,200);
    assert.deepEqual(first.fix.zones,['harbor-yard']);
    for(const result of repeated) {
      assert.equal(result.status,200);
      assert.equal(result.events.length,1);
      assert.equal(result.events[0].id,first.events[0].id);
    }
    assert.equal(repeated.filter((value)=>!value.replayed).length,1);
    assert.equal((await send({...boundary,longitude:28.959})).code,'conflict');
    assert.deepEqual((await send(sample(3,edge))).events,[]);
    const overlapping=await send(sample(4,overlap));
    assert.deepEqual(overlapping.fix.zones,['harbor-yard','north-dock']);
    assert.deepEqual(overlapping.events.map((item)=>item.direction),['enter']);
    const moved=await send(sample(6,north));
    assert.deepEqual(moved.fix.zones,['north-dock']);
    assert.equal(moved.events[0].direction,'exit');
    assert.equal(moved.events[0].zoneId,'harbor-yard');
    assert.equal((await send(sample(5,north))).code,'outOfOrder');
    assert.equal((await send({...sample(7,outside),observedAt:sample(3,edge).observedAt})).code,'outOfOrder');
    await store.cache.put(first.fix);
    const current=(await call('/v1/overview')).vehicles.find((van)=>van.id===vehicleId);
    assert.equal(current.source,'redis');
    assert.equal(current.fix.sequence,6);
    assert.deepEqual(current.trail,[outside,edge,edge,overlap,north]);
    const ttl=await store.cache.client.pTTL(store.cache.key(vehicleId));
    assert.ok(ttl>0 && ttl<=2000);
    await setTimeout(ttl+120);
    assert.equal(await store.cache.client.get(store.cache.key(vehicleId)),null);
    const durable=await call('/v1/overview');
    const recovered=durable.vehicles.find((van)=>van.id===vehicleId);
    assert.equal(recovered.source,'postgres');
    assert.deepEqual(recovered.fix,current.fix);
    assert.equal(durable.events.filter((event)=>event.vehicleId===vehicleId).length,3);

    await store.cache.client.set(store.cache.key(vehicleId),JSON.stringify({...moved.fix,sequence:500}),{EX:2});
    const mismatch=(await call('/v1/overview')).vehicles.find((van)=>van.id===vehicleId);
    assert.equal(mismatch.source,'postgres');
    assert.equal(mismatch.fix.sequence,6);

    const postgresOnly=openStore({...env,ZONE_REDIS_URL:''});
    try {
      const fallback=(await postgresOnly.overview()).vehicles.find((van)=>van.id===vehicleId);
      assert.equal(fallback.source,'postgres');
      assert.deepEqual(fallback.fix,current.fix);
    } finally { await postgresOnly.close(); }
  });
