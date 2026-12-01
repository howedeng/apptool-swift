import Foundation

/// UUIDv7 —— 时间有序的 UUID。
///
/// 为什么不用 `UUID()`（v4）：事件表主键是 (day, event_id)，v4 会让索引变成随机写，
/// 批量导入时明显更慢。v7 把毫秒时间戳放在前缀，写入接近顺序追加。
///
/// 布局（RFC 9562）：
///   48 bit 毫秒时间戳 | 4 bit 版本(7) | 12 bit rand_a | 2 bit 变体(10) | 62 bit rand_b
enum UUIDv7 {
    static func generate() -> String {
        generate(at: Date())
    }

    static func generate(at date: Date) -> String {
        var bytes = [UInt8](repeating: 0, count: 16)

        // 1. 前 48 bit：毫秒时间戳
        let ms = UInt64(date.timeIntervalSince1970 * 1000)
        for i in 0..<6 {
            bytes[i] = UInt8((ms >> (8 * UInt64(5 - i))) & 0xFF)
        }

        // 2. 其余 80 bit 随机
        var random = [UInt8](repeating: 0, count: 10)
        for i in 0..<10 {
            random[i] = UInt8.random(in: 0...255)
        }
        for i in 0..<10 {
            bytes[6 + i] = random[i]
        }

        // 3. 版本号 7（高 4 bit of byte 6）
        bytes[6] = (bytes[6] & 0x0F) | 0x70
        // 4. 变体 10（高 2 bit of byte 8）
        bytes[8] = (bytes[8] & 0x3F) | 0x80

        return format(bytes)
    }

    /// 输出小写带连字符的 36 字符形式 —— 服务端 decodeUUIDv7 按这个解析。
    private static func format(_ b: [UInt8]) -> String {
        var out = ""
        out.reserveCapacity(36)
        for (i, byte) in b.enumerated() {
            if i == 4 || i == 6 || i == 8 || i == 10 {
                out.append("-")
            }
            out += String(format: "%02x", byte)
        }
        return out
    }
}
