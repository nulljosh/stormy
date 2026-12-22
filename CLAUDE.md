# Stormy
v1.0.0

Forecast app, formerly Weather. iPhone and Mac (SwiftUI, `ios/`) plus the web page at `stormy.jaybulb.com`. Forecasts come from MET Norway everywhere. The apps ask directly and search cities with Apple Maps; the web page asks through `/api/forecast` and searches with OpenStreetMap. No key, nothing stored.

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
- `worker/`: `index.mjs` serves `web/` and `/api/forecast` (names the app to MET Norway, keeps answers until they expire), `met.mjs` turns their answer into what the page draws (same rules as `MetNorway.swift`), `tz.cjs` is @photostructure/tz-lookup 11.8.0 (CC0).
- Cloudflare Worker. Deploy: `npx wrangler deploy`.
- `ios/project.yml`: xcodegen spec, one target for iOS and macOS.
- `kmp/`: Kotlin Multiplatform module (JVM, iOS, macOS) with the weather codes and words, same rules as `MetNorway.swift` and `Model.swift`. No app uses it yet. Test: `cd kmp && gradle jvmTest` (needs Gradle and a JDK; no wrapper).

## Stormy Pro (Apple apps)
`ios/App/AppPro.swift` is the same file in every app; `StormyPro.swift` has this app's words, the best hours and the city comparison. `MetNorway.swift` turns their answer into the `Forecast` the screens draw. Keep `ios/UITests/Stormy.storekit` the same as App Store Connect. Money: `docs/MONEY.md`.
