// DemoApp.swift —— 一个用满所有公开 API 的最小 SwiftUI App。
//
// 这个文件不是 Xcode 工程，只用来展示「每个 API 该放在哪、长什么样」。
// 把 AppTool 作为 SPM 依赖加进来后，把下面这些片段抄进你自己的 App 即可。

import AppTool
import SwiftUI

// MARK: - 1. 启动配置（三种写法选一种）

@main
struct DemoApp: App {
    init() {
        // ① 99% 的场景：只给 key，其余全默认
        AppTool.configure(key: "0123456789abcdef0123456789abcdef")

        // ② 要改会话超时：用完整配置
        // var config = AppToolConfig(key: "0123456789abcdef0123456789abcdef")
        // config.sessionTimeout = 60    // 后台超过 60 秒才算新会话（默认 30）
        // AppTool.configure(config)
    }

    var body: some Scene {
        WindowGroup { RootView() }
    }
}

// MARK: - 2. 页面与事件

struct RootView: View {
    var body: some View {
        TabView {
            HomeView()
                .tabItem { Label("首页", systemImage: "house") }
            AccountView()
                .tabItem { Label("我的", systemImage: "person") }
        }
    }
}

struct HomeView: View {
    @State private var cartCount = 0

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                Text("购物车：\(cartCount) 件")

                Button("加入购物车") {
                    cartCount += 1

                    // 业务事件：名字全小写、下划线分隔
                    AppTool.track("add_to_cart", props: [
                        "sku": "pro_monthly",
                        "price": 68,          // Int
                        "trial": true,        // Bool
                        "ratio": 0.35,        // Double
                    ])
                }

                Button("去结算") {
                    // 用 props 做漏斗步骤的区分
                    AppTool.track("checkout_start", props: ["items": cartCount, "source": "home"])
                }

                Button("完成购买") {
                    AppTool.track("purchase", props: ["items": cartCount, "amount": 68])

                    // 订单这类关键事件，希望尽快落库时手动触发一次
                    AppTool.flush()
                }
            }
            .navigationTitle("首页")
        }
        // 页面曝光：不带参数 → 用视图类型名（HomeView → home）
        .appToolScreen()
    }
}

struct AccountView: View {
    @State private var status = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("调试") {
                    Button("立即发送队列") {
                        AppTool.flush()
                        status = "已触发"
                    }

                    Text(status).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("我的")
        }
        // 也可以显式给名字，重构改名时历史不断
        .appToolScreen("account")
    }
}

// MARK: - 3. 不用 SwiftUI 而是 AppDelegate / 手动接生命周期时

#if canImport(UIKit)
import UIKit

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        // configure 已自动挂好 UIApplication 通知，这里不需要再做什么。
        // 只有当你关掉了自动挂载（比如自己做生命周期管理）时才需要下面两行：
        //
        //   applicationDidBecomeActive → AppTool.resumeSession()
        //   applicationDidEnterBackground → AppTool.pauseSession()
        true
    }

    func applicationDidEnterBackground(_ application: UIApplication) {
        // 退到后台前把最后一批发出去；失败也没关系，下次启动会重发
        AppTool.flush()
    }
}
#endif
