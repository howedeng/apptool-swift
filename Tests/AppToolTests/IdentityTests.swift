import XCTest
@testable import AppTool

final class IdentityTests: XCTestCase {
    func testUIDShapeAndRotation() {
        let secret = "test-secret"
        let a = Identity.uid(secret: secret, day: "2026-12-01")
        let a2 = Identity.uid(secret: secret, day: "2026-12-01")
        let b = Identity.uid(secret: secret, day: "2026-12-02")

        XCTAssertEqual(a.count, 22, "uid 必须是 22 个 base64url 字符")
        XCTAssertEqual(a, a2, "同一天必须稳定")
        XCTAssertNotEqual(a, b, "跨天必须完全变化")
        XCTAssertFalse(a.contains("+") || a.contains("/") || a.contains("="), "必须是 URL 安全字符")
    }

    func testDayFormat() {
        XCTAssertEqual(Identity.day(of: Date()).count, 10)
        let d = Identity.day(of: Date())
        XCTAssertEqual(d.filter { $0 == "-" }.count, 2)
    }

    func testTimezoneOffsetIsInMinutes() {
        let tz = Identity.tzOffset()
        XCTAssertTrue(tz >= -720 && tz <= 840, "时区偏移应在 ±14 小时内：\(tz)")
    }

    func testDeviceSecretIsStableAndCoherent() {
        let suite = UserDefaults(suiteName: "apptool.tests")!
        suite.removePersistentDomain(forName: "apptool.tests")

        let first = Identity.deviceSecret(defaults: suite)
        let second = Identity.deviceSecret(defaults: suite)
        XCTAssertEqual(first, second, "同一个 UserDefaults 里必须稳定")
        XCTAssertFalse(first.isEmpty)
    }

    func testCohortIsWrittenOnce() {
        let suite = UserDefaults(suiteName: "apptool.tests.cohort")!
        suite.removePersistentDomain(forName: "apptool.tests.cohort")

        let first = Identity.cohort(defaults: suite, now: Date(timeIntervalSince1970: 1_700_000_000))
        let later = Identity.cohort(defaults: suite, now: Date(timeIntervalSince1970: 1_800_000_000))
        XCTAssertEqual(first, later, "安装日只在首次写入，之后不再变")
    }
}
