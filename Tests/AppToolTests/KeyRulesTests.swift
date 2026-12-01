import XCTest
@testable import AppTool

final class KeyRulesTests: XCTestCase {
    func testTrimsWhitespaceAndNewlines() {
        XCTAssertEqual(KeyRules.normalize("  abc123\n"), "abc123")
        XCTAssertEqual(KeyRules.normalize("\tabc\r\n"), "abc")
    }

    func testStripsQuotesFromCopyPaste() {
        XCTAssertEqual(KeyRules.normalize("\"abc123\""), "abc123")
        XCTAssertEqual(KeyRules.normalize("'abc123'"), "abc123")
        // 引号外面还有空格也要能处理
        XCTAssertEqual(KeyRules.normalize("  \"abc\"  "), "abc")
    }

    func testStripsBearerPrefix() {
        XCTAssertEqual(KeyRules.normalize("Bearer abc123"), "abc123")
        XCTAssertEqual(KeyRules.normalize("bearer abc123"), "abc123")
    }

    func testDetectsIngestKeyShape() {
        XCTAssertTrue(KeyRules.looksLikeIngestKey(String(repeating: "a", count: 32)))
        XCTAssertTrue(KeyRules.looksLikeIngestKey("0123456789abcdef0123456789abcdef"))
        XCTAssertFalse(KeyRules.looksLikeIngestKey("short"))
        XCTAssertFalse(KeyRules.looksLikeIngestKey(String(repeating: "z", count: 32)), "z 不是十六进制")
    }

    func testDetectsURLPastAsKey() {
        XCTAssertTrue(KeyRules.looksLikeURL("https://apptool.cn/api/v1/ingest"))
        XCTAssertTrue(KeyRules.looksLikeURL("HTTP://x"))
        XCTAssertFalse(KeyRules.looksLikeURL("0123456789abcdef0123456789abcdef"))
    }

    /// 最常见的三种粘贴错误，必须都能被纠正或识别
    func testCommonPasteMistakes() {
        let realKey = "0123456789abcdef0123456789abcdef"

        XCTAssertEqual(KeyRules.normalize(" \(realKey)\n"), realKey)
        XCTAssertEqual(KeyRules.normalize("\"\(realKey)\""), realKey)
        XCTAssertTrue(KeyRules.looksLikeURL("https://apptool.cn/api/v1/ingest"))
    }
}
