import XCTest
@testable import AppTool

/// 回归测试：configure 时 App 已经在前台，不能死锁。
///
/// 曾经的实现里 setup() 已经持有 stateQueue，却又调用了 resume()，
/// 而 resume() 对同一串行队列再 sync 一次 —— 在 App.init 里配置时必崩。
/// 现在 setup 调 resumeLocked，这里守住它不被改回去。
final class AppToolLifecycleTests: XCTestCase {
    func testConfigureWhileApplicationIsActiveDoesNotDeadlock() {
        let previous = AppTool.shared.applicationIsActive
        defer { AppTool.shared.applicationIsActive = previous }

        // 模拟「配置时 App 已经在前台」—— 正是 App.init 里 configure 的处境
        AppTool.shared.applicationIsActive = { true }

        let done = expectation(description: "configure 正常返回")

        DispatchQueue.global().async {
            // 两次 configure：第一次走 setup，第二次模拟重新配置
            AppTool.configure(key: String(repeating: "a", count: 32))
            AppTool.configure(key: String(repeating: "b", count: 32))
            done.fulfill()
        }

        // 死锁时这里超时失败，而不是把整个测试进程挂住
        wait(for: [done], timeout: 5)
    }
}
