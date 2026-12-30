import Foundation
import CoreLocation
import MapKit
import Observation

enum API {
    /// Towns and cities by name, from Apple Maps, each with its own time zone.
    static func search(_ q: String) async throws -> [Place] {
        let r = MKLocalSearch.Request()
        r.naturalLanguageQuery = q
        r.resultTypes = .address
        r.addressFilter = MKAddressFilter(including: [.locality])
        var seen = Set<String>()
        return try await MKLocalSearch(request: r).start().mapItems.compactMap { item in
            let m = item.placemark, at = m.coordinate
            guard let name = m.locality ?? item.name else { return nil }
            let id = String(format: "%.2f,%.2f", at.latitude, at.longitude)
            guard seen.insert(id).inserted else { return nil }
            return Place(id: id, name: name, detail: [m.administrativeArea, m.country].compactMap { $0 }.joined(separator: ", "),
                         lat: at.latitude, lon: at.longitude, tz: item.timeZone?.identifier)
        }
    }

    static func forecast(_ p: Place) async throws -> Forecast {
        // Two decimals are about a kilometre: close enough for weather, and no one's front door.
        let at = ["lat": String(format: "%.2f", p.lat), "lon": String(format: "%.2f", p.lon)]
        let day = DateFormatter()
        day.locale = Locale(identifier: "en_US_POSIX"); day.timeZone = p.zone
        day.dateFormat = "yyyy-MM-dd"; let date = day.string(from: .now)
        day.dateFormat = "xxx"; let offset = day.string(from: .now)
        async let sun = try? MetNorway.get("sunrise/3.0/sun", at.merging(["date": date, "offset": offset]) { $1 })
        let d = try await MetNorway.get("locationforecast/2.0/complete", at)
        let decoder = JSONDecoder()
        let s = await sun.flatMap { try? decoder.decode(MetNorway.Sun.self, from: $0) }
        guard let f = try decoder.decode(MetNorway.self, from: d).forecast(tz: p.zone, sun: s) else { throw URLError(.cannotParseResponse) }
        return f
    }
}

@MainActor
final class Locator: NSObject, CLLocationManagerDelegate {
    private let m = CLLocationManager()
    private var cont: CheckedContinuation<CLLocation, Error>?

    override init() { super.init(); m.delegate = self }

    func current() async throws -> CLLocation {
        finish(.failure(CancellationError()))   // a second tap takes over from the first, which would otherwise wait forever
        return try await withCheckedThrowingContinuation { c in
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
    var selectedID: String? {
        didSet {
            UserDefaults.standard.set(selectedID, forKey: "selected")
            if selectedID != oldValue { error = nil }   // it was about the last pick, and would show over the new city while it loads
        }
    }
    var forecasts: [String: Forecast] = [:]
    var fetched: [String: Date] = [:]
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

    /// Rain or melted snow, or nil when it is too little to mention.
    func rain(_ mm: Double?) -> String? {
        guard let mm, mm >= 0.1 else { return nil }
        if imperial { return mm < 0.254 ? "<0.01 in" : "\((mm / 25.4).formatted(.number.precision(.fractionLength(2)))) in" }
        return "\(mm.formatted(.number.precision(.fractionLength(mm < 10 ? 1 : 0)))) mm"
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
           let f = try? JSONDecoder().decode(Forecast.self, from: d) { forecasts[p.id] = f }
        loading = true; defer { loading = false }
        do {
            let f = try await API.forecast(p)
            forecasts[p.id] = f; fetched[p.id] = .now; error = nil
            UserDefaults.standard.set(try? JSONEncoder().encode(f), forKey: "fc." + p.id)
            tellWatch(p, f)
        } catch is CancellationError {
        } catch let e as URLError where e.code == .cancelled {
        } catch {
            self.error = forecasts[p.id] == nil ? "Can't reach the forecast. Check your connection." : "Offline. Showing the last forecast."
        }
    }

    /// The watch shows the city on screen: now, then the next days.
    private func tellWatch(_ p: Place, _ f: Forecast) {
        #if os(iOS)
        let days = f.daily.time.indices.prefix(6).map { i in
            ["title": i == 0 ? "Today" : f.date(f.daily.time[i]).formatted(.dateTime.weekday(.wide)),
             "detail": "\(temp(f.daily.temperature_2m_max[i])) / \(temp(f.daily.temperature_2m_min[i])) \u{00b7} \(Sky.label(f.daily.weather_code[i] ?? 0))"]
        }
        WatchLink.shared.send(summary: "\(p.name) \(temp(f.current.temperature_2m)) \(Sky.label(f.current.weather_code))", rows: days)
        #endif
    }

    /// For the comparison: every city that has no forecast from the last half hour.
    func loadAll() async {
        for p in places where Date.now.timeIntervalSince(fetched[p.id] ?? .distantPast) > 1800 {
            if let f = try? await API.forecast(p) { forecasts[p.id] = f; fetched[p.id] = .now }
        }
    }

    func refreshIfStale() async {
        guard let id = selectedID, Date.now.timeIntervalSince(fetched[id] ?? .distantPast) > 1800 else { return }
        await load()
    }

    func useHere() async {
        do {
            let l = try await locator.current()
            let p = Place(id: "here", name: "My Location", detail: "", lat: l.coordinate.latitude, lon: l.coordinate.longitude)
            if let i = places.firstIndex(where: { $0.id == "here" }) { places[i] = p } else { places.insert(p, at: 0) }
            selectedID = "here"
            await load()
        } catch is CancellationError {
        } catch let e as CLError where e.code != .denied {
            self.error = "Can't find where you are. Try again, or search for a city."
        } catch {
            self.error = "Location is off. Allow it in Settings, or search for a city."
        }
    }
}
