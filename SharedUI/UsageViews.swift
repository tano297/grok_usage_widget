import SwiftUI

struct ProgressBarView: View {
    let fraction: Double
    let color: Color

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.12))
                Capsule()
                    .fill(color)
                    .frame(width: max(3, geometry.size.width * min(1, max(0, fraction))))
            }
        }
    }
}

struct LimitRow: View {
    let window: UsageWindow
    let now: Date
    var compact = false
    var showMetadata = true

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 2 : 3) {
            HStack(spacing: 4) {
                Text(window.title)
                    .font(.system(size: compact ? 11 : 12, weight: .medium))
                    .lineLimit(1)
                Spacer(minLength: 4)
                if window.bar.severity.showsWarningGlyph {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 9))
                        .foregroundStyle(window.bar.severity.color)
                }
                Text(percentString(window.bar.percent))
                    .font(.system(size: compact ? 11 : 12, weight: .semibold))
                    .foregroundStyle(window.bar.severity.color)
                    .monospacedDigit()
            }
            ProgressBarView(fraction: window.bar.percent / 100, color: window.bar.severity.color)
                .frame(height: compact ? 5 : 6)
            if showMetadata, window.detail != nil || window.bar.resetsAt != nil {
                HStack(spacing: 6) {
                    if let detail = window.detail {
                        Text(detail).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    if let reset = window.bar.resetsAt {
                        Text("resets in \(countdownString(to: reset, from: now))")
                    }
                }
                .font(.system(size: compact ? 9 : 10))
                .foregroundStyle(.secondary)
                .monospacedDigit()
            }
        }
    }
}

struct CreditBalanceRow: View {
    let credits: CreditBalance
    var compact = false

    var body: some View {
        HStack(spacing: 4) {
            Label("Prepaid", systemImage: "creditcard")
                .font(.system(size: compact ? 10 : 12, weight: .medium))
            Spacer(minLength: 4)
            Text(value)
                .font(.system(size: compact ? 10 : 12))
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
    }

    private var value: String {
        if credits.unlimited { return "Unlimited" }
        if let balance = credits.balance { return "$\(balance) remaining" }
        return "Available"
    }
}

struct UsageList: View {
    let snapshot: UsageSnapshot
    let now: Date
    var compact = false
    var spacing: CGFloat? = nil
    var showMetadata = true
    var maxWindows: Int? = nil

    var body: some View {
        let limit = maxWindows ?? snapshot.windows.count
        let displayed = Array(snapshot.windows.prefix(limit))
        let hidden = max(0, snapshot.windows.count - displayed.count)

        VStack(alignment: .leading, spacing: spacing ?? (compact ? 7 : 10)) {
            ForEach(displayed) { window in
                LimitRow(window: window, now: now, compact: compact, showMetadata: showMetadata)
            }
            if hidden > 0 {
                Text("+\(hidden) more limit\(hidden == 1 ? "" : "s") in the menu")
                    .font(.system(size: compact ? 9 : 10))
                    .foregroundStyle(.secondary)
            }
            if let credits = snapshot.creditBalance {
                CreditBalanceRow(credits: credits, compact: compact)
            }
        }
    }
}

struct FreshnessRow: View {
    let snapshot: UsageSnapshot
    var dotSize: CGFloat = 7
    var font: Font = .caption2

    var body: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(snapshot.stale ? Color.orange : GrokTheme.accent)
                .frame(width: dotSize, height: dotSize)
            (Text(snapshot.stale ? "Stale · " : "Updated ")
             + Text(snapshot.fetchedAt, style: .relative))
                .foregroundStyle(snapshot.stale ? Color.orange : Color.secondary)
        }
        .font(font)
    }
}

struct UsageRing: View {
    let percent: Double
    let severity: Severity

    var body: some View {
        ZStack {
            Circle().stroke(Color.primary.opacity(0.12), lineWidth: 7)
            Circle()
                .trim(from: 0, to: min(1, max(0, percent / 100)))
                .stroke(severity.color, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text(percentString(percent))
                .font(.system(size: 15, weight: .bold))
                .monospacedDigit()
        }
    }
}
