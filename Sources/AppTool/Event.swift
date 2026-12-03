import Foundation

/// 属性值：只用协议允许的四种标量。
///
/// 服务端会拒绝嵌套对象和数组，与其让整条事件被拒，不如在 SDK 里先收窄成字符串。
enum JSONValue: Codable, Equatable {
    case string(String)
    case int(Int64)
    case double(Double)
    case bool(Bool)

    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .string(let v): try c.encode(v)
        case .int(let v): try c.encode(v)
        case .double(let v): try c.encode(v)
        case .bool(let v): try c.encode(v)
        }
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let v = try? c.decode(Bool.self) { self = .bool(v); return }
        if let v = try? c.decode(Int64.self) { self = .int(v); return }
        if let v = try? c.decode(Double.self) { self = .double(v); return }
        if let v = try? c.decode(String.self) { self = .string(v); return }
        throw DecodingError.typeMismatch(JSONValue.self, .init(codingPath: decoder.codingPath, debugDescription: "不支持的类型"))
    }

    /// 归一化任意 Swift 值。超过协议上限的内容就地丢弃或截断。
    static func normalize(_ any: Any) -> JSONValue? {
        switch any {
        case let v as String:
            return .string(String(v.prefix(256)))
        case let v as Bool:
            return .bool(v)
        case let v as Int:
            return .int(Int64(v))
        case let v as Int64:
            return .int(v)
        case let v as Double:
            return .double(v)
        case let v as Float:
            return .double(Double(v))
        case let v as NSNumber:
            // Bool 会被匹配成 NSNumber，前面已经处理过了
            return .double(v.doubleValue)
        case let v as Date:
            return .string(ISO8601DateFormatter().string(from: v))
        default:
            return nil // 嵌套对象 / 数组 / 其它类型：直接丢
        }
    }
}

/// 事件上下文：平台与设备信息。
struct Context: Codable {
    let platform: String
    let os: String
    let app: String
    let build: String
    let locale: String
    let device: String
    /// 精确机型，如 iPhone15,3
    let model: String
    /// 是否为调试构建。控制台可以据此屏蔽开发者自己的测试数据。
    let isDebug: Bool
    let sdk: String
}

/// 一条事件，字段与服务端 RawEvent 一一对应。
struct Event: Codable {
    let id: String
    let name: String
    let ts: Int64
    let day: String
    let tz: Int
    let uid: String
    let cohort: String
    let sid: String?
    let ctx: Context
    let props: [String: JSONValue]?
}

/// 上报信封。
struct Envelope: Codable {
    let v: Int
    let sdk: String
    let sentAt: Int64
    let batch: [Event]

    enum CodingKeys: String, CodingKey {
        case v, sdk, batch
        case sentAt = "sent_at"
    }
}
