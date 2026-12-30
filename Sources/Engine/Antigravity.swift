import Foundation

public struct Antigravity: Harness {
    public let name = "Antigravity"
    private let customPath: String
    public let model: String?
    let effort: String?
    public init(path: String = "", model: String? = nil, effort: String? = nil) {
        self.effort = effort
        customPath = path
        self.model = model
    }

    public var location: String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let paths =
            customPath.isEmpty
            ? [
                home + "/.local/bin/agy", "/opt/homebrew/bin/agy", "/usr/local/bin/agy",
                home + "/.antigravity/bin/agy", home + "/.gemini/antigravity/bin/agy",
                "/Applications/Antigravity.app/Contents/Resources/bin/agy",
            ] : [customPath]
        return paths.first(where: FileManager.default.isExecutableFile) ?? ""
    }

    public func cached() -> Quota? { nil }

    public struct Group: Identifiable, Sendable {
        public let id: String
        public let name: String
        public let models: [String]
        public let quota: Quota
    }

    private struct Usage: Decodable {
        let status: String
        let command: Command
        struct Command: Decodable {
            let name: String
            let data: Payload
        }
        struct Payload: Decodable { let groups: [Entry] }
        struct Entry: Decodable {
            let name: String
            let description: String?
            let buckets: [Bucket]
        }
        struct Bucket: Decodable {
            let id: String
            let window: String
            let remaining_fraction: Double?
            let reset_time: String?
        }
    }

    public func groups() throws -> [Group] {
        try Self.parse(CLIProcess(name: name, path: location).run(["usage", "--json"]))
    }

    public func read() throws -> Quota {
        guard let q = Self.selectedQuota(try groups(), model: model) else {
            throw Issue("请选择要跟踪的 Antigravity 模型")
        }
        return q
    }

    public static func selectedQuota(_ groups: [Group], model: String?) -> Quota? {
        let matching = model.map { target in groups.filter { $0.models.contains(target) } } ?? groups
        return matching.count == 1 ? matching[0].quota : nil
    }

    static func parse(_ data: Data) throws -> [Group] {
        guard let result = try? JSONDecoder().decode(Usage.self, from: data),
            result.status == "SUCCESS", result.command.name == "usage"
        else {
            throw Issue("agy 未返回有效额度，请检查登录并运行 agy usage --json")
        }
        func used(_ bucket: Usage.Bucket) throws -> Int {
            guard let left = bucket.remaining_fraction, (0...1).contains(left) else {
                throw Issue("模型组缺少有效的剩余比例，已暂停按额度触发")
            }
            // Only an exact 1.0 is full. Rounding a partially used window to full would send early.
            return left == 1 ? 0 : max(1, 100 - Int((left * 100).rounded()))
        }
        var groups: [Group] = []
        for entry in result.command.data.groups {
            let five = entry.buckets.filter { $0.window == "5h" }
            let weekly = entry.buckets.filter { $0.window == "weekly" }
            guard !five.isEmpty else { continue }
            guard five.count == 1, weekly.count <= 1, !five[0].id.isEmpty,
                !groups.contains(where: { $0.id == five[0].id })
            else {
                throw Issue("agy 返回重复的额度窗口，已暂停按额度触发")
            }
            var reset: Date?
            if let stamp = five[0].reset_time, !stamp.isEmpty {
                let iso = ISO8601DateFormatter()
                reset = iso.date(from: stamp)
                iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
                reset = reset ?? iso.date(from: stamp)
            }
            let quota = try Quota(used: used(five[0]), reset: reset, weekly: weekly.first.map(used))
            let prefix = "Models within this group:"
            let description = entry.description ?? ""
            let models =
                description.hasPrefix(prefix)
                ? description.dropFirst(prefix.count).split(separator: ",").map {
                    $0.trimmingCharacters(in: .whitespacesAndNewlines)
                }.filter { !$0.isEmpty && !$0.hasPrefix("-") } : []
            groups.append(Group(id: five[0].id, name: entry.name, models: models, quota: quota))
        }
        guard !groups.isEmpty else { throw Issue("当前 agy 账号未返回 5 小时额度") }
        return groups
    }

    @discardableResult public func send(_ message: String) throws -> Reply {
        guard !message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw Issue("消息不能为空")
        }
        var args: [String] = []
        if let model { args += ["--model", model] }
        if let effort { args += ["--effort", effort] }
        args += ["--output-format", "json"]
        let output = try CLIProcess(name: name, path: location).run(
            args + [
                "--sandbox", "--disable-slash-commands", "--print-timeout", "75s", "-p", message,
            ])
        guard let object = try? JSONSerialization.jsonObject(with: output) as? [String: Any],
            object["status"] as? String == "SUCCESS", let response = object["response"] as? String
        else {
            throw Issue.diagnose(String(decoding: output, as: UTF8.self))
        }
        return try Reply(prompt: message, text: response)
    }
}
