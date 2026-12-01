import Foundation

/// 持久化队列：事件先落盘，再按批发出。
///
/// 为什么落盘：用户在地铁里用完 App 就杀进程，内存队列会全丢。
/// 落盘后下次启动能接着发；服务端按事件 id 去重，重发是安全的。
final class Store {
    private let fileURL: URL
    private let maxQueueSize: Int
    private let queue = DispatchQueue(label: "cn.apptool.store")
    private var events: [Event]

    init?(directory: URL, fileName: String = "queue.json", maxQueueSize: Int = 2000) {
        self.maxQueueSize = maxQueueSize
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        } catch {
            return nil
        }
        self.fileURL = directory.appendingPathComponent(fileName)
        self.events = Store.load(from: fileURL)
    }

    var count: Int { queue.sync { events.count } }

    func append(_ event: Event) {
        queue.sync {
            events.append(event)
            // 超过上限丢最旧的：宁可丢老数据，也不要让磁盘无限涨
            if events.count > maxQueueSize {
                events.removeFirst(events.count - maxQueueSize)
            }
            persist()
        }
    }

    /// 取最多 limit 条准备发送（不删除）。
    func peek(limit: Int) -> [Event] {
        queue.sync { Array(events.prefix(limit)) }
    }

    /// 发送成功后按 id 删除。只删确实发出去的，避免并发时误删新事件。
    func remove(ids: Set<String>) {
        queue.sync {
            events.removeAll { ids.contains($0.id) }
            persist()
        }
    }

    func clear() {
        queue.sync {
            events.removeAll()
            persist()
        }
    }

    // MARK: - 磁盘

    private static func load(from url: URL) -> [Event] {
        guard let data = try? Data(contentsOf: url) else { return [] }
        let decoder = JSONDecoder()
        // 损坏的文件不该让 SDK 崩，直接当空队列
        return (try? decoder.decode([Event].self, from: data)) ?? []
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(events) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }
}
