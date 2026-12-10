import { readFile } from 'node:fs/promises';
import { setTimeout } from 'node:timers/promises';

const base=new URL(process.env.ZONE_REPLAY_URL??'http://127.0.0.1:18793/');
if(base.protocol!=='http:'||base.hostname!=='127.0.0.1') throw new Error('Replay only to a loopback fixture.');
const source=JSON.parse(await readFile(new URL('../assets/demo_fleet.json',import.meta.url),'utf8'));
const vehicleId=source.vehicles[0].id;
const origin=base.origin;
const snapshot=await fetch(origin+'/v1/overview',{headers:{authorization:'Bearer '+process.env.ZONE_READ_KEY}});
if(!snapshot.ok) throw new Error('Could not load the demo fleet.');
const fleet=await snapshot.json();
let sequence=fleet.vehicles.find((vehicle)=>vehicle.id===vehicleId)?.fix?.sequence??0;
for(const [longitude,latitude] of source.route) {
  const response=await fetch(origin+'/v1/fixes',{
    method:'POST',headers:{authorization:'Bearer '+process.env.ZONE_WRITE_KEY,'content-type':'application/json'},
    body:JSON.stringify({vehicleId,sequence:++sequence,longitude,latitude,observedAt:new Date().toISOString()}),
  });
  const updated=await response.json();
  if(!response.ok) throw new Error('Replay failed: '+updated.code);
  console.log('Fix',sequence,updated.events.map((event)=>event.direction+' '+event.zoneId).join(', ')||'no crossing');
  await setTimeout(1200);
}
