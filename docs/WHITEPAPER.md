# Stormy Technical Whitepaper

**v1.0.0** | September 2026

Every weather app buries the number you actually want under ads, hourly
gauges, and a forecast for a city you're not in. Stormy exists to answer
one question fast: what's it like outside, right now, here. Type a city or
share your location, read the forecast.
Live at [weather.heyitsmejosh.com](https://weather.heyitsmejosh.com).

## The mechanic

Two requests. The first asks OpenStreetMap to turn a city name into
coordinates. The second sends those coordinates, rounded to about a kilometre,
to a small Cloudflare Worker, which asks MET Norway for the forecast and the
sun times and answers in the clock of the place. MET Norway needs no key, but
it does ask that apps name themselves and keep an answer until it expires. A
browser cannot do the first, so the Worker does both.

MET Norway names its weather with words like "lightrainshowers". Those become
WMO numbers, the same ones the sky and icons are drawn from in the apps.

WMO weather codes come back as integers. A small table maps them to plain
words. Temperatures arrive in Celsius and are converted on render if the
visitor picked Fahrenheit.

The last place and the unit are kept in localStorage, so a return visit
loads without asking, because the whole point is speed and a repeat visitor
shouldn't re-type a city they already gave once. First visit with nothing
stored asks for geolocation.

## Design

One column. The current temperature is the biggest thing on the page,
because it's the one number a visitor came for. Dark by default, light on
`prefers-color-scheme: light`. No icons, no imagery; an icon takes longer to
read than the word it's standing in for.

## Security / Privacy

No accounts. Rounded coordinates go through the Worker to MET Norway and
nowhere else; the forecast is kept for up to an hour and requests are not
logged. Nothing else is stored beyond the browser's own localStorage.

## License

MIT 2026, Joshua Trommel
