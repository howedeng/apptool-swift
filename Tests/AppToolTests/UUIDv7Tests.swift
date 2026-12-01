import XCTest
@testable import AppTool

final class UUIDv7Tests: XCTestCase {
    func testShape() {
        let id = UUIDv7.generate()
        XCTAssertEqual(id.count, 36, "必须是 36 字符的规范 UUID")

        let parts = id.split(separator: "-")
        XCTAssertEqual(parts.map(\.count), [8, 4, 4, 4, 12])
        XCTAssertEqual(parts[2].first, "7", "第 3 段的最高 4 bit 必须是版本号 7")
    }

    func testVariantBits() {
        for _ in 0..<50 {
            let id = UUIDv7.generate()
            let compact = id.replacingOccurrences(of: "-", with: "")
            let index = compact.index(compact.startIndex, offsetBy: 16)
            let byte = compact[index]
            // 变体是高 2 bit：10xx → 首字符必须是 8/9/a/b
            XCTAssertTrue("89ab".contains(byte), "变体位不对：\(byte)")
        }
    }

    func testTimePrefixIsOrdered() {
        let early = UUIDv7.generate(at: Date(timeIntervalSince1970: 1_700_000_000))
        let late = UUIDv7.generate(at: Date(timeIntervalSince1970: 1_700_001_000))
        XCTAssertLessThan(early, late, "v7 的前缀应该按时间递增")
    }

    func testUniqueness() {
        var seen = Set<String>()
        for _ in 0..<1000 { seen.insert(UUIDv7.generate()) }
        XCTAssertEqual(seen.count, 1000)
    }
}
