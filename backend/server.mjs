import { createServer } from 'node:http';
import { pathToFileURL } from 'node:url';
import { authorizer,Problem,telemetry } from './protocol.mjs';
import { openStore } from './store.mjs';

async function json(req) {
  if(req.headers['content-type']?.split(';')[0].trim().toLowerCase()!=='application/json') {
    throw new Problem(415,'invalid');
  }
  if(Number(req.headers['content-length'])>4096) throw new Problem(413,'invalid');
  const chunks=[];
  let length=0;
  for await(const chunk of req) {
    length+=chunk.length;
    if(length>4096) throw new Problem(413,'invalid');
    chunks.push(chunk);
  }
  try { return JSON.parse(new TextDecoder('utf-8',{fatal:true}).decode(Buffer.concat(chunks))); }
  catch { throw new Problem(400,'invalid'); }
}

export function createApi(store,{read,write}) {
  const authenticate=authorizer(read,write);
  return createServer({headersTimeout:6000,requestTimeout:12000},async(req,res)=>{
    function respond(status,value) {
      if(res.destroyed) return;
      res.writeHead(status,{'Content-Type':'application/json; charset=utf-8','Cache-Control':'no-store',
        'X-Content-Type-Options':'nosniff'});
      res.end(JSON.stringify(value));
    }
    try {
      if(req.method==='GET'&&req.url==='/health') return respond(200,{ok:true});
      if(req.method==='GET'&&req.url==='/v1/session') {
        authenticate('read',req.headers.authorization);
        return respond(200,{ok:true});
      }
      if(req.method==='GET'&&req.url==='/v1/overview') {
        authenticate('read',req.headers.authorization);
        return respond(200,await store.overview());
      }
      if(req.method==='POST'&&req.url==='/v1/fixes') {
        authenticate('write',req.headers.authorization);
        return respond(200,await store.ingest(telemetry(await json(req))));
      }
      return respond(404,{code:'missing'});
    } catch(error) {
      if(error instanceof Problem) return respond(error.status,{code:error.code});
      console.error('Delivery Zone request failed',{type:error?.constructor?.name,code:error?.code});
      return respond(503,{code:'unavailable'});
    }
  });
}

if(process.argv[1]&&import.meta.url===pathToFileURL(process.argv[1]).href) {
  const store=openStore();
  const server=createApi(store,{read:process.env.ZONE_READ_KEY,write:process.env.ZONE_WRITE_KEY});
  server.listen(Number(process.env.ZONE_PORT??18793),process.env.ZONE_BIND??'127.0.0.1',
    ()=>console.log('Delivery Zone API is listening.'));
  for(const signal of ['SIGINT','SIGTERM']) process.once(signal,()=>server.close(()=>{void store.close();}));
}
