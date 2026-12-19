# Stormy
v1.0.0

Forecast app, formerly Weather. iPhone and Mac (SwiftUI, `ios/`) plus the web page at `stormy.jaybulb.com`. The apps use MET Norway (forecast) and Apple Maps (city search); the web page uses Open-Meteo. No key, no backend.

Store name Stormy, ASC 6840893038 (iOS record, Mac platform not added yet).

## Still on old names on purpose
- Bundle ID `com.nulljosh.weather`, Worker name `weather`, host `weather.jaybulb.com` (keeps serving).
- Xcode project, target and scheme `Weather`, Swift types `WeatherApp`, `WeatherFX`. Display name is Stormy via `CFBundleDisplayName`.
- localStorage keys `place`, `unit`.

## Structure
- `web/index.html`: landing + app, single file. `CODES` maps WMO codes to words.
- `web/devices.css`: landing device frame (shared fleet file).
- `web/test.mjs`: self-check, kept off the deploy by `web/.assetsignore`.
- `docs/`: architecture, whitepaper, security, contributing. `brand/`: icons and tokens. `PRIVACY.md` stays at the root because the App Store privacy link points at it.
- Cloudflare Worker, static assets only. Deploy: `npx wrangler deploy`.
- `ios/project.yml`: xcodegen spec, one target for iOS and macOS.

## Stormy Pro (Apple apps)
`ios/App/AppPro.swift` is the same file in every app; `StormyPro.swift` has this app's words, the best hours and the city comparison. `MetNorway.swift` turns their answer into the `Forecast` the screens draw. Keep `ios/UITests/Stormy.storekit` the same as App Store Connect. Money: `docs/MONEY.md`.
