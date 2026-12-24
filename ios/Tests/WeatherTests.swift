import XCTest
@testable import Weather

final class WeatherTests: XCTestCase {
    /// Hourly from 8 in the morning at 8 hours behind UTC (a fixed zone: BC's own clock rules changed in 2026) with rain from 11, then one 6-hour step the next day.
    private func sample() throws -> Forecast {
        var steps = (0..<10).map { h in
            """
            {"time":"2026-11-29T\(String(format: "%02d", (16 + h) % 24)):00:00Z","data":{"instant":{"details":{"air_temperature":\(8 + h),"apparent_air_temperature":\(6 + h),"relative_humidity":80.4,"wind_speed":5,"wind_from_direction":90,"ultraviolet_index_clear_sky":0.8}},
             "next_1_hours":{"summary":{"symbol_code":"\(h < 3 ? "partlycloudy_day" : "rain")"},"details":{"precipitation_amount":\(h < 3 ? 0 : 1.5)}}}}
            """
        }
        for i in 8..<10 { steps[i] = steps[i].replacingOccurrences(of: "2026-11-29T", with: "2026-11-30T") }   // past midnight UTC
        steps.append("""
            {"time":"2026-11-30T20:00:00Z","data":{"instant":{"details":{"air_temperature":4}},"next_6_hours":{"summary":{"symbol_code":"lightsnowshowers_day"},"details":{"precipitation_amount":2,"air_temperature_max":6,"air_temperature_min":1}}}}
            """)
        let json = "{\"properties\":{\"timeseries\":[\(steps.joined(separator: ","))]}}"
        let sun = #"{"properties":{"sunrise":{"time":"2026-11-29T07:43-08:00"},"sunset":{"time":"2026-11-29T16:17-08:00"}}}"#
        let d = JSONDecoder()
        return try XCTUnwrap(d.decode(MetNorway.self, from: Data(json.utf8)).forecast(tz: TimeZone(secondsFromGMT: -28800)!, sun: d.decode(MetNorway.Sun.self, from: Data(sun.utf8))))
    }

    func testMetNorway() throws {
        let f = try sample()
        XCTAssertEqual(f.current.time, "2026-11-29T08:00")
        XCTAssertTrue(f.isDay)
        XCTAssertEqual(f.current.weather_code, 2)
        XCTAssertEqual(f.current.apparent_temperature, 6)
        XCTAssertEqual(f.current.relative_humidity_2m, 80)
        XCTAssertEqual(f.current.wind_speed_10m, 18, accuracy: 0.01)   // m/s to km/h
        XCTAssertEqual(f.hourly.time.count, 10)
        XCTAssertEqual(f.upcoming.count, 10)
        XCTAssertEqual(f.daily.time, ["2026-11-29", "2026-11-30"])
        XCTAssertEqual(f.daily.temperature_2m_max, [17, 6])
        XCTAssertEqual(f.daily.temperature_2m_min, [8, 1])
        XCTAssertEqual(f.daily.rain[0], 10.5, accuracy: 0.01)
        XCTAssertEqual(f.daily.weather_code[1], 85)
        XCTAssertEqual(f.daily.sunset.first, "2026-11-29T16:17")
        XCTAssertEqual(f.tz.secondsFromGMT(), -28800)
        XCTAssertEqual(try JSONDecoder().decode(Forecast.self, from: JSONEncoder().encode(f)).daily.rain, f.daily.rain)   // kept for offline
    }

    func testSymbols() {
        XCTAssertEqual(MetNorway.code("heavyrainshowersandthunder_night"), 95)
        XCTAssertEqual(MetNorway.code("lightsleet"), 68)
        XCTAssertEqual(MetNorway.code("clearsky_polartwilight"), 0)
        XCTAssertNil(MetNorway.code(nil))
    }

    func testSunsetAfterMidnight() {
        XCTAssertTrue(MetNorway.daylight("14:00", "02:55", "00:04"))
        XCTAssertTrue(MetNorway.daylight("00:01", "02:55", "00:04"))
        XCTAssertFalse(MetNorway.daylight("01:30", "02:55", "00:04"))
        XCTAssertFalse(MetNorway.daylight("17:00", "07:43", "16:17"))
    }

    func testHourlyIconsFollowTheSun() throws {
        let f = try sample()   // up at 07:43, down at 16:17
        XCTAssertFalse(f.isDayAt("2026-11-29T07:00"))
        XCTAssertTrue(f.isDayAt("2026-11-29T16:00"))
        XCTAssertFalse(f.isDayAt("2026-11-29T17:00"))
    }

    func testBestHoursAvoidRain() throws {
        let best = try sample().best(.run)
        XCTAssertEqual(best.first?.start, "2026-11-29T08:00")   // dry until 11, and the earliest of equal hours wins
        XCTAssertEqual(Outing.word(Outing.picnic.score(feels: 2, rain: 3, wind: 40, uv: 0)), "Poor")
        XCTAssertEqual(Outing.run.score(feels: 12, rain: 0, wind: 10, uv: 2), 100)
    }

    /// The real service, so a change on their side shows up here first.
    func testLive() async throws {
        let f = try await API.forecast(Place(id: "t", name: "Oslo", detail: "", lat: 59.91, lon: 10.75, tz: "Europe/Oslo"))
        XCTAssertGreaterThan(f.hourly.time.count, 24)
        XCTAssertGreaterThanOrEqual(f.daily.time.count, 8)
        XCTAssertNotNil(f.daily.sunrise.first ?? nil)
        XCTAssertFalse(f.best(.walk).isEmpty)
    }

    func testSkyMapping() {
        XCTAssertEqual(Sky.label(95), "Thunderstorm")
        XCTAssertEqual(Sky.symbol(0, day: false), "moon.stars.fill")
        XCTAssertEqual(Sky.symbol(65, day: true), "cloud.heavyrain.fill")
        XCTAssertEqual(uvLabel(7), "High")
    }

    @MainActor func testNewPickClearsTheError() {
        let s = Store(), before = s.selectedID
        defer { s.selectedID = before }
        s.error = "Location is off. Allow it in Settings, or search for a city."
        s.selectedID = "test"
        XCTAssertNil(s.error)
    }

    @MainActor func testUnits() {
        let s = Store(); s.imperial = true
        XCTAssertEqual(s.temp(0), "32°")
        XCTAssertEqual(s.rain(25.4), "1.00 in")
        s.imperial = false
        XCTAssertEqual(s.temp(21.6), "22°")
        XCTAssertEqual(s.wind(10), "10 km/h")
        XCTAssertEqual(s.rain(1.5), "1.5 mm")
        XCTAssertNil(s.rain(0))
    }
}
