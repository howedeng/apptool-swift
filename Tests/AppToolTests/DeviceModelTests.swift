import XCTest
@testable import AppTool

final class DeviceModelTests: XCTestCase {
    /// 机型标识应该能取到，且只含服务端接受的字符。
    func testModelIsReadableAndWellFormed() {
        let model = DeviceModel.current()

        // 在模拟器/单测进程里也应该能拿到（SIMULATOR_MODEL_IDENTIFIER 或 uname）
        XCTAssertFalse(model.isEmpty, "机型为空，接入方就拿不到机型分布")

        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789,._-")
        XCTAssertNil(model.rangeOfCharacter(from: allowed.inverted), "机型里出现了服务端会拒绝的字符: \(model)")
        XCTAssertLessThanOrEqual(model.count, 32, "机型超长，服务端会截断")
    }

    /// 事件里的 Context 必须带上 model 字段（漏了的话服务端收到空串）。
    func testEventContextCarriesModel() throws {
        let ctx = Context(platform: "ios", os: "18.3", app: "1.0", build: "1",
                          locale: "zh_CN", device: "phone", model: "iPhone15,3",
                          isDebug: false, sdk: "test")
        let data = try JSONEncoder().encode(ctx)
        let json = try XCTUnwrap(String(data: data, encoding: .utf8))
        XCTAssertTrue(json.contains("\"model\":\"iPhone15,3\""), "Context 编码里没有 model: \(json)")
    }
}

/// 上下文只算一次：连发多条事件时，设备信息来自同一份快照。
final class ContextCachingTests: XCTestCase {
    func testContextIsStableAcrossCalls() {
        let a = AppTool.shared.contextForTesting()
        let b = AppTool.shared.contextForTesting()
        XCTAssertEqual(a.os, b.os)
        XCTAssertEqual(a.model, b.model)
        XCTAssertEqual(a.device, b.device)
        XCTAssertEqual(a.sdk, b.sdk)
    }
}

/// isDebug 要随事件发出去：控制台靠它区分「开发者自己在测」和真实用户。
final class DebugFlagTests: XCTestCase {
    func testContextCarriesDebugFlag() throws {
        let ctx = Context(platform: "ios", os: "18.3", app: "1.0", build: "1",
                          locale: "zh_CN", device: "phone", model: "iPhone15,3",
                          isDebug: true, sdk: "test")
        let json = try XCTUnwrap(String(data: JSONEncoder().encode(ctx), encoding: .utf8))
        XCTAssertTrue(json.contains("\"isDebug\":true"), "事件里没带 isDebug: \(json)")
    }

    /// 配置里可以强制覆盖：便于在 Release 包里验证这条链路。
    func testConfigCanOverrideDebugFlag() {
        var cfg = AppToolConfig(key: String(repeating: "a", count: 32))
        XCTAssertNil(cfg.isDebug, "默认应交给构建配置判断")
        cfg.isDebug = true
        XCTAssertEqual(cfg.isDebug, true)
    }
}
