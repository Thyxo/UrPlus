// Relæ-klienten (samme kontrakt som SecretKeys, Fake Google, Noter+): GET /r/{rum}/events (SSE), POST /r/{rum}.
// SSE læses byte for byte, fordi `bytes.lines` springer de tomme linjer over, som afslutter en besked.
import Foundation

final class Relay {
    enum Status { case off, connecting, online, offline }
    static let base = "https://relay-production-03f5.up.railway.app"

    var onState: (([String: Any]) -> Void)?
    var onStatus: ((Status) -> Void)?
    private var task: Task<Void, Never>?
    private var url: URL?
    private let session: URLSession = {
        let c = URLSessionConfiguration.default
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        c.timeoutIntervalForRequest = 60
        c.timeoutIntervalForResource = 24 * 3600
        return URLSession(configuration: c)
    }()

    /// Lyt i rummet. For kort rum = fra.
    func listen(_ room: String) {
        task?.cancel()
        task = nil
        let r = Secrets.cleanRoom(room)
        guard r.count >= 3, let u = URL(string: "\(Self.base)/r/\(r)") else { url = nil; emit(.off); return }
        url = u
        task = Task { [weak self] in await self?.loop(u) }
    }

    func stop() {
        task?.cancel()
        task = nil
        url = nil
        emit(.off)
    }

    private func emit(_ s: Status) { DispatchQueue.main.async { self.onStatus?(s) } }

    private func loop(_ u: URL) async {
        var wait = 0.5
        emit(.connecting)
        while !Task.isCancelled {
            do {
                var req = URLRequest(url: u.appendingPathComponent("events"))
                req.setValue("text/event-stream", forHTTPHeaderField: "Accept")
                let (bytes, resp) = try await session.bytes(for: req)
                guard (resp as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
                emit(.online)
                wait = 0.5
                let parser = SSEParser()
                var buf: [UInt8] = []
                for try await b in bytes {
                    guard b == 0x0A else { buf.append(b); continue }
                    var line = String(decoding: buf, as: UTF8.self)
                    if line.hasSuffix("\r") { line.removeLast() }
                    buf.removeAll(keepingCapacity: true)
                    if let ev = parser.feedLine(line), let d = ev.data.data(using: .utf8),
                       let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any], let st = o["state"] as? [String: Any] {
                        DispatchQueue.main.async { self.onState?(st) }
                    }
                }
            } catch {}
            if Task.isCancelled { return }
            emit(.offline)
            try? await Task.sleep(nanoseconds: UInt64(wait * 1e9))
            wait = min(5, wait * 2)
        }
    }

    /// Fejl er tavse: tilskueren må aldrig se noget
    func send(_ patch: [String: Any]) {
        guard let url, let body = try? JSONSerialization.data(withJSONObject: patch) else { return }
        var req = URLRequest(url: url, timeoutInterval: 8)
        req.httpMethod = "POST"
        req.setValue("text/plain", forHTTPHeaderField: "Content-Type")
        req.httpBody = body
        session.dataTask(with: req).resume()
    }
}
