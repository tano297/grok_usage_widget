import WidgetKit
import SwiftUI

struct UsageEntry: TimelineEntry {
    let date: Date
    let snapshot: UsageSnapshot
}

/// The widget is a read-only renderer. It never launches Grok, accesses credentials, or performs
/// network requests; the menu-bar agent owns refreshes and writes the minimal snapshot.
struct UsageProvider: TimelineProvider {
    func placeholder(in context: Context) -> UsageEntry {
        UsageEntry(date: Date(), snapshot: .placeholder())
    }

    func getSnapshot(in context: Context, completion: @escaping (UsageEntry) -> Void) {
        let snapshot = context.isPreview ? .placeholder() : (SharedStore.load() ?? .noData())
        completion(UsageEntry(date: Date(), snapshot: snapshot))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<UsageEntry>) -> Void) {
        let snapshot = SharedStore.load() ?? .noData()
        let now = Date()
        let entries = (0..<6).map { step in
            UsageEntry(date: now.addingTimeInterval(Double(step) * 300), snapshot: snapshot)
        }
        completion(Timeline(entries: entries, policy: .after(now.addingTimeInterval(900))))
    }
}
