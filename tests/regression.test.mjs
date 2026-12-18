// Lokale Regressionstests mit synthetischen Daten. Node 22+, aus dem Awaymate-Checkout starten.
// Keine externen Aufrufe oder Änderungen an Dateien. Fehlgeschlagene Tests zeigen Abweichungen vom Soll.
import test from 'node:test';
import assert from 'node:assert/strict';
import {createEngine} from '../server/core.mjs';
import {mcp} from '../server/mcp.mjs';
import {apnsJwt, pushViaRelay, pushViaFetch} from '../server/apns.mjs';
import site from '../site/worker.mjs';
const sample=()=>({version:5,trips:[{id:crypto.randomUUID().toUpperCase(),name:"Musterreise",
  start:"2027-01-20T12:00:00Z",end:"2027-02-10T12:00:00Z",notes:"",packing:[],
  plan:{days:[{date:"2027-01-22",title:"Alt",items:[]}],tips:[],packing:[],summary:"",budget:""}}],
  bookings:[], flights:[], deleted:{}});
function memory(){
  let stored=null;
  const engine=createEngine({cfg:{token:'fixture',pushMode:'off'},state:{devices:{}},save:async()=>{},
    sendPush:()=>assert.fail('Unerwarteter Push'),store:{get:async()=>structuredClone(stored),put:async d=>{stored=structuredClone(d)}}});
  return (method,payload,path='/data',token='fixture')=>engine.handle({method,path,authorization:'Bearer '+token,body:JSON.stringify(payload)});
}
test('Website leitet auf HTTPS um und erhält Pfad und Query',async()=>{
  const r=await site.fetch(new Request('http://example.invalid/x?lang=de'),{});
  assert.equal(r.status,308);
  assert.equal(r.headers.get('location'),'https://example.invalid/x?lang=de');
});
test('Sync entfernt das alte Klartextfeld access',async()=>{
  const call=memory(), d=sample();
  d.bookings=[{id:crypto.randomUUID(),name:'Beispiel',kind:'hotel',city:'Test',address:'',bookingReference:'',
    provider:'',start:d.trips[0].start,end:d.trips[0].end,cancelled:false,access:'MARKER'}];
  assert.equal((await call('PUT',{rev:0,data:JSON.stringify(d)})).status,200);
  assert.equal(JSON.parse((await call('GET')).json.data).bookings[0].access,undefined);
});
test('Sync schützt vor veralteten Revisionen und verlangt nach Löschen einen expliziten Neustart',async()=>{
  const call=memory(), data=JSON.stringify(sample());
  assert.equal((await call('PUT',{rev:0,data})).status,200);
  assert.equal((await call('PUT',{rev:0,data})).status,409);
  await call('DELETE');
  const {rev,cleared}= (await call('GET')).json;
  assert.equal(cleared,true);
  assert.equal((await call('PUT',{rev,data})).status,409);
  assert.equal((await call('PUT',{rev,data,restart:true})).status,200);
});
test('Ein unvollständiges Sync-Dokument lässt die letzte lesbare Revision stehen',async()=>{
  const call=memory(),data=JSON.stringify(sample());
  const {json:{rev}}=await call('PUT',{rev:0,data});
  const r=await call('PUT',{rev,data:data.slice(0,-1)});
  const got=(await call('GET')).json;
  assert.deepEqual({rejected:r.status>=400,retained:got.data===data,rev:got.rev},{rejected:true,retained:true,rev});
});
async function plan(args) {
  let saved=false,doc=sample();
  const result=await mcp({id:1,method:'tools/call',params:{name:'set_trip_plan',arguments:{trip:"Musterreise",...args}}},
    {codes:true,write:true,load:async()=>structuredClone(doc),save:async d=>{saved=true;doc=d}});
  return {error:!!result.result.isError,saved,days:doc.trips[0].plan?.days?.map(d=>d.date)??null};
}
test('Ein korrektes Datum wird übernommen',async()=>{
  assert.deepEqual(await plan({days:[{date:"2027-01-24",items:[]}]}),{error:false,saved:true,days:['2027-01-24']});
});
test('Nur eine explizit leere Tagesliste löscht den Plan',async()=>{
  assert.deepEqual(await plan({days:[]}),{error:false,saved:true,days:null});
});
for(const [title,args] of [
  ['Das fehlende Pflichtfeld days bewahrt den Plan',{}],
  ['Ein ungültiges Datum in einer Liste verhindert eine teilweise Ersetzung',{days:[{date:'2027-01-24',items:[]},{date:'2027-02-30',items:[]}]}]
]) test(title,async()=>assert.deepEqual(await plan(args),{error:true,saved:false,days:['2027-01-22']}));

test('Fehlerhafte Feldtypen ändern weder Revision noch Inhalt',async()=>{
  const call=memory(),data=JSON.stringify(sample());
  const {json:{rev}}=await call('PUT',{rev:0,data});
  for (const bad of [null, [], {}, {flights:null}, {flights:[false]}, {trips:{}}, {bookings:[null]}, {deleted:[]},
                     {deleted:{id:'wrong'}}, {version:'5'}, {profile:{answers:[]}}, {accessKey:42},
                     {trips:[{...sample().trips[0],packing:"wrong"}]}]) {
    const value=bad && !Array.isArray(bad) && Object.keys(bad).length ? {...sample(),...bad} : bad;
    const r=await call('PUT',{rev,data:JSON.stringify(value)});
    assert.equal(r.status,400, JSON.stringify(bad));
    const got=(await call('GET')).json;
    assert.equal(got.data,data);
    assert.equal(got.rev,rev);
  }
});
test('Alte Dokumente ohne Version und neue Zusatzfelder bleiben erhalten',async()=>{
  const call=memory(),d=sample();
  delete d.version;
  assert.equal((await call('PUT',{rev:0,data:JSON.stringify(d)})).status,200);
  d.version=8;
  d.future={value:42};
  d.trips[0].future=true;
  assert.equal((await call('PUT',{rev:1,data:JSON.stringify(d)})).status,200);
  assert.deepEqual(JSON.parse((await call('GET')).json.data),d);
});
test('Bei parallelen Änderungen gewinnt nur eine Revision',async()=>{
  const call=memory();
  const writes=[sample(),sample()].map(d=>call('PUT',{rev:0,data:JSON.stringify(d)}));
  assert.deepEqual((await Promise.all(writes)).map(r=>r.status).sort(),[200,409]);
});
test('Ein ungültiger Umzug übernimmt auch keine Geräte und Einladungen',async()=>{
  const call=memory();
  const state={guests:{test:{name:'MARKER'}}};
  for (const data of ['[', '{}', 'null', 'MARKER', 42]) {
    const r=await call('POST',{state,sync:{data,rev:7}},'/move/import');
    assert.equal(r.status,400);
    assert.ok(!JSON.stringify(r).includes('MARKER'));
    assert.equal((await call('GET')).json.rev,0);
    assert.deepEqual((await call('GET',null,'/guests')).json.guests,[]);
  }
  assert.equal((await call('POST',{state,sync:{data:null,rev:7}},'/move/import')).status,200);
  assert.deepEqual((await call('GET')).json,{data:null,rev:7,cleared:true});
});
test('Sync, Umzug und Assistent verbergen persönliche Listeneinträge',async()=>{
  const doc=sample(), item=name=>({id:crypto.randomUUID(),name,done:false});
  const trip=doc.trips[0];
  trip.prep=trip.packing=[item('Ordinary'),{...item('MARKER'),personal:true}];
  for(const path of ['/data','/move/import']){
    const call=memory(),sync={rev:0,data:JSON.stringify(doc)};
    const r=path==='/data'?await call('PUT',sync):await call('POST',{state:{},sync},path);
    assert.equal(r.status,200);
    const data=(await call('GET')).json.data;
    assert.ok(!data.includes('MARKER'));
    assert.ok(data.includes('Ordinary'));
  }
  for(const codes of [true,false]){
    const r=await mcp({id:1,method:'tools/call',params:{name:'get_trip',arguments:{trip:trip.name}}},
      {codes,write:false,load:async()=>doc});
    assert.ok(!JSON.stringify(r).includes('MARKER'));
    assert.ok(JSON.stringify(r).includes('Ordinary'));
  }
});
test('Fehlerhafte Tageslisten und Grenzverletzungen ersetzen nichts',async()=>{
  const date='2027-01-26', day={date,items:[]};
  for(const args of [
    {days:null},{days:{}},{days:[day, null]},{days:[{date}]},{days:[{date,items:[{title:'  '}]}]},
    {days:[{date,items:[{title:'x',time:4}]}]},{days:[{...day,date:'2029-01-26'}]},
    {days:Array(61).fill(day)},{days:[{date,items:Array(31).fill({title:'x'})}]},
    {days:[day],tips:[42]},{days:[day],summary:'x'.repeat(2001)}
  ]) assert.deepEqual(await plan(args),{error:true,saved:false,days:['2027-01-22']});
});
test('Freigaben bestätigen nur aktive Links und gespeicherte Einträge',async()=>{
  const call=memory(),future='2099-01-01',past='2001-01-01';
  const trip=(i,end=future)=>({token:String(i).repeat(24),end,items:Array(61).fill({kind:'stay',start:end,end})});
  const trips=[trip(1),trip(2,past),trip(3),trip(4),trip(5),trip(6)];
  const flights=[{id:'first',share:'a'.repeat(24),arr:future},{id:'second',share:'b'.repeat(24),arr:past}];
  const body={deviceToken:'1'.repeat(64),flights,trips,revokedShares:[trips[2].token]};
  const {json:{published}}=await call('POST',body,'/sync');
  assert.deepEqual(published,{flights:[flights[0].share],trips:[0,3,4].map(i=>({token:trips[i].token,count:60}))});
  assert.equal((await call('GET',null,'/t/'+trips[0].token)).status,200);
  const {json:{code}}=await call('POST',{name:'Guest'},'/guests');
  const r=await call('POST',{deviceToken:'2'.repeat(64),trips:[trip(7)]},'/g/sync',code);
  assert.deepEqual(r.json.published,{flights:[],trips:[{token:trip(7).token,count:60}]});
});
test('Relay und APNs begrenzen auch die Wartezeit auf den Antworttext',async t=>{
  const keys=await crypto.subtle.generateKey({name:'ECDSA',namedCurve:'P-256'},true,['sign','verify']);
  const creds={keyId:'mock',teamId:'test',p8:Buffer.from(await crypto.subtle.exportKey('pkcs8',keys.privateKey)).toString('base64')};
  // Keep first-use crypto initialization outside the simulated network deadline.
  await apnsJwt(creds);
  let calls=0;
  t.mock.method(globalThis,'fetch',async (_, {signal})=>{
    const stall=()=>new Promise((_,reject)=>{
      if(!signal) return reject(Error('Missing signal'));
      if(signal.aborted) return reject(signal.reason);
      signal.addEventListener('abort',()=>reject(signal.reason),{once:true});
      calls++;
    });
    return {ok:true,status:202,json:stall,text:stall};
  });
  for (const [fn,config] of [[pushViaRelay,'https://example.invalid'],[pushViaFetch,creds]]){
    const r=await fn(config,'1'.repeat(64),{},{timeoutMs:10});
    assert.equal(r.ok,false);
    assert.equal(r.status,0);
  }
  assert.equal(calls,2);
});
test('Ein blockiertes Gerät stoppt weder das nächste Gerät noch den Folgelauf',async()=>{
  const device=()=>({flights:[{id:'flight',state:'canceled'}],last:{flight:{tellCancel:true}}});
  const state={devices:{slow:device(),second:device()}},sent=[];
  const engine=createEngine({state,cfg:{pushMode:'direct',pushTimeoutMs:5},save:async()=>{},
    sendPush:async token=>{sent.push(token);return token==='slow'?new Promise(()=>{}):{ok:true};}});
  await engine.loop();
  state.devices.next=device();
  await engine.loop();
  assert.ok(sent.includes('second') && sent.includes('next'));
});

test('Ein beschädigter Worker-Block wird nie unbemerkt übersprungen',async()=>{
  const {chunkStore}=await import('../server/document.mjs');
  let records=new Map(),fail=false;
  const store=chunkStore({
    get:async key=>Array.isArray(key)?new Map(key.map(k=>[k,records.get(k)])):records.get(key),
    transaction:async fn=>{
      const fresh=new Map(records);
      await fn({get:async key=>fresh.get(key),delete:async key=>fresh.delete(key),
        put:async (key,value)=>{
          if(fail && key==='sync:meta') throw Error('simulated disk failure');
          fresh.set(key,value);
        }});
      records=fresh;
    }
  });
  const first={rev:1,data:JSON.stringify({...sample(),extra:'🍎'.repeat(70_000)})};
  await store.put(first);
  assert.deepEqual(await store.get(),first);
  fail=true;
  await assert.rejects(store.put({rev:2,data:'{}'}));
  assert.deepEqual(await store.get(),first);
  fail=false;
  records.delete('sync:1');
  await assert.rejects(store.get());
  await store.put({rev:2,data:null});
  assert.deepEqual(await store.get(),{rev:2,data:null});
  assert.equal(records.size,1);
});
test('Node und Worker setzen dieselben Schutz-Header auch bei Weiterleitungen',async()=>{
  const {responseHeaders}=await import('../server/core.mjs');
  for(const result of [{html:'page'},{text:'{}'},{json:{}},{redirect:'https://example.invalid'}]){
    const headers=responseHeaders(result);
    assert.equal(headers['cache-control'],'no-store');
    assert.equal(headers['referrer-policy'],'no-referrer');
    assert.equal(headers['x-content-type-options'],'nosniff');
    assert.match(headers['strict-transport-security'],/max-age=/);
    if(result.redirect) assert.equal(headers.location,result.redirect);
    if(result.html) assert.match(headers['content-security-policy'],/frame-ancestors 'none'/);
  }
});
test('Geräte-ID bleibt bei Grossschreibung demselben Besitzer zugeordnet',async()=>{
  const call=memory(),deviceToken='a'.repeat(64);
  await call('POST',{deviceToken},'/sync');
  const {json:{code}}=await call('POST',{name:'Guest'},'/guests');
  const r=await call('POST',{deviceToken:deviceToken.toUpperCase()},'/g/sync',code);
  assert.equal(r.status,409);
});

test('Ein alter Connector-Auftrag überholt beim Hashen keinen neueren Widerruf',async()=>{
  const call=memory();
  const prior=call('POST',{on:true,password:'test-password',changedAt:1},'/mcp-config');
  const revoke=call('POST',{on:false,changedAt:2},'/mcp-config');
  await Promise.all([prior,revoke]);
  assert.equal((await call('GET',null,'/.well-known/oauth-authorization-server')).status,404);
});
test('Letzte bezahlte Gastabfrage erlaubt keine zweite Quelle im selben Durchlauf',async t=>{
  const code='A'.repeat(16),month=new Date().toISOString().slice(0,7);
  const state={guests:{[code]:{limit:1,used:0,month}},devices:{
    owner:{faKey:'test',adbKey:'test'},
    guest:{guest:code,flights:[{id:'id',number:'LX92',dep:new Date(Date.now()+30*60000).toISOString()}]}
  }};
  let paid=0;
  t.mock.method(globalThis,'fetch',async()=>{paid++;return Response.json({flights:[]});});
  const engine=createEngine({state,cfg:{pushMode:'off'},save:async()=>{},sendPush:()=>assert.fail('unexpected push')});
  await engine.loop();
  assert.equal(paid,1);
  assert.equal(state.guests[code].used,1);
});
test('MCP bewahrt Häkchen und nennt die fehlerhafte Stelle ohne Inhaltsausgabe',async()=>{
  const doc=sample(),date='2027-01-22',title='Fähre';
  doc.trips[0].plan.days[0].items=[{title,done:true}];
  let saved=null;
  const call=days=>mcp({id:1,method:'tools/call',params:{name:'set_trip_plan',arguments:{trip:'Musterreise',days}}},
    {write:true,codes:true,load:async()=>structuredClone(doc),save:async d=>{saved=d}});
  const r=await call([{date,items:[]},{date,items:[{title:'MARKER'},{}]}]);
  assert.equal(saved,null);
  assert.match(r.result.content[0].text,/days\[1\].items\[1\].title/);
  assert.ok(!r.result.content[0].text.includes('MARKER'));
  await call([{date,items:[{title}]}]);
  assert.equal(saved.trips[0].plan.days[0].items[0].done,true);
  doc.trips.push(sample().trips[0]);
  saved=null;
  assert.ok((await call([])).result.isError);
  assert.equal(saved,null);
});

test('OAuth und MCP schreiben gültige Änderungen und verwerfen einen abgemeldeten Zugriff',async()=>{
  const state={devices:{}},store={get:async()=>store.doc,put:async d=>{store.doc=d}};
  const engine=createEngine({cfg:{token:'fixture',pushMode:'off'},state,store,save:async()=>{}});
  const request=(path,body,method='POST',token='fixture')=>engine.handle({path,method,origin:'https://example.invalid',
    body:body instanceof URLSearchParams?String(body):JSON.stringify(body),authorization:'Bearer '+token});
  const doc={...sample(),extra:'known only on future client'};
  await request('/data',{data:JSON.stringify(doc),rev:0},'PUT');
  const password='test-password',settings={on:true,write:true,codes:true,password};
  await request('/mcp-config',{...settings,changedAt:1});
  const redirect_uri='https://client.invalid/callback';
  const {json:{client_id}}=await request('/oauth/register',{redirect_uris:[redirect_uri]});
  const code_verifier='v'.repeat(43);
  const code_challenge=Buffer.from(await crypto.subtle.digest('SHA-256',new TextEncoder().encode(code_verifier))).toString('base64url');
  const {redirect}=await request('/oauth/authorize',new URLSearchParams({client_id,redirect_uri,code_challenge,
    code_challenge_method:'S256',response_type:'code',password}));
  const code=new URL(redirect).searchParams.get('code');
  const {json:{access_token}}=await request('/oauth/token',new URLSearchParams({client_id,redirect_uri,code,code_verifier,grant_type:'authorization_code'}));
  const call=(name,args)=>request('/mcp',{id:1,method:'tools/call',params:{name,arguments:args}},'POST',access_token);
  assert.equal((await call('set_trip_plan',{trip:'Musterreise'})).json.result.isError,true);
  assert.equal(store.doc.rev,1);
  for(const [name,args] of [
    ['set_trip_plan',{trip:'Musterreise',days:[{date:'2027-01-26',items:[{title:'Fähre'}]}]}],
    ['add_flight',{date:'2027-01-20',number:'LX123',from:'ZRH',to:'LHR'}],
    ['add_booking',{kind:'hotel',name:'Test',from:'2027-01-20'}],
    ['update_checklist',{list:'packing',trip:'Musterreise',add:[{item:'Regenjacke'}]}]
  ]) assert.equal((await call(name,args)).json.result.isError,false,name);
  assert.equal(store.doc.rev,5);
  assert.equal(JSON.parse(store.doc.data).extra,doc.extra);
  await request('/mcp-config',{...settings,revoke:true,changedAt:2});
  assert.equal((await call('list_trips',{})).status,401);
});
test('Aktuelle Buchungsdatensätze müssen lesbare Pflichtfelder enthalten',async()=>{
  const d=sample(),call=memory();
  d.bookings=[{id:crypto.randomUUID(),kind:'hotel',name:'Stay',city:'Test',address:'',bookingReference:'',
    provider:'',start:d.trips[0].start,end:d.trips[0].end,cancelled:false}];
  assert.equal((await call('PUT',{data:JSON.stringify(d),rev:0})).status,200);
  delete d.bookings[0].start;
  assert.equal((await call('PUT',{data:JSON.stringify(d),rev:1})).status,400);
  assert.equal((await call('GET')).json.rev,1);
});

// Mindestfelder der ersten DeviceSync-Fassung, dann die Erweiterungen der Versionen 2 bis 5.
test('Geräteabgleich akzeptiert alle bisherigen Dokumentfassungen',async()=>{
  const call=memory(),doc=sample(),trip=doc.trips[0];
  delete doc.version;
  trip.packing=[{id:crypto.randomUUID(),name:'Papiere',done:false}];
  doc.bookings=[{id:crypto.randomUUID(),kind:'hotel',name:'Stay',city:'Test',address:'',bookingReference:'',
    provider:'',start:trip.start,end:trip.end,cancelled:false}];
  doc.flights=[{id:crypto.randomUUID(),number:'LX92',date:'2027-01-20',departure:{iata:'ZRH'},arrival:{iata:'LHR'},seat:'',notes:''}];
  for(let v=1;v<=5;v++){
    if(v>=2) doc.version=v;
    if(v===3) doc.profile={answers:{},essentials:[{name:'Test',category:'other',perDay:false}]};
    if(v===4) doc.accessKey='public key';
    if(v===5) doc.flights[0].edited=trip.start;
    const data=JSON.stringify(doc);
    assert.equal((await call('PUT',{rev:v-1,data})).status,200);
    assert.equal((await call('GET')).json.data,data);
  }
});

test('Änderungen vergleichen Buchungstage unabhängig von der ursprünglichen Zeitzone', async () => {
  const id = crypto.randomUUID();
  const doc = sample();
  doc.bookings = [{id, name:'Stay', kind:'hotel', start:'2026-06-03T05:00:00Z', end:'2026-06-06T05:00:00Z'}];
  let saved;
  const update = to => mcp({id:1, method:'tools/call', params:{name:'update_booking', arguments:{id, to}}},
    {write:true, codes:true, load:async () => structuredClone(doc), save:async d => { saved=d; }});
  assert.equal((await update('2026-06-02')).result.isError, true);
  assert.equal(saved, undefined);
  assert.equal((await update('2026-06-03')).result.isError, false);
  assert.equal(saved.bookings[0].start, saved.bookings[0].end);
});
