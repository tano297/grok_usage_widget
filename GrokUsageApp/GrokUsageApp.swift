import SwiftUI
import AppKit
import WidgetKit
import ServiceManagement

@main
struct GrokUsageApp: App {
    @StateObject private var agent = UsageAgent()

    var body: some Scene {
        MenuBarExtra {
            MenuContent(agent: agent)
        } label: {
            HStack(spacing: 3) {
                Image(systemName: "gauge.medium")
                Text(agent.menuBarText).monospacedDigit()
            }
        }
        .menuBarExtraStyle(.window)
    }
}

@MainActor
final class UsageAgent: ObservableObject {
    @Published private(set) var snapshot: UsageSnapshot?
    @Published private(set) var isRefreshing = false

    let refreshInterval: TimeInterval = 180
    private let minimumFetchInterval: TimeInterval = 20
    private var lastFetchAt = Date.distantPast
    private var timer: Timer?

    init() {
        snapshot = SharedStore.load()

        if !UserDefaults.standard.bool(forKey: "didAutoEnableLoginItem") {
            UserDefaults.standard.set(true, forKey: "didAutoEnableLoginItem")
            setLaunchAtLogin(true)
        }
        if Self.notificationsEnabled { NotificationPoster.shared.prepare() }

        Task { await refresh() }
        timer = Timer.scheduledTimer(withTimeInterval: refreshInterval, repeats: true) { [weak self] _ in
            Task { await self?.refresh() }
        }

        RefreshSignal.startObserving()
        NotificationCenter.default.addObserver(
            forName: RefreshSignal.didRequestRefresh,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { await self?.refresh() }
        }
    }

    func refresh() async {
        guard !isRefreshing else { return }
        let now = Date()
        guard now.timeIntervalSince(lastFetchAt) >= minimumFetchInterval else {
            WidgetCenter.shared.reloadAllTimelines()
            return
        }

        isRefreshing = true
        lastFetchAt = now
        let next = await UsageClient.fetchSnapshot(previous: snapshot)
        try? SharedStore.save(next)
        snapshot = next
        notifyThresholds(for: next)
        isRefreshing = false
        WidgetCenter.shared.reloadAllTimelines()
    }

    static let notificationsEnabledKey = "notificationsEnabled"
    private let thresholdStateKey = "thresholdNotifyState"

    static var notificationsEnabled: Bool {
        UserDefaults.standard.object(forKey: notificationsEnabledKey) == nil
            || UserDefaults.standard.bool(forKey: notificationsEnabledKey)
    }

    private func notifyThresholds(for snapshot: UsageSnapshot) {
        let stored = ThresholdPlanner.decodeState(
            UserDefaults.standard.string(forKey: thresholdStateKey)
        )
        let planned = ThresholdPlanner.plan(snapshot: snapshot, state: stored, now: Date())
        UserDefaults.standard.set(
            ThresholdPlanner.encodeState(planned.state),
            forKey: thresholdStateKey
        )
        if Self.notificationsEnabled { NotificationPoster.shared.post(planned.alerts) }
    }

    var menuBarText: String { menuBarSummary(snapshot) }
}

struct MenuContent: View {
    @ObservedObject var agent: UsageAgent
    @State private var launchAtLogin = (SMAppService.mainApp.status == .enabled)
    @State private var loginItemNote: String?
    @State private var notificationsEnabled = UsageAgent.notificationsEnabled
    @State private var notificationNote: String?
    @State private var now = Date()
    private let tick = Timer.publish(every: 60, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let snapshot = agent.snapshot {
                HStack(spacing: 7) {
                    GrokMark(size: 21)
                    Text("Grok").font(.headline)
                    Text(snapshot.planLabel).font(.subheadline).foregroundStyle(.secondary)
                    Spacer()
                    if agent.isRefreshing { ProgressView().controlSize(.small) }
                }

                if snapshot.hasData {
                    UsageList(snapshot: snapshot, now: now)
                    FreshnessRow(snapshot: snapshot)
                    if snapshot.stale, let error = snapshot.error {
                        Text(error)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                } else {
                    Text(snapshot.error ?? "No usage yet.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                Text("Loading usage…").foregroundStyle(.secondary)
            }

            Divider()

            Toggle("Launch at login", isOn: Binding(
                get: { launchAtLogin },
                set: { enabled in
                    loginItemNote = setLaunchAtLogin(enabled)
                    launchAtLogin = (SMAppService.mainApp.status == .enabled)
                }
            ))
            .toggleStyle(.checkbox)
            .font(.caption)

            if let loginItemNote {
                Button { SMAppService.openSystemSettingsLoginItems() } label: {
                    Label(loginItemNote, systemImage: "exclamationmark.triangle")
                        .font(.caption2)
                        .foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .buttonStyle(.plain)
            }

            Toggle("Notify every 10% used", isOn: Binding(
                get: { notificationsEnabled },
                set: { enabled in
                    notificationsEnabled = enabled
                    UserDefaults.standard.set(enabled, forKey: UsageAgent.notificationsEnabledKey)
                    if enabled { NotificationPoster.shared.prepare() }
                    refreshNotificationNote()
                }
            ))
            .toggleStyle(.checkbox)
            .font(.caption)

            if let notificationNote {
                Button { openNotificationSettings() } label: {
                    Label(notificationNote, systemImage: "exclamationmark.triangle")
                        .font(.caption2)
                        .foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .buttonStyle(.plain)
            }

            Text("Uses Grok Build’s local ACP agent and updates every \(Int(agent.refreshInterval / 60)) min. Tap ↻ on the widget for an instant refresh.")
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .fixedSize(horizontal: false, vertical: true)

            HStack {
                Button {
                    Task { await agent.refresh() }
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
                Spacer()
                Button("Quit") { NSApplication.shared.terminate(nil) }
            }
            .font(.caption)
        }
        .padding(14)
        .frame(width: 310)
        .onReceive(tick) { now = $0 }
        .onAppear {
            now = Date()
            launchAtLogin = (SMAppService.mainApp.status == .enabled)
            refreshNotificationNote()
            Task { await agent.refresh() }
        }
    }

    private func refreshNotificationNote() {
        guard notificationsEnabled else { notificationNote = nil; return }
        Task {
            notificationNote = await NotificationPoster.shared.authorizationDenied()
                ? "Allow notifications for “Grok Usage” in System Settings ▸ Notifications."
                : nil
        }
    }
}

private func openNotificationSettings() {
    if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") {
        NSWorkspace.shared.open(url)
    }
}

@discardableResult
func setLaunchAtLogin(_ enabled: Bool) -> String? {
    do {
        if enabled {
            try SMAppService.mainApp.register()
            if SMAppService.mainApp.status == .requiresApproval {
                return "Enable “Grok Usage” in System Settings ▸ General ▸ Login Items."
            }
        } else {
            try SMAppService.mainApp.unregister()
        }
        return nil
    } catch {
        NSLog("GrokUsage: login item toggle failed")
        return "Couldn't update the login item — open Login Items settings."
    }
}
