// The code table covers every code the forecast uses, and worker/met.mjs reads MET Norway the way the apps do
// (the same numbers as testMetNorway in ios/Tests/WeatherTests.swift). Run: node web/test.mjs
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import vm from 'node:vm';
import {code,forecast,local,offset} from '../worker/met.mjs';
import worker from '../worker/index.mjs';
const js=readFileSync(new URL('./app.js',import.meta.url),'utf8');
const codes=[...js.matchAll(/(\d+):'/g)].map(m=>+m[1]);
for(const c of [0,1,2,3,45,61,63,65,68,69,71,73,75,80,81,82,85,86,95]) assert(codes.includes(c),'missing code '+c);
assert(!/open-meteo/i.test(js),'Open-Meteo does not allow commercial use on its free service');

const pick=vm.runInNewContext(js.match(/^const pick=[\s\S]*?\n.*\n/m)[0]+'pick');
const places=[['Langley',.57,6.3],['Langley',.51,-122.7],['Langley Township',.49,-122.6],['Langley',.35,-95]].map(([name,importance,lon])=>({name,importance,lon:String(lon)}));
assert.equal(pick(places,-120).lon,'-122.7'); assert.equal(pick([{name:'Richmond',importance:.67,lon:'-77'},{name:'Richmond',importance:.55,lon:'-123'}],-120).lon,'-123'); assert.equal(pick(places,15).lon,'6.3'); assert.equal(pick([],0),undefined);
assert.equal(pick([{name:'Paris',importance:.88,lon:'2.3'},{name:'Paris',importance:.5,lon:'-95.5'}],-120).lon,'2.3');

assert.equal(code('heavyrainshowersandthunder_night'),95); assert.equal(code('lightsleet'),68); assert.equal(code('clearsky_polartwilight'),0); assert.equal(code(undefined),null);
const at=Date.UTC(2026,11,18,16), TZ='Etc/GMT+8';
assert.equal(local(at,TZ),'2026-12-18T08:00'); assert.equal(offset(at,TZ),'-08:00'); assert.equal(offset(at,'Asia/Kolkata'),'+05:30'); assert.equal(offset(at,'UTC'),'+00:00');

// Hourly from 8 in the morning with rain from 11, then one 6-hour step the next day.
const step=(h)=>({time:new Date(Date.UTC(2026,10,29,16+h)).toISOString(),data:{instant:{details:{air_temperature:8+h,apparent_air_temperature:6+h,relative_humidity:80.4,wind_speed:5,wind_from_direction:90,ultraviolet_index_clear_sky:.8}},
  next_1_hours:{summary:{symbol_code:h<3?'partlycloudy_day':'rain'},details:{precipitation_amount:h<3?0:1.5}}}});
const met={properties:{timeseries:[...Array(10).keys()].map(step).concat({time:'2026-11-30T20:00:00Z',data:{instant:{details:{air_temperature:4}},next_6_hours:{summary:{symbol_code:'lightsnowshowers_day'},details:{precipitation_amount:2,air_temperature_max:6,air_temperature_min:1}}}})}};
const sun={properties:{sunrise:{time:'2026-11-29T07:43-08:00'},sunset:{time:'2026-11-29T16:17-08:00'}}};
const f=forecast(met,TZ,sun);
assert.equal(f.current.time,'2026-11-29T08:00'); assert.equal(f.current.is_day,1); assert.equal(f.current.weather_code,2); assert.equal(f.current.relative_humidity_2m,80); assert.equal(f.current.wind_speed_10m,18);
assert.equal(f.hourly.time.length,10);
assert.deepEqual(f.daily.time,['2026-11-29','2026-11-30']); assert.deepEqual(f.daily.temperature_2m_max,[17,6]); assert.deepEqual(f.daily.temperature_2m_min,[8,1]); assert.equal(f.daily.rain[0],10.5); assert.equal(f.daily.weather_code[1],85);
assert.deepEqual(forecast(met,TZ,null).daily.sunrise,[null]); // the poles, or their sun service down
const late=(rise,set)=>forecast(met,TZ,{properties:{sunrise:{time:`2026-06-21T${rise}-08:00`},sunset:{time:`2026-06-22T${set}-08:00`}}}).current.is_day; // it is 08:00
assert.equal(late('02:55','00:04'),1); assert.equal(late('09:00','00:04'),0); // the sun sets after midnight

// The Worker, with MET Norway played by a stub.
const real=globalThis.fetch, asked=[];
globalThis.fetch=async(u,o)=>{asked.push([u,o.headers['User-Agent']]); return String(u).includes('sunrise')?Response.json(sun):Response.json(met,{headers:{expires:new Date(Date.now()+9e5).toUTCString()}})};
const env={ASSETS:{fetch:()=>new Response('page')}}, ask=q=>worker.fetch(new Request('https://stormy.jaybulb.com'+q),env,{waitUntil(){}});
assert.equal(await (await ask('/')).text(),'page');
for(const q of ['','?lat=&lon=','?lat=91&lon=0','?lat=x&lon=1','?lat=1']) assert.equal((await ask('/api/forecast'+q)).status,400,q);
assert.equal(asked.length,0);
const ok=await ask('/api/forecast?lat=49.04567&lon=-122.81234');
assert.equal(ok.status,200); assert.match(ok.headers.get('cache-control'),/max-age=(89\d|900)/);
assert(asked.every(([u,ua])=>u.includes('lat=49.05&lon=-122.81')&&ua.startsWith('Stormy/')),'rounded, and named');
globalThis.fetch=async()=>new Response('no',{status:429}); assert.equal((await ask('/api/forecast?lat=1&lon=1')).status,502);
globalThis.fetch=real;

// The page on a first visit: the location answers after a city was searched, and must not replace it.
const els={}, el=id=>els[id]??={setAttribute(){},click(){this.onclick()}}, urls=[]; let located;
const page=vm.createContext({document:{getElementById:el},localStorage:{getItem:()=>null,setItem(){}},navigator:{geolocation:{getCurrentPosition:ok=>{located=ok}}},fetch:u=>{urls.push(u); return new Promise(()=>{})}}); vm.runInContext(js,page);
el('q').value='Oslo'; el('tool').onsubmit({preventDefault(){}});
located({coords:{latitude:49,longitude:-122}});
assert.equal(urls.length,1); assert.match(urls[0],/nominatim.*q=Oslo/);
const hrs=r=>({rain:r,weather_code:r.map(()=>61),time:r.map((_,i)=>`2026-12-18T${String(8+i).padStart(2,'0')}:00`)});
assert.equal(page.outlook(hrs([0,0,0]),0),'Dry for the next 3 hours.'); assert.equal(page.outlook(hrs([0,0,1]),0),'Rain from 10 AM.');
assert.equal(page.outlook(hrs([1,1,0]),0),'Rain until 10 AM.'); assert.equal(page.outlook(hrs([1,1]),0),'Rain for the next 2 hours.'); assert.equal(page.outlook(hrs([null]),0),'');
console.log('ok');
