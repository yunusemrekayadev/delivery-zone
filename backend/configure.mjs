import { randomBytes } from 'node:crypto';
import { readFile,writeFile } from 'node:fs/promises';
import { setTimeout } from 'node:timers/promises';
import pg from 'pg';

if(process.argv.includes('--prepare')) {
  const password=randomBytes(24).toString('hex');
  const redis=randomBytes(24).toString('hex');
  const settings=[
    'ZONE_DB_PASSWORD='+password,'ZONE_DB_URL=postgresql://delivery:'+password+'@127.0.0.1:18544/delivery_zone',
    'ZONE_REDIS_PASSWORD='+redis,'ZONE_REDIS_URL=redis://:'+redis+'@127.0.0.1:18639',
    'ZONE_READ_KEY='+randomBytes(32).toString('hex'),'ZONE_WRITE_KEY='+randomBytes(32).toString('hex'),
    'ZONE_BIND=127.0.0.1','ZONE_PORT=18793','ZONE_CACHE_TTL=45','ZONE_CACHE_PREFIX=delivery-zone:v1',
  ].join('\n');
  try {
    await writeFile(new URL('.env',import.meta.url),settings+'\n',{flag:'wx',mode:0o600});
    console.log('Created ignored fixture credentials.');
  } catch(error) {
    if(error.code!=='EEXIST') throw error;
    console.log('Kept existing fixture credentials.');
  }
} else {
  if(!process.env.ZONE_DB_URL) throw new Error('Set ZONE_DB_URL.');
  const url=new URL(process.env.ZONE_DB_URL);
  if(process.argv.includes('--demo')&&url.hostname!=='127.0.0.1') throw new Error('Install the demo only on loopback.');
  const pool=new pg.Pool({connectionString:url.href,connectionTimeoutMillis:2500});
  try {
    const schema=await readFile(new URL('schema.sql',import.meta.url),'utf8');
    for(let attempt=0;attempt<35;attempt++) {
      try { await pool.query(schema);break; }
      catch(error) {
        const starting=['ECONNREFUSED','ECONNRESET','57P03','57P01'].includes(error.code) ||
          error.message==='Connection terminated unexpectedly';
        if(attempt===34||!starting) throw error;
        await setTimeout(1000);
      }
    }
    if(process.argv.includes('--demo')) {
      const data=JSON.parse(await readFile(new URL('../assets/demo_fleet.json',import.meta.url),'utf8'));
      for(const zone of data.zones) {
        await pool.query(`INSERT INTO delivery_zone(id,label,area)
          VALUES($1,$2,ST_SetSRID(ST_GeomFromGeoJSON($3::text),4326)) ON CONFLICT(id) DO NOTHING`,
          [zone.id,zone.label,JSON.stringify({type:'Polygon',coordinates:zone.rings})]);
      }
      for(const van of data.vehicles) {
        await pool.query('INSERT INTO delivery_vehicle(id,label) VALUES($1,$2) ON CONFLICT(id) DO NOTHING',[van.id,van.label]);
      }
    }
    console.log('The PostGIS schema is ready.');
  } finally { await pool.end(); }
}
