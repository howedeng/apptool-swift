import Foundation

/// 只管「把一批事件 POST 出去」，不做重试策略 —— 重试由调用方决定。
final class Transport {
    enum Outcome {
        case success          // 202：全部收下（可能部分重复，服务端已去重）
        case permanentFailure // 4xx：数据本身有问题，重发也没用
        case retryable        // 5xx / 网络错误：留着下次再发
    }

    private let url: URL
    private let key: String
    private let session: URLSession

    init(url: URL, key: String, session: URLSession = .shared) {
        self.url = url
        self.key = key
        self.session = session
    }

    func send(batch: [Event], sdk: String, completion: @escaping (Outcome, Int) -> Void) {
        let envelope = Envelope(
            v: 1,
            sdk: sdk,
            sentAt: Int64(Date().timeIntervalSince1970),
            batch: batch
        )

        guard let body = try? JSONEncoder().encode(envelope) else {
            completion(.permanentFailure, 0)
            return
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 15
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = body

        session.dataTask(with: request) { _, response, error in
            guard error == nil, let http = response as? HTTPURLResponse else {
                completion(.retryable, 0)
                return
            }
            switch http.statusCode {
            case 200..<300:
                completion(.success, http.statusCode)
            case 400..<500:
                completion(.permanentFailure, http.statusCode)
            default:
                completion(.retryable, http.statusCode)
            }
        }.resume()
    }
}
