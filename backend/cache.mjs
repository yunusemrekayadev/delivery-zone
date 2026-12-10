import { createClient } from 'redis';
import { setTimeout } from 'node:timers/promises';

const update = `
local current = redis.call('GET', KEYS[1])
if current then
  local valid, item = pcall(cjson.decode,current)
  if valid and type(item) == 'table' and type(item.sequence) == 'number'
     and item.sequence > tonumber(ARGV[1]) then return 0 end
end
return redis.call('SET', KEYS[1], ARGV[2], 'EX', ARGV[3])
`;

export function openCache(env=process.env) {
  const ttl=Number(env.ZONE_CACHE_TTL??45);
  const prefix=env.ZONE_CACHE_PREFIX??'delivery-zone:v1';
  if (!Number.isInteger(ttl)||ttl<1||ttl>3600||!/^[a-z0-9:_-]{1,50}$/.test(prefix)) {
    throw new Error('Invalid cache configuration.');
  }
  const client=env.ZONE_REDIS_URL?createClient({
    url:env.ZONE_REDIS_URL,disableOfflineQueue:true,commandsQueueMaxLength:64,
    socket:{connectTimeout:700,reconnectStrategy:(retries)=>Math.min(100+retries*120,3000)},
  }):null;
  client?.on('error',()=>{});
  const connecting=client?.connect().catch(()=>{});
  const key=(id)=>prefix+':'+id;

  async function bestEffort(work,fallback) {
    if(!client?.isReady) return fallback;
    const timer=new AbortController();
    try {
      return await Promise.race([
        work(),
        setTimeout(280,fallback,{signal:timer.signal}),
      ]);
    } catch {
      return fallback;
    } finally {
      timer.abort();
    }
  }

  return {
    client,key,async ready() { await connecting; },
    async read(ids) {
      if(ids.length===0) return new Map();
      const values=await bestEffort(()=>client.mGet(ids.map(key)),[]);
      const fixes=new Map();
      values.forEach((entry,index)=>{
        if(!entry) return;
        try {
          const value=JSON.parse(entry);
          if(Number.isInteger(value.sequence)&&value.vehicleId===ids[index]&&
             Number.isFinite(value.latitude)&&Number.isFinite(value.longitude)&&
             typeof value.observedAt==='string'&&Array.isArray(value.zones)) {
            fixes.set(ids[index],value);
          }
        } catch { /* PostgreSQL covers missing or malformed cache entries. */ }
      });
      return fixes;
    },
    put(fix) {
      return bestEffort(()=>client.eval(update,{keys:[key(fix.vehicleId)],
        arguments:[String(fix.sequence),JSON.stringify(fix),String(ttl)]}),null);
    },
    close() { if(client?.isOpen) client.destroy(); },
  };
}
