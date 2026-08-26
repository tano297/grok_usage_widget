import Foundation

// MARK: - Grok ACP billing response shape

private struct RPCResponse: Decodable {
    struct RPCError: Decodable {
        let code: Int?
        let message: String?
        let data: FlexibleErrorData?
    }

    let id: Int?
    let result: RawBillingResult?
    let error: RPCError?
}

/// ACP errors sometimes put a string in `data`, sometimes an object. Only the text is consumed.
private struct FlexibleErrorData: Decodable {
    let text: String?

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let text = try? container.decode(String.self) {
            self.text = text
            return
        }
        self.text = nil
    }
}

private struct RawCent: Decodable {
    let val: Int64

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        val = try container.decodeIfPresent(Int64.self, forKey: .val) ?? 0
    }

    enum CodingKeys: String, CodingKey { case val }
}

private struct RawPeriod: Decodable {
    let type: String?
    let start: String?
    let end: String?
}

private struct RawProductUsage: Decodable {
    let product: String?
    let usagePercent: Double?
}

private struct RawBillingConfig: Decodable {
    let creditUsagePercent: Double?
    let currentPeriod: RawPeriod?
    let monthlyLimit: RawCent?
    let used: RawCent?
    let onDemandCap: RawCent?
    let onDemandUsed: RawCent?
    let prepaidBalance: RawCent?
    let billingPeriodStart: String?
    let billingPeriodEnd: String?
    let productUsage: [RawProductUsage]?
}

private struct RawBillingResult: Decodable {
    let config: RawBillingConfig?
    let subscriptionTier: String?
    let onDemandEnabled: Bool?

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: DynamicKey.self)
        config = decode(RawBillingConfig.self, from: container, keys: ["config"])
        subscriptionTier = decode(String.self, from: container, keys: ["subscriptionTier", "subscription_tier"])
        onDemandEnabled = decode(Bool.self, from: container, keys: ["onDemandEnabled", "on_demand_enabled"])
    }
}

private struct DynamicKey: CodingKey {
    var stringValue: String
    init?(stringValue: String) { self.stringValue = stringValue }
    var intValue: Int?
    init?(intValue: Int) { nil }
}

private func decode<T: Decodable>(_ type: T.Type,
                                  from container: KeyedDecodingContainer<DynamicKey>,
                                  keys: [String]) -> T? {
    for name in keys {
        guard let key = DynamicKey(stringValue: name) else { continue }
        if let value = try? container.decode(T.self, forKey: key) { return value }
    }
    return nil
}

public enum UsageParseError: Error, Equatable {
    case rpc(String?)
    case missingResult
    case noUsageBars
}

// MARK: - Pure parser

public enum UsageParser {
    public static func parseRPCResponse(_ data: Data, fetchedAt: Date) throws -> UsageSnapshot {
        let response = try JSONDecoder().decode(RPCResponse.self, from: data)
        if let error = response.error {
            let message = [error.message, error.data?.text]
                .compactMap { $0 }
                .first { !$0.isEmpty }
            throw UsageParseError.rpc(message)
        }
        guard let result = response.result else { throw UsageParseError.missingResult }
        return try parse(result, fetchedAt: fetchedAt)
    }

    private static func parse(_ result: RawBillingResult, fetchedAt: Date) throws -> UsageSnapshot {
        guard let config = result.config else { throw UsageParseError.noUsageBars }

        let periodEnd = parseISODate(config.currentPeriod?.end)
            ?? parseISODate(config.billingPeriodEnd)
        let periodStart = parseISODate(config.currentPeriod?.start)
            ?? parseISODate(config.billingPeriodStart)
        let poolTitle = periodLabel(type: config.currentPeriod?.type, start: periodStart, end: periodEnd)

        var windows: [UsageWindow] = []

        if let percent = config.creditUsagePercent {
            windows.append(UsageWindow(
                id: "grok:pool",
                title: poolTitle,
                menuLabel: shortPeriodLabel(poolTitle),
                bar: LimitBar(percent: percent, resetsAt: periodEnd)
            ))
        } else if config.currentPeriod != nil {
            // proto3 omits zero scalars. A typed current period without a percent is 0% used.
            windows.append(UsageWindow(
                id: "grok:pool",
                title: poolTitle,
                menuLabel: shortPeriodLabel(poolTitle),
                bar: LimitBar(percent: 0, resetsAt: periodEnd)
            ))
        } else if let limit = config.monthlyLimit?.val, limit > 0 {
            let used = Double(config.used?.val ?? 0)
            let percent = min(100, max(0, used / Double(limit) * 100))
            windows.append(UsageWindow(
                id: "grok:monthly",
                title: "Monthly",
                menuLabel: "M",
                bar: LimitBar(percent: percent, resetsAt: periodEnd),
                detail: "\(usdCentsString(config.used?.val ?? 0)) / \(usdCentsString(limit))"
            ))
        }

        for product in config.productUsage ?? [] {
            guard let percent = product.usagePercent else { continue }
            let rawName = product.product?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let title = productTitle(rawName.isEmpty ? "Additional limit" : rawName)
            windows.append(UsageWindow(
                id: "grok:product:\(stableID(rawName.isEmpty ? title : rawName))",
                title: title,
                menuLabel: shortPeriodLabel(title),
                bar: LimitBar(percent: percent, resetsAt: periodEnd)
            ))
        }

        let onDemandEnabled = result.onDemandEnabled ?? true
        if onDemandEnabled, let cap = config.onDemandCap?.val, cap > 0 {
            let used = config.onDemandUsed?.val ?? 0
            let percent = min(100, max(0, Double(used) / Double(cap) * 100))
            windows.append(UsageWindow(
                id: "grok:on-demand",
                title: "On-demand",
                menuLabel: windows.contains(where: { $0.menuLabel != nil }) ? nil : "OD",
                bar: LimitBar(percent: percent, resetsAt: periodEnd),
                detail: "\(usdCentsString(used)) / \(usdCentsString(cap))"
            ))
        }

        let credits: CreditBalance?
        if let prepaid = config.prepaidBalance?.val, prepaid > 0 {
            credits = CreditBalance(balance: usdCentsString(prepaid), unlimited: false)
        } else {
            credits = nil
        }

        guard !windows.isEmpty || credits != nil else { throw UsageParseError.noUsageBars }

        return UsageSnapshot(
            fetchedAt: fetchedAt,
            planLabel: planLabel(result.subscriptionTier),
            windows: windows,
            creditBalance: credits,
            stale: false,
            error: nil
        )
    }
}

// MARK: - Process client

private enum UsageClientError: Error {
    case grokNotFound
    case timedOut
    case serverEnded
}

public enum UsageClient {
    static let timeout: TimeInterval = 20

    public static func fetchSnapshot(previous: UsageSnapshot? = nil) async -> UsageSnapshot {
        let result: Result<Data, Error> = await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                continuation.resume(returning: Result { try readBillingResponse() })
            }
        }

        switch result {
        case .success(let data):
            do {
                return try UsageParser.parseRPCResponse(data, fetchedAt: Date())
            } catch {
                return staleSnapshot(previous: previous, message: safeMessage(for: error))
            }
        case .failure(let error):
            return staleSnapshot(previous: previous, message: safeMessage(for: error))
        }
    }

    private static func staleSnapshot(previous: UsageSnapshot?, message: String) -> UsageSnapshot {
        guard var previous else { return .noData(error: message) }
        previous.stale = true
        previous.error = message
        return previous
    }

    private static func safeMessage(for error: Error) -> String {
        if let clientError = error as? UsageClientError {
            switch clientError {
            case .grokNotFound: return "Grok CLI not found. Install Grok Build, then refresh."
            case .timedOut: return "Grok took too long to return usage. Try again."
            case .serverEnded: return "Grok couldn't return usage. Make sure you're signed in."
            }
        }
        if case UsageParseError.rpc(let rawMessage) = error {
            let message = rawMessage?.lowercased() ?? ""
            if message.contains("login") || message.contains("auth") || message.contains("credential") {
                return "Sign in with `grok login`, then refresh."
            }
            if message.contains("method") && message.contains("not found") {
                return "Update Grok CLI to a version that supports usage reporting."
            }
        }
        if case UsageParseError.noUsageBars = error {
            return "Grok returned no usage windows for this account."
        }
        return "Grok couldn't return usage. Try again."
    }

    /// Starts Grok's official local ACP agent, reads only the `_x.ai/billing` response, then
    /// terminates it. The initialization result and unrelated notifications may contain machine
    /// metadata; they are ignored in memory and are never logged or persisted.
    private static func readBillingResponse() throws -> Data {
        guard let command = grokCommand() else { throw UsageClientError.grokNotFound }

        let process = Process()
        process.executableURL = command.executable
        process.arguments = command.arguments + ["agent", "--no-leader", "stdio"]
        process.environment = grokEnvironment()
        process.currentDirectoryURL = URL(fileURLWithPath: homePath(source: ProcessInfo.processInfo.environment),
                                          isDirectory: true)

        let input = Pipe()
        let output = Pipe()
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice

        try process.run()

        let deadline = Date().addingTimeInterval(timeout)
        let timer = DispatchSource.makeTimerSource(queue: .global(qos: .utility))
        timer.schedule(deadline: .now() + timeout)
        timer.setEventHandler {
            if process.isRunning { process.terminate() }
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 1) {
                if process.isRunning { kill(process.processIdentifier, SIGKILL) }
            }
        }
        timer.resume()

        defer {
            timer.cancel()
            try? input.fileHandleForWriting.close()
            try? output.fileHandleForReading.close()
            if process.isRunning {
                process.terminate()
                Thread.sleep(forTimeInterval: 1)
                if process.isRunning { kill(process.processIdentifier, SIGKILL) }
            }
            process.waitUntilExit()
        }

        let initialize = #"{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":1,"clientInfo":{"name":"grok-usage-widget","title":"Grok Usage Widget","version":"1.0.0"},"clientCapabilities":{"fs":{"readTextFile":false,"writeTextFile":false},"terminal":false}}}"#
        input.fileHandleForWriting.write(Data((initialize + "\n").utf8))

        var buffer = Data()
        _ = try readResponse(id: 1, process: process, output: output, buffer: &buffer, deadline: deadline)

        let followUp = [
            #"{"jsonrpc":"2.0","method":"initialized","params":{}}"#,
            #"{"jsonrpc":"2.0","id":2,"method":"_x.ai/billing","params":{}}"#,
        ].joined(separator: "\n") + "\n"
        input.fileHandleForWriting.write(Data(followUp.utf8))

        return try readResponse(id: 2, process: process, output: output, buffer: &buffer, deadline: deadline)
    }

    private static func readResponse(id: Int,
                                     process: Process,
                                     output: Pipe,
                                     buffer: inout Data,
                                     deadline: Date) throws -> Data {
        while process.isRunning || Date() < deadline {
            if let line = nextLine(in: &buffer), isTargetResponse(line, id: id) {
                return line
            }

            let remaining = deadline.timeIntervalSinceNow
            guard remaining > 0 else { break }

            // availableData can block until the child writes; the watchdog kills a wedged grok.
            let chunk = output.fileHandleForReading.availableData
            if chunk.isEmpty {
                if !process.isRunning { break }
                continue
            }
            buffer.append(chunk)
        }

        if let line = nextLine(in: &buffer), isTargetResponse(line, id: id) {
            return line
        }
        if Date() >= deadline { throw UsageClientError.timedOut }
        throw UsageClientError.serverEnded
    }

    private static func nextLine(in buffer: inout Data) -> Data? {
        guard let newline = buffer.firstIndex(of: 0x0A) else { return nil }
        let line = Data(buffer[..<newline])
        buffer.removeSubrange(...newline)
        return line
    }

    private static func isTargetResponse(_ data: Data, id: Int) -> Bool {
        guard !data.isEmpty,
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let value = object["id"] as? NSNumber else { return false }
        return value.intValue == id
    }

    private struct Command {
        let executable: URL
        let arguments: [String]
    }

    private static func grokCommand() -> Command? {
        let environment = ProcessInfo.processInfo.environment
        let home = homePath(source: environment)
        let grokHome = environment["GROK_HOME"].flatMap { $0.isEmpty ? nil : $0 } ?? "\(home)/.grok"
        var candidates: [String] = []
        if let override = environment["GROK_BIN"], !override.isEmpty { candidates.append(override) }
        candidates += [
            "\(grokHome)/bin/grok",
            "\(home)/.grok/bin/grok",
            "\(home)/.local/bin/grok",
            "\(home)/.bun/bin/grok",
            "/opt/homebrew/bin/grok",
            "/usr/local/bin/grok",
        ]
        for directory in pathDirectories(environment["PATH"]) {
            candidates.append("\(directory)/grok")
        }

        if let path = candidates.first(where: { FileManager.default.isExecutableFile(atPath: $0) }) {
            return Command(executable: URL(fileURLWithPath: path), arguments: [])
        }
        return nil
    }

    private static func grokEnvironment() -> [String: String] {
        let source = ProcessInfo.processInfo.environment
        var environment: [String: String] = [:]
        // Do not forward the app's entire environment. Grok needs its home/config location and
        // standard locale/proxy settings, not arbitrary API keys or unrelated process secrets.
        let allowedKeys = [
            "HOME", "USER", "LOGNAME", "SHELL", "TMPDIR", "LANG", "LC_ALL", "LC_CTYPE",
            "GROK_HOME", "XDG_CONFIG_HOME", "XDG_DATA_HOME",
            "HTTP_PROXY", "HTTPS_PROXY", "ALL_PROXY", "NO_PROXY",
            "http_proxy", "https_proxy", "all_proxy", "no_proxy",
            "SSL_CERT_FILE", "SSL_CERT_DIR",
        ]
        for key in allowedKeys {
            if let value = source[key] { environment[key] = value }
        }
        let home = homePath(source: source)
        environment["HOME"] = source["HOME"].flatMap { $0.isEmpty ? nil : $0 } ?? home
        environment["TMPDIR"] = source["TMPDIR"].flatMap { $0.isEmpty ? nil : $0 } ?? NSTemporaryDirectory()
        let grokHome = environment["GROK_HOME"] ?? "\(home)/.grok"
        let additions = [
            "\(grokHome)/bin",
            "\(home)/.grok/bin",
            "\(home)/.local/bin",
            "\(home)/.bun/bin",
            "/opt/homebrew/bin",
            "/usr/local/bin",
            "/usr/bin",
            "/bin",
        ]
        environment["PATH"] = unique(additions + pathDirectories(source["PATH"])).joined(separator: ":")
        environment["NO_COLOR"] = "1"
        return environment
    }

    private static func pathDirectories(_ path: String?) -> [String] {
        (path ?? "").split(separator: ":").map(String.init).filter { !$0.isEmpty }
    }

    private static func homePath(source: [String: String]) -> String {
        if let value = source["HOME"], !value.isEmpty { return value }
        if let password = getpwuid(getuid()), let directory = password.pointee.pw_dir {
            return String(cString: directory)
        }
        return FileManager.default.homeDirectoryForCurrentUser.path
    }

    private static func unique(_ values: [String]) -> [String] {
        var seen = Set<String>()
        return values.filter { seen.insert($0).inserted }
    }
}
