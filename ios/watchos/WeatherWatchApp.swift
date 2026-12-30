import SwiftUI

@main
struct WeatherWatchApp: App {
    var body: some Scene {
        WindowGroup {
            GlanceView(title: "Weather", empty: "Open Stormy on your iPhone to see the weather here.", tint: .cyan)
        }
    }
}
