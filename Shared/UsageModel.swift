import Foundation

// MARK: - Severity

public enum Severity: String, Codable, Sendable, Equatable {
    case normal
    case warning
    case high
    case critical

    public static func from(percent: Double) -> Severity {
        switch percent {
        case ..<60: return .normal
        case ..<80: return .warning
        case ..<95: return .high
        default: return .critical
        }
    }
}

// MARK: - Display model

public struct LimitBar: Codable, Sendable, Equatable {
    public var percent: Double
    public var resetsAt: Date?
    public var severity: Severity

    public init(percent: Double, resetsAt: Date?, severity: Severity? = nil) {
        self.percent = min(100, max(0, percent))
        self.resetsAt = resetsAt
        self.severity = severity ?? .from(percent: percent)
    }
}

/// One row in the widget. Grok reports a weekly (or monthly) pool plus optional per-product and
/// on-demand windows, so rows are data-driven rather than hard-coded to a 5-hour + weekly pair.
public struct UsageWindow: Codable, Sendable, Equatable, Identifiable {
    public var id: String
    public var title: String
    public var menuLabel: String?
    public var bar: LimitBar
    public var detail: String?

    public init(id: String, title: String, menuLabel: String?, bar: LimitBar, detail: String? = nil) {
        self.id = id
        self.title = title
        self.menuLabel = menuLabel
        self.bar = bar
        self.detail = detail
    }
}

public struct CreditBalance: Codable, Sendable, Equatable {
    public var balance: String?
    public var unlimited: Bool

    public init(balance: String?, unlimited: Bool) {
        self.balance = balance
        self.unlimited = unlimited
    }
}

/// The only persisted data: display-ready limits, reset times, plan, and prepaid totals. Raw ACP
/// messages, credentials, email addresses, account IDs, and host metadata never enter this type
/// and therefore cannot reach disk.
public struct UsageSnapshot: Codable, Sendable, Equatable {
    public var fetchedAt: Date
    public var planLabel: String
    public var windows: [UsageWindow]
    public var creditBalance: CreditBalance?
    public var stale: Bool
    public var error: String?

    public init(fetchedAt: Date,
                planLabel: String,
                windows: [UsageWindow],
                creditBalance: CreditBalance?,
                stale: Bool,
                error: String?) {
        self.fetchedAt = fetchedAt
        self.planLabel = planLabel
        self.windows = windows
        self.creditBalance = creditBalance
        self.stale = stale
        self.error = error
    }

    public var hasData: Bool {
        !windows.isEmpty || creditBalance != nil
    }

    public static func noData(now: Date = Date(), error: String? = nil) -> UsageSnapshot {
        UsageSnapshot(
            fetchedAt: now,
            planLabel: "Grok",
            windows: [],
            creditBalance: nil,
            stale: true,
            error: error ?? "Waiting for first update — is Grok Usage running?"
        )
    }

    /// Representative data for the WidgetKit gallery only. A real load miss always uses noData().
    public static func placeholder(now: Date = Date()) -> UsageSnapshot {
        UsageSnapshot(
            fetchedAt: now,
            planLabel: "SuperGrok",
            windows: [
                UsageWindow(
                    id: "preview:weekly",
                    title: "Weekly",
                    menuLabel: "W",
                    bar: LimitBar(percent: 42, resetsAt: now.addingTimeInterval(4 * 86_400))
                ),
                UsageWindow(
                    id: "preview:build",
                    title: "Grok Build",
                    menuLabel: "B",
                    bar: LimitBar(percent: 18, resetsAt: now.addingTimeInterval(4 * 86_400))
                ),
            ],
            creditBalance: nil,
            stale: false,
            error: nil
        )
    }
}

// MARK: - Labels

public func planLabel(_ raw: String?) -> String {
    guard let raw else { return "Grok" }
    let cleaned = safeDisplayLabel(raw) ?? ""
    guard !cleaned.isEmpty else { return "Grok" }
    switch cleaned.lowercased() {
    case "free": return "Free"
    case "super grok", "supergrok", "super_grok": return "SuperGrok"
    case "super grok heavy", "supergrok heavy", "supergrok_heavy", "super_grok_heavy":
        return "SuperGrok Heavy"
    case "x premium", "x_premium", "xpremium": return "X Premium"
    case "x premium+","x premium plus", "x_premium_plus", "premium+": return "X Premium+"
    default:
        return cleaned.count <= 40 ? cleaned : "Grok"
    }
}

public func periodLabel(type: String?, start: Date?, end: Date?) -> String {
    let folded = type?.uppercased() ?? ""
    if folded.contains("WEEK") { return "Weekly" }
    if folded.contains("MONTH") { return "Monthly" }
    if let start, let end {
        let days = end.timeIntervalSince(start) / 86_400
        if days >= 4 && days <= 12 { return "Weekly" }
        if days >= 20 && days <= 45 { return "Monthly" }
    }
    return "Current period"
}

public func shortPeriodLabel(_ title: String) -> String {
    switch title {
    case "Weekly": return "W"
    case "Monthly": return "M"
    case "Current period": return "P"
    case "On-demand": return "OD"
    default:
        let word = title.split(whereSeparator: { $0.isWhitespace || $0 == "-" }).last.map(String.init) ?? title
        let letters = word.filter { $0.isLetter || $0.isNumber }
        return letters.isEmpty ? "U" : String(letters.prefix(1)).uppercased()
    }
}

public func productTitle(_ raw: String) -> String {
    let folded = raw
        .replacingOccurrences(of: "PRODUCT_", with: "")
        .replacingOccurrences(of: "-", with: "_")
        .uppercased()
    switch folded {
    case "GROK_BUILD", "GROKBUILD", "BUILD": return "Grok Build"
    case "GROK_CHAT", "GROKCHAT", "CHAT": return "Chat"
    case "IMAGINE", "GROK_IMAGINE": return "Imagine"
    case "VOICE", "GROK_VOICE": return "Voice"
    case "API": return "API"
    default:
        return safeDisplayLabel(raw.replacingOccurrences(of: "_", with: " ")) ?? "Additional limit"
    }
}

/// Limit IDs and product slugs become notification thread keys. Restrict them to a small alphabet.
public func stableID(_ raw: String) -> String {
    let allowed = raw.lowercased().unicodeScalars.map { scalar -> Character in
        switch scalar.value {
        case 45, 48...57, 95, 97...122: return Character(String(scalar))
        default: return "-"
        }
    }
    let value = String(allowed.prefix(80))
    return value.isEmpty ? "limit" : value
}

public func safeDisplayLabel(_ raw: String?) -> String? {
    guard let raw else { return nil }
    let punctuation = CharacterSet(charactersIn: "-+()./")
    let mapped = raw.prefix(80).unicodeScalars.map { scalar -> Character in
        CharacterSet.alphanumerics.contains(scalar)
            || CharacterSet.whitespaces.contains(scalar)
            || punctuation.contains(scalar) ? Character(String(scalar)) : " "
    }
    let collapsed = String(mapped)
        .split(whereSeparator: { $0.isWhitespace })
        .joined(separator: " ")
    return collapsed.isEmpty ? nil : collapsed
}

/// Official billing amounts are USD cents (`{ "val": 1250 }` → `$12.50`).
public func usdCentsString(_ cents: Int64) -> String {
    let negative = cents < 0
    let magnitude = cents == Int64.min ? Int64.max : abs(cents)
    let dollars = magnitude / 100
    let remainder = magnitude % 100
    return String(format: "%@%lld.%02lld", negative ? "-" : "", dollars, remainder)
}
