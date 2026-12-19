// Serves web/, and /api/forecast?lat=&lon=. A browser cannot name the app in its User-Agent, which MET Norway asks for,
// and they ask that answers are kept until they expire. This does both. Their data is CC BY 4.0: keep the credit line.
import tz from './tz.cjs'
import { forecast, local, offset } from './met.mjs'

const UA = 'Stormy/1.0 stormy.jaybulb.com'
const MET = 'https://api.met.no/weatherapi'
const json = (body, status = 200, headers = {}) => Response.json(body, { status, headers })

async function weather(url, ctx) {
  // '' and null both turn into 0, a real place in the sea, so ask for the text first
  const [lat, lon] = ['lat', 'lon'].map(k => url.searchParams.get(k) ? Number(url.searchParams.get(k)) : NaN)
  if (!(Math.abs(lat) <= 90 && Math.abs(lon) <= 180)) return json({ error: 'lat and lon are needed' }, 400)
  const at = `lat=${lat.toFixed(2)}&lon=${lon.toFixed(2)}` // about a kilometre, so neighbours share an answer
  const cache = globalThis.caches?.default, key = `${url.origin}/api/forecast?${at}`
  const hit = await cache?.match(key)
  if (hit) return hit
  const zone = tz(+lat.toFixed(2), +lon.toFixed(2)), now = Date.now()
  const get = path => fetch(`${MET}/${path}`, { headers: { 'User-Agent': UA } })
  const [met, sun] = await Promise.all([
    get(`locationforecast/2.0/complete?${at}`),
    get(`sunrise/3.0/sun?${at}&date=${local(now, zone).slice(0, 10)}&offset=${encodeURIComponent(offset(now, zone))}`).then(r => r.ok ? r.json() : null).catch(() => null),
  ])
  if (!met.ok) return json({ error: 'The forecast service is not answering. Try again in a minute.' }, 502)
  const left = Math.round((Date.parse(met.headers.get('expires')) - now) / 1000)
  const res = json(forecast(await met.json(), zone, sun), 200, { 'Cache-Control': `public, max-age=${Math.min(3600, Math.max(60, left || 0))}` })
  if (cache) ctx.waitUntil(cache.put(key, res.clone()))
  return res
}

export default {
  async fetch(request, env, ctx) {
    const url = new URL(request.url)
    if (url.pathname !== '/api/forecast') return env.ASSETS.fetch(request)
    if (request.method !== 'GET') return json({ error: 'GET only' }, 405)
    try { return await weather(url, ctx) } catch { return json({ error: 'The forecast could not be read. Try again in a minute.' }, 502) }
  },
}
