import Foundation

/// 会话生命周期的入口。
///
/// 对外的部分刻意不公开：`configure` 会挂好 UIApplication 的生命周期通知，
/// 接入方不需要自己调。保留 internal 是为了让测试能直接驱动会话状态。
extension AppTool {
    /// 进入前台：开始（或恢复）会话。
    static func resumeSession() {
        shared._resume()
    }

    /// 退到后台：记录时间并发送队列。
    static func pauseSession() {
        shared._pause()
    }
}
