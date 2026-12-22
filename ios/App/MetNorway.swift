import Foundation

/// Forecasts from the Norwegian Meteorological Institute: worldwide, no key, CC BY 4.0, paid apps allowed.
/// Their rules: name the app in User-Agent, at most 4 decimals, keep answers until they expire (URLSession does).
struct MetNorway: Decodable {
    struct Properties: Decodable { let timeseries: [Entry] }
    struct Entry: Decodable { let time: String; let data: Parts }
    struct Parts: Decodable {
        let instant: Instant
        let next_1_hours: Next?, next_6_hours: Next?, next_12_hours: Next?
    }
    struct Instant: Decodable { let details: Details }
    struct Details: Decodable {
        let air_temperature: Double?, apparent_air_temperature: Double?, relative_humidity: Double?
        let wind_speed: Double?, wind_speed_of_gust: Double?, wind_from_direction: Double?, ultraviolet_index_clear_sky: Double?
    }
    struct Next: Decodable {
        struct Summary: Decodable { let symbol_code: String? }
        struct Amounts: Decodable { let precipitation_amount: Double?, air_temperature_max: Double?, air_temperature_min: Double? }
        let summary: Summary?, details: Amounts?
    }
    let properties: Properties

    struct Sun: Decodable {
        struct Moment: Decodable { let time: String? }
        struct Properties: Decodable { let sunrise: Moment?, sunset: Moment? }
        let properties: Properties
    }

    static func get(_ path: String, _ query: [String: String]) async throws -> Data {
        var c = URLComponents(string: "https://api.met.no/weatherapi/\(path)")!
        c.percentEncodedQueryItems = query.sorted { $0.key < $1.key }.map { .init(name: $0.key, value: $0.value.replacingOccurrences(of: "+", with: "%2B")) }
        var r = URLRequest(url: c.url!)
        r.setValue("Stormy/1.0 stormy.jaybulb.com", forHTTPHeaderField: "User-Agent")
        let (d, res) = try await URLSession.shared.data(for: r)
        guard (res as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return d
    }

    /// Their picture names ("lightrainshowers_day") as the WMO numbers the sky is drawn from.
    static func code(_ symbol: String?) -> Int? {
        guard let name = symbol?.split(separator: "_").first.map(String.init) else { return nil }
        if name.contains("thunder") { return 95 }
        let heavy = name.hasPrefix("heavy"), light = name.hasPrefix("light")
        if name.contains("sleet") { return light ? 68 : 69 }
        if name.contains("snowshowers") { return light ? 85 : 86 }
        if name.contains("snow") { return light ? 71 : heavy ? 75 : 73 }
        if name.contains("rainshowers") { return light ? 80 : heavy ? 82 : 81 }
        if name.contains("rain") { return light ? 61 : heavy ? 65 : 63 }
        return ["clearsky": 0, "fair": 1, "partlycloudy": 2, "cloudy": 3, "fog": 45][name]
    }

    /// Clock times ("08:03"). In a northern summer the sun can set after midnight, before it rises on the clock.
    static func daylight(_ clock: Substring, _ rise: Substring, _ set: Substring) -> Bool {
        set < rise ? clock >= rise || clock < set : clock >= rise && clock < set
    }

    private struct Slot { let date: Date, stamp: String, part: Parts }

    /// The shape the app draws, in the place's own time.
    func forecast(tz: TimeZone, sun: Sun? = nil) -> Forecast? {
        let utc = ISO8601DateFormatter()
        var cal = Calendar(identifier: .gregorian); cal.timeZone = tz
        let local = DateFormatter()
        local.locale = Locale(identifier: "en_US_POSIX"); local.timeZone = tz; local.dateFormat = "yyyy-MM-dd'T'HH:mm"
        let all = properties.timeseries.compactMap { e in utc.date(from: e.time).map { Slot(date: $0, stamp: local.string(from: $0), part: e.data) } }
        guard let first = all.first, let temp = first.part.instant.details.air_temperature else { return nil }
        let now = first.part.instant.details

        // Sun times come as "2026-12-18T08:03-08:00", already local.
        let rise = sun?.properties.sunrise?.time.map { String($0.prefix(16)) }, set = sun?.properties.sunset?.time.map { String($0.prefix(16)) }
        let clock = first.stamp.suffix(5)
        let day = if let rise, let set { Self.daylight(clock, rise.suffix(5), set.suffix(5)) } else { (6..<20).contains(cal.component(.hour, from: first.date)) }

        let hours = all.filter { $0.part.next_1_hours != nil }
        let days = Dictionary(grouping: all) { String($0.stamp.prefix(10)) }.sorted { $0.key < $1.key }
            .filter { $0.value.last.map { cal.component(.hour, from: $0.date) >= 12 } ?? false }   // not a last day that stops at dawn
            .prefix(10)
        func kmh(_ ms: Double?) -> Double? { ms.map { $0 * 3.6 } }

        return Forecast(
            utc_offset_seconds: tz.secondsFromGMT(for: first.date),
            current: .init(time: first.stamp, temperature_2m: temp, apparent_temperature: now.apparent_air_temperature ?? temp,
                           relative_humidity_2m: Int((now.relative_humidity ?? 0).rounded()), wind_speed_10m: kmh(now.wind_speed) ?? 0,
                           weather_code: Self.code(first.part.next_1_hours?.summary?.symbol_code ?? first.part.next_6_hours?.summary?.symbol_code) ?? 3,
                           is_day: day ? 1 : 0, wind_direction_10m: now.wind_from_direction, wind_gusts_10m: kmh(now.wind_speed_of_gust)),
            hourly: .init(time: hours.map(\.stamp), temperature_2m: hours.map(\.part.instant.details.air_temperature),
                          weather_code: hours.map { Self.code($0.part.next_1_hours?.summary?.symbol_code) },
                          rain: hours.map { $0.part.next_1_hours?.details?.precipitation_amount },
                          feels: hours.map(\.part.instant.details.apparent_air_temperature), wind: hours.map { kmh($0.part.instant.details.wind_speed) },
                          uv: hours.map(\.part.instant.details.ultraviolet_index_clear_sky)),
            daily: .init(time: days.map(\.key),
                         weather_code: days.map { d in
                             // The stretch that starts nearest 7 in the morning speaks for the day.
                             let e = d.value.min { abs(cal.component(.hour, from: $0.date) - 7) < abs(cal.component(.hour, from: $1.date) - 7) }
                             return Self.code(e?.part.next_12_hours?.summary?.symbol_code ?? e?.part.next_6_hours?.summary?.symbol_code ?? e?.part.next_1_hours?.summary?.symbol_code)
                         },
                         temperature_2m_max: days.map { d in d.value.flatMap { [$0.part.instant.details.air_temperature, $0.part.next_1_hours == nil ? $0.part.next_6_hours?.details?.air_temperature_max : nil] }.compactMap { $0 }.max() },
                         temperature_2m_min: days.map { d in d.value.flatMap { [$0.part.instant.details.air_temperature, $0.part.next_1_hours == nil ? $0.part.next_6_hours?.details?.air_temperature_min : nil] }.compactMap { $0 }.min() },
                         sunrise: [rise], sunset: [set],
                         uv_index_max: days.map { d in d.value.compactMap(\.part.instant.details.ultraviolet_index_clear_sky).max() },
                         rain: days.map { d in d.value.map { ($0.part.next_1_hours ?? $0.part.next_6_hours)?.details?.precipitation_amount ?? 0 }.reduce(0, +) }))
    }
}
