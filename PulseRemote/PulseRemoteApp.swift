import SwiftUI

@main
struct PulseRemoteApp: App {
    @StateObject private var broadcaster = Broadcaster.shared
    @StateObject private var library = Library.shared
    @StateObject private var player = PatternPlayer.shared
    @StateObject private var remote = Remote.shared
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("stopOnLeave") private var stopOnLeave = false

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(broadcaster)
                .environmentObject(library)
                .environmentObject(player)
                .environmentObject(remote)
                .preferredColorScheme(.dark)
                .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        }
        .onChange(of: scenePhase) { phase in
            switch phase {
            case .active:
                remote.appBecameActive()
            case .inactive:
                // iPhones can't send these broadcasts from the background.
                // By default the device keeps running its last command while
                // another app is open. With "Stop when I leave the app" on,
                // Stop goes out now, while the app can still send.
                if stopOnLeave && remote.isRunning {
                    remote.stop(label: "Left app")
                }
            default:
                break
            }
        }
    }
}

struct RootView: View {
    var body: some View {
        TabView {
            ControlView()
                .withStopBar()
                .tabItem { Label("Control", systemImage: "dial.medium") }
            PatternsView()
                .withStopBar()
                .tabItem { Label("Patterns", systemImage: "waveform.path") }
            SettingsView()
                .withStopBar()
                .tabItem { Label("Settings", systemImage: "gearshape") }
        }
        .tint(.pink)
    }
}
