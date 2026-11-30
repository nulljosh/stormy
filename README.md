<img src="brand/icon.svg" width="80" style="border-radius:18px">

![version](https://img.shields.io/badge/version-v1.0.0-blue) ![license](https://img.shields.io/badge/license-MIT-green) [![GitHub](https://img.shields.io/badge/GitHub-nulljosh%2Fstormy-black?logo=github)](https://github.com/nulljosh/stormy)

The forecast, and nothing else. Formerly Weather.

Type a city or use your location. You get the temperature now, what it feels like, and the week ahead, under a sky that moves with the weather. No account, no ads.

**[stormy.jaybulb.com →](https://stormy.jaybulb.com)**

<img src="docs/progress.svg" width="460">

## Features

- **Any city.** Search by name, or one tap for where you are. Save as many as you like.
- **Live sky.** Clouds, rain, snow, fog, lightning, sun and moon, drawn for the weather right now.
- **The whole day.** Hourly forecast, ten days ahead, wind, UV, sunrise and sunset, humidity, air quality and the moon.
- **Celsius or Fahrenheit.** Your pick is remembered.

## Platforms

| | |
|---|---|
| iPhone and Mac | `ios/`, one SwiftUI app (App Store name Stormy) |
| Web | `web/`, deployed to Cloudflare Workers |

## Running locally

```bash
npx wrangler dev                       # web
cd ios && xcodegen generate && open Weather.xcodeproj   # iPhone and Mac
```

## Deploying

```bash
npx wrangler deploy
```

## Architecture

<img src="docs/architecture.svg" width="600">
