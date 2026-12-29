import SwiftUI
import WhiteoutCore

@main
struct WhiteoutNavigatorApp: App {
    @StateObject private var env = AppEnvironment.forLaunch()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            MapScreen()
                .environmentObject(env)
        }
        .onChange(of: scenePhase) { _, phase in
            // One small write when leaving the app; nothing while panning or navigating (R1.1).
            if phase == .background { env.saveMapRegion() }
            // Compass course cues only while the app is on screen (screen locked = pocket).
            env.controller.isOnScreen = phase == .active
        }
    }
}
