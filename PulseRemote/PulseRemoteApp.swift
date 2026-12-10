import SwiftUI

@main
struct PulseRemoteApp: App {
    @StateObject private var broadcaster = Broadcaster()
    @StateObject private var library = Library()
    @StateObject private var player = PatternPlayer()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(broadcaster)
                .environmentObject(library)
                .environmentObject(player)
                .preferredColorScheme(.dark)
                .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        }
        .onChange(of: scenePhase) { phase in
            // iPhones can't send these broadcasts from the background,
            // so stop the device before the app leaves the screen.
            if phase == .background {
                player.stop(sendStop: false)
                broadcaster.send(frequency: 0, label: "Stop")
            }
        }
    }
}

struct RootView: View {
    var body: some View {
        TabView {
            ControlView()
                .tabItem { Label("Control", systemImage: "dial.medium") }
            PatternsView()
                .tabItem { Label("Patterns", systemImage: "waveform.path") }
            SettingsView()
                .tabItem { Label("Settings", systemImage: "gearshape") }
        }
        .tint(.pink)
    }
}
