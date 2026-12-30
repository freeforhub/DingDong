import XCTest

@testable import Engine

final class FeedbackTests: XCTestCase {
    func testReplyContent() throws {
        XCTAssertEqual(try Reply(prompt: "叮咚鸡", text: "大狗叫！").match, true)
        XCTAssertEqual(try Reply(prompt: "叮咚鸡", text: "汪汪！").match, false)
        XCTAssertNil(try Reply(prompt: "Hello", text: "大狗叫").match)
        XCTAssertThrowsError(try Reply(prompt: "叮咚鸡", text: "  \n"))
    }

    func testDiagnosis() {
        for (raw, hint) in [
            ("You've hit your usage limit", "额度已用尽"),
            ("429 Too Many Requests", "过频"),
            ("authentication required", "登录"),
            ("invalid reasoning effort", "推理强度"),
            ("model_not_found", "模型"),
            ("stream disconnected", "连接"),
            ("unexpected argument '--effort'", "CLI"),
            ("timestamp=12342998 effort: high, network error", "连接"), ("unknown server message", "退出码 7"),
        ] {
            let description = Issue.diagnose("private-marker " + raw, code: 7).localizedDescription
            XCTAssertTrue(description.contains(hint), description)
            XCTAssertFalse(description.contains("private-marker"))
        }
    }

    func testQuotaFeedback() {
        XCTAssertTrue(Quota(used: 100, reset: Date(), weekly: 0).blockReason!.contains("预计重置"))
        XCTAssertTrue(Quota(used: 5, reset: nil, weekly: 100).blockReason!.contains("本周"))
        XCTAssertNotNil(Quota(used: 5, reset: nil, weekly: 10, allowed: false).blockReason)
        XCTAssertNil(Quota(used: 5, reset: nil, weekly: 15).blockReason)
    }

    func testModelDiscovery() {
        let models = ModelChoice.parse(
            Data(
                #"{"models":[{"slug":"demo","visibility":"list","supported_reasoning_levels":[{"effort":"low"}]},{"slug":"hidden","visibility":"hide"}]}"#
                    .utf8))
        XCTAssertEqual(models.map(\.slug), ["demo"])
        XCTAssertEqual(models.first?.efforts, ["low"])
    }

    func testRealStderrPath() throws {
        let cli = CLIProcess(name: "Simulator", path: "/bin/sh")
        XCTAssertThrowsError(try cli.run(["-c", "echo 'usage_limit_reached' >&2; exit 1"])) { error in
            XCTAssertTrue(error.localizedDescription.contains("额度已用尽"), error.localizedDescription)
        }
    }
}
