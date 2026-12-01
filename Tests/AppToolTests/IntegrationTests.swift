import XCTest
@testable import AppTool

/// 端到端用例：真的发到一台跑着的服务上。
///
/// 需要显式提供环境变量才会跑，否则跳过 —— CI 里不应该依赖外部服务：
///
/// ```bash
/// APPTool_INGEST_URL=http://127.0.0.1:8080/api/v1/ingest \
/// APPTool_INGEST_KEY=<ingest_key> \
/// swift test --filter IntegrationTests
/// ```
final class IntegrationTests: XCTestCase {
    func testEventsReachServer() throws {
        let env = ProcessInfo.processInfo.environment
        guard let urlString = env["APPTool_INGEST_URL"],
              let key = env["APPTool_INGEST_KEY"],
              let url = URL(string: urlString) else {
            throw XCTSkip("未设置 APPTool_INGEST_URL / APPTool_INGEST_KEY，跳过端到端用例")
        }

        var config = AppToolConfig(key: key)
        config.endpoint = url      // internal：测试专用，产品里没有这个开关
        Tuning.maxBatchSize = 5    // 让测试快速攒满一批
        Tuning.flushInterval = 0.2
        AppTool.configure(config)

        AppTool.resumeSession()
        AppTool.track("checkout_start", props: ["step": 1, "nested": ["x": 1], "ok": true])
        AppTool.trackScreen("integration_test")
        AppTool.flush()

        XCTAssertTrue(AppTool.waitUntilFlushed(timeout: 10), "队列应在 10 秒内清空")
    }
}
