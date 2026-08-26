import WidgetKit
import SwiftUI

@main
struct GrokUsageWidgetBundle: WidgetBundle {
    var body: some Widget {
        GrokUsageWidget()
    }
}

struct GrokUsageWidget: Widget {
    let kind = "GrokUsageWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: UsageProvider()) { entry in
            UsageWidgetView(entry: entry)
                .containerBackground(.background, for: .widget)
        }
        .configurationDisplayName("Grok Usage")
        .description("Weekly, product, and prepaid limits for Grok Build.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
