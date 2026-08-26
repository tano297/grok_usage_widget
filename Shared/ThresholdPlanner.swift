import Foundation

public struct ThresholdKeyState: Codable, Equatable, Sendable {
    public var bucket: Int
    public var resetsAt: Date?

    public init(bucket: Int, resetsAt: Date?) {
        self.bucket = bucket
        self.resetsAt = resetsAt
    }
}

public struct ThresholdAlert: Equatable, Sendable {
    public var key: String
    public var title: String
    public var body: String
    public var bucket: Int
}

public enum ThresholdPlanner {
    static let resetTolerance: TimeInterval = 60

    /// Seed first sightings silently, then notify once at the highest newly crossed 10% boundary.
    public static func plan(snapshot: UsageSnapshot,
                            state: [String: ThresholdKeyState],
                            now: Date) -> (alerts: [ThresholdAlert], state: [String: ThresholdKeyState]) {
        guard !snapshot.stale else { return ([], state) }

        var alerts: [ThresholdAlert] = []
        var newState: [String: ThresholdKeyState] = [:]

        for window in snapshot.windows {
            let key = window.id
            let bucket = max(0, min(10, Int(window.bar.percent / 10)))
            newState[key] = ThresholdKeyState(bucket: bucket, resetsAt: window.bar.resetsAt)
            guard let old = state[key] else { continue }

            if let previousReset = old.resetsAt, let nextReset = window.bar.resetsAt,
               abs(previousReset.timeIntervalSince(nextReset)) > resetTolerance {
                continue
            }
            guard bucket > old.bucket else { continue }

            let eventTitle = bucket >= 10
                ? "\(window.title) limit reached"
                : "\(window.title) at \(bucket * 10)%"
            let title = "Grok · \(eventTitle)"
            let body = window.bar.resetsAt.map { "resets in \(countdownString(to: $0, from: now))" } ?? ""
            alerts.append(ThresholdAlert(key: key, title: title, body: body, bucket: bucket))
        }

        return (alerts, newState)
    }

    public static func encodeState(_ state: [String: ThresholdKeyState]) -> String {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(state) else { return "{}" }
        return String(data: data, encoding: .utf8) ?? "{}"
    }

    public static func decodeState(_ json: String?) -> [String: ThresholdKeyState] {
        guard let json, let data = json.data(using: .utf8) else { return [:] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([String: ThresholdKeyState].self, from: data)) ?? [:]
    }
}
