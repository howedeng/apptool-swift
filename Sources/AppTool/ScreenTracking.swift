#if canImport(SwiftUI)
import SwiftUI

/// 页面曝光的 SwiftUI 写法。底层统一发系统事件 `$screen_view`。
///
/// 有两种用法：
///
/// ```swift
/// // ① 自动用视图类型名（ProductListView → product_list）
/// struct ProductListView: View {
///     var body: some View { ... .appToolScreen() }
/// }
///
/// // ② 显式给名字（推荐用于重要页面：改名不丢历史）
/// ContentView().appToolScreen("home")
/// ```
///
/// 为什么不能「全自动」：SwiftUI 没有公开 API 能知道当前屏幕上的是哪个视图，
/// 只能在视图出现时由视图自己上报 —— 所以每个页面至少要写一次这个修饰符。
public extension View {
    /// 用当前视图的类型名作为页面名，不用自己想名字。
    ///
    /// 类型名会转成事件名规则：去掉 `View` 后缀、驼峰转下划线。
    /// `ProductListView` → `product_list`。
    func appToolScreen() -> some View {
        let name = NameRules.screenName(fromType: String(describing: Self.self))
        return onAppear { AppTool.trackScreen(name) }
    }

    /// 显式指定页面名。
    func appToolScreen(_ name: String) -> some View {
        onAppear { AppTool.trackScreen(name) }
    }
}
#endif
