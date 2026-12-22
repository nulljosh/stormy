import SwiftUI

extension ProPlan {
    /// Pro was there from the first version on the App Store, so nobody had the app before it.
    static let app = ProPlan(
        name: "Stormy Pro", base: "com.nulljosh.weather.pro", firstVersion: "1.0", firstBuild: "1",
        symbol: "cloud.sun.fill",
        points: [("The best hours for a run, a ride, a picnic and more", "figure.run"),
                 ("Compare all your cities side by side", "rectangle.split.3x1")],
        alwaysFree: "The whole forecast stays free, in as many cities as you like.",
        privacy: URL(string: "https://stormy.jaybulb.com/privacy")!)
}

/// What someone wants to do outside, and the weather it likes.
enum Outing: String, CaseIterable, Identifiable {
    case run = "Run", ride = "Bike ride", walk = "Walk", picnic = "Picnic", laundry = "Dry laundry outside"
    var id: Self { self }
    var symbol: String { switch self { case .run: "figure.run"; case .ride: "bicycle"; case .walk: "figure.walk"; case .picnic: "basket"; case .laundry: "tshirt" } }
    /// Feels-like range that suits it, in Celsius.
    var ideal: ClosedRange<Double> { switch self { case .run: 5...17; case .ride: 12...25; case .walk: 8...25; case .picnic: 18...27; case .laundry: 14...35 } }
    /// The wind it puts up with, in km/h.
    var wind: Double { switch self { case .run: 25; case .ride: 18; case .walk: 30; case .picnic: 15; case .laundry: 35 } }

    /// 100 is perfect. Rain costs the most, then the temperature, then wind and strong sun.
    func score(feels: Double, rain: Double, wind w: Double, uv: Double) -> Int {
        let off = max(ideal.lowerBound - feels, feels - ideal.upperBound, 0)
        let s = 100 - off * 5 - min(rain * 60, 70) - max(w - wind, 0) * 2 - max(uv - 7, 0) * 6
        return Int(min(max(s, 0), 100).rounded())
    }

    static func word(_ score: Int) -> String { score >= 80 ? "Great" : score >= 60 ? "Good" : score >= 35 ? "Fair" : "Poor" }
}

struct BestHour: Identifiable {
    let start: String, score: Int, temp: Double?, rain: Double, code: Int
    var id: String { start }
}

extension Forecast {
    /// The best two hours in a row of each day, between 6:00 and 20:00, for as long as there is an hourly forecast.
    func best(_ outing: Outing) -> [BestHour] {
        guard let feels = hourly.feels, let wind = hourly.wind else { return [] }
        func score(_ i: Int) -> Int { outing.score(feels: feels[i] ?? hourly.temperature_2m[i] ?? 0, rain: hourly.rain[i] ?? 0, wind: wind[i] ?? 0, uv: hourly.uv?[i] ?? 0) }
        let pairs = hourly.time.indices.dropLast().filter { isWaking(hourly.time[$0]) && isWaking(hourly.time[$0 + 1]) }
        return Dictionary(grouping: pairs) { hourly.time[$0].prefix(10) }.values.compactMap { day in
            day.sorted().max { min(score($0), score($0 + 1)) < min(score($1), score($1 + 1)) }
        }
        .map { i in BestHour(start: hourly.time[i], score: min(score(i), score(i + 1)), temp: hourly.temperature_2m[i], rain: (hourly.rain[i] ?? 0) + (hourly.rain[i + 1] ?? 0), code: hourly.weather_code[i] ?? 3) }
        .sorted { $0.start < $1.start }
    }
}

/// In the forecast: when to go, for what you picked.
struct BestHours: View {
    @Environment(Store.self) private var store
    @ObservedObject private var pro = ProStore.shared
    @AppStorage("outing") private var outing = Outing.run
    let f: Forecast

    var body: some View {
        if pro.isPro {
            Menu {
                Picker("Outing", selection: $outing) { ForEach(Outing.allCases) { Label($0.rawValue, systemImage: $0.symbol).tag($0) } }
            } label: {
                HStack(spacing: 6) { Image(systemName: outing.symbol); Text(outing.rawValue); Image(systemName: "chevron.up.chevron.down").font(.caption) }.font(.body.weight(.medium))
            }
            .buttonStyle(.plain)
            ForEach(f.best(outing)) { b in
                Divider().overlay(.white.opacity(0.18))
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(f.date(b.start).formatted(f.style().weekday(.wide))).font(.body.weight(.medium))
                        Text("\(hour(b.start)) to \(hour(b.start, plus: 2))").font(.subheadline).foregroundStyle(.white.opacity(0.75))
                    }
                    Spacer()
                    Image(systemName: Sky.symbol(b.code, day: true)).symbolRenderingMode(.multicolor)
                    Text(store.temp(b.temp)).monospacedDigit().frame(width: 40, alignment: .trailing)
                    Text(Outing.word(b.score)).font(.subheadline.weight(.semibold)).frame(width: 48, alignment: .trailing)
                }
                .accessibilityElement(children: .combine)
            }
        } else {
            Text("When to go for a run, a ride or a picnic, today and the next two days.").font(.subheadline)
            Button { Task { _ = await pro.allows() } } label: { Label("Show the best hours", systemImage: "lock").font(.subheadline.weight(.semibold)) }
                .buttonStyle(.bordered).buttonBorderShape(.capsule).tint(.white)
        }
    }

    private func hour(_ s: String, plus: Double = 0) -> String { f.date(s).addingTimeInterval(plus * 3600).formatted(f.style().hour()) }
}

/// Every saved city in its own column.
struct CompareCities: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss

    private var rows: [(String, (Forecast) -> String)] {
        [("Now", { store.temp($0.current.temperature_2m) }),
         ("Sky", { Sky.label($0.current.weather_code) }),
         ("Feels like", { store.temp($0.current.apparent_temperature) }),
         ("Today", { range($0, 0) }),
         ("Tomorrow", { range($0, 1) }),
         ("Rain tomorrow", { f in f.daily.rain.indices.contains(1) ? store.rain(f.daily.rain[1]) ?? "None" : "–" }),
         ("Warmest day", { f in
             guard let i = f.daily.temperature_2m_max.indices.max(by: { (f.daily.temperature_2m_max[$0] ?? -99) < (f.daily.temperature_2m_max[$1] ?? -99) }) else { return "–" }
             return "\(f.date(f.daily.time[i]).formatted(f.style().weekday(.abbreviated))) \(store.temp(f.daily.temperature_2m_max[i]))"
         }),
         ("Wind", { store.wind($0.current.wind_speed_10m) })]
    }

    private func range(_ f: Forecast, _ i: Int) -> String {
        guard f.daily.time.indices.contains(i) else { return "–" }
        return "\(store.temp(f.daily.temperature_2m_max[i])) / \(store.temp(f.daily.temperature_2m_min[i]))"
    }

    var body: some View {
        NavigationStack {
            ScrollView([.horizontal, .vertical]) {
                Grid(alignment: .topLeading, horizontalSpacing: 20, verticalSpacing: 14) {
                    GridRow {
                        Text("")
                        ForEach(store.places) { Text($0.name).font(.headline).frame(width: 120, alignment: .leading) }
                    }
                    ForEach(rows, id: \.0) { name, value in
                        Divider().gridCellUnsizedAxes(.horizontal)
                        GridRow {
                            Text(name).font(.subheadline).foregroundStyle(.secondary)
                            ForEach(store.places) { p in
                                Text(store.forecasts[p.id].map(value) ?? "…").font(.subheadline.weight(.medium)).frame(width: 120, alignment: .leading)
                            }
                        }
                    }
                }
                .padding(20)
            }
            .navigationTitle("Compare cities")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } } }
            .task { await store.loadAll() }
        }
        #if os(macOS)
        .frame(minWidth: 560, minHeight: 440)
        #endif
    }
}
