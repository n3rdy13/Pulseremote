import SwiftUI

@main
struct PulseRemoteApp: App {
    @StateObject private var broadcaster = Broadcaster()
    @StateObject private var library = Library()
    @StateObject private var player = PatternPlayer()
    @StateObject private var xtoys = XToysBridge()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(broadcaster)
                .environmentObject(library)
                .environmentObject(player)
                .environmentObject(xtoys)
                .preferredColorScheme(.dark)
                .onAppear {
                    UIApplication.shared.isIdleTimerDisabled = true
                    xtoys.attach(broadcaster: broadcaster, player: player)
                }
        }
        .onChange(of: scenePhase) { phase in
            // iPhones can't send these broadcasts from the background,
            // so stop the device before the app leaves the screen.
            if phase == .background {
                xtoys.suspend()
                player.stop(sendStop: false)
                broadcaster.send(frequency: 0, label: "Stop")
            } else if phase == .active {
                xtoys.resume()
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
            XToysView()
                .tabItem { Label("XToys", systemImage: "antenna.radiowaves.left.and.right") }
            SettingsView()
                .tabItem { Label("Settings", systemImage: "gearshape") }
        }
        .tint(.pink)
    }
}
