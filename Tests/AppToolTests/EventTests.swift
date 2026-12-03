import XCTest
@testable import AppTool

final class EventTests: XCTestCase {
    func testNormalizeKeepsScalarsOnly() {
        XCTAssertEqual(JSONValue.normalize("hi"), .string("hi"))
        XCTAssertEqual(JSONValue.normalize(42), .int(42))
        XCTAssertEqual(JSONValue.normalize(1.5), .double(1.5))
        XCTAssertEqual(JSONValue.normalize(true), .bool(true))

        // 嵌套与数组直接丢弃：服务端会拒，不如在客户端就收窄
        XCTAssertNil(JSONValue.normalize(["a": 1]))
        XCTAssertNil(JSONValue.normalize([1, 2, 3]))
        XCTAssertNil(JSONValue.normalize(URL(string: "https://x")!))
    }

    func testNormalizeTruncatesLongStrings() {
        let long = String(repeating: "字", count: 400)
        guard case .string(let got)? = JSONValue.normalize(long) else {
            return XCTFail("应归一化为字符串")
        }
        XCTAssertEqual(got.count, 256, "服务端上限 256 字符，SDK 先截断")
    }

    func testBoolIsNotDecodedAsInt() throws {
        let data = try JSONEncoder().encode(["ok": JSONValue.bool(true), "n": JSONValue.int(7)])
        let back = try JSONDecoder().decode([String: JSONValue].self, from: data)
        XCTAssertEqual(back["ok"], .bool(true))
        XCTAssertEqual(back["n"], .int(7))
    }

    func testEnvelopeMatchesProtocolSchema() throws {
        let event = Event(
            id: "01930000-0000-7000-8000-000000000000",
            name: "checkout_start",
            ts: 1_764_547_200_000,
            day: "2026-12-01",
            tz: 480,
            uid: String(repeating: "a", count: 22),
            cohort: "2026-11-01",
            sid: nil,
            ctx: Context(platform: "ios", os: "17.0", app: "1.0.0", build: "1",
                         locale: "zh_Hans_CN", device: "phone", model: "iPhone15,3",
                         isDebug: false, sdk: "apptool-ios/0.3.0"),
            props: ["step": .int(1)]
        )

        let data = try JSONEncoder().encode(Envelope(v: 1, sdk: "apptool-ios/0.1.0", sentAt: 1, batch: [event]))
        let obj = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])

        XCTAssertEqual(obj["v"] as? Int, 1)
        XCTAssertNotNil(obj["sdk"])
        XCTAssertNotNil(obj["sent_at"])
        XCTAssertNil(obj["sentAt"], "信封字段必须是 sent_at 蛇形")

        let batch = try XCTUnwrap(obj["batch"] as? [[String: Any]])
        let e = try XCTUnwrap(batch.first)
        for key in ["id", "name", "ts", "day", "tz", "uid", "cohort", "ctx", "props"] {
            XCTAssertNotNil(e[key], "缺字段 \(key)")
        }
        XCTAssertNil(e["sid"], "没有会话时不该输出 sid")

        let ctx = try XCTUnwrap(e["ctx"] as? [String: Any])
        for key in ["platform", "os", "app", "build", "locale", "device", "sdk"] {
            XCTAssertNotNil(ctx[key], "ctx 缺字段 \(key)")
        }
        let props = try XCTUnwrap(e["props"] as? [String: Any])
        XCTAssertEqual(props["step"] as? Int, 1)
    }
}

final class StoreTests: XCTestCase {
    private var dir: URL!

    override func setUp() {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: dir)
    }

    private func makeEvent(_ name: String) -> Event {
        Event(id: UUIDv7.generate(), name: name, ts: 0, day: "2026-12-01", tz: 480,
              uid: String(repeating: "a", count: 22), cohort: "2026-12-01", sid: nil,
              ctx: Context(platform: "ios", os: "17", app: "1", build: "1",
                           locale: "zh", device: "phone", model: "iPhone15,3",
                           isDebug: false, sdk: "apptool-ios/0.3.0"),
              props: nil)
    }

    func testAppendPeekRemove() throws {
        let store = try XCTUnwrap(Store(directory: dir, maxQueueSize: 100))
        store.append(makeEvent("a"))
        store.append(makeEvent("b"))
        XCTAssertEqual(store.count, 2)

        let peeked = store.peek(limit: 1)
        XCTAssertEqual(peeked.count, 1)
        XCTAssertEqual(peeked[0].name, "a")

        store.remove(ids: [peeked[0].id])
        XCTAssertEqual(store.count, 1)
    }

    func testPersistsAcrossInstances() throws {
        let first = try XCTUnwrap(Store(directory: dir, maxQueueSize: 100))
        first.append(makeEvent("a"))
        first.append(makeEvent("b"))

        // 模拟杀进程后重启
        let second = try XCTUnwrap(Store(directory: dir, maxQueueSize: 100))
        XCTAssertEqual(second.count, 2, "重启后队列应还在")
        XCTAssertEqual(second.peek(limit: 10).map(\.name), ["a", "b"], "顺序不能乱")
    }

    func testDropsOldestWhenFull() throws {
        let store = try XCTUnwrap(Store(directory: dir, maxQueueSize: 3))
        for name in ["a", "b", "c", "d", "e"] { store.append(makeEvent(name)) }

        XCTAssertEqual(store.count, 3)
        XCTAssertEqual(store.peek(limit: 10).map(\.name), ["c", "d", "e"], "应丢最旧的")
    }

    func testCorruptedFileIsTreatedAsEmpty() throws {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: dir.appendingPathComponent("queue.json"))

        let store = try XCTUnwrap(Store(directory: dir, maxQueueSize: 10))
        XCTAssertEqual(store.count, 0, "坏文件不该让 SDK 崩")
    }
}
