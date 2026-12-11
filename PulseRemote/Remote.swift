import SwiftUI
import UserNotifications

/// One place that starts and stops the device, so every screen, Siri and the
/// auto-stop timer agree on what is running.
final class Remote: ObservableObject {
    static let shared = Remote()

    let broadcaster = Broadcaster.shared
    let player = PatternPlayer.shared

    /// The level picked by hand, or nil when stopped or a pattern is playing.
    @Published private(set) var manualLevel: Int?
    /// When the device was last started from a stop.
    @Published private(set) var runningSince: Date?
    /// When the auto-stop timer will stop the device.
    @Published private(set) var autoStopEnd: Date?

    private var autoStopTimer: Timer?
    private static let reminderID = "pulse-autostop"

    init() {
        player.onFinished = { [weak self] in
            self?.manualLevel = nil
            self?.runningSince = nil
        }
    }

    var isRunning: Bool { runningSince != nil }

    func setLevel(_ level: Int) {
        player.halt()
        manualLevel = level
        broadcaster.send(frequency: level, label: "F\(level)")
        markRunning()
        Haptics.tap()
    }

    func send(_ command: CustomCommand) {
        guard let bytes = DeviceProtocol.commandBytes(uuid5: command.uuid5, uuid6: command.uuid6) else { return }
        player.halt()
        manualLevel = nil
        broadcaster.send(payload: DeviceProtocol.payload(commandBytes: bytes), label: command.name)
        markRunning()
        Haptics.tap()
    }

    func play(_ pattern: Pattern) {
        manualLevel = nil
        player.play(pattern)
        markRunning()
        Haptics.tap()
    }

    func playRandom(_ settings: RandomSettings) {
        manualLevel = nil
        player.playRandom(settings)
        markRunning()
        Haptics.tap()
    }

    func toggle(_ pattern: Pattern) {
        if player.playingID == pattern.id { stop() } else { play(pattern) }
    }

    func stop(label: String = "Stop") {
        player.halt()
        manualLevel = nil
        runningSince = nil
        cancelAutoStop()
        broadcaster.send(frequency: 0, label: label)
        Haptics.stop()
    }

    private func markRunning() {
        if runningSince == nil { runningSince = Date() }
    }

    // MARK: Auto-stop

    func setAutoStop(minutes: Int) {
        cancelAutoStop()
        guard minutes > 0 else { return }
        let end = Date().addingTimeInterval(Double(minutes) * 60)
        autoStopEnd = end
        autoStopTimer = Timer.scheduledTimer(withTimeInterval: end.timeIntervalSinceNow, repeats: false) { [weak self] _ in
            self?.stop(label: "Auto-stop")
        }
        scheduleReminder(at: end)
    }

    private func cancelAutoStop() {
        autoStopTimer?.invalidate()
        autoStopTimer = nil
        autoStopEnd = nil
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [Remote.reminderID])
    }

    /// Timers don't run while the app is in the background, so catch up here.
    func appBecameActive() {
        if let end = autoStopEnd, Date() >= end {
            stop(label: "Auto-stop")
        }
    }

    /// The phone can't send Stop from the background, so if the timer runs out
    /// while another app is open, a notification asks to come back and stop.
    private func scheduleReminder(at end: Date) {
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else { return }
            let content = UNMutableNotificationContent()
            content.title = "Auto-stop time"
            content.body = "Open Pulse Remote to stop the device. It can't stop it from the background."
            content.sound = .default
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, end.timeIntervalSinceNow),
                                                            repeats: false)
            center.add(UNNotificationRequest(identifier: Remote.reminderID, content: content, trigger: trigger))
        }
    }
}

enum Haptics {
    private static var enabled: Bool {
        UserDefaults.standard.object(forKey: "haptics") as? Bool ?? true
    }

    static func tap() {
        guard enabled else { return }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    static func tick() {
        guard enabled else { return }
        UISelectionFeedbackGenerator().selectionChanged()
    }

    static func stop() {
        guard enabled else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }
}

/// "1:05" or "1:02:05"
func clockString(_ totalSeconds: Int) -> String {
    let s = max(0, totalSeconds)
    if s >= 3600 {
        return String(format: "%d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60)
    }
    return String(format: "%d:%02d", s / 60, s % 60)
}
