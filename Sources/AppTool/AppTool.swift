import Foundation

#if canImport(UIKit)
import UIKit
#endif

/// AppTool 的公开版本号，会随每条事件一起上报。
public let AppToolVersion = "0.3.0"

/// 内部调参：这些不是产品配置项，接入方不需要调；测试可以临时改。
enum Tuning {
    /// 攒够多少条发一次
    static var maxBatchSize = 20
    /// 定时发送间隔（秒）
    static var flushInterval: TimeInterval = 30
    /// 离线队列上限，超了丢最旧的
    static var maxQueueSize = 2000
}

/// 只在 Debug 构建里输出，用来把「静默失败」变成为「说人话的报错」。
func appToolLog(_ message: String) {
    #if DEBUG
    print("[AppTool] \(message)")
    #endif
}

/// 事件名校验：与服务端同一套规则，提前在客户端拦住，避免「发了但被静默丢弃」。
enum NameRules {
    /// 业务事件：小写字母开头，只含小写字母 / 数字 / 下划线，1–64 字符。
    static func isValidBusiness(_ s: String) -> Bool {
        guard let first = s.first, first.isLowercaseASCII, s.count <= 64 else { return false }
        return s.allSatisfy { $0.isLowercaseASCII || $0.isNumber || $0 == "_" }
    }

    /// 系统事件：`$` 开头，其余同业务事件，最长 32 字符。
    static func isValidSystem(_ s: String) -> Bool {
        guard s.hasPrefix("$") else { return false }
        let rest = s.dropFirst()
        guard let first = rest.first, first.isLowercaseASCII, rest.count <= 32 else { return false }
        return rest.allSatisfy { $0.isLowercaseASCII || $0.isNumber || $0 == "_" }
    }

    /// 把 Swift 类型名转成事件名：`ProductListView` → `product_list`。
    ///
    /// 只用于「不想自己起页面名」的场景：类型名是天然的、不会漏，但没有语义，
    /// 重构改名后历史数据就断了 —— 重要页面还是显式给名字更稳。
    static func screenName(fromType typeName: String) -> String {
        var name = typeName
        if let lt = name.firstIndex(of: "<") {           // 泛型参数不参与命名
            name = String(name[..<lt])
        }
        if name.hasSuffix("View") {                       // SwiftUI 的惯例后缀
            name = String(name.dropLast(4))
        }

        var out = ""
        for (i, ch) in name.enumerated() {
            if ch.isUppercase {
                if i > 0 { out.append("_") }
                out.append(Character(ch.lowercased()))
            } else if ch.isNumber || ch == "_" {
                out.append(ch)
            } else if ch == "." {                         // 去掉模块前缀
                out = ""
            } else {
                out.append(ch)
            }
        }

        let cleaned = out.trimmingCharacters(in: CharacterSet(charactersIn: "_"))
        return NameRules.isValidBusiness(cleaned) ? cleaned : "unnamed"
    }
}

extension Character {
    /// 只认 a–z；`Character.isLowercase` 会放过 é 这类字符，而服务端的正则不认。
    var isLowercaseASCII: Bool { ("a"..."z").contains(self) }
}

/// 密钥归一化：粘贴时最常见的是多了空格、换行、引号，或者把整条 curl 复制进来。
enum KeyRules {
    static func normalize(_ raw: String) -> String {
        var key = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if key.lowercased().hasPrefix("bearer ") {
            key = String(key.dropFirst("bearer ".count))
        }
        let quotes: [(Character, Character)] = [("\"", "\""), ("'", "'")]
        for (open, close) in quotes where key.first == open && key.last == close && key.count >= 2 {
            key = String(key.dropFirst().dropLast())
        }
        return key.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 32 位十六进制。不是的话大概率是复制错东西了。
    static func looksLikeIngestKey(_ s: String) -> Bool {
        s.count == 32 && s.allSatisfy { $0.isHexDigit }
    }

    static func looksLikeURL(_ s: String) -> Bool {
        s.lowercased().hasPrefix("http://") || s.lowercased().hasPrefix("https://")
    }
}

/// 配置。只有 key 与会话超时需要给，其余（批次、队列上限、发送间隔）都由 SDK 定。
public struct AppToolConfig {
    /// 上报地址。产品不开源、不提供自托管，所以这里不是公开配置项；
    /// 保留成 internal 只为让测试能指向本地服务。
    static let defaultEndpoint = URL(string: "https://apptool.cn/api/v1/ingest")!

    /// 这个 App 的上报密钥，在控制台的「接入」页能看到。
    public var key: String

    var endpoint: URL

    /// 退到后台超过这个时长（秒）就结束会话；回来时开新会话。
    ///
    /// 它直接决定「活跃用户」与「使用时长」怎么算，所以留成可配。
    public var sessionTimeout: TimeInterval

    /// 强制标记为调试事件（nil = 按构建配置自动判断）。
    ///
    /// 用途：在 Release 包里验证「控制台屏蔽调试数据」是否生效，
    /// 或者反过来，把 Debug 包的数据当成真实数据看。
    public var isDebug: Bool?

    public init(key: String) {
        self.key = key
        self.endpoint = AppToolConfig.defaultEndpoint
        self.sessionTimeout = 30
        self.isDebug = nil
    }
}

/// SDK 入口。所有方法都是线程安全的。
public final class AppTool {
    public static let shared = AppTool()

    // MARK: - 公开 API

    /// 初始化。在 App 启动时调用一次，越早越好。
    ///
    /// ```swift
    /// AppTool.configure(key: "在「接入」页拿到的那串")
    /// ```
    public static func configure(key: String) {
        shared.setup(AppToolConfig(key: key))
    }

    /// 需要调批次大小、会话超时等参数时用完整配置。
    public static func configure(_ config: AppToolConfig) {
        shared.setup(config)
    }

    /// 上报一条业务事件。名字必须全小写、下划线分隔，如 `checkout_start`。
    public static func track(_ name: String, props: [String: Any] = [:]) {
        shared.track(name, props: props)
    }

    /// 页面上报。发的是系统事件 `$screen_view`，不需要（也不允许）自己发这个前缀。
    ///
    /// SwiftUI 里更省事：
    /// ```swift
    /// ProductListView().appToolScreen()        // 用类型名
    /// ContentView().appToolScreen("home")      // 显式命名
    /// ```
    public static func trackScreen(_ name: String) {
        shared.stateQueue.sync {
            shared.trackLocked("$screen_view", props: ["screen": name], isSystem: true)
        }
    }

    /// 立即把队列发出去。
    public static func flush() {
        shared.flush()
    }

    /// 等待队列清空，仅用于测试。返回是否在超时前清空。
    static func waitUntilFlushed(timeout: TimeInterval) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if shared.pendingCount == 0 { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        return shared.pendingCount == 0
    }

    // MARK: - 状态

    private struct SessionState {
        var sid: String
        var startedAt: Date
    }

    private let stateQueue = DispatchQueue(label: "cn.apptool.state")
    private var config: AppToolConfig?
    private var store: Store?
    private var transport: Transport?
    private var session: SessionState?
    private var lastBackgroundAt: Date?
    private var didOpen = false
    private var isFlushing = false
    private var timer: Timer?

    private var defaults: UserDefaults { .standard }

    /// App 当前是否在前台。
    ///
    /// 做成可注入而不是直接读 UIApplication：一来 macOS 上没有 UIKit，
    /// 二来只有把它抽出来，单测才能覆盖「configure 时已经 active」这条死锁路径。
    var applicationIsActive: () -> Bool = {
        #if canImport(UIKit)
        return UIApplication.shared.applicationState == .active
        #else
        return false
        #endif
    }

    private init() {}

    private func lock<T>(_ body: () -> T) -> T {
        stateQueue.sync(execute: body)
    }

    // MARK: - 配置

    private func setup(_ config: AppToolConfig) {
        var config = config
        config.key = KeyRules.normalize(config.key)

        if config.key.isEmpty {
            appToolLog("AppTool.configure(key:) 收到空 key，SDK 不会上报任何事件。去控制台「接入」页复制。")
            return
        }
        if KeyRules.looksLikeURL(config.key) {
            appToolLog("AppTool.configure(key:) 收到的是一个 URL：\(config.key)。key 是 32 位十六进制，不是上报地址。")
            return
        }
        if !KeyRules.looksLikeIngestKey(config.key) {
            appToolLog("key 看起来不是 32 位十六进制（当前 \(config.key.count) 个字符），上报可能被拒。请核对「接入」页。")
        }

        Self.debugOverride = config.isDebug

        stateQueue.sync {
            self.config = config
            self.transport = Transport(url: config.endpoint, key: config.key)
            self.store = Store(directory: Self.storageDirectory(), maxQueueSize: Tuning.maxQueueSize)

            self.installLifecycleObservers()
            self.startTimer(interval: Tuning.flushInterval)

            // configure 调得晚（App 已经在前台）时，等不到下一次 didBecomeActive，
            // 这里补一次，避免「接入了但一条数据都没有」。
            //
            // 必须调 resumeLocked：这里已经持有 stateQueue，再调 resume()（内部
            // 又 sync 同一队列）会直接崩，在 App.init 里 configure 时必现。
            if self.applicationIsActive() {
                self.resumeLocked()
            }
        }
    }

    /// 队列文件放 Application Support：不占用户可见空间，也不会被 iCloud 同步。
    private static func storageDirectory() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let bundle = Bundle.main.bundleIdentifier ?? "apptool"
        return base.appendingPathComponent(bundle, isDirectory: true).appendingPathComponent("AppTool", isDirectory: true)
    }

    // MARK: - 事件

    private func track(_ name: String, props: [String: Any]) {
        stateQueue.sync {
            self.trackLocked(name, props: props, isSystem: false)
        }
    }

    /// 调用前必须已经持有 stateQueue —— 否则同一个串行队列上嵌套 sync 会崩。
    private func trackLocked(_ name: String, props: [String: Any], isSystem: Bool = false) {
        guard self.config != nil else {
            appToolLog("还没初始化就调用了 track(\(name))，这条事件被丢弃了。")
            return
        }

        // 系统事件（$ 开头）只有 SDK 自己能发：业务代码发了会污染
        // 「启动次数」「会话数」这些由 $ 事件算出来的指标。
        if name.hasPrefix("$") && !isSystem {
            appToolLog("不要上报 \(name)：$ 开头的是系统事件，由 SDK 自己发；业务事件请用普通名字。")
            return
        }

        let valid = isSystem ? NameRules.isValidSystem(name) : NameRules.isValidBusiness(name)
        if !valid {
            appToolLog("事件名 \(name) 不合规：只能小写字母开头、含小写字母/数字/下划线，最长 64 字符。这条被丢弃了。")
            return
        }

            let now = Date()
            let day = Identity.day(of: now)
            let secret = Identity.deviceSecret(defaults: defaults)

            // 属性先做归一化：嵌套 / 数组丢弃，字符串截断到 256
            var normalized: [String: JSONValue] = [:]
            for (key, value) in props.prefix(25) {
                if let v = JSONValue.normalize(value) {
                    normalized[key] = v
                }
            }

            let event = Event(
                id: UUIDv7.generate(at: now),
                name: name,
                ts: Int64(now.timeIntervalSince1970 * 1000),
                day: day,
                tz: Identity.tzOffset(of: now),
                uid: Identity.uid(secret: secret, day: day),
                cohort: Identity.cohort(defaults: defaults, now: now),
                sid: self.session?.sid,
                ctx: Self.context(),
                props: normalized.isEmpty ? nil : normalized
            )

            self.store?.append(event)

        if let count = self.store?.count, count >= Tuning.maxBatchSize {
            self.flushLocked()
        }
    }

    /// 设备侧上下文在一个进程里不会变，算一次就够。
    ///
    /// 之前是每条事件都重新取一遍：uname / Bundle / Locale 虽然都很快，
    /// 但它们在 stateQueue 的锁里执行，而且 SDK 一次 flush 可能就是几十条。
    private struct DeviceFacts {
        let platform: String
        let os: String
        let app: String
        let build: String
        let locale: String
        let device: String
        let model: String
        let isDebug: Bool

        static func current() -> DeviceFacts {
            let bundle = Bundle.main
            let app = bundle.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.0.0"
            let build = bundle.infoDictionary?["CFBundleVersion"] as? String ?? "0"

            #if canImport(UIKit)
            let os = UIDevice.current.systemVersion
            let device = UIDevice.current.userInterfaceIdiom == .pad ? "tablet" : "phone"
            return DeviceFacts(platform: "ios", os: os, app: app, build: build,
                               locale: Locale.current.identifier, device: device,
                               model: DeviceModel.current(), isDebug: buildIsDebug)
            #else
            let v = ProcessInfo.processInfo.operatingSystemVersion
            return DeviceFacts(platform: "macos", os: "\(v.majorVersion).\(v.minorVersion)",
                               app: app, build: build, locale: Locale.current.identifier,
                               device: "desktop", model: DeviceModel.current(), isDebug: buildIsDebug)
            #endif
        }
    }

    /// 是否调试构建。允许用 configure(_:) 里的 isDebug 覆盖：
    /// 有时需要在 Release 包里验证「屏蔽调试数据」这条链路。
    private static var debugOverride: Bool?

    private static var buildIsDebug: Bool {
        if let debugOverride { return debugOverride }
        #if DEBUG
        return true
        #else
        return false
        #endif
    }

    private static let deviceFacts = DeviceFacts.current()

    private static func context() -> Context {
        let f = deviceFacts
        return Context(platform: f.platform, os: f.os, app: f.app, build: f.build,
                       locale: f.locale, device: f.device, model: f.model,
                       isDebug: f.isDebug, sdk: AppToolVersion)
    }

    // MARK: - 发送

    private func flush() {
        stateQueue.sync { flushLocked() }
    }

    /// 调用前必须已经持有 stateQueue。
    private func flushLocked() {
        guard self.config != nil,
              let store = self.store, let transport = self.transport,
              !isFlushing else { return }

        let batch = store.peek(limit: Tuning.maxBatchSize)
        guard !batch.isEmpty else { return }

        isFlushing = true
        let ids = Set(batch.map { $0.id })

        transport.send(batch: batch, sdk: "apptool-ios/\(AppToolVersion)") { outcome, status in
            self.stateQueue.async {
                self.isFlushing = false

                switch outcome {
                case .success:
                    store.remove(ids: ids)
                    // 还有积压就接着发，但一次只推进一批，避免长时间占用
                    if store.count > 0 { self.flushLocked() }
                case .permanentFailure:
                    // 4xx 重发也没用：丢掉，避免卡住整个队列
                    store.remove(ids: ids)
                    if status == 401 {
                        appToolLog("服务端返回 401：key 无效。去控制台「接入」页重新复制一次。")
                    } else {
                        appToolLog("批次被服务端拒绝（HTTP \(status)），已丢弃 \(batch.count) 条。多为事件名或属性不合规。")
                    }
                case .retryable:
                    break // 留着下一轮再发
                }
            }
        }
    }

    private func startTimer(interval: TimeInterval) {
        timer?.invalidate()
        let t = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            self?.flush()
        }
        // .common 让滚动时也照常触发
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    // MARK: - 会话

    private func installLifecycleObservers() {
        #if canImport(UIKit)
        let c = NotificationCenter.default
        c.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            self?.resume()
        }
        c.addObserver(forName: UIApplication.willResignActiveNotification, object: .none, queue: .main) { [weak self] _ in
            self?.pause()
        }
        c.addObserver(forName: UIApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
            self?.flush()
        }
        #endif
    }

    /// 回到前台：开新会话，必要时先结束上一个。
    func _resume() { resume() }

    /// 退到后台。
    func _pause() { pause() }

    private func resume() {
        stateQueue.sync { resumeLocked() }
    }

    /// 调用前必须已经持有 stateQueue。
    ///
    /// 之所以拆成两份：configure 在 App.init 里被调用时，App 可能已经 active，
    /// 这时 setup 已经在 sync 里了，再调 resume() 就是同一队列嵌套 sync，必崩。
    private func resumeLocked() {
        let now = Date()

        // 上一个会话还没结束且已超时：补一条 $session_end
        if let last = lastBackgroundAt, let config = config,
           now.timeIntervalSince(last) > config.sessionTimeout {
            closeSession(at: last)
        }
        lastBackgroundAt = nil

        guard session == nil else { return }

        if !didOpen {
            didOpen = true
            // $app_open 每个进程只发一次：它代表「启动」
            trackLocked("$app_open", props: [:], isSystem: true)
        }

        let sid = UUIDv7.generate(at: now)
        session = SessionState(sid: sid, startedAt: now)
        trackLocked("$session_start", props: [:], isSystem: true)
    }

    /// 退到后台：记录时间，先把队列发出去。
    private func pause() {
        stateQueue.sync {
            lastBackgroundAt = Date()
        }
        flush()
    }

    private func closeSession(at end: Date) {
        guard let current = session else { return }
        let duration = max(0, Int(end.timeIntervalSince(current.startedAt)))
        trackLocked("$session_end", props: ["duration_s": duration], isSystem: true)
        session = nil
    }

    /// 仅用于测试：取当前上下文快照。
    func contextForTesting() -> Context { Self.context() }

    /// 仅用于测试与调试：当前还没发出去的事件数。
    var pendingCount: Int {
        stateQueue.sync { store?.count ?? 0 }
    }

}
