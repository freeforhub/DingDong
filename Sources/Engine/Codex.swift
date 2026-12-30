import Foundation

public struct Issue: LocalizedError {
    public let errorDescription: String?
    init(_ value: String) { errorDescription = value }
}

public struct Codex: Harness {
    public let name = "Codex"
    let path: String
    let model: String?
    let effort: String?
    public init(path: String = "", model: String? = nil, effort: String? = nil) {
        self.model = model
        self.effort = effort
        self.path =
            path.isEmpty
            ? [
                "/Applications/ChatGPT.app/Contents/Resources/codex-cli/bin/codex",
                "/Applications/Codex.app/Contents/Resources/codex",
                "/opt/homebrew/bin/codex", "/usr/local/bin/codex",
            ].first(where: FileManager.default.isExecutableFile) ?? "" : path
    }
    public var location: String { path }
    typealias Object = [String: Any]

    func run(_ args: [String], input: String = "", rpc: Bool = false) throws -> Data {
        try CLIProcess(name: name, path: path).run(args, input: input, rpc: rpc)
    }

    static let request = """
        {"method":"initialize","id":1,"params":{"clientInfo":{"name":"dingdong","version":"1.0"}}}
        {"method":"initialized"}
        {"id":2,"method":"account/rateLimits/read","params":null}

        """
    public func read() throws -> Quota {
        try Self.decode(run(["app-server"], input: Self.request, rpc: true))
    }

    static func decode(_ data: Data) throws -> Quota {
        let response = try JSONSerialization.jsonObject(with: data) as? Object
        if let error = response?["error"] as? Object, let message = error["message"] as? String {
            throw Issue.diagnose(message)
        }
        let result = response?["result"] as? Object
        let map = result?["rateLimitsByLimitId"] as? Object
        guard let limits = (map?["codex"] ?? result?["rateLimits"]) as? Object,
            var q = parse(limits)
        else { throw Issue("未获取到 5 小时额度，请检查 ChatGPT 登录和网络") }
        q.allowed = result?["ordinaryUsageAllowed"] as? Bool
        return q
    }

    static func parse(_ limits: Object) -> Quota? {
        let windows = ["primary", "secondary"].compactMap { limits[$0] as? Object }
        func window(_ minutes: Int) -> Object? {
            windows.first { ($0["windowDurationMins"] ?? $0["window_minutes"]) as? Int == minutes }
        }
        func percent(_ obj: Object?) -> Int? {
            guard let n = (obj?["usedPercent"] ?? obj?["used_percent"]) as? NSNumber,
                (0...100).contains(n.doubleValue)
            else { return nil }
            return Int(ceil(n.doubleValue))
        }
        guard let five = window(300), let used = percent(five) else { return nil }
        let timestamp = (five["resetsAt"] ?? five["resets_at"]) as? Double
        return Quota(
            used: used, reset: timestamp.map { Date(timeIntervalSince1970: $0) },
            weekly: percent(window(10080)))
    }

    public func cached() -> Quota? {
        let fm = FileManager.default
        let root = fm.homeDirectoryForCurrentUser.appendingPathComponent(".codex/sessions")
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.dateFormat = "yyyy/MM/dd"
        for offset in 0...1 {
            let folder = root.appendingPathComponent(
                format.string(from: Date().addingTimeInterval(Double(-86400 * offset))))
            let files =
                (try? fm.contentsOfDirectory(
                    at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
            func modified(_ url: URL) -> Date {
                (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate)
                    ?? .distantPast
            }
            for file in files.filter({ $0.pathExtension == "jsonl" }).sorted(by: {
                modified($0) > modified($1)
            }).prefix(8) {
                guard let handle = try? FileHandle(forReadingFrom: file) else { continue }
                defer { try? handle.close() }
                guard let size = try? handle.seekToEnd() else { continue }
                try? handle.seek(toOffset: size > 524288 ? size - 524288 : 0)
                guard let data = try? handle.read(upToCount: 524288) else { continue }
                for line in data.split(separator: 10).reversed()
                where line.range(of: Data("\"rate_limits\"".utf8)) != nil {
                    if let event = try? JSONSerialization.jsonObject(with: line) as? Object,
                        let payload = event["payload"] as? Object,
                        payload["type"] as? String == "token_count",
                        let limits = payload["rate_limits"] as? Object, let quota = Self.parse(limits)
                    {
                        return quota
                    }
                }
            }
        }
        return nil
    }

    @discardableResult public func send(_ message: String) throws -> Reply {
        let status = try run(["login", "status"])
        guard String(decoding: status, as: UTF8.self).contains("Logged in using ChatGPT") else {
            throw Issue("请先使用 ChatGPT 账号登录 Codex")
        }
        var args = [
            "exec", "--ephemeral", "--ignore-user-config", "--ignore-rules", "--skip-git-repo-check",
            "--sandbox", "read-only", "--no-read-memories", "--no-subagents", "--web-search", "disabled",
        ]
        if let model { args += ["--model", model] }
        if let effort { args += ["--effort", effort] }
        let data = try CLIProcess(name: name, path: path).run(
            args + ["-"], input: message, finalMessage: true)
        return try Reply(prompt: message, text: String(decoding: data, as: UTF8.self))
    }
}
