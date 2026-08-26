import AppIntents
import WidgetKit

struct RefreshUsageIntent: AppIntent {
    static var title: LocalizedStringResource = "Refresh Grok usage"
    static var description = IntentDescription("Fetch the latest Grok usage now.")

    func perform() async throws -> some IntentResult {
        RefreshSignal.post()
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}
