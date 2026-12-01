import CryptoKit
import Foundation

/// 身份与日期：一切与「谁、哪一天」相关的计算。
///
/// 隐私设计（07 §6.2）：服务端只收到**日轮换假名** uid，
/// 同一个设备同一天 uid 相同、跨天完全不同，因此无法长期追踪单台设备。
enum Identity {
    // MARK: - 日期

    private static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar(identifier: .gregorian)
        f.dateFormat = "yyyy-MM-dd"
        f.timeZone = .current
        return f
    }()

    /// 设备本地日，如 "2026-12-01"。
    static func day(of date: Date = Date()) -> String {
        dayFormatter.string(from: date)
    }

    /// 时区偏移（分钟），取**该时刻**的偏移，跨夏令时也正确。
    static func tzOffset(of date: Date = Date()) -> Int {
        TimeZone.current.secondsFromGMT(for: date) / 60
    }

    // MARK: - 设备密钥

    /// 设备级密钥：首次启动随机生成并持久化。
    ///
    /// 存 UserDefaults 而不是 Keychain，是有意的：
    /// 卸载重装后密钥丢失 = 等同于新设备，符合「不长期追踪」的定位。
    static func deviceSecret(defaults: UserDefaults) -> String {
        let key = "apptool.device_secret"
        if let existing = defaults.string(forKey: key), !existing.isEmpty {
            return existing
        }
        var bytes = [UInt8](repeating: 0, count: 32)
        for i in 0..<32 {
            bytes[i] = UInt8.random(in: 0...255)
        }
        let secret = Data(bytes).base64EncodedString()
        defaults.set(secret, forKey: key)
        return secret
    }

    /// 安装日：cohort。只在首次启动写一次。
    static func cohort(defaults: UserDefaults, now: Date = Date()) -> String {
        let key = "apptool.cohort"
        if let existing = defaults.string(forKey: key), existing.count == 10 {
            return existing
        }
        let today = day(of: now)
        defaults.set(today, forKey: key)
        return today
    }

    /// 日轮换假名：sha256(secret + day) 取前 16 字节，base64url 无填充 = 22 字符。
    static func uid(secret: String, day: String) -> String {
        let digest = SHA256.hash(data: Data((secret + "|" + day).utf8))
        let prefix = Data(digest.prefix(16))
        return prefix.base64URLEncodedString()
    }
}

extension Data {
    /// base64url 无填充 —— 与服务端 decodeUID 的 RawURLEncoding 对齐。
    func base64URLEncodedString() -> String {
        base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}
