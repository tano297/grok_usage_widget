import Foundation
import GrokUsageCore

var failures = 0

func check(_ condition: Bool, _ message: String, line: UInt = #line) {
    if condition {
        print("  ok   \(message)")
    } else {
        failures += 1
        print("  FAIL \(message)  (line \(line))")
    }
}

func equal<T: Equatable>(_ actual: T?, _ expected: T, _ message: String, line: UInt = #line) {
    check(actual == expected, "\(message)  [\(String(describing: actual)) == \(expected)]", line: line)
}

if CommandLine.arguments.contains("--live") {
    let semaphore = DispatchSemaphore(value: 0)
    Task {
        let snapshot = await UsageClient.fetchSnapshot()
        print("LIVE snapshot — plan: \(snapshot.planLabel)\(snapshot.stale ? "  [STALE]" : "")")
        if let error = snapshot.error { print("  error: \(error)") }
        for window in snapshot.windows {
            let reset = window.bar.resetsAt.map { "resets in \(countdownString(to: $0, from: Date()))" } ?? "—"
            let detail = window.detail.map { " · \($0)" } ?? ""
            print("  \(window.title.padding(toLength: 16, withPad: " ", startingAt: 0)) \(percentString(window.bar.percent)) · \(reset)\(detail)")
        }
        if let credits = snapshot.creditBalance {
            print("  Credits: \(credits.unlimited ? "unlimited" : (credits.balance.map { "\($0) remaining" } ?? "available"))")
        }
        semaphore.signal()
    }
    semaphore.wait()
    exit(0)
}

let root = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent()
    .deletingLastPathComponent()
    .deletingLastPathComponent()

func fixture(_ name: String) -> Data {
    try! Data(contentsOf: root.appendingPathComponent("fixtures/\(name).json"))
}

let now = Date(timeIntervalSince1970: 1_767_225_600) // 2026-01-01T00:00:00Z

func parse(_ name: String) -> UsageSnapshot {
    try! UsageParser.parseRPCResponse(fixture(name), fetchedAt: now)
}

func expectParseFailure(_ name: String, expected: UsageParseError, line: UInt = #line) {
    do {
        _ = try UsageParser.parseRPCResponse(fixture(name), fetchedAt: now)
        check(false, "\(name) is rejected", line: line)
    } catch let error as UsageParseError {
        equal(error, expected, "\(name) failure kind", line: line)
    } catch {
        check(false, "\(name) uses UsageParseError", line: line)
    }
}

print("weekly credits config:")
let weekly = parse("weekly")
equal(weekly.planLabel, "SuperGrok", "plan label")
equal(weekly.windows.count, 2, "pool plus product with a percent")
equal(weekly.windows[0].title, "Weekly", "primary period label")
equal(weekly.windows[0].menuLabel, "W", "weekly menu label")
equal(weekly.windows[0].bar.percent, 42.5, "weekly percent")
equal(weekly.windows[0].bar.severity, .normal, "42.5% is normal")
equal(weekly.windows[1].title, "Grok Build", "product title from PRODUCT_GROK_BUILD")
equal(weekly.windows[1].bar.percent, 61.2, "product percent")
check(weekly.creditBalance == nil, "zero prepaid stays hidden")
equal(menuBarSummary(weekly), "W43 B61", "compact summary rounds percents")
check(weekly.windows[0].bar.resetsAt == parseISODate("2026-06-08T00:00:00Z"), "weekly reset parsed")

print("proto3 omitted weekly percent:")
let zero = parse("zero_weekly")
equal(zero.planLabel, "X Premium", "X Premium plan")
equal(zero.windows.count, 1, "typed period without percent is one window")
equal(zero.windows[0].bar.percent, 0, "omitted percent is 0%")
equal(zero.windows[0].title, "Weekly", "period still weekly")

print("legacy monthly units:")
let monthly = parse("monthly_legacy")
equal(monthly.planLabel, "Free", "free plan")
equal(monthly.windows.count, 1, "one monthly window")
equal(monthly.windows[0].title, "Monthly", "monthly title")
equal(monthly.windows[0].bar.percent, 25, "500/2000 cents")
equal(monthly.windows[0].detail, "5.00 / 20.00", "cents formatted without currency guesswork beyond USD cents")
equal(monthly.windows[0].bar.severity, .normal, "25% is normal")

print("products, on-demand, prepaid, fractional timestamps:")
let extra = parse("products_and_ondemand")
equal(extra.planLabel, "SuperGrok Heavy", "heavy plan")
equal(extra.windows.count, 5, "pool + 3 products + on-demand")
equal(extra.windows[0].bar.percent, 92, "pool 92%")
equal(extra.windows[0].bar.severity, .high, "92% is high")
equal(extra.windows[1].title, "Grok Build", "GrokBuild product")
equal(extra.windows[2].title, "API", "Api product")
equal(extra.windows[3].title, "Imagine", "Imagine product")
equal(extra.windows[4].title, "On-demand", "on-demand window")
equal(extra.windows[4].bar.percent, 25, "1250/5000 on-demand")
equal(extra.windows[4].detail, "12.50 / 50.00", "on-demand cents")
equal(extra.creditBalance?.balance, "12.50", "prepaid cents")
check(extra.creditBalance?.unlimited == false, "finite prepaid")
check(extra.windows[0].bar.resetsAt != nil, "fractional RFC3339 reset parsed")
equal(menuBarSummary(extra), "W92 B40 A18 I5", "menu keeps the first four labeled windows")

print("privacy boundary:")
let encoder = JSONEncoder()
encoder.dateEncodingStrategy = .iso8601
encoder.outputFormatting = [.sortedKeys]
let persisted = String(data: try! encoder.encode(weekly), encoding: .utf8)!
check(!persisted.contains("nobody@example.test"), "ignored email cannot reach snapshot")
check(!persisted.contains("fixture-only-not-a-real-id"), "ignored user id cannot reach snapshot")
check(!persisted.contains("fixture_access_token_never_persist"), "token never reaches snapshot")
check(!persisted.lowercased().contains("token"), "snapshot has no token field")
check(!persisted.contains("history"), "billing history is not persisted")
check(!persisted.contains("2026-05-25"), "prior period timestamps are discarded")

print("labels and formatting:")
equal(planLabel("super_grok"), "SuperGrok", "snake super grok")
equal(planLabel("X Premium"), "X Premium", "already-display plan kept")
equal(planLabel("new-plan-not-known-yet"), "new-plan-not-known-yet", "unknown short labels pass through")
equal(planLabel(String(repeating: "x", count: 80)), "Grok", "overlong labels are not echoed")
equal(productTitle("PRODUCT_GROK_CHAT"), "Chat", "chat product")
equal(productTitle("Voice"), "Voice", "voice product")
equal(periodLabel(type: "USAGE_PERIOD_TYPE_MONTHLY", start: nil, end: nil), "Monthly", "monthly enum")
equal(usdCentsString(1250), "12.50", "cents to dollars")
equal(usdCentsString(0), "0.00", "zero cents")
equal(countdownString(to: now.addingTimeInterval(4 * 3_600 + 53 * 60), from: now), "4h 53m", "hour countdown")
equal(countdownString(to: now.addingTimeInterval(2 * 86_400 + 4 * 3_600), from: now), "2d 4h", "day countdown")
equal(percentString(45.6), "46%", "percent rounds")
check(parseISODate("2026-06-08T00:00:00.404090+00:00") != nil, "fractional offset timestamps parse")

print("threshold notifications:")
let reset = now.addingTimeInterval(3_600)
let seeded = ThresholdPlanner.plan(snapshot: UsageSnapshot(
    fetchedAt: now,
    planLabel: "SuperGrok",
    windows: [UsageWindow(id: "weekly", title: "Weekly", menuLabel: "W", bar: LimitBar(percent: 45, resetsAt: reset))],
    creditBalance: nil,
    stale: false,
    error: nil
), state: [:], now: now)
check(seeded.alerts.isEmpty, "first sighting seeds silently")
equal(seeded.state["weekly"]?.bucket, 4, "seeded bucket")

let crossedSnapshot = UsageSnapshot(
    fetchedAt: now,
    planLabel: "SuperGrok",
    windows: [UsageWindow(id: "weekly", title: "Weekly", menuLabel: "W", bar: LimitBar(percent: 61, resetsAt: reset))],
    creditBalance: nil,
    stale: false,
    error: nil
)
let crossed = ThresholdPlanner.plan(snapshot: crossedSnapshot, state: seeded.state, now: now)
equal(crossed.alerts.count, 1, "multi-step increase sends one alert")
equal(crossed.alerts.first?.title, "Grok · Weekly at 60%", "provider and highest crossed threshold")
equal(crossed.alerts.first?.body, "resets in 1h 0m", "alert includes reset")

var stale = crossedSnapshot
stale.stale = true
let stalePlan = ThresholdPlanner.plan(snapshot: stale, state: crossed.state, now: now)
check(stalePlan.alerts.isEmpty, "stale snapshots never alert")
equal(stalePlan.state, crossed.state, "stale snapshot leaves state unchanged")

let roundTrip = ThresholdPlanner.decodeState(ThresholdPlanner.encodeState(crossed.state))
equal(roundTrip["weekly"]?.bucket, 6, "notification state round trip")
check(ThresholdPlanner.decodeState("not-json").isEmpty, "corrupt state fails closed")

print("error and placeholder states:")
expectParseFailure("error", expected: .rpc("Method not found"))
expectParseFailure("auth_error", expected: .rpc("Authentication required to fetch billing data"))
expectParseFailure("missing_result", expected: .missingResult)
expectParseFailure("empty_config", expected: .noUsageBars)
check(UsageSnapshot.noData(now: now).windows.isEmpty, "no-data state fabricates no limits")
check(!UsageSnapshot.placeholder(now: now).stale, "gallery placeholder is explicitly fresh")
equal(UsageSnapshot.placeholder(now: now).planLabel, "SuperGrok", "placeholder plan")

print("grok usage --json (Grok CLI 2.0):")
func parseCLI(_ name: String) -> UsageSnapshot {
    try! UsageParser.parseCLIUsage(fixture(name), fetchedAt: now)
}

func expectCLIFailure(_ name: String, expected: UsageParseError, line: UInt = #line) {
    do {
        _ = try UsageParser.parseCLIUsage(fixture(name), fetchedAt: now)
        check(false, "\(name) is rejected", line: line)
    } catch let error as UsageParseError {
        equal(error, expected, "\(name) failure kind", line: line)
    } catch {
        check(false, "\(name) uses UsageParseError", line: line)
    }
}

let cli = parseCLI("cli_weekly")
equal(cli.planLabel, "Ultra", "plan passes through")
equal(cli.windows.count, 2, "weekly pool plus pay-as-you-go")
equal(cli.windows[0].id, "grok:pool", "same id as the ACP pool, so alert state carries over")
equal(cli.windows[0].title, "Weekly", "weekly period")
equal(cli.windows[0].menuLabel, "W", "weekly menu label")
check(abs(cli.windows[0].bar.percent - 0.42) < 0.0001, "usedPercent is already a percent")
check(cli.windows[0].bar.resetsAt == parseISODate("2026-06-08T00:00:00Z"), "reset parsed")
equal(cli.windows[1].title, "Pay-as-you-go", "pay-as-you-go window")
equal(cli.windows[1].bar.percent, 25, "1250/5000 cents")
equal(cli.windows[1].detail, "12.50 / 50.00", "pay-as-you-go dollars")
check(cli.windows[1].menuLabel == nil, "pay-as-you-go stays out of the menu bar beside the pool")
check(cli.windows[1].bar.resetsAt == nil, "no reset is invented for pay-as-you-go")
check(!cli.stale && cli.error == nil, "fresh")
let cliPersisted = String(data: try! encoder.encode(cli), encoding: .utf8)!
check(!cliPersisted.contains("nobody@example.test"), "ignored email cannot reach snapshot")
check(!cliPersisted.lowercased().contains("token"), "ignored token cannot reach snapshot")

let cliMonthly = parseCLI("cli_monthly_ms")
equal(cliMonthly.planLabel, "SuperGrok", "plan label normalized")
equal(cliMonthly.windows.count, 1, "disabled pay-as-you-go is hidden")
equal(cliMonthly.windows[0].title, "Monthly", "monthly period")
equal(cliMonthly.windows[0].bar.percent, 64.5, "monthly percent")
check(cliMonthly.windows[0].bar.resetsAt == Date(timeIntervalSince1970: 1_767_830_400), "resetsAtMs parsed")

expectCLIFailure("cli_signed_out", expected: .status("not_signed_in"))
expectCLIFailure("cli_no_limits", expected: .noUsageBars)

print(String(repeating: "-", count: 40))
if failures == 0 {
    print("ALL CHECKS PASSED")
    exit(0)
}
print("\(failures) CHECK(S) FAILED")
exit(1)
