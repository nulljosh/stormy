import Foundation
import CoreLocation
import Observation

enum API {
    static let decoder = JSONDecoder()

    static func search(_ q: String) async throws -> [Place] {
        var c = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")!
        c.queryItems = [.init(name: "name", value: q), .init(name: "count", value: "6"),
                        .init(name: "language", value: Locale.current.language.languageCode?.identifier ?? "en")]
        let (d, _) = try await URLSession.shared.data(from: c.url!)
        struct R: Decodable {
            struct P: Decodable { let name: String; let latitude: Double; let longitude: Double; let admin1: String?; let country: String? }
            let results: [P]?
        }
        return try decoder.decode(R.self, from: d).results?.map {
            Place(id: String(format: "%.2f,%.2f", $0.latitude, $0.longitude), name: $0.name,
                  detail: [$0.admin1, $0.country].compactMap { $0 }.joined(separator: ", "),
                  lat: $0.latitude, lon: $0.longitude)
        } ?? []
    }

    static func forecast(_ p: Place) async throws -> (Forecast, Data) {
        var c = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        c.queryItems = [
            .init(name: "latitude", value: String(p.lat)), .init(name: "longitude", value: String(p.lon)),
            .init(name: "current", value: "is_day,temperature_2m,apparent_temperature,weather_code,wind_speed_10m,wind_direction_10m,wind_gusts_10m,relative_humidity_2m"),
            .init(name: "hourly", value: "temperature_2m,weather_code,precipitation_probability"),
            .init(name: "daily", value: "weather_code,temperature_2m_max,temperature_2m_min,sunrise,sunset,uv_index_max,precipitation_probability_max"),
            .init(name: "timezone", value: "auto"), .init(name: "forecast_days", value: "10"),
        ]
        let (d, r) = try await URLSession.shared.data(from: c.url!)
        guard (r as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return (try decoder.decode(Forecast.self, from: d), d)
    }
}

extension API {
    static func aqi(_ p: Place) async -> Int? {
        var c = URLComponents(string: "https://air-quality-api.open-meteo.com/v1/air-quality")!
        c.queryItems = [.init(name: "latitude", value: String(p.lat)), .init(name: "longitude", value: String(p.lon)), .init(name: "current", value: "us_aqi")]
        struct R: Decodable { struct C: Decodable { let us_aqi: Int? }; let current: C }
        guard let (d, _) = try? await URLSession.shared.data(from: c.url!) else { return nil }
        return (try? decoder.decode(R.self, from: d))?.current.us_aqi
    }
}

@MainActor
final class Locator: NSObject, CLLocationManagerDelegate {
    private let m = CLLocationManager()
    private var cont: CheckedContinuation<CLLocation, Error>?

    override init() { super.init(); m.delegate = self }

    func current() async throws -> CLLocation {
        try await withCheckedThrowingContinuation { c in
            cont = c
            switch m.authorizationStatus {
            case .notDetermined: m.requestWhenInUseAuthorization()
            case .denied, .restricted: finish(.failure(CLError(.denied)))
            default: m.requestLocation()
            }
        }
    }
    private func finish(_ r: Result<CLLocation, Error>) { cont?.resume(with: r); cont = nil }

    nonisolated func locationManagerDidChangeAuthorization(_ m: CLLocationManager) {
        Task { @MainActor in
            guard cont != nil else { return }
            switch m.authorizationStatus {
            case .notDetermined: break
            case .denied, .restricted: finish(.failure(CLError(.denied)))
            default: m.requestLocation()
            }
        }
    }
    nonisolated func locationManager(_ m: CLLocationManager, didUpdateLocations l: [CLLocation]) {
        guard let last = l.last else { return }
        Task { @MainActor in finish(.success(last)) }
    }
    nonisolated func locationManager(_ m: CLLocationManager, didFailWithError e: Error) {
        Task { @MainActor in finish(.failure(e)) }
    }
}

@MainActor @Observable
final class Store {
    var places: [Place] { didSet { save() } }
    var selectedID: String? { didSet { UserDefaults.standard.set(selectedID, forKey: "selected") } }
    var forecasts: [String: Forecast] = [:]
    var fetched: [String: Date] = [:]
    var aqi: [String: Int] = [:]
    var error: String?
    var loading = false
    var imperial: Bool { didSet { UserDefaults.standard.set(imperial, forKey: "imperial") } }
    @ObservationIgnored private let locator = Locator()

    init() {
        let d = UserDefaults.standard
        let saved = (d.data(forKey: "places").flatMap { try? JSONDecoder().decode([Place].self, from: $0) }) ?? []
        places = saved
        selectedID = d.string(forKey: "selected") ?? saved.first?.id
        imperial = d.object(forKey: "imperial") as? Bool ?? (Locale.current.measurementSystem == .us)
    }

    var selected: Place? { places.first { $0.id == selectedID } }
    var forecast: Forecast? { selectedID.flatMap { forecasts[$0] } }

    private func save() { UserDefaults.standard.set(try? JSONEncoder().encode(places), forKey: "places") }

    func temp(_ c: Double?) -> String {
        guard let c else { return "–" }
        return "\(Int((imperial ? c * 9 / 5 + 32 : c).rounded()))°"
    }
    func wind(_ kmh: Double) -> String {
        imperial ? "\(Int((kmh * 0.621371).rounded())) mph" : "\(Int(kmh.rounded())) km/h"
    }

    func add(_ p: Place) {
        if !places.contains(where: { $0.id == p.id }) { places.append(p) }
        selectedID = p.id
    }
    func remove(_ p: Place) {
        places.removeAll { $0.id == p.id }
        forecasts[p.id] = nil
        UserDefaults.standard.removeObject(forKey: "fc." + p.id)
        if selectedID == p.id { selectedID = places.first?.id }
    }

    func load() async {
        guard let p = selected else { return }
        if forecasts[p.id] == nil, let d = UserDefaults.standard.data(forKey: "fc." + p.id),
           let f = try? API.decoder.decode(Forecast.self, from: d) { forecasts[p.id] = f }
        loading = true; defer { loading = false }
        do {
            let (f, d) = try await API.forecast(p)
            forecasts[p.id] = f; fetched[p.id] = .now; error = nil
            Task { if let a = await API.aqi(p) { aqi[p.id] = a } }
            UserDefaults.standard.set(d, forKey: "fc." + p.id)
        } catch is CancellationError {
        } catch let e as URLError where e.code == .cancelled {
        } catch {
            self.error = forecasts[p.id] == nil ? "Can't reach the forecast. Check your connection." : "Offline. Showing the last forecast."
        }
    }

    func refreshIfStale() async {
        guard let id = selectedID, Date.now.timeIntervalSince(fetched[id] ?? .distantPast) > 600 else { return }
        await load()
    }

    func useHere() async {
        do {
            let l = try await locator.current()
            let p = Place(id: "here", name: "My Location", detail: "", lat: l.coordinate.latitude, lon: l.coordinate.longitude)
            if let i = places.firstIndex(where: { $0.id == "here" }) { places[i] = p } else { places.insert(p, at: 0) }
            selectedID = "here"
            await load()
        } catch {
            self.error = "Location is off. Allow it in Settings, or search for a city."
        }
    }
}
