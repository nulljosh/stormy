// Forecasts come from MET Norway through /api/forecast (worker/), city names from OpenStreetMap. Last place + unit in localStorage.
const $=id=>document.getElementById(id);
const CODES={0:'Clear',1:'Mostly clear',2:'Partly cloudy',3:'Overcast',45:'Fog',48:'Rime fog',51:'Light drizzle',53:'Drizzle',55:'Heavy drizzle',
  56:'Freezing drizzle',57:'Freezing drizzle',61:'Light rain',63:'Rain',65:'Heavy rain',66:'Freezing rain',67:'Freezing rain',68:'Light sleet',69:'Sleet',71:'Light snow',73:'Snow',
  75:'Heavy snow',77:'Snow grains',80:'Showers',81:'Showers',82:'Heavy showers',85:'Snow showers',86:'Snow showers',95:'Thunderstorm',96:'Thunderstorm, hail',99:'Thunderstorm, hail'};
let unit=localStorage.getItem('unit')||'C', last=null, shown=null; // shown: the place and forecast on screen
// Animated inline SVG per WMO code. day=false swaps sun for moon.
const CLOUD='<path class="c" d="M19 47a9 9 0 0 1-.5-18 13 13 0 0 1 25-3 10 10 0 0 1 2.5 21z"/>';
const sun=(x,y,r)=>`<g class="rays" style="transform-origin:${x}px ${y}px">${[...Array(8)].map((_,i)=>`<line class="r" x1="${x}" y1="${y-r-4}" x2="${x}" y2="${y-r-8}" transform="rotate(${i*45} ${x} ${y})"/>`).join('')}</g><circle class="s" cx="${x}" cy="${y}" r="${r}"/>`;
const moon=(x,y)=>`<path class="m moon" d="M${x+6} ${y-12}a14 14 0 1 0 8 22 11 11 0 0 1-8-22z"/>`;
const drops=(n)=>[...Array(n)].map((_,i)=>`<line class="d fall" x1="${22+i*8}" y1="50" x2="${20+i*8}" y2="56" style="animation-delay:${(i*.27).toFixed(2)}s"/>`).join('');
const flakes=()=>[0,1,2].map(i=>`<circle class="k snow" cx="${24+i*9}" cy="53" r="2" style="animation-delay:${(i*.8).toFixed(1)}s"/>`).join('');
function icon(code,day=true){
  const body=code===0?(day?sun(32,32,10):moon(30,32)):
    code<=2?(day?sun(24,24,8):moon(22,24))+`<g class="drift">${CLOUD}</g>`:
    code===3?`<g class="drift">${CLOUD}</g>`:
    code<=48?[0,1,2].map(i=>`<line class="f fog" x1="${16+i*3}" y1="${24+i*10}" x2="${40+i*3}" y2="${24+i*10}" style="animation-delay:-${i*1.4}s"/>`).join(''):
    code<=57?CLOUD+drops(2):
    code<=69||(code>=80&&code<=82)?CLOUD+drops(4):
    code<=77||code===85||code===86?CLOUD+flakes():
    CLOUD+'<path class="b bolt" d="M34 40l-8 11h6l-3 9 11-13h-6z"/>';
  return `<svg class="wx" viewBox="0 0 64 64" role="img" aria-label="${CODES[code]||''}">${body}</svg>`;
}
// Same sky palette as the apps (ios/App/Model.swift Sky.colors): dark enough that white text holds contrast.
function sky(c,day){
  const p=[95,96,99].includes(c)?['1B2030','3A4156']:(c>=51&&c<=69)||(c>=80&&c<=82)?(day?['2B3A4F','4A5C74']:['131B2A','2A3A50']):
    (c>=71&&c<=77)||c===85||c===86?(day?['465A78','6A7E9C']:['1B2740','3D5070']):[45,48,3].includes(c)?(day?['4A5A6E','6B7C90']:['182030','2F3C50']):
    (day?['1D5FC4','3A86DA']:['0B1530','1B2D55']);
  const s=document.documentElement.style; s.setProperty('--sky1','#'+p[0]); s.setProperty('--sky2','#'+p[1]);
  document.documentElement.classList.add('sky'); document.querySelector('meta[name=theme-color]').content='#'+p[0];
}
const uvLabel=v=>v<3?'Low':v<6?'Moderate':v<8?'High':v<11?'Very high':'Extreme';
const isDay=(iso,rise,set)=>{const c=iso.slice(11,16),r=rise?.slice(11,16)||'06:00',s=set?.slice(11,16)||'20:00';return s<r?c>=r||c<s:c>=r&&c<s}; // a northern summer sun can set after midnight
const say=m=>$('status').textContent=m;
const t=c=>Math.round(unit==='F'?c*9/5+32:c)+'°';

const esc=x=>String(x).replace(/[&<>"]/g,m=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;'}[m])); // place names come from a map anyone can edit
const get=u=>fetch(u).catch(()=>{throw new Error("Can't reach the forecast. Check your connection.")}); // the browser's own words are "Failed to fetch"
// Same name, near enough the same rank (Langley, Surrey, Richmond): take the first one near your time zone. Paris stays Paris.
const pick=(list,lon=-new Date(2000,0,1).getTimezoneOffset()/4)=>{const [a]=list, near=p=>Math.abs((p.lon-lon+540)%360-180)<30; // January: summer time must not move you
  return list.find(p=>p.name===a.name&&p.importance>a.importance-.2&&near(p))||a;};
async function geocode(name){
  const r=await get(`https://nominatim.openstreetmap.org/search?q=${encodeURIComponent(name)}&format=jsonv2&limit=10&addressdetails=1&featureType=settlement&accept-language=en`);
  if(!r.ok) throw new Error('City search is not answering. Try again in a minute.');
  const p=pick(await r.json()); if(!p) throw new Error('No such place');
  const a=p.address||{}, parts=[p.name,a.state||a.region,a.country_code?.toUpperCase()].filter(Boolean);
  return {name:[...new Set(parts)].join(', '),lat:+p.lat,lon:+p.lon};
}
async function load(p){
  last=p; keep(p); localStorage.setItem('place',JSON.stringify(p)); say('Loading…');
  const r=await get(`/api/forecast?lat=${(+p.lat).toFixed(2)}&lon=${(+p.lon).toFixed(2)}`), j=await r.json().catch(()=>null);
  if(!r.ok||!j) throw new Error(j?.error||'The forecast is not answering. Try again in a minute.');
  if(last===p){ shown=[p,j]; render(p,j); say(''); }
}
const wd=k=>unit==='F'?Math.round(k*.621371)+' mph':Math.round(k)+' km/h';
const compass=d=>['N','NE','E','SE','S','SW','W','NW'][Math.round(d/45)%8];
const MOONS=['New Moon','Waxing Crescent','First Quarter','Waxing Gibbous','Full Moon','Waning Gibbous','Last Quarter','Waning Crescent'], moonSvg=mp=>{const k=Math.cos(2*Math.PI*mp)*20,w=mp<.5;return `<svg viewBox="0 0 56 56" width="56" height="56" aria-hidden="true"><circle cx="28" cy="28" r="20" fill="rgba(255,255,255,.18)"/><path fill="#e8eef8" d="M28 8A20 20 0 0 ${w?1:0} 28 48A${Math.abs(k)} 20 0 0 ${((k>0)===w)?0:1} 28 8z"/></svg>`}
const moonPhase=ms=>{const p=((ms/864e5-10962.76)/29.530588853)%1;return p<0?p+1:p};
const hr=x=>{const n=+x.slice(11,13);return (n%12||12)+(n<12?' AM':' PM')};
const wet=mm=>!(mm>=.1)?'':unit==='F'?(mm<.254?'<0.01 in':(mm/25.4).toFixed(2)+' in'):mm.toFixed(mm<10?1:0)+' mm'; // same words as the apps
// One line on the next 24 hours, from the hourly amounts.
function outlook(h,from){
  const rain=h.rain.slice(from,from+24), wetAt=x=>x>=.1, first=rain.findIndex(wetAt);
  if(!rain.length||rain.every(x=>x==null)) return '';
  if(first<0) return `Dry for the next ${rain.length} hours.`;
  const c=h.weather_code[from+first], what=(c>=71&&c<=77)||c===85||c===86?'Snow':'Rain';
  if(first>0) return `${what} from ${hr(h.time[from+first])}.`;
  const dry=rain.findIndex(x=>!wetAt(x));
  return dry<0?`${what} for the next ${rain.length} hours.`:`${what} until ${hr(h.time[from+dry])}.`;
}
// a damaged saved value reads as empty instead of stopping the page; a copy is kept so the next save cannot destroy it
const stored=(k,d)=>{ let raw = null; try { raw = localStorage.getItem(k); return JSON.parse(raw) ?? d; } catch { try { if (raw) localStorage.setItem(k + '.unreadable', raw); } catch {} return d; } };
let places=stored('places',[]);
function chips(){ $('cities').innerHTML=places.map((p,i)=>`<span class="chip"><button type="button" data-i="${i}" aria-label="${esc(p.name)}">${esc(p.name.split(',')[0])}</button><button type="button" data-x="${i}" aria-label="Remove ${esc(p.name)}">×</button></span>`).join('');
  $('cities').onclick=e=>{const {i,x}=e.target.dataset; if(x!=null) return forget(+x); if(i!=null) run(()=>load(places[i]));}; }
function forget(x){ const [gone]=places.splice(x,1); localStorage.setItem('places',JSON.stringify(places));
  if(stored('place',null)?.name===gone.name) localStorage.removeItem('place'); // or it comes back on the next visit
  chips(); }
function keep(p){ if(p.name==='My location'||places.some(x=>x.name===p.name)) return; places.push(p); localStorage.setItem('places',JSON.stringify(places)); chips(); }
chips();
function render(p,j){
  const c=j.current, d=j.daily, h=j.hourly;
  $('now').hidden=false; $('loc').hidden=p.name!=='My location'; $('place').textContent=p.name; $('temp').textContent=t(c.temperature_2m);
  $('desc').textContent=CODES[c.weather_code]||'-'; $('wx').innerHTML=icon(c.weather_code,c.is_day!==0);
  $('meta').textContent=`H:${t(d.temperature_2m_max[0])}  L:${t(d.temperature_2m_min[0])}`;
  // next 24 hours from the current one
  const now=c.time.slice(0,13), s0=Math.max(0,h.time.findIndex(x=>x.slice(0,13)===now));
  $('outlook').textContent=outlook(h,s0);
  $('hourly').hidden=false;
  $('hours').innerHTML=h.time.slice(s0,s0+24).map((time,n)=>{const i=s0+n;return `<div class="hour"><b>${n?hr(time):'Now'}</b>${icon(h.weather_code[i],isDay(time,d.sunrise?.[0],d.sunset?.[0]))}
    <div class="p">${esc(wet(h.rain[i]))}</div><div class="t">${Number.isFinite(h.temperature_2m[i])?t(h.temperature_2m[i]):'-'}</div></div>`}).join('');
  $('daily').hidden=false; $('dtitle').textContent=`${d.time.length}-day forecast`;
  const lo=Math.min(...d.temperature_2m_min), hi=Math.max(Math.max(...d.temperature_2m_max),lo+1), f=v=>(v-lo)/(hi-lo)*100;
  $('days').innerHTML=d.time.map((x,i)=>`<div class="day"><span class="n">${i?new Date(x+'T12:00').toLocaleDateString(undefined,{weekday:'short'}):'Today'}</span>
    <span class="ic">${icon(d.weather_code[i])}<small>${esc(wet(d.rain[i]))}</small></span>
    <span class="lo">${t(d.temperature_2m_min[i])}</span><span class="bar"><i style="left:${f(d.temperature_2m_min[i])}%;width:${Math.max(6,f(d.temperature_2m_max[i])-f(d.temperature_2m_min[i]))}%"></i></span><span class="hi">${t(d.temperature_2m_max[i])}</span></div>`).join('');
  sky(c.weather_code,c.is_day!==0);
  const uv=d.uv_index_max?.[0], hm=x=>x?x.slice(11,16):'-', dir=c.wind_direction_10m||0, diff=c.apparent_temperature-c.temperature_2m;
  const mp=moonPhase(Date.parse(c.time+'Z')), mi=Math.round(mp*8)%8, ticks=[...Array(36)].map((_,k)=>k%9?`<line x1="62" y1="3" x2="62" y2="8" stroke="rgba(255,255,255,.35)" transform="rotate(${k*10} 62 62)"/>`:'').join('');
  const card=(ti,body)=>`<div class="card"><h3>${ti}</h3>${body}</div>`;
  $('cards').innerHTML=
    card('Wind',`<svg class="dial" viewBox="0 0 124 124" role="img" aria-label="Wind ${wd(c.wind_speed_10m)} from ${compass(dir)}"><circle cx="62" cy="62" r="61" fill="none" stroke="rgba(255,255,255,.25)"/>${ticks}
      <g font-size="10" font-weight="600" text-anchor="middle"><text x="62" y="21">N</text><text x="62" y="107">S</text><text x="106" y="66">E</text><text x="18" y="66">W</text></g>
      <text x="62" y="66" font-size="20" font-weight="600" text-anchor="middle">${wd(c.wind_speed_10m).split(' ')[0]}</text><text x="62" y="80" font-size="10" text-anchor="middle">${unit==='F'?'mph':'km/h'}</text>
      <g transform="rotate(${dir} 62 62)" stroke="#fff" stroke-width="1.5"><circle cx="62" cy="8" r="3.5" fill="#fff"/><line x1="62" y1="12" x2="62" y2="44"/><line x1="62" y1="80" x2="62" y2="112"/><path d="M58 108h8l-4 8z" fill="#fff"/></g></svg>`+
      (Number.isFinite(c.wind_gusts_10m)?`<small>Gusts: ${wd(c.wind_gusts_10m)} ${compass(dir)}</small>`:''))+
    card('Moon',`<div class="moonicon" aria-hidden="true">${moonSvg(mp)}</div><small>${MOONS[mi]}</small><small>${Math.round((1-Math.cos(2*Math.PI*mp))/2*100)}% lit</small>`)+
    (Number.isFinite(uv)?card('UV index',`<b>${Math.round(uv)}</b><small>${uvLabel(uv)}</small>`):'')+
    (d.sunrise?.[0]&&d.sunset?.[0]?card('Sunrise',`<b>${hm(d.sunrise[0])}</b><small>Sunset: ${hm(d.sunset[0])}</small>`):'')+
    card('Feels like',`<b>${t(c.apparent_temperature)}</b><small>${Math.abs(diff)<1.5?'Similar to the actual temperature.':diff>0?'Warmer than the actual temperature.':'Colder than the actual temperature.'}</small>`)+
    card('Humidity',`<b>${c.relative_humidity_2m}%</b><small>${c.relative_humidity_2m>70?'Muggy.':c.relative_humidity_2m<30?'Dry air.':'Comfortable.'}</small>`);
}
let turn=0; // the newest pick wins: a slow location or search must not replace a city picked after it
const run=f=>{const n=++turn; return f(()=>n===turn).catch(e=>{if(n===turn) say(e.message)});};
$('tool').onsubmit=e=>{e.preventDefault(); const q=$('q').value.trim(); if(q) run(async live=>{const p=await geocode(q); if(live()) await load(p);});};
$('here').onclick=()=>{
  if(!navigator.geolocation) return say('This browser cannot share your location. Search for a city.');
  const n=++turn;
  navigator.geolocation.getCurrentPosition(
    g=>{if(n===turn) run(()=>load({name:'My location',lat:g.coords.latitude,lon:g.coords.longitude}));},
    e=>{if(n===turn) say(e.code===1?'Location is off. Allow it in your browser, or search for a city.':"Can't find where you are. Try again, or search for a city.");});
};
function setUnit(u){unit=u; localStorage.setItem('unit',u); $('unit').textContent=u==='C'?'°F':'°C'; $('unit').setAttribute('aria-pressed',u==='F'); if(shown) render(...shown);}
$('unit').onclick=()=>setUnit(unit==='C'?'F':'C');
$('unit').textContent=unit==='C'?'°F':'°C'; $('unit').setAttribute('aria-pressed',unit==='F');
try{ const p=JSON.parse(localStorage.getItem('place')); if(p) run(()=>load(p)); else $('here').click(); }catch{}
