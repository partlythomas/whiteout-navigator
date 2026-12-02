import SwiftUI
import WhiteoutCore

@main
struct WhiteoutNavigatorApp: App {
    @StateObject private var env = AppEnvironment()

    var body: some Scene {
        WindowGroup {
            MapScreen()
                .environmentObject(env)
        }
    }
}
