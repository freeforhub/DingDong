import XCTest

@testable import Engine

final class EngineTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let full = Quota(used: 0, reset: nil, weekly: 10)
    func active() -> Schedule {
        var s = Schedule()
        s.enabled = true
        s.restart(at: now)
        return s
    }

    func testResetAndRelaunch() throws {
        var s = active()
        let end = now.addingTimeInterval(60)
        XCTAssertFalse(s.claim(now, quota: Quota(used: 80, reset: end, weekly: nil)))
        XCTAssertFalse(s.claim(now, quota: full))
        XCTAssertTrue(s.claim(end, quota: full))
        let data = try JSONEncoder().encode(s)
        var restored = try JSONDecoder().decode(Schedule.self, from: data)
        XCTAssertFalse(restored.claim(end.addingTimeInterval(120), quota: full))
        XCTAssertTrue(restored.claim(end.addingTimeInterval(18001), quota: full))
    }

    func testUnavailable() {
        var s = active()
        XCTAssertFalse(s.claim(now, quota: nil))
        XCTAssertFalse(s.claim(now, quota: Quota(used: 0, reset: nil, weekly: 100)))
        XCTAssertFalse(s.claim(now, quota: Quota(used: 0, reset: nil, weekly: nil, allowed: false)))
        XCTAssertNil(Codex.parse(["primary": ["window_minutes": 60, "used_percent": 0]]))
        s.enabled = false
        XCTAssertFalse(s.claim(now, quota: full))
        XCTAssertTrue(s.claim(now, quota: nil, manual: true))
    }

    func testDailyWakeAndMiss() {
        var s = active()
        s.automatic = false
        let start = Calendar.current.startOfDay(for: now)
        s.restart(at: start)
        s.times = [60, 120, 180]
        XCTAssertTrue(s.claim(start.addingTimeInterval(3900), quota: nil))
        XCTAssertFalse(s.claim(start.addingTimeInterval(3910), quota: nil))
        XCTAssertFalse(s.claim(start.addingTimeInterval(8000), quota: nil))
        XCTAssertTrue(s.claim(start.addingTimeInterval(10801), quota: nil))
    }

    func testLiveDecode() throws {
        let q = try Codex.decode(
            Data(
                #"{"result":{"ordinaryUsageAllowed":true,"rateLimitsByLimitId":{"codex":{"primary":{"windowDurationMins":300,"usedPercent":62,"resetsAt":1800000000},"secondary":{"windowDurationMins":10080,"usedPercent":21}}}}}"#
                    .utf8))
        XCTAssertEqual(q.used, 62)
        XCTAssertEqual(q.reset, now)
        XCTAssertEqual(q.weekly, 21)
        XCTAssertThrowsError(try Codex.decode(Data("{}".utf8)))
    }

    func testFakeCLI() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        let script = #"""
            #!/bin/sh
            case "$1" in
            login) echo "Logged in using ChatGPT" >&2 ;;
            app-server)
              read a; read b; read c
              echo '{"id":1,"result":{}}'
              echo '{"id":2,"result":{"rateLimits":{"primary":{"windowDurationMins":300,"usedPercent":7}}}}'
              read more ;;
            exec)
              [ "$PWD" != "/" ] && [ -z "$(ls -A)" ] || exit 2
              case "$*" in *--ephemeral*--skip-git-repo-check*--sandbox\ read-only*) ;; *) exit 3;; esac
              [ "$(cat)" = '叮咚鸡 $(exit 1)' ] || exit 4
              case "$*" in *"--model demo --effort low"*) ;; *) exit 5;; esac
              while [ "$1" != "--output-last-message" ]; do shift || exit 6; done
              echo "大狗叫" >&2
              echo "你好" > "$2" ;;
            *) exit 5 ;;
            esac
            """#
        try script.write(to: file, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: file.path)
        let cli = Codex(path: file.path, model: "demo", effort: "low")
        XCTAssertEqual(try cli.read().used, 7)
        XCTAssertEqual(try cli.send("叮咚鸡 $(exit 1)").text, "你好")
    }

    func testLocalReadOnly() throws {
        guard ProcessInfo.processInfo.environment["DINGDONG_LOCAL_TEST"] == "1" else { throw XCTSkip() }
        let cli = Codex()
        XCTAssertNotNil(cli.cached())
        let data = try cli.run(["login", "status"])
        XCTAssertTrue(String(decoding: data, as: UTF8.self).contains("Logged in using ChatGPT"))
    }
}

extension EngineTests {
    func testNewWindowAlreadyInUse() {
        var schedule = active()
        let nextReset = now.addingTimeInterval(17_000)
        let inUse = Quota(used: 1, reset: nextReset, weekly: 12)
        XCTAssertFalse(schedule.claim(now, quota: inUse))
        XCTAssertEqual(schedule.boundary, nextReset)
        XCTAssertFalse(schedule.claim(nextReset, quota: nil))
        XCTAssertTrue(schedule.claim(nextReset, quota: full))
    }

    func testDailySkipsKnownExhaustionAndDoesNotRetry() {
        var schedule = active()
        schedule.automatic = false
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(secondsFromGMT: 0)!
        let start = utc.startOfDay(for: now)
        schedule.restart(at: start)
        schedule.times = [540, 780]
        let morning = start.addingTimeInterval(9 * 3600)
        let empty = Quota(used: 100, reset: nil, weekly: 30)
        XCTAssertFalse(schedule.claim(morning, quota: empty, calendar: utc))
        XCTAssertFalse(schedule.claim(morning.addingTimeInterval(30), quota: full, calendar: utc))
        XCTAssertTrue(schedule.claim(start.addingTimeInterval(13 * 3600), quota: nil, calendar: utc))
    }

    func testManualAttemptStartsCooldown() {
        var schedule = active()
        XCTAssertTrue(schedule.claim(now, quota: nil, manual: true))
        XCTAssertFalse(schedule.claim(now.addingTimeInterval(17_999), quota: full))
        XCTAssertTrue(schedule.claim(now.addingTimeInterval(18_000), quota: full))
    }
}
