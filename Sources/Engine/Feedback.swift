import Foundation

public struct Reply: Sendable {
    public let text: String
    public let match: Bool?

    public init(prompt: String, text: String) throws {
        self.text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !self.text.isEmpty else { throw Issue("未收到最终回复，请先核对用量再重试") }
        match =
            prompt.trimmingCharacters(in: .whitespacesAndNewlines) == "叮咚鸡"
            ? self.text.contains("大狗叫") : nil
    }
    public var summary: String {
        guard let match else { return "已收到回复" }
        return match ? "回复包含「大狗叫」" : "回复未包含「大狗叫」"
    }
}

extension Quota {
    public var blockReason: String? {
        if (weekly ?? 0) >= 100 { return "本周额度已用尽" }
        if used >= 100 {
            return "5 小时额度已用尽"
                + (reset.map { "，预计重置 " + $0.formatted(date: .abbreviated, time: .shortened) } ?? "")
        }
        return allowed == false ? "服务端当前不允许使用订阅额度" : nil
    }
}

// Only fixed descriptions and numeric exit codes reach persistent history.
extension Issue {
    static func diagnose(_ detail: String, code: Int32? = nil) -> Issue {
        let line = detail.lowercased()
        func has(_ tokens: String...) -> Bool { tokens.contains { line.contains($0) } }
        func http(_ status: String) -> Bool {
            line.range(of: "\\b" + status + "\\b", options: .regularExpression) != nil
        }
        if has("weekly limit", "weekly quota", "week_limit", "周额度") { return Issue("本周额度已用尽，请等待重置") }
        if has("5-hour limit", "5 hour limit", "5h limit", "5 小时额度") { return Issue("5 小时额度已用尽，请等待重置") }
        if has(
            "usage_limit_reached", "usage limit", "quota exceeded", "quota exhausted", "insufficient_quota",
            "quota_exceeded", "out of credits", "额度用尽", "额度已用尽")
        {
            return Issue("服务端提示额度已用尽，请刷新额度并查看重置时间")
        }
        if http("429") || has("rate_limit", "rate limit", "too many requests", "resource_exhausted") {
            return Issue("请求过频或服务限流，请稍后重试并核对剩余额度")
        }
        if http("401")
            || has(
                "unauthorized", "not logged in", "authentication required", "unauthenticated",
                "token expired", "invalid_grant", "sign in required")
        {
            return Issue("登录失效或尚未登录，请重新登录对应 CLI")
        }
        if has("unknown flag", "flag provided but not defined", "unexpected argument", "unrecognized option")
        {
            return Issue("当前 CLI 不支持所用参数，请检查版本并升级")
        }
        if has("effort", "reasoning level")
            && has(
                "invalid", "unsupported", "not supported", "not available", "must be", "unknown",
                "does not support")
        {
            return Issue("推理强度不受支持，请改为默认强度")
        }
        if has(
            "model_not_found", "unknown model", "invalid model", "model not found", "unsupported model",
            "model is not supported", "model is not available", "model does not exist",
            "not supported when using codex")
        {
            return Issue("模型不存在或账号无权使用，请切换模型")
        }
        if http("403") || has("forbidden", "permission_denied") { return Issue("访问被拒绝，请检查账号权限和模型访问范围") }
        if has("timed out", "timeout", "deadline exceeded") { return Issue("等待回复超时，请核对用量后再试") }
        if http("503") || http("502") || has("overloaded", "capacity", "server error") {
            return Issue("服务暂时不可用，请稍后重试")
        }
        if has(
            "network", "connection", "dns", "proxy", "tls", "certificate", "error sending request",
            "failed to connect", "stream disconnected")
        {
            return Issue("连接失败，请检查网络、代理和证书")
        }
        if has("permission denied", "operation not permitted") { return Issue("本机拒绝访问，请检查 CLI 文件和运行权限") }
        return Issue(code.map { "CLI 执行失败（退出码 \($0)），未识别到具体原因" } ?? "服务未返回可识别的结果，请检查 CLI 版本")
    }
}

public struct ModelChoice: Decodable, Sendable {
    public let slug: String
    public let efforts: [String]
    private struct Level: Decodable { let effort: String }
    private struct Catalog: Decodable { let models: [ModelChoice] }
    private let visibility: String?
    private enum CodingKeys: String, CodingKey { case slug, visibility, supported_reasoning_levels }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        slug = try c.decode(String.self, forKey: .slug)
        visibility = try c.decodeIfPresent(String.self, forKey: .visibility)
        efforts =
            try c.decodeIfPresent([Level].self, forKey: .supported_reasoning_levels)?.map(\.effort) ?? []
    }
    public static func codex() -> [ModelChoice] {
        let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
            ".codex/models_cache.json")
        guard let data = try? Data(contentsOf: url) else { return [] }
        return parse(data)
    }
    static func parse(_ data: Data) -> [ModelChoice] {
        let catalog = try? JSONDecoder().decode(Catalog.self, from: data)
        return catalog?.models.filter { $0.visibility == "list" && !$0.slug.isEmpty } ?? []
    }
}
