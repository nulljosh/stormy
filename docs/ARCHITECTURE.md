# Architecture

Stormy is a weather forecast. Enter a city or allow location access, see the current temperature and week ahead. No account, no ads, no app to install. One static page.

## How it runs

`web/index.html` uses the browser's Geolocation API (if permitted) or accepts city search via form input. OpenStreetMap turns a city into coordinates, and `/api/forecast` on our Worker turns coordinates into a forecast from MET Norway. Results display as current conditions, the next 24 hours, ten days and a few cards. The Worker keeps an answer until MET Norway says it expires, at most an hour.

| File | What it owns |
|---|---|
| `web/index.html` | Sole page. Geolocation permission prompt (on load if not denied), city search form, current weather display, ten-day forecast. Inline CSS. |
| `web/app.js` | City search, the request to `/api/forecast`, and drawing the answer. |
| `worker/index.mjs` | Serves the page and `/api/forecast`. |
| `worker/met.mjs` | MET Norway's answer as the shape the page draws. |
| `worker/tz.cjs` | Time zone for a coordinate, offline (@photostructure/tz-lookup, CC0). |
| `web/devices.css` | Responsive design styling. |
| `web/test.mjs` | Checks for the forecast shape, the Worker and the weather code table. |
| `wrangler.toml` | Cloudflare Worker deployment config. |
| `ios/App/MetNorway.swift` | The apps' forecast: asks MET Norway and turns the answer into `Forecast`. |
| `ios/App/StormyPro.swift` | What Stormy Pro sells: best hours and the city comparison. |
| `ios/App/AppPro.swift` | The App Store side of Pro: plans, buying, restore. The same file in every Jaybulb app. |
