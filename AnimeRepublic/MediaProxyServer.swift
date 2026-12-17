import Foundation
import Network

/// 本地 HTTP 反向代理：把没有扩展名 / 伪装成图片 / 需要 Referer 的视频地址，
/// 以标准 `http://127.0.0.1:port/video.mp4` 形式交给 AVPlayer，并原样转发 Range 请求。
final class MediaProxyServer {
    private let remoteURL: URL
    private let userAgent: String
    private let referer: String?
    private let fileExtension: String
    private let queue = DispatchQueue(label: "com.comiccity.mediaproxy.http")
    private let workQueue = DispatchQueue(label: "com.comiccity.mediaproxy.work")
    private var listener: NWListener?
    private(set) var port: UInt16 = 0
    private var stopped = false

    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 20
        config.timeoutIntervalForResource = 45
        return URLSession(configuration: config, delegate: AnimeSessionDelegate.shared, delegateQueue: nil)
    }()

    var localURL: URL {
        URL(string: "http://127.0.0.1:\(port)/video.\(fileExtension)")!
    }

    private init(remoteURL: URL, userAgent: String, referer: String?, fileExtension: String) {
        self.remoteURL = remoteURL
        self.userAgent = userAgent
        self.referer = referer
        self.fileExtension = fileExtension.isEmpty ? "mp4" : fileExtension
    }

    static func start(remoteURL: URL, userAgent: String, referer: String?, fileExtension: String = "mp4") async throws -> MediaProxyServer {
        let server = MediaProxyServer(remoteURL: remoteURL, userAgent: userAgent, referer: referer, fileExtension: fileExtension)
        try server.startListener()
        return server
    }

    private func startListener() throws {
        let parameters = NWParameters.tcp
        parameters.allowLocalEndpointReuse = true
        let l = try NWListener(using: parameters, on: .any)
        let sem = DispatchSemaphore(value: 0)
        l.stateUpdateHandler = { state in
            if case .ready = state { sem.signal() }
        }
        l.newConnectionHandler = { [weak self] conn in
            self?.accept(conn)
        }
        l.start(queue: queue)
        _ = sem.wait(timeout: .now() + 5)
        guard let p = l.port?.rawValue else {
            l.cancel()
            throw AnimeError.message("本地媒体代理启动失败")
        }
        listener = l
        port = p
    }

    func stop() {
        stopped = true
        listener?.cancel()
        listener = nil
    }

    private func accept(_ conn: NWConnection) {
        conn.start(queue: queue)
        receive(conn, buffer: Data())
    }

    private func receive(_ conn: NWConnection, buffer: Data) {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, isComplete, error in
            guard let self else { conn.cancel(); return }
            var buf = buffer
            if let data { buf.append(data) }
            if let range = buf.range(of: Data("\r\n\r\n".utf8)) {
                let head = String(decoding: buf.subdata(in: 0..<range.lowerBound), as: UTF8.self)
                self.workQueue.async { self.handle(head: head, conn: conn) }
            } else if error == nil && !isComplete && buf.count < 65536 {
                self.receive(conn, buffer: buf)
            } else {
                conn.cancel()
            }
        }
    }

    private func handle(head: String, conn: NWConnection) {
        let lines = head.components(separatedBy: "\r\n")
        guard let requestLine = lines.first else { conn.cancel(); return }
        let parts = requestLine.components(separatedBy: " ")
        guard parts.count >= 2 else { conn.cancel(); return }
        var rangeHeader: String?
        for l in lines.dropFirst() {
            if let r = l.range(of: ":") {
                let key = l[..<r.lowerBound].lowercased()
                let val = l[r.upperBound...].trimmingCharacters(in: .whitespaces)
                if key == "range" { rangeHeader = val }
            }
        }

        var req = URLRequest(url: remoteURL)
        req.httpMethod = "GET"
        req.timeoutInterval = 25
        req.setValue(userAgent.isEmpty ? AnimeAPI.ua : userAgent, forHTTPHeaderField: "User-Agent")
        req.setValue("*/*", forHTTPHeaderField: "Accept")
        if let referer, !referer.isEmpty {
            req.setValue(referer, forHTTPHeaderField: "Referer")
        }
        if let rangeHeader {
            var upstreamRange = rangeHeader
            // 防止播放器请求 bytes=0- 时把整部几百 MB 的文件一次性读进内存，按 16MB 分块转发
            if rangeHeader.lowercased().hasPrefix("bytes=") {
                let spec = rangeHeader.dropFirst("bytes=".count)
                let comps = spec.components(separatedBy: "-")
                if let start = Int(comps.first ?? "") {
                    let requestedEnd = comps.count > 1 ? Int(comps[1]) : nil
                    let maxChunk = 16 * 1024 * 1024
                    if requestedEnd == nil || (requestedEnd ?? 0) - start + 1 > maxChunk {
                        upstreamRange = "bytes=\(start)-\(start + maxChunk - 1)"
                    }
                }
            }
            req.setValue(upstreamRange, forHTTPHeaderField: "Range")
        }

        let sem = DispatchSemaphore(value: 0)
        var resultData: Data?
        var resultResponse: URLResponse?
        let task = Self.session.dataTask(with: req) { data, response, _ in
            resultData = data
            resultResponse = response
            sem.signal()
        }
        task.resume()
        _ = sem.wait(timeout: .now() + 35)
        guard let data = resultData, let response = resultResponse as? HTTPURLResponse else {
            respondStatus(conn, status: "502 Bad Gateway")
            return
        }

        var body = data
        var status = response.statusCode
        let contentType = response.value(forHTTPHeaderField: "Content-Type") ?? "video/mp4"
        var contentRange = response.value(forHTTPHeaderField: "Content-Range")

        // 上游忽略 Range 返回 200 时，本地补齐 206 与 Content-Range
        if status == 200, let rangeHeader, rangeHeader.lowercased().hasPrefix("bytes=") {
            let spec = rangeHeader.dropFirst("bytes=".count)
            let comps = spec.components(separatedBy: "-")
            let start = Int(comps.first ?? "") ?? 0
            let requestedEnd = comps.count > 1 ? Int(comps[1]) : nil
            let end = min(requestedEnd ?? (data.count - 1), data.count - 1)
            if start >= 0 && start <= end && start < data.count {
                body = data.subdata(in: start..<(end + 1))
                status = 206
                contentRange = "bytes \(start)-\(end)/\(data.count)"
            }
        }

        var headLines = [
            "HTTP/1.1 \(status) \(status == 206 ? "Partial Content" : (status == 200 ? "OK" : "Remote"))",
            "Content-Type: \(contentType)",
            "Content-Length: \(body.count)",
            "Accept-Ranges: bytes",
            "Cache-Control: no-store",
            "Connection: close"
        ]
        if let contentRange { headLines.append("Content-Range: \(contentRange)") }
        let header = headLines.joined(separator: "\r\n") + "\r\n\r\n"
        var out = Data(header.utf8)
        out.append(body)
        conn.send(content: out, completion: .contentProcessed { _ in
            conn.cancel()
        })
    }

    private func respondStatus(_ conn: NWConnection, status: String) {
        let head = "HTTP/1.1 \(status)\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
        conn.send(content: Data(head.utf8), completion: .contentProcessed { _ in
            conn.cancel()
        })
    }
}
