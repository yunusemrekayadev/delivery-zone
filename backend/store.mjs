import pg from 'pg';
import { openCache } from './cache.mjs';
import { changes,Problem } from './protocol.mjs';

const fields=`vehicle_id AS "vehicleId", sequence, observed_at AS "observedAt",
  ST_X(position) AS longitude, ST_Y(position) AS latitude, zone_ids AS zones`;
const readFix=`SELECT ${fields} FROM delivery_fix WHERE vehicle_id=$1 AND sequence=$2`;
const point='ST_SetSRID(ST_MakePoint($1,$2),4326)';
const mapFix=(row)=>({...row,observedAt:row.observedAt.toISOString()});
const mapEvent=(row)=>({...row,observedAt:row.observedAt.toISOString()});

export function openStore(env=process.env) {
  if(!env.ZONE_DB_URL) throw new Error('Set ZONE_DB_URL.');
  const pool=new pg.Pool({connectionString:env.ZONE_DB_URL,max:8,connectionTimeoutMillis:3500,
    statement_timeout:4500,idle_in_transaction_session_timeout:12000});
  pool.on('error',()=>console.error('An idle PostgreSQL connection was closed.'));
  const cache=openCache(env);
  async function transaction(begin,work) {
    const connection=await pool.connect();
    try {
      await connection.query(begin);
      const result=await work(connection);
      await connection.query('COMMIT');
      return result;
    } catch(error) {
      try { await connection.query('ROLLBACK'); } catch { /* Return the original failure. */ }
      throw error;
    } finally { connection.release(); }
  }

  return {
    pool,cache,
    async ingest(input) {
      const {vehicleId,sequence,longitude,latitude,observedAt}=input;
      const outcome=await transaction('BEGIN',async(connection)=>{
        const vehicle=(await connection.query(
          'SELECT latest_sequence FROM delivery_vehicle WHERE id=$1 FOR UPDATE',[vehicleId])).rows[0];
        if(!vehicle) throw new Problem(404,'missing');
        const head=vehicle.latest_sequence;
        if(head!==null&&sequence<=head) {
          const match=(await connection.query(readFix,[vehicleId,sequence])).rows[0];
          if(!match) throw new Problem(409,'outOfOrder');
          const fix=mapFix(match);
          if(fix.observedAt!==observedAt||fix.longitude!==longitude||fix.latitude!==latitude) {
            throw new Problem(409,'conflict');
          }
          const result=await connection.query(`SELECT e.id::text, e.zone_id AS "zoneId", e.direction
            FROM delivery_crossing e WHERE e.vehicle_id=$1 AND e.sequence=$2 ORDER BY e.id`,[vehicleId,sequence]);
          return {fix,events:result.rows,replayed:true,head};
        }
        const prior=head===null?null:(await connection.query(readFix,[vehicleId,head])).rows[0];
        if(prior&&Date.parse(observedAt)<prior.observedAt.getTime()) throw new Problem(409,'outOfOrder');
        const coverage=await connection.query(`SELECT id FROM delivery_zone
          WHERE area && ${point} AND ST_Covers(area,${point}) ORDER BY id`,[longitude,latitude]);
        const zones=coverage.rows.map((zone)=>zone.id);
        const fix={...input,zones};
        await connection.query(`INSERT INTO delivery_fix(vehicle_id,sequence,observed_at,position,zone_ids)
          VALUES ($3,$4,$5,${point},$6)`,[longitude,latitude,vehicleId,sequence,observedAt,zones]);
        await connection.query('UPDATE delivery_vehicle SET latest_sequence=$1 WHERE id=$2',[sequence,vehicleId]);
        const transitions=changes(prior?.zones??null,zones);
        const events=[];
        for(const event of transitions) {
          const result=await connection.query(`INSERT INTO delivery_crossing(vehicle_id,sequence,zone_id,direction,observed_at)
            VALUES ($1,$2,$3,$4,$5) RETURNING id::text`,[vehicleId,sequence,event.zoneId,event.direction,observedAt]);
          events.push({id:result.rows[0].id,...event});
        }
        return {fix,events,replayed:false,head:sequence};
      });
      if(outcome.head===sequence) await cache.put(outcome.fix);
      const {head:_,...publicResult}=outcome;
      return publicResult;
    },
    async overview() {
      const result=await transaction('BEGIN ISOLATION LEVEL REPEATABLE READ READ ONLY',async(connection)=>{
        const zones=await connection.query(`SELECT id,label,ST_AsGeoJSON(area,8)::json->'coordinates' AS rings
          FROM delivery_zone ORDER BY id`);
        const vehicles=await connection.query('SELECT id,label,latest_sequence FROM delivery_vehicle ORDER BY id');
        const tracked=vehicles.rows.filter((row)=>row.latest_sequence!==null);
        const cached=await cache.read(tracked.map((row)=>row.id));
        const missed=tracked.filter((row)=>cached.get(row.id)?.sequence!==row.latest_sequence);
        const restored=new Map();
        if(missed.length) {
          const result=await connection.query(`SELECT ${fields} FROM delivery_fix
            WHERE (vehicle_id,sequence) IN (SELECT * FROM unnest($1::text[],$2::integer[]))`,
            [missed.map((row)=>row.id),missed.map((row)=>row.latest_sequence)]);
          for(const row of result.rows) restored.set(row.vehicleId,mapFix(row));
        }
        const trails=await connection.query(`SELECT v.id, array_agg(ARRAY[f.longitude,f.latitude]
          ORDER BY f.sequence) AS trail FROM delivery_vehicle v JOIN LATERAL (
            SELECT sequence,ST_X(position) AS longitude,ST_Y(position) AS latitude FROM delivery_fix
            WHERE vehicle_id=v.id AND sequence<v.latest_sequence ORDER BY sequence DESC LIMIT 15
          ) f ON true GROUP BY v.id`);
        const byVehicle=new Map(trails.rows.map((row)=>[row.id,row.trail]));
        const events=await connection.query(`SELECT e.id::text,e.vehicle_id AS "vehicleId",e.zone_id AS "zoneId",
          e.direction,e.observed_at AS "observedAt",e.sequence FROM delivery_crossing e ORDER BY e.id DESC LIMIT 100`);
        const fleet=vehicles.rows.map((row)=>{
          const local=cached.get(row.id);
          const fix=local?.sequence===row.latest_sequence?local:restored.get(row.id);
          const trail=byVehicle.get(row.id)??[];
          if(fix) trail.push([fix.longitude,fix.latitude]);
          return {id:row.id,label:row.label,fix:fix??null,trail,
            source:fix===undefined?'none':fix===local?'redis':'postgres'};
        });
        return {payload:{zones:zones.rows,vehicles:fleet,events:events.rows.map(mapEvent),
          fetchedAt:new Date().toISOString()},restored:[...restored.values()]};
      });
      await Promise.all(result.restored.map((fix)=>cache.put(fix)));
      return result.payload;
    },
    async close() {
      cache.close();
      await pool.end();
    },
  };
}
