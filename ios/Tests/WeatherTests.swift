import XCTest
@testable import Weather

final class WeatherTests: XCTestCase {
    let json = """
    {"utc_offset_seconds":-28800,
     "current":{"time":"2026-11-29T14:00","temperature_2m":8.4,"apparent_temperature":5.1,"relative_humidity_2m":80,"wind_speed_10m":12.5,"weather_code":63,"is_day":1},
     "hourly":{"time":["2026-11-29T13:00","2026-11-29T14:00","2026-11-29T15:00"],"temperature_2m":[8,8.4,null],"weather_code":[61,63,null],"precipitation_probability":[40,60,null]},
     "daily":{"time":["2026-11-29"],"weather_code":[63],"temperature_2m_max":[9],"temperature_2m_min":[4],"sunrise":["2026-11-29T07:30"],"sunset":["2026-11-29T16:20"],"uv_index_max":[0.8],"precipitation_probability_max":[70]}}
    """

    func testDecodeAndUpcoming() throws {
        let f = try JSONDecoder().decode(Forecast.self, from: Data(json.utf8))
        XCTAssertEqual(f.current.weather_code, 63)
        XCTAssertEqual(f.upcoming, [1, 2])           // starts at the current hour
        XCTAssertNil(f.hourly.temperature_2m[2])     // nulls survive
        XCTAssertEqual(f.tz.secondsFromGMT(), -28800)
    }

    func testSkyMapping() {
        XCTAssertEqual(Sky.label(95), "Thunderstorm")
        XCTAssertEqual(Sky.symbol(0, day: false), "moon.stars.fill")
        XCTAssertEqual(Sky.symbol(65, day: true), "cloud.heavyrain.fill")
        XCTAssertEqual(uvLabel(7), "High")
    }

    @MainActor func testUnits() {
        let s = Store(); s.imperial = true
        XCTAssertEqual(s.temp(0), "32°")
        s.imperial = false
        XCTAssertEqual(s.temp(21.6), "22°")
        XCTAssertEqual(s.wind(10), "10 km/h")
    }
}
