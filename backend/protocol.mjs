import { createHash,timingSafeEqual } from 'node:crypto';

export const validId=(value)=>typeof value==='string' && /^[a-z][a-z0-9-]{1,31}$/.test(value);
export const validKey=(value)=>typeof value==='string' && /^[a-f0-9]{64}$/.test(value);
const hash=(value)=>createHash('sha256').update(value).digest();
const isNumber=(value,min,max)=>typeof value==='number' && Number.isFinite(value) && value>=min && value<=max;

export class Problem extends Error {
  constructor(status,code) {
    super(code); this.status=status; this.code=code;
  }
}

export function authorizer(read,write) {
  if (!validKey(read)||!validKey(write)||read===write) throw new Error('Configure distinct reading and telemetry keys.');
  const keys = { read:hash('Bearer '+read),write:hash('Bearer '+write) };
  return (scope,header)=>{
    if(typeof header!=='string'||!timingSafeEqual(keys[scope],hash(header))) throw new Problem(401,'unauthorized');
  };
}

export function telemetry(data,now=Date.now()) {
  const {vehicleId,sequence,longitude,latitude,observedAt}=data??{};
  const when=typeof observedAt==='string'&&/^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d(?:\.\d{1,6})?Z$/.test(observedAt)
    ? Date.parse(observedAt):NaN;
  if(!validId(vehicleId)||!Number.isSafeInteger(sequence)||sequence<1||sequence>2147483647||
    !isNumber(longitude,-180,180)||!isNumber(latitude,-90,90)||!Number.isFinite(when)||
    when<now-172800000||when>now+300000) throw new Problem(400,'invalid');
  const rounded=(coordinate)=>Math.round(coordinate*1000000)/1000000 || 0;
  return {vehicleId,sequence,observedAt:new Date(when).toISOString(),
    longitude:rounded(longitude),latitude:rounded(latitude)};
}

export function changes(before,current) {
  if (before===null) return [];
  const old=new Set(before);
  const next=new Set(current);
  return [
    ...before.filter((zoneId)=>!next.has(zoneId)).map((zoneId)=>({zoneId,direction:'exit'})),
    ...current.filter((zoneId)=>!old.has(zoneId)).map((zoneId)=>({zoneId,direction:'enter'})),
  ];
}
