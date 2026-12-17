import SwiftUI

@main
struct MuseWatchCompanionApp: App {
    var body: some Scene {
        WindowGroup {
            CompanionView()
                .preferredColorScheme(.dark)
        }
    }
}
