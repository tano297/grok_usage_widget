import Foundation

/// Parse RFC 3339 timestamps from Grok billing, including fractional seconds and explicit offsets
/// such as `2026-06-08T00:00:00.404090+00:00`.
public func parseISODate(_ value: String?) -> Date? {
    guard let value, !value.isEmpty else { return nil }

    let withFraction = ISO8601DateFormatter()
    withFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    if let date = withFraction.date(from: value) { return date }

    let plain = ISO8601DateFormatter()
    plain.formatOptions = [.withInternetDateTime]
    if let date = plain.date(from: value) { return date }

    if let fraction = value.range(of: #"\.\d+"#, options: .regularExpression) {
        var stripped = value
        stripped.removeSubrange(fraction)
        if let date = plain.date(from: stripped) { return date }
    }
    return nil
}

public func countdownString(to date: Date, from now: Date) -> String {
    let seconds = Int(date.timeIntervalSince(now))
    if seconds <= 0 { return "now" }
    let days = seconds / 86_400
    let hours = (seconds % 86_400) / 3_600
    let minutes = (seconds % 3_600) / 60
    if days > 0 { return hours > 0 ? "\(days)d \(hours)h" : "\(days)d" }
    if hours > 0 { return "\(hours)h \(minutes)m" }
    return "\(minutes)m"
}

public func percentString(_ percent: Double) -> String {
    "\(Int(percent.rounded()))%"
}

public func shortDateString(_ date: Date, calendar: Calendar = .current) -> String {
    let formatter = DateFormatter()
    formatter.calendar = calendar
    formatter.locale = Locale.current
    formatter.setLocalizedDateFormatFromTemplate("MMMd")
    return formatter.string(from: date)
}
