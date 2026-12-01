# AppTool iOS SDK

轻量埋点 SDK：SwiftUI 优先，iOS 15+，零第三方依赖。

## 安装

Xcode → File → Add Package Dependencies → 粘贴仓库地址：

```
https://github.com/howedeng/apptool-swift.git
```

或者在自己的 `Package.swift` 里：

```swift
.package(url: "https://github.com/howedeng/apptool-swift.git", from: "0.1.0")
```

## 一行接入

```swift
import AppTool

@main
struct MyApp: App {
    init() {
        AppTool.configure(key: "控制台「接入」页里的 App Key")
    }

    var body: some Scene {
        WindowGroup { ContentView() }
    }
}
```

就这一行。启动、会话、会话时长全部自动采集 —— SDK 在 `configure` 时就挂好了
`UIApplication` 的生命周期通知，不需要在 View 上再加任何东西。

上报地址内置，不需要配置。

埋点：

```swift
AppTool.track("checkout_start", props: ["step": 1, "coupon": true])
```

页面曝光（可选）就是一条约定名事件：

```swift
.onAppear { AppTool.track("screen_view", props: ["screen": "product_list"]) }
```

## API 一览

完整可编译的示例见 [`Examples/DemoApp.swift`](Examples/DemoApp.swift)（用 `swiftc -typecheck` 验证过）。

| API | 作用 |
|---|---|
| `AppTool.configure(key:)` | 初始化，App 启动时调一次 |
| `AppTool.configure(_:)` | 传完整 `AppToolConfig`（批次、超时等） |
| `AppTool.track(_:props:)` | 上报业务事件 |
| `AppTool.flush()` | 立即把队列发出去 |
| `AppTool.resumeSession()` / `pauseSession()` | 手动接管生命周期（非 UIKit 环境） |

### 最常用：业务事件

```swift
Button("加入购物车") {
    AppTool.track("add_to_cart", props: [
        "sku": "pro_monthly",
        "price": 68,       // Int
        "trial": true,     // Bool
        "ratio": 0.35,     // Double
    ])
}
```

属性只收标量。嵌套对象、数组会被静默丢弃 —— 与其等服务端整条拒绝，不如在客户端就收窄。

### 关键事件立刻发

默认是「攒 20 条或每 30 秒」发一次。支付、注册这类事件不想等：

```swift
AppTool.track("purchase", props: ["amount": 68])
AppTool.flush()
```

### 页面曝光

没有专门的 API —— 它就是一条约定好名字的事件：

```swift
.onAppear {
    AppTool.track("screen_view", props: ["screen": "product_list"])
}
```

建议统一用 `screen_view` + `screen` 属性（一条事件、按属性拆分），
而不是每个页面一个事件名（`home_view`、`cart_view`…）—— 后者会让事件列表很快被页面名淹没。

叫什么都不影响功能：SDK 和后端都不认识 `screen_view`，它只是你之后自己筛数据时用的名字。

### 调会话超时

只有这一个参数值得调 —— 它决定「什么算一次使用」：

```swift
var config = AppToolConfig(key: "0123456789abcdef0123456789abcdef")
config.sessionTimeout = 60    // 后台超过 60 秒才算新会话（默认 30）
AppTool.configure(config)
```

批次大小（20 条）、发送间隔（30 秒）、离线队列上限（2000 条）都由 SDK 定死，接入方不用管。

### 不用 SwiftUI（AppDelegate / UIKit 老工程）

```swift
func applicationDidEnterBackground(_ app: UIApplication) {
    AppTool.flush()
}
```

`configure` 已经挂好了 `didBecomeActive` / `willResignActive` / `willTerminate`，
一般不需要手动调 `resumeSession()` / `pauseSession()`。

## 自动采集的事件

| 事件 | 时机 | 说明 |
|---|---|---|
| `$app_open` | 每次进程启动的首次激活 | 代表「启动」，同一进程只发一次 |
| `$session_start` | 会话开始 | 带 `sid`（UUIDv7） |
| `$session_end` | 退到后台超过 `sessionTimeout` | 带 `props.duration_s`，服务端据此算人均时长 |

会话判定：退到后台超过 30 秒（可配）就算结束，回来时开新会话。
这是「活跃用户」与「使用时长」的计算基础。

## 配置项

```swift
var config = AppToolConfig(key: "你的 key")
config.sessionTimeout = 30    // 会话超时（秒），唯一值得调的参数
AppTool.configure(config)
```

其余参数（批次 20 条、间隔 30 秒、队列上限 2000 条）由 SDK 内部决定。

## 可靠性

- **先落盘再发**：事件写入 `Application Support/<bundle>/AppTool/queue.json`，
  杀进程、断网都不会丢。下次启动接着发。
- **重发安全**：服务端按事件 `id` 去重，重复上报不会重复计数。
- **4xx 直接丢弃**：数据本身不合法时重发没有意义，丢掉避免堵住队列。
- **5xx / 网络错误保留队列**，下一轮再试。

## 隐私

- `uid` 是**日轮换假名**：`sha256(设备密钥 + 日期)` 取前 16 字节。
  同一设备同一天稳定，跨天完全不同 —— 服务端无法长期追踪单台设备。
- 设备密钥存 `UserDefaults`，**卸载重装即重置**（等同于新设备），这是刻意的。
- 属性只收标量（字符串 / 整数 / 浮点 / 布尔），嵌套对象和数组会被丢弃。
- 邮箱、手机号、带 query 的 URL 会被服务端直接拒绝。

## 命名与限制

| 项 | 规则 |
|---|---|
| 业务事件名 | `^[a-z][a-z0-9_]{0,63}$`，全小写 |
| 系统事件名 | 以 `$` 开头，SDK 专用 |
| 属性个数 | ≤ 25 |
| 属性键 | ≤ 40 字符，字母开头 |
| 字符串值 | ≤ 256 字符（SDK 先截断） |
| 单条属性体积 | ≤ 4 KB |

## 常见错误（Debug 构建会在控制台直接提示）

| 你看到的日志 | 原因 | 怎么办 |
|---|---|---|
| `configure(key:) 收到空 key` | 没配或配成了空串 | 去「接入」页复制 App Key |
| `收到的是一个 URL` | 把上报地址当 key 传了 | key 是 32 位十六进制 |
| `key 看起来不是 32 位十六进制` | 复制少了字符 / 混进了空格 | 重新复制一次 |
| `还没 configure 就调用了 track(...)` | 漏了 `AppTool.configure` | 在 `init` 里加一行 |
| `服务端返回 401：key 无效` | key 对不上任何 App | 核对「接入」页，可能是别的环境的 key |
| `批次被服务端拒绝（HTTP 4xx）` | 事件名或属性不合规 | 名字全小写、属性只放标量 |

这三类**粘贴事故**会自动修好，不需要用户干预：

```
"  abc123  
"      →  abc123      （去掉空格换行）
""abc123""        →  abc123      （去掉引号）
"Bearer abc123"    →  abc123      （去掉 Bearer 前缀）
```

## 已知限制

- 没用 background `URLSession`：App 被系统挂起时，最后一批可能在下次启动才发出。
- 没有 gzip 压缩：单批 ≤ 20 条时没必要。
- 单进程假设：App Extension 与主 App 会各写各的队列文件。
- 最低 iOS 15；macOS 12 只是为了让单测能在本地跑，未做桌面适配。

## 测试

```bash
cd sdk/ios && swift test        # 17 个单测
# 或在仓库根目录：make sdk-test
```

端到端用例需要一台跑着的服务：

```bash
APPTool_INGEST_URL=http://127.0.0.1:8080/api/v1/ingest \
APPTool_INGEST_KEY=<ingest_key> \
swift test --filter IntegrationTests
```
