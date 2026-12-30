import XCTest

@testable import Engine

final class AntigravityTests: XCTestCase {
    // Synthetic agy 1.6.5 structure, no personal usage history.
    let fixture = #"""
        {"status":"SUCCESS","command":{"name":"usage","data":{"groups":[
          {"name":"Gemini Models","description":"Models within this group: Gemini A, Gemini B","buckets":[
            {"id":"gemini-weekly","window":"weekly","remaining_fraction":0.891},
            {"id":"gemini-5h","window":"5h","remaining_fraction":0.953,"reset_time":"2030-01-01T10:00:00Z"}]},
          {"name":"Claude and GPT models","description":"Models within this group: Claude A","buckets":[
            {"id":"3p-5h","window":"5h","remaining_fraction":1},
            {"id":"3p-weekly","window":"weekly","remaining_fraction":1}]}
        ]}}}
        """#

    func testGroupedUsage() throws {
        let groups = try Antigravity.parse(Data(fixture.utf8))
        XCTAssertEqual(groups.count, 2)
        XCTAssertNil(Antigravity.selectedQuota(groups, model: nil))
        XCTAssertNil(Antigravity.selectedQuota(groups, model: "missing"))
        let q = try XCTUnwrap(Antigravity.selectedQuota(groups, model: "Gemini B"))
        XCTAssertEqual(q.used, 5)
        XCTAssertEqual(q.weekly, 11)
        XCTAssertEqual(q.reset, ISO8601DateFormatter().date(from: "2030-01-01T10:00:00Z"))
        let other = try XCTUnwrap(Antigravity.selectedQuota(groups, model: "Claude A"))
        XCTAssertEqual(other.used, 0)
        XCTAssertNil(other.reset)
        var plan = Schedule()
        plan.enabled = true
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        plan.restart(at: now)
        XCTAssertFalse(plan.claim(now, quota: q))
        XCTAssertFalse(plan.claim(now, quota: nil))
        plan.restart(at: now)
        XCTAssertTrue(plan.claim(now, quota: other))
    }

    func testRejectInvalidOrDuplicate() {
        for text in [
            "{}", fixture.replacingOccurrences(of: "SUCCESS", with: "ERROR"),
            fixture.replacingOccurrences(of: "0.953", with: "1.1"),
            fixture.replacingOccurrences(of: "0.953", with: "null"),
            fixture.replacingOccurrences(of: "3p-5h", with: "gemini-5h"),
        ] {
            XCTAssertThrowsError(try Antigravity.parse(Data(text.utf8)))
        }
    }

    func testAlmostFullCannotTrigger() throws {
        let text = fixture.replacingOccurrences(of: "0.953", with: "0.9999")
        XCTAssertGreaterThan(try Antigravity.parse(Data(text.utf8))[0].quota.used, 0)
    }

    func testFakeAGY() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        let script = #"""
            #!/bin/sh
            [ -z "$(ls -A)" ] || exit 1
            if [ "$1" = usage ]; then
              [ "$2" = --json ] || exit 5
              cat <<'END'
            \#(fixture)
            END
              exit 0
            fi
            [ "$1" = --model ] && [ "$2" = 'Gemini B' ] || exit 4
            [ "$3" = --effort ] && [ "$4" = high ] && [ "$5" = --output-format ] && [ "$6" = json ] || exit 6
            shift 6
            [ "$#" = 6 ] && [ "$1" = --sandbox ] && [ "$2" = --disable-slash-commands ] || exit 2
            [ "$5" = -p ] && [ "$6" = '叮咚鸡 $(exit 1)' ] || exit 3
            echo '{"status":"SUCCESS","response":"大狗叫"}'
            """#
        try script.write(to: url, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: url.path)
        let agy = Antigravity(path: url.path, model: "Gemini B", effort: "high")
        XCTAssertEqual(try agy.read().used, 5)
        XCTAssertNil(agy.cached())
        XCTAssertEqual(try agy.send("叮咚鸡 $(exit 1)").text, "大狗叫")
        XCTAssertThrowsError(try agy.send("  "))
        XCTAssertThrowsError(try Antigravity(path: url.path + ".missing").read())
    }
}
