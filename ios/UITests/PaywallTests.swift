import StoreKitTest
import XCTest

/// Buys Pro in the real app from Apple's local test store: no card, no Apple ID, nothing charged.
/// The plans come from the .storekit file, so keep its price and trial the same as App Store Connect.
/// Needs a signed build (CODE_SIGN_IDENTITY=-) on iOS 26.2: from 26.3 to 26.5 the simulator ignores test stores outside Xcode.
@MainActor
final class PaywallTests: XCTestCase {
    // The app's own words and the way to its Get Pro button. The rest is the same in every app.
    private let proName = "Stormy Pro", plans = "Stormy", yearly = "com.nulljosh.weather.pro.yearly"

    /// A fresh launch, on the screen with the Get Pro button.
    private func openPro() {
        launch(["-calm", "YES"] + cities)
        waitFor("HOURLY FORECAST")   // it opens on the forecast; Back leads to the list of cities
        app.navigationBars.buttons["Stormy"].firstMatch.tap()
    }

    private var store: SKTestSession!
    private let app = XCUIApplication()

    override func setUp() async throws {
        continueAfterFailure = false
        store = try SKTestSession(configurationFileNamed: plans)
        store.resetToDefaultState()
        store.clearTransactions()
        store.disableDialogs = true
    }

    /// Locked, plans, buy, unlocked, still unlocked after a restart, locked again once the plan runs out.
    /// The "paywall" picture is also the App Review image.
    func testBuyUnlocksAndExpiryLocks() throws {
        openPro()
        waitFor("Get \(proName)")
        app.buttons["get-pro"].firstMatch.tap()
        let screen = waitFor("14.99")
        sleep(5)   // the plans fade in, and a sheet in the wrong place closes itself
        picture("paywall")
        for (what, pattern) in [("title", proName), ("yearly price", "14\\.99"), ("monthly price", "[^0-9]1\\.99"), ("3-day trial", "(3|three)[ -]?days?"), ("restore", "restore")] {
            XCTAssertNotNil(screen.range(of: pattern, options: [.regularExpression, .caseInsensitive]), "\(what) missing from: \(screen)")
        }
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Try It Free'")).firstMatch.tap()
        waitFor("You have \(proName)")
        picture("bought")
        XCTAssertEqual(store.allTransactions().map(\.productIdentifier), [yearly])

        openPro()
        waitFor("You have \(proName)")

        try store.expireSubscription(productIdentifier: yearly)
        openPro()
        waitFor("Get \(proName)")
        picture("expired")
    }

    /// Two saved cities, handed to the app as a launch argument.
    private var cities: [String] {
        let json = #"[{"id":"t1","name":"Vancouver","detail":"BC, Canada","lat":49.28,"lon":-123.12,"tz":"America/Vancouver"},{"id":"t2","name":"Oslo","detail":"Norway","lat":59.91,"lon":10.75,"tz":"Europe/Oslo"}]"#
        return ["-places", "<" + json.utf8.map { String(format: "%02x", $0) }.joined() + ">"]
    }

    /// Cities are free; comparing them opens the plans.
    func testCompareAsksForPro() {
        openPro()
        waitFor("Compare cities")
        app.buttons["Compare cities"].firstMatch.tap()
        waitFor("The best hours for a run")
    }

    private func launch(_ arguments: [String]) {
        app.terminate()
        app.launchArguments = ["-sellPro"] + arguments
        app.launch()
    }

    /// One whole snapshot every few seconds: a live query times out on a slow CI simulator.
    @discardableResult
    private func waitFor(_ text: String, file: StaticString = #filePath, line: UInt = #line) -> String {
        var screen = ""
        for _ in 0..<15 {
            sleep(3)
            if let now = try? app.snapshot() { screen = labels(in: now).joined(separator: " | ") }
            if screen.contains(text) { return screen }
        }
        picture("missing")
        XCTFail("\(text) missing from: \(screen)", file: file, line: line)
        return screen
    }

    private func picture(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func labels(in element: XCUIElementSnapshot) -> [String] {
        (element.label.isEmpty ? [] : [element.label]) + element.children.flatMap { labels(in: $0) }
    }
}
