# AppTool iOS SDK

给 iOS App 用的轻量埋点 SDK。SwiftUI 优先，iOS 15+，不依赖任何第三方库。

- 接入只需一行：启动、会话、使用时长自动采集
- 事件先写本地再上传，断网和杀进程都不丢
- 匿名标识按天轮换，不追踪单台设备

## 安装

Xcode → File → Add Package Dependencies → 粘贴：

```
https://github.com/howedeng/apptool-swift.git
```

或在 `Package.swift` 里：

```swift
.package(url: "https://github.com/howedeng/apptool-swift.git", from: "0.1.0")
```

## 快速开始

**1. 初始化**（App 启动时调一次）

```swift
import AppTool
import SwiftUI

@main
struct MyApp: App {
    init() {
        // App Key 在控制台「接入」页
        AppTool.configure(key: "your-app-key")
    }

    var body: some Scene {
        WindowGroup { ContentView() }
    }
}
```

> **0.1.3 之前请放在 AppDelegate。** 旧版本在 App 已经 active 时调用
> `configure` 会在内部串行队列上嵌套 `sync` 直接崩溃（SIGTRAP）。
> 用 0.1.3 及以上时，`App.init` 与 `AppDelegate.didFinishLaunching` 都可以：
> 两者都在首次 `didBecomeActive` 之前，生命周期监听都能正常装上。

**2. 上报事件**

```swift
AppTool.track("add_to_cart", props: [
    "sku": "pro_monthly",
    "price": 68,      // Int
    "trial": true,    // Bool
    "ratio": 0.35,    // Double
])
```

**3. 上报页面**

```swift
ProductListView().appToolScreen()          // 页面名自动取 product_list
ContentView().appToolScreen("home")        // 或自己指定
```

不用写任何生命周期代码。上报地址内置，只有 App Key 需要配置。

## 自动采集的事件

| 事件 | 触发时机 | 说明 |
|---|---|---|
| `$app_open` | 每次启动后首次进入前台 | 一个进程一次 |
| `$session_start` | 会话开始 | 带会话 ID |
| `$session_end` | 退到后台超过 30 秒 | 带停留时长，用于算人均使用时长 |
| `$screen_view` | 调用 `appToolScreen` / `trackScreen` | 页面分析用，带页面名 |

「退到后台超过 30 秒算一次使用结束」是活跃用户和使用时长的计算依据，可通过 `sessionTimeout` 调整。

## API

| 方法 | 说明 |
|---|---|
| `AppTool.configure(key:)` | 初始化，启动时调一次 |
| `AppTool.configure(_:)` | 传入完整配置（见「配置」） |
| `AppTool.track(_:props:)` | 上报业务事件 |
| `AppTool.trackScreen(_:)` | 上报页面（非 SwiftUI 环境用） |
| `AppTool.flush()` | 立即发送当前队列 |
| `View.appToolScreen()` | 页面曝光，页面名取视图类型名 |
| `View.appToolScreen(_:)` | 页面曝光，指定页面名 |

完整可编译的示例：[`Examples/DemoApp.swift`](Examples/DemoApp.swift)。

### 关键事件立即发送

默认攒够 20 条或每 30 秒发送一次。支付、注册这类事件不想等：

```swift
AppTool.track("purchase", props: ["amount": 68])
AppTool.flush()
```

### 页面名

页面名会出现在控制台「页面」页，用来做访问量和停留时长统计。

```swift
// 自动：类型名去掉 View 后缀、驼峰转下划线
// ProductListView → product_list
ProductListView().appToolScreen()

// 手动指定
ContentView().appToolScreen("home")
```

页面名一经上线建议保持稳定：改名后历史数据会拆成两个页面。

## 配置

只有会话超时需要调整：

```swift
var config = AppToolConfig(key: "your-app-key")
config.sessionTimeout = 60    // 后台超过 60 秒才算新会话，默认 30
AppTool.configure(config)
```

批次大小、发送间隔、离线队列上限由 SDK 决定，无需配置。

## 数据与隐私

- **匿名标识按天轮换**：`sha256(设备密钥 + 日期)` 的结果作为用户标识，同一设备同一天稳定，跨天完全不同，服务端无法长期追踪一台设备。
- **设备密钥存 UserDefaults**：卸载重装后自动重置，等同新设备。
- **属性只收标量**：字符串、整数、浮点、布尔。嵌套对象和数组会被丢弃。
- **敏感信息会被拒绝**：邮箱、手机号、带查询参数的 URL 不会入库。

## 命名与限制

| 项 | 规则 |
|---|---|
| 业务事件名 | 小写字母开头，只能含小写字母、数字、下划线，最长 64 字符 |
| 系统事件名 | 以 `$` 开头，由 SDK 上报，业务代码不可使用 |
| 属性个数 | 每条最多 25 个 |
| 属性键 | 最长 40 字符，字母开头 |
| 字符串值 | 最长 256 字符，超出会截断 |
| 单条属性体积 | 最大 4 KB |

## 排错

Debug 构建下，SDK 会在 Xcode 控制台输出带 `[AppTool]` 前缀的提示：

| 提示 | 原因 | 处理 |
|---|---|---|
| `收到空 key` | 没有配置或配置成空字符串 | 从「接入」页复制 App Key |
| `收到的是一个 URL` | 把上报地址当成 App Key 传入 | App Key 是 32 位十六进制字符串 |
| `key 看起来不是 32 位十六进制` | 复制不完整或混入空格 | 重新复制一次 |
| `还没初始化就调用了 track` | 漏了 `AppTool.configure` | 在 `App.init` 里补上 |
| `服务端返回 401` | App Key 无效 | 核对「接入」页里的 App Key |
| `批次被服务端拒绝（HTTP 4xx）` | 事件名或属性不符合规则 | 参见「命名与限制」 |

复制 App Key 时以下情况会自动纠正，无需手动处理：多余的空格与换行、外层引号、`Bearer ` 前缀。

## 可靠性

- 事件先写入 `Application Support/<bundle>/AppTool/queue.json`，再批量上传；杀进程或断网后会在下次启动继续发送。
- 服务端按事件 ID 去重，重复发送不会重复计数。
- 服务端返回 4xx 时丢弃该批次（数据本身有误，重发无意义）；5xx 与网络错误保留队列，下轮重试。

## 已知限制

- 未使用 background `URLSession`：App 被系统挂起时，最后一批可能延迟到下次启动才发出。
- 不做 gzip 压缩：单批不超过 20 条，收益有限。
- App Extension 与主 App 各自维护队列文件。

## 开发

```bash
swift test          # 单元测试
```

端到端测试需要一台可访问的服务：

```bash
APPTool_INGEST_URL=http://127.0.0.1:8080/api/v1/ingest \
APPTool_INGEST_KEY=<app-key> \
swift test --filter IntegrationTests
```
