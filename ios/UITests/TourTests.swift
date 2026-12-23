import StoreKitTest
import XCTest

/// The tour App Review asks for: launch, search, forecast, plans, free trial, and what Pro adds. `record.yml` films it,
/// and it runs on every pull request: the first film showed that a searched city opened an empty screen. Buys from Apple's local test store, so nothing is charged.
@MainActor
final class TourTests: XCTestCase {
    private let app = XCUIApplication()

    func testTour() throws {
        continueAfterFailure = false
        let store = try SKTestSession(configurationFileNamed: "Stormy")
        store.resetToDefaultState()
        store.clearTransactions()
        store.disableDialogs = true

        app.launchArguments = ["-sellPro", "-places", "<5b5d>"]   // sell Pro so the Get Stormy Pro row shows; no cities, whatever an earlier test left
        app.launch()
        sleep(3)
        add("Vancouver")
        waitFor("HOURLY FORECAST")
        sleep(4)
        swipe(up: true); sleep(3)
        swipe(up: true); sleep(3)
        swipe(up: false); swipe(up: false); sleep(1)

        back()
        add("Oslo")
        waitFor("HOURLY FORECAST")
        sleep(3)

        back()
        tap("Get Stormy Pro")
        waitFor("14.99")
        sleep(6)
        tap("Try It Free")
        waitFor("You have Stormy Pro")
        sleep(3)
        tap("Compare cities")
        sleep(6)
    }

    private func add(_ city: String) {
        if find("Search for a city") == nil { back() }
        tap("Search for a city")
        sleep(1)
        app.typeText(city)
        tap(city, button: true)
    }

    private func back() { tap("Stormy", button: true) }

    private func swipe(up: Bool) {
        let a = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: up ? 0.75 : 0.35)), b = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: up ? 0.3 : 0.8))
        a.press(forDuration: 0.05, thenDragTo: b)
    }

    /// By position, from one whole snapshot: a live query times out on a slow CI simulator.
    private func tap(_ label: String, button: Bool = false, line: UInt = #line) {
        for _ in 0..<12 {
            if let frame = find(label, button: button) {
                app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: frame.midX, dy: frame.midY)).tap()
                return
            }
            sleep(2)
        }
        XCTFail("no \(label) in: \(screen())", line: line)
    }

    private func find(_ label: String, button: Bool = false) -> CGRect? {
        func look(_ e: XCUIElementSnapshot) -> CGRect? {
            let kind = button ? e.elementType == .button : [.button, .searchField, .textField].contains(e.elementType)
            if kind, !e.frame.isEmpty, e.label.hasPrefix(label) || (e.placeholderValue ?? "").hasPrefix(label) { return e.frame }
            for child in e.children { if let hit = look(child) { return hit } }
            return nil
        }
        return (try? app.snapshot()).flatMap(look)
    }

    private func waitFor(_ text: String, line: UInt = #line) {
        for _ in 0..<20 {
            if screen().contains(text) { return }
            sleep(2)
        }
        XCTFail("\(text) missing from: \(screen())", line: line)
    }

    private func screen() -> String {
        func labels(_ e: XCUIElementSnapshot) -> [String] { (e.label.isEmpty ? [] : [e.label]) + e.children.flatMap(labels) }
        return (try? app.snapshot()).map { labels($0).joined(separator: " | ") } ?? ""
    }
}
