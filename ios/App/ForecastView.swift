import SwiftUI

private let rainBlue = Color(red: 0.45, green: 0.82, blue: 1)

struct ForecastView: View {
    @Environment(Store.self) private var store

    var body: some View {
        @Bindable var store = store
        ZStack {
            background.ignoresSafeArea()
            if let f = store.forecast, let p = store.selected {
                Dashboard(place: p, f: f)
            } else if store.selected != nil, store.error == nil {
                ProgressView().controlSize(.large).tint(.white)
            } else {
                Welcome()
            }
        }
        .foregroundStyle(.white)
        .toolbar {
            ToolbarItem {
                #if os(iOS)
                Menu {
                    Picker("Units", selection: $store.imperial) { Text("Celsius").tag(false); Text("Fahrenheit").tag(true) }
                } label: { Label("Units", systemImage: "ellipsis.circle") }
                #else
                Picker("Units", selection: $store.imperial) { Text("°C").tag(false); Text("°F").tag(true) }
                    .pickerStyle(.segmented).accessibilityLabel("Temperature unit")
                #endif
            }
            #if os(macOS)
            ToolbarItem {
                Button { Task { await store.load() } } label: { Label("Refresh", systemImage: "arrow.clockwise") }.keyboardShortcut("r")
            }
            #endif
        }
        .toolbarBackground(.hidden, for: .automatic)
    }

    private var background: some View {
        let f = store.forecast
        var code = f?.current.weather_code ?? 0, day = f?.isDay ?? true
        #if DEBUG
        if let o = ProcessInfo.processInfo.environment["WEATHER_FX"] { let p = o.split(separator: ","); code = Int(p[0]) ?? code; day = p.count > 1 ? p[1] == "1" : day }
        #endif
        return ZStack {
            LinearGradient(colors: Sky.colors(code, day: day), startPoint: .top, endPoint: .bottom)
            if f != nil { WeatherFX(code: code, day: day).transition(.opacity) }
        }
        .animation(.smooth(duration: 0.8), value: code)
        .animation(.smooth(duration: 0.8), value: day)
    }
}

struct Welcome: View {
    @Environment(Store.self) private var store
    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "cloud.sun.fill").symbolRenderingMode(.multicolor).font(.system(size: 64))
            Text("The forecast, and nothing else").font(.title2.weight(.semibold)).multilineTextAlignment(.center)
            Text("Search for a city, or use where you are.").foregroundStyle(.white.opacity(0.8))
            if let e = store.error { Text(e).font(.callout).multilineTextAlignment(.center) }
            if store.selected != nil {   // a city is picked but its forecast did not load
                Button("Try Again") { Task { await store.load() } }.buttonStyle(.bordered).tint(.white).controlSize(.large).disabled(store.loading)
            }
            Button { Task { await store.useHere() } } label: {
                Label("Use My Location", systemImage: "location.fill").padding(.horizontal, 8)
            }
            .buttonStyle(.borderedProminent).tint(.white).foregroundStyle(.black).controlSize(.large)
        }
        .padding(32)
    }
}

/// Apple Weather's card: small caps title, dark translucent fill, hairline border.
private struct Card<C: View>: View {
    let title: String, icon: String
    @ViewBuilder var content: C
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title.uppercased(), systemImage: icon).font(.caption.weight(.semibold)).foregroundStyle(.white.opacity(0.65))
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(.black.opacity(0.18), in: .rect(cornerRadius: 14))
        .background(.ultraThinMaterial, in: .rect(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(.white.opacity(0.08)))
    }
}

struct Dashboard: View {
    @Environment(Store.self) private var store
    let place: Place
    let f: Forecast
    @State private var width: CGFloat = 400

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                header
                if let e = store.error { Text(e).font(.footnote).padding(10).background(.black.opacity(0.25), in: .capsule) }
                if width >= 760 {
                    HStack(alignment: .top, spacing: 12) {
                        VStack(spacing: 12) { hourly; daily; best }
                        VStack(spacing: 12) { small }.frame(width: 250)
                    }
                } else {
                    hourly
                    daily
                    best
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible())], spacing: 12) { small }
                }
                Link("Weather data from MET Norway, CC BY 4.0", destination: URL(string: "https://api.met.no/doc/License")!)
                    .font(.caption).foregroundStyle(.white.opacity(0.7)).padding(.top, 8)
            }
            .frame(maxWidth: 1000)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 16)
            .padding(.bottom, 32)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .refreshable { await store.load() }
        .scrollIndicators(.never)
    }

    private var header: some View {
        VStack(spacing: 0) {
            if place.id == "here" { Label("MY LOCATION", systemImage: "location.fill").labelStyle(.titleAndIcon).font(.caption2.weight(.semibold)).foregroundStyle(.white.opacity(0.8)) }
            Text(place.name).font(.system(size: 34, weight: .regular)).multilineTextAlignment(.center)
            Text(store.temp(f.current.temperature_2m)).font(.system(size: 96, weight: .thin)).monospacedDigit()
            Text(Sky.label(f.current.weather_code)).font(.title3.weight(.medium))
            if let hi = f.daily.temperature_2m_max.first, let lo = f.daily.temperature_2m_min.first {
                Text("H:\(store.temp(hi))  L:\(store.temp(lo))").font(.title3.weight(.medium))
            }
        }
        .padding(.top, 20).padding(.bottom, 12)
        .shadow(color: .black.opacity(0.15), radius: 6)
        .accessibilityElement(children: .combine)
    }

    // MARK: hourly

    private var hourly: some View {
        Card(title: "Hourly forecast", icon: "clock") {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 18) {
                    ForEach(Array(f.upcoming.enumerated()), id: \.element) { n, i in
                        let when = n == 0 ? "Now" : f.date(f.hourly.time[i]).formatted(f.style().hour())
                        let wet = store.rain(f.hourly.rain[i])
                        let code = f.hourly.weather_code[i] ?? 0
                        VStack(spacing: 6) {
                            Text(when).font(.subheadline.weight(.semibold))
                            Image(systemName: Sky.symbol(code, day: f.isDayAt(f.hourly.time[i]))).symbolRenderingMode(.multicolor).font(.title2).frame(height: 28)
                            Text(wet ?? " ").font(.caption2.weight(.semibold)).foregroundStyle(rainBlue)
                            Text(store.temp(f.hourly.temperature_2m[i])).font(.headline).monospacedDigit()
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel("\(when), \(Sky.label(code)), \(store.temp(f.hourly.temperature_2m[i]))\(wet.map { ", \($0) of rain or snow" } ?? "")")
                    }
                }
                .padding(.vertical, 2)
            }
            .scrollIndicators(.never)
        }
    }

    // MARK: 10-day

    private var daily: some View {
        let lows = f.daily.temperature_2m_min.compactMap { $0 }, highs = f.daily.temperature_2m_max.compactMap { $0 }
        let lo = lows.min() ?? 0, hi = max(highs.max() ?? 1, lo + 1)
        return Card(title: "\(f.daily.time.count)-day forecast", icon: "calendar") {
            VStack(spacing: 0) {
                ForEach(Array(f.daily.time.enumerated()), id: \.offset) { i, d in
                    let dmin = f.daily.temperature_2m_min[i], dmax = f.daily.temperature_2m_max[i]
                    let wet = store.rain(f.daily.rain[i])
                    let code = f.daily.weather_code[i] ?? 0
                    Divider().overlay(.white.opacity(0.18))
                    HStack(spacing: 8) {
                        Text(i == 0 ? "Today" : f.date(d).formatted(f.style().weekday(.abbreviated))).font(.body.weight(.medium)).frame(width: 52, alignment: .leading)
                        VStack(spacing: 0) {
                            Image(systemName: Sky.symbol(code, day: true)).symbolRenderingMode(.multicolor)
                            Text(wet ?? " ").font(.caption2.weight(.semibold)).foregroundStyle(rainBlue).lineLimit(1).fixedSize()
                        }.frame(width: 48)
                        Text(store.temp(dmin)).foregroundStyle(.white.opacity(0.6)).monospacedDigit().frame(width: 38, alignment: .trailing)
                        RangeBar(lo: ((dmin ?? lo) - lo) / (hi - lo), hi: ((dmax ?? hi) - lo) / (hi - lo))
                        Text(store.temp(dmax)).monospacedDigit().frame(width: 38, alignment: .leading)
                    }
                    .padding(.vertical, 8)
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("\(i == 0 ? "Today" : f.date(d).formatted(f.style().weekday(.wide))), \(Sky.label(code)), high \(store.temp(dmax)), low \(store.temp(dmin))\(wet.map { ", \($0) of rain or snow" } ?? "")")
                }
            }
        }
    }

    private var best: some View {
        Card(title: "Best hours outside", icon: "figure.run") { BestHours(f: f) }
    }

    // MARK: small cards

    @ViewBuilder private var small: some View {
        wind
        moon
        uv
        sun
        feels
        humidity
    }

    private var wind: some View {
        let dir = f.current.wind_direction_10m ?? 0
        return Card(title: "Wind", icon: "wind") {
            ZStack {
                Circle().strokeBorder(.white.opacity(0.25), lineWidth: 1)
                ForEach(0..<36) { k in
                    Capsule().fill(.white.opacity(k % 9 == 0 ? 0 : 0.35)).frame(width: 1, height: 5)
                        .offset(y: -57).rotationEffect(.degrees(Double(k) * 10))
                }
                CompassLetters()
                VStack(spacing: 0) {
                    Text(store.wind(f.current.wind_speed_10m).split(separator: " ").first.map(String.init) ?? "").font(.title2.weight(.semibold))
                    Text(store.imperial ? "mph" : "km/h").font(.caption2)
                }
                WindArrow().rotationEffect(.degrees(dir))
            }
            .frame(width: 124, height: 124).frame(maxWidth: .infinity)
            if let g = f.current.wind_gusts_10m { Text("Gusts: \(store.wind(g)) \(compass(dir))").font(.caption) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Wind \(store.wind(f.current.wind_speed_10m)) from \(compass(dir))\(f.current.wind_gusts_10m.map { ", gusts \(store.wind($0))" } ?? "")")
    }

    private var moon: some View {
        let d = f.date(f.current.time)
        return Card(title: "Moon", icon: "moonphase.waxing.gibbous") {
            Image(systemName: Moon.symbol(d)).symbolRenderingMode(.hierarchical).font(.system(size: 56)).frame(maxWidth: .infinity)
            Text(Moon.name(d)).font(.subheadline.weight(.medium))
            Text("\(Moon.lit(d))% lit").font(.caption)
        }
        .accessibilityElement(children: .combine)
    }

    /// Left out when there is no reading, like the web page: a made-up 0 would say "Low".
    @ViewBuilder private var uv: some View {
        if let v = f.daily.uv_index_max.first.flatMap({ $0 }) {
            Card(title: "UV index", icon: "sun.max.fill") {
                Text(String(Int(v.rounded()))).font(.largeTitle.weight(.light))
                Text(uvLabel(v)).font(.subheadline.weight(.medium))
            }
            .accessibilityElement(children: .combine)
        }
    }

    @ViewBuilder private var sun: some View {
        if let r = f.daily.sunrise.first.flatMap({ $0 }), let s = f.daily.sunset.first.flatMap({ $0 }) {
            Card(title: "Sunrise", icon: "sunrise.fill") {
                Text(f.date(r).formatted(f.style().hour().minute())).font(.title.weight(.light))
                Text("Sunset: \(f.date(s).formatted(f.style().hour().minute()))").font(.caption)
            }
            .accessibilityElement(children: .combine)
        }
    }

    private var feels: some View {
        let diff = f.current.apparent_temperature - f.current.temperature_2m
        return Card(title: "Feels like", icon: "thermometer.medium") {
            Text(store.temp(f.current.apparent_temperature)).font(.largeTitle.weight(.light))
            Text(abs(diff) < 1.5 ? "Similar to the actual temperature." : diff > 0 ? "Warmer than the actual temperature." : "Colder than the actual temperature.").font(.caption)
        }
        .accessibilityElement(children: .combine)
    }

    private var humidity: some View {
        let h = f.current.relative_humidity_2m
        return Card(title: "Humidity", icon: "humidity.fill") {
            Text("\(h)%").font(.largeTitle.weight(.light))
            Text(h > 70 ? "Muggy." : h < 30 ? "Dry air." : "Comfortable.").font(.caption)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct CompassLetters: View {
    var body: some View {
        ZStack {
            Text("N").offset(y: -46); Text("S").offset(y: 46); Text("E").offset(x: 46); Text("W").offset(x: -46)
        }
        .font(.system(size: 10, weight: .semibold)).foregroundStyle(.white.opacity(0.75))
    }
}

/// Dot on the side the wind comes from, arrow head on the side it blows to.
private struct WindArrow: View {
    var body: some View {
        VStack(spacing: 0) {
            Circle().fill(.white).frame(width: 7, height: 7)
            Rectangle().fill(.white).frame(width: 1.5, height: 36)
            Spacer(minLength: 0)
            Rectangle().fill(.white).frame(width: 1.5, height: 36)
            Image(systemName: "arrowtriangle.down.fill").font(.system(size: 9))
        }
        .frame(height: 104)
    }
}

private struct RangeBar: View {
    let lo: Double, hi: Double
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.2))
                Capsule().fill(LinearGradient(colors: [Color(red: 0.45, green: 0.85, blue: 0.95), Color(red: 1, green: 0.8, blue: 0.3)], startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(6, g.size.width * (hi - lo))).offset(x: g.size.width * lo)
            }
        }
        .frame(height: 5)
        .accessibilityHidden(true)
    }
}

extension Forecast {
    /// Day/night for an hourly icon, from today's sun times like the web page; 6:00 to 20:00 without them.
    func isDayAt(_ s: String) -> Bool {
        guard let rise = daily.sunrise.first.flatMap({ $0 }), let set = daily.sunset.first.flatMap({ $0 }) else { return isWaking(s) }
        return MetNorway.daylight(s.suffix(5), rise.suffix(5), set.suffix(5))
    }

    /// 6:00 to 20:00 in the place's zone.
    func isWaking(_ s: String) -> Bool {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = tz
        let h = cal.component(.hour, from: date(s))
        return h >= 6 && h < 20
    }
}
