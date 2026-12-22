// MET Norway's answer as the shape the page draws. The same rules as ios/App/MetNorway.swift; keep them alike.
const NAMES = { clearsky: 0, fair: 1, partlycloudy: 2, cloudy: 3, fog: 45 }

// Their picture names ("lightrainshowers_day") as the WMO numbers the sky is drawn from.
export function code(symbol) {
  if (!symbol) return null
  const name = symbol.split('_')[0], heavy = name.startsWith('heavy'), light = name.startsWith('light')
  if (name.includes('thunder')) return 95
  if (name.includes('sleet')) return light ? 68 : 69
  if (name.includes('snowshowers')) return light ? 85 : 86
  if (name.includes('snow')) return light ? 71 : heavy ? 75 : 73
  if (name.includes('rainshowers')) return light ? 80 : heavy ? 82 : 81
  if (name.includes('rain')) return light ? 61 : heavy ? 65 : 63
  return NAMES[name] ?? null
}

// "2026-12-18T08:00" on the clock of the place, and that clock's offset as "-08:00".
export function local(date, tz) {
  const p = Object.fromEntries(new Intl.DateTimeFormat('en-GB', { timeZone: tz, year: 'numeric', month: '2-digit', day: '2-digit', hour: '2-digit', minute: '2-digit', hourCycle: 'h23' })
    .formatToParts(date).map(x => [x.type, x.value]))
  return `${p.year}-${p.month}-${p.day}T${p.hour}:${p.minute}`
}
export function offset(date, tz) {
  const m = Math.round((Date.parse(local(date, tz) + 'Z') - Math.floor(date / 6e4) * 6e4) / 6e4), a = Math.abs(m)
  return `${m < 0 ? '-' : '+'}${String(Math.floor(a / 60)).padStart(2, '0')}:${String(a % 60).padStart(2, '0')}`
}

// Clock times ("08:03"). In a northern summer the sun can set after midnight, before it rises on the clock.
const daylight = (clock, rise, set) => set < rise ? clock >= rise || clock < set : clock >= rise && clock < set
const kmh = ms => Number.isFinite(ms) ? ms * 3.6 : null
const nums = xs => xs.filter(Number.isFinite)
const most = xs => nums(xs).length ? Math.max(...nums(xs)) : null
const least = xs => nums(xs).length ? Math.min(...nums(xs)) : null

export function forecast(met, tz, sun) {
  const all = met.properties.timeseries.map(e => ({ stamp: local(Date.parse(e.time), tz), now: e.data.instant.details, h1: e.data.next_1_hours, h6: e.data.next_6_hours, h12: e.data.next_12_hours }))
  const first = all[0], now = first?.now
  if (!Number.isFinite(now?.air_temperature)) throw new Error('no forecast for this place')
  // Sun times come as "2026-12-18T08:03-08:00", already local.
  const rise = sun?.properties?.sunrise?.time?.slice(0, 16) ?? null, set = sun?.properties?.sunset?.time?.slice(0, 16) ?? null
  const clock = first.stamp.slice(11), hour = s => +s.slice(11, 13)
  const day = rise && set ? daylight(clock, rise.slice(11), set.slice(11)) : hour(first.stamp) >= 6 && hour(first.stamp) < 20
  const hours = all.filter(s => s.h1)
  const groups = new Map()
  for (const s of all) { const k = s.stamp.slice(0, 10); groups.set(k, [...(groups.get(k) ?? []), s]) }
  const days = [...groups].filter(([, v]) => hour(v.at(-1).stamp) >= 12).slice(0, 10) // not a last day that stops at dawn
  return {
    current: {
      time: first.stamp, is_day: day ? 1 : 0, temperature_2m: now.air_temperature, apparent_temperature: now.apparent_air_temperature ?? now.air_temperature,
      relative_humidity_2m: Math.round(now.relative_humidity ?? 0), weather_code: code(first.h1?.summary?.symbol_code ?? first.h6?.summary?.symbol_code) ?? 3,
      wind_speed_10m: kmh(now.wind_speed) ?? 0, wind_direction_10m: now.wind_from_direction ?? null, wind_gusts_10m: kmh(now.wind_speed_of_gust),
    },
    hourly: { time: hours.map(s => s.stamp), temperature_2m: hours.map(s => s.now.air_temperature ?? null), weather_code: hours.map(s => code(s.h1.summary?.symbol_code)), rain: hours.map(s => s.h1.details?.precipitation_amount ?? null) },
    daily: {
      time: days.map(([k]) => k),
      weather_code: days.map(([, v]) => { // the stretch that starts nearest 7 in the morning speaks for the day
        const e = v.reduce((a, b) => Math.abs(hour(b.stamp) - 7) < Math.abs(hour(a.stamp) - 7) ? b : a)
        return code((e.h12 ?? e.h6 ?? e.h1)?.summary?.symbol_code)
      }),
      temperature_2m_max: days.map(([, v]) => most(v.flatMap(s => [s.now.air_temperature, s.h1 ? null : s.h6?.details?.air_temperature_max]))),
      temperature_2m_min: days.map(([, v]) => least(v.flatMap(s => [s.now.air_temperature, s.h1 ? null : s.h6?.details?.air_temperature_min]))),
      rain: days.map(([, v]) => v.reduce((n, s) => n + ((s.h1 ?? s.h6)?.details?.precipitation_amount ?? 0), 0)),
      uv_index_max: days.map(([, v]) => most(v.map(s => s.now.ultraviolet_index_clear_sky))),
      sunrise: [rise], sunset: [set],
    },
  }
}
