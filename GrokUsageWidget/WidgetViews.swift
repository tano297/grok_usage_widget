import WidgetKit
import SwiftUI

struct UsageWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: UsageEntry

    var body: some View {
        switch family {
        case .systemSmall: SmallUsageView(entry: entry)
        default: MediumUsageView(entry: entry)
        }
    }
}

struct MediumUsageView: View {
    let entry: UsageEntry

    var body: some View {
        let snapshot = entry.snapshot
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                GrokMark(size: 18)
                Text("Grok").font(.system(size: 13, weight: .bold))
                Text(snapshot.planLabel).font(.system(size: 12)).foregroundStyle(.secondary)
                Spacer()
                Button(intent: RefreshUsageIntent()) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 11, weight: .semibold))
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
            }

            if !snapshot.hasData {
                Spacer()
                Text(snapshot.error ?? "No usage data yet")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                Spacer()
            } else {
                ViewThatFits(in: .vertical) {
                    content(snapshot, spacing: 8, showMetadata: true, showFreshness: true, maxWindows: nil)
                    content(snapshot, spacing: 5, showMetadata: true, showFreshness: true, maxWindows: nil)
                    content(snapshot, spacing: 4, showMetadata: false, showFreshness: true, maxWindows: nil)
                    content(snapshot, spacing: 3, showMetadata: false, showFreshness: false, maxWindows: 3)
                    content(snapshot, spacing: 2, showMetadata: false, showFreshness: false, maxWindows: 2)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
    }

    private func content(_ snapshot: UsageSnapshot,
                         spacing: CGFloat,
                         showMetadata: Bool,
                         showFreshness: Bool,
                         maxWindows: Int?) -> some View {
        VStack(alignment: .leading, spacing: spacing) {
            UsageList(
                snapshot: snapshot,
                now: entry.date,
                compact: true,
                spacing: spacing,
                showMetadata: showMetadata,
                maxWindows: maxWindows
            )
            if showFreshness {
                FreshnessRow(snapshot: snapshot, dotSize: 6, font: .system(size: 9))
            }
        }
    }
}

struct SmallUsageView: View {
    let entry: UsageEntry

    var body: some View {
        let snapshot = entry.snapshot
        let highest = snapshot.windows.max { $0.bar.percent < $1.bar.percent }

        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                GrokMark(size: 17)
                Text(snapshot.planLabel)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Button(intent: RefreshUsageIntent()) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 10, weight: .semibold))
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
            }

            if let highest {
                UsageRing(percent: highest.bar.percent, severity: highest.bar.severity)
                    .frame(width: 58, height: 58)
                    .frame(maxWidth: .infinity, alignment: .center)
                Text("\(highest.title) · \(highest.bar.resetsAt.map { countdownString(to: $0, from: entry.date) } ?? "—")")
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .center)
                FreshnessRow(snapshot: snapshot, dotSize: 5, font: .system(size: 8))
                    .frame(maxWidth: .infinity, alignment: .center)
            } else {
                Spacer()
                Text(snapshot.error ?? "No data")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, alignment: .center)
                Spacer()
            }
        }
    }
}
