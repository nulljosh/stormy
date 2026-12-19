import Foundation
import SwiftUI

struct Place: Codable, Identifiable, Hashable {
    var id: String
    var name: String
    var detail: String
    var lat: Double
    var lon: Double
    var tz: String? = nil   // nil: the same as this device
    var zone: TimeZone { tz.flatMap { TimeZone(identifier: $0) } ?? .current }
}

struct Forecast: Codable {
    struct Current: Codable {
        let time: String
        let temperature_2m: Double
        let apparent_temperature: Double
        let relative_humidity_2m: Int
        let wind_speed_10m: Double
        let weather_code: Int
        let is_day: Int
        let wind_direction_10m: Double?
        let wind_gusts_10m: Double?
    }
    struct Hourly: Codable {
        let time: [String]
        let temperature_2m: [Double?]
        let weather_code: [Int?]
        let rain: [Double?]      // mm in the hour
        var feels: [Double?]? = nil
        var wind: [Double?]? = nil   // km/h
        var uv: [Double?]? = nil
    }
    struct Daily: Codable {
        let time: [String]
        let weather_code: [Int?]
        let temperature_2m_max: [Double?]
        let temperature_2m_min: [Double?]
        let sunrise: [String?]
        let sunset: [String?]
        let uv_index_max: [Double?]
        let rain: [Double]       // mm in the day
    }
    let utc_offset_seconds: Int
    let current: Current
    let hourly: Hourly
    let daily: Daily

    var tz: TimeZone { TimeZone(secondsFromGMT: utc_offset_seconds) ?? .current }
    var isDay: Bool { current.is_day != 0 }

    /// Local times ("2026-11-29T14:00") are in the place's own zone.
    func date(_ s: String) -> Date {
        let n = s.split(whereSeparator: { "-T:".contains($0) }).compactMap { Int($0) }
        guard n.count >= 3 else { return .now }
        var c = DateComponents()
        c.year = n[0]; c.month = n[1]; c.day = n[2]
        c.hour = n.count > 3 ? n[3] : 12; c.minute = n.count > 4 ? n[4] : 0
        var cal = Calendar(identifier: .gregorian); cal.timeZone = tz
        return cal.date(from: c) ?? .now
    }
    func style() -> Date.FormatStyle { Date.FormatStyle(date: .omitted, time: .omitted, timeZone: tz) }

    /// The next 24 hours, starting at the current one.
    var upcoming: [Int] {
        let now = current.time.prefix(13)
        let start = hourly.time.firstIndex { $0.prefix(13) == now } ?? 0
        return Array(start..<min(start + 24, hourly.time.count))
    }
}

enum Sky {
    static func label(_ c: Int) -> String {
        switch c {
        case 0: "Clear"
        case 1: "Mostly clear"
        case 2: "Partly cloudy"
        case 3: "Overcast"
        case 45, 48: "Fog"
        case 51: "Light drizzle"
        case 53: "Drizzle"
        case 55: "Heavy drizzle"
        case 56, 57: "Freezing drizzle"
        case 61: "Light rain"
        case 63: "Rain"
        case 65: "Heavy rain"
        case 66, 67: "Freezing rain"
        case 68: "Light sleet"
        case 69: "Sleet"
        case 71: "Light snow"
        case 73: "Snow"
        case 75: "Heavy snow"
        case 77: "Snow grains"
        case 80, 81: "Showers"
        case 82: "Heavy showers"
        case 85, 86: "Snow showers"
        case 95: "Thunderstorm"
        case 96, 99: "Thunderstorm, hail"
        default: "Unknown"
        }
    }

    static func symbol(_ c: Int, day: Bool) -> String {
        switch c {
        case 0: day ? "sun.max.fill" : "moon.stars.fill"
        case 1, 2: day ? "cloud.sun.fill" : "cloud.moon.fill"
        case 3: "cloud.fill"
        case 45, 48: "cloud.fog.fill"
        case 51...57: "cloud.drizzle.fill"
        case 66...69: "cloud.sleet.fill"
        case 65, 82: "cloud.heavyrain.fill"
        case 61...64, 80, 81: "cloud.rain.fill"
        case 71...77, 85, 86: "cloud.snow.fill"
        case 95: "cloud.bolt.fill"
        case 96, 99: "cloud.bolt.rain.fill"
        default: "questionmark.circle"
        }
    }

    /// Dark enough that white text holds contrast.
    static func colors(_ c: Int, day: Bool) -> [Color] {
        func hex(_ v: UInt32) -> Color { Color(red: Double(v >> 16 & 255) / 255, green: Double(v >> 8 & 255) / 255, blue: Double(v & 255) / 255) }
        switch c {
        case 95, 96, 99: return [hex(0x1B2030), hex(0x3A4156)]
        case 51...69, 80...82: return day ? [hex(0x2B3A4F), hex(0x4A5C74)] : [hex(0x131B2A), hex(0x2A3A50)]
        case 71...77, 85, 86: return day ? [hex(0x465A78), hex(0x6A7E9C)] : [hex(0x1B2740), hex(0x3D5070)]
        case 45, 48, 3: return day ? [hex(0x4A5A6E), hex(0x6B7C90)] : [hex(0x182030), hex(0x2F3C50)]
        default: return day ? [hex(0x1D5FC4), hex(0x3A86DA)] : [hex(0x0B1530), hex(0x1B2D55)]
        }
    }
}

func uvLabel(_ v: Double) -> String {
    switch v {
    case ..<3: "Low"
    case ..<6: "Moderate"
    case ..<8: "High"
    case ..<11: "Very high"
    default: "Extreme"
    }
}

enum Moon {
    /// 0 = new, 0.5 = full. Anchored on the 2000-01-06 new moon.
    static func phase(_ d: Date) -> Double {
        let p = ((d.timeIntervalSince1970 / 86400 - 10962.76) / 29.530588853).truncatingRemainder(dividingBy: 1)
        return p < 0 ? p + 1 : p
    }
    private static let names = ["New Moon", "Waxing Crescent", "First Quarter", "Waxing Gibbous", "Full Moon", "Waning Gibbous", "Last Quarter", "Waning Crescent"]
    private static let symbols = ["moonphase.new.moon", "moonphase.waxing.crescent", "moonphase.first.quarter", "moonphase.waxing.gibbous", "moonphase.full.moon", "moonphase.waning.gibbous", "moonphase.last.quarter", "moonphase.waning.crescent"]
    static func name(_ d: Date) -> String { names[Int((phase(d) * 8).rounded()) % 8] }
    static func symbol(_ d: Date) -> String { symbols[Int((phase(d) * 8).rounded()) % 8] }
    static func lit(_ d: Date) -> Int { Int(((1 - cos(2 * .pi * phase(d))) / 2 * 100).rounded()) }
}

func compass(_ deg: Double) -> String {
    ["N", "NE", "E", "SE", "S", "SW", "W", "NW"][Int((deg / 45).rounded()) % 8]
}
