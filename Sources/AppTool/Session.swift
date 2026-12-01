import Foundation

/// 会话生命周期的公开入口。
///
/// 用 UIKit AppDelegate 或 SwiftUI 的 scenePhase 都能驱动它：
///   - `.appToolAutoTrack()` 已经自动接好
///   - 手动接管时，在 didBecomeActive 调 `resumeSession()`，
///     在 didEnterBackground 调 `pauseSession()`
public extension AppTool {
    /// 进入前台：开始（或恢复）会话。
    static func resumeSession() {
        shared._resume()
    }

    /// 退到后台：记录时间并发送队列。
    static func pauseSession() {
        shared._pause()
    }
}
