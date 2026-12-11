import Foundation

/// Turns one message from an XToys custom webhook toy into a device level.
///
/// XToys lets each custom toy define its own message, so this accepts the common shapes:
///   {"vibrate": 40}          {"intensity": 0.4}        {"level": 40, "time": 5}
///   {"action": "stop"}       {"vibrate": {"value": 40}} 40
/// Strength is read as 0-100. A fraction between 0 and 1 (like 0.4) is read as 0-1.
enum XToysMessage {
    struct Command: Equatable {
        /// 0-100. 0 means stop.
        var percent: Double
        /// Seconds to hold it, then stop (if the message had a time).
        var seconds: Double?
    }

    /// Field names that carry the strength, in the order they're tried.
    static let strengthKeys = ["vibrate", "vibration", "intensity", "level", "speed", "strength", "power", "value", "position"]
    static let timeKeys = ["time", "duration", "seconds"]
    static let stopWords: Set<String> = ["stop", "off", "end", "stopall", "stop_all"]

    static func parse(_ text: String) -> Command? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let n = Double(trimmed) { return Command(percent: percent(n), seconds: nil) }
        if stopWords.contains(trimmed.lowercased()) { return Command(percent: 0, seconds: nil) }
        guard let data = trimmed.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) else { return nil }
        return parse(json: json)
    }

    private static func parse(json: Any) -> Command? {
        if let n = number(json) { return Command(percent: percent(n), seconds: nil) }
        // A list of commands: use the last one.
        if let list = json as? [Any] { return list.compactMap { parse(json: $0) }.last }
        guard let dict = lowered(json) else { return nil }

        for key in ["action", "command", "cmd", "type"] {
            if let word = dict[key] as? String, stopWords.contains(word.lowercased()) {
                return Command(percent: 0, seconds: nil)
            }
        }
        let seconds = timeKeys.lazy.compactMap { number(dict[$0]) }.first.flatMap { $0 > 0 ? $0 : nil }
        for key in strengthKeys {
            guard let raw = dict[key] else { continue }
            if let n = number(raw) { return Command(percent: percent(n), seconds: seconds) }
            // Nested, like {"vibrate": {"value": 40}}.
            if let inner = parse(json: raw) { return Command(percent: inner.percent, seconds: seconds ?? inner.seconds) }
        }
        // Wrapped, like {"data": {...}} or {"params": {...}}.
        for key in ["data", "params", "payload", "message"] {
            if let raw = dict[key], let inner = parse(json: raw) { return inner }
        }
        return nil
    }

    /// 0-100 strength to a device level (0 = stop, otherwise 1...maxLevel).
    static func level(forPercent p: Double, maxLevel: Int) -> Int {
        let top = min(max(maxLevel, 1), DeviceProtocol.confirmedMax)
        guard p > 0.5 else { return 0 }
        return min(top, max(1, Int((p / 100 * Double(top)).rounded(.up))))
    }

    private static func percent(_ n: Double) -> Double {
        let p = (n > 0 && n < 1) ? n * 100 : n
        return min(max(p, 0), 100)
    }

    private static func number(_ v: Any?) -> Double? {
        switch v {
        case let n as NSNumber: return n.doubleValue
        case let s as String: return Double(s.trimmingCharacters(in: .whitespaces))
        default: return nil
        }
    }

    private static func lowered(_ v: Any) -> [String: Any]? {
        guard let d = v as? [String: Any] else { return nil }
        var out: [String: Any] = [:]
        for (k, val) in d { out[k.lowercased()] = val }
        return out
    }
}
