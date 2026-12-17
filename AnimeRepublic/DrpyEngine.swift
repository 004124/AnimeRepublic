import Foundation
import JavaScriptCore

// MARK: - drpy2 JS 爬虫引擎（JavaScriptCore 运行 drpy_all.js 打包运行时）

@objc protocol DrpyHostJSExports: JSExport {
    func req(_ payload: String) -> String
}

/// 提供给 JS 的同步 HTTP host（drpy2 的 req(url, options) 需要同步返回）
final class DrpyHost: NSObject, DrpyHostJSExports {
    private let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 16
        config.timeoutIntervalForResource = 24
        config.httpShouldSetCookies = true
        config.httpCookieAcceptPolicy = .always
        return URLSession(configuration: config)
    }()

    private static func decode(_ data: Data) -> String {
        if let s = String(data: data, encoding: .utf8) { return s }
        let gb = CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue))
        if let s = String(data: data, encoding: String.Encoding(rawValue: gb)) { return s }
        return String(decoding: data, as: UTF8.self)
    }

    func req(_ payload: String) -> String {
        let empty = "{\"content\":\"\",\"headers\":{},\"code\":0}"
        guard let pdata = payload.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: pdata) as? [String: Any],
              let urlString = obj["url"] as? String,
              let url = URL(string: urlString) else {
            return empty
        }
        let method = ((obj["method"] as? String) ?? "GET").uppercased()
        var headers: [String: String] = [:]
        if let h = obj["headers"] as? [String: Any] {
            for (k, v) in h {
                if let s = v as? String { headers[k] = s } else if !(v is NSNull) { headers[k] = "\(v)" }
            }
        }
        if headers.keys.first(where: { $0.lowercased() == "user-agent" }) == nil {
            headers["User-Agent"] = AnimeAPI.ua
        }

        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = 16
        for (k, v) in headers { request.setValue(v, forHTTPHeaderField: k) }

        let ct = headers.first(where: { $0.key.lowercased() == "content-type" })?.value.lowercased() ?? ""
        var bodyData: Data?
        if let body = obj["body"], !(body is NSNull) {
            if let s = body as? String {
                bodyData = s.data(using: .utf8)
            } else if let d = body as? [String: Any] {
                if ct.contains("json") {
                    bodyData = try? JSONSerialization.data(withJSONObject: d)
                } else {
                    bodyData = Self.formEncode(d).data(using: .utf8)
                }
            } else if let a = body as? [Any] {
                bodyData = try? JSONSerialization.data(withJSONObject: a)
            }
        } else if let data = obj["data"], !(data is NSNull) {
            if let s = data as? String {
                bodyData = s.data(using: .utf8)
            } else if let d = data as? [String: Any] {
                if ct.contains("json") {
                    bodyData = try? JSONSerialization.data(withJSONObject: d)
                } else {
                    bodyData = Self.formEncode(d).data(using: .utf8)
                }
            }
        }
        if let bodyData {
            request.httpBody = bodyData
            if request.httpMethod == "GET" { request.httpMethod = "POST" }
        }

        let sem = DispatchSemaphore(value: 0)
        var resultData: Data?
        var resultResponse: URLResponse?
        let task = session.dataTask(with: request) { data, response, _ in
            resultData = data
            resultResponse = response
            sem.signal()
        }
        task.resume()
        _ = sem.wait(timeout: .now() + 20)

        let http = resultResponse as? HTTPURLResponse
        var hdrs: [String: String] = [:]
        if let all = http?.allHeaderFields {
            for (k, v) in all {
                let key = (k as? String) ?? "\(k)"
                let val = (v as? String) ?? "\(v)"
                hdrs[key] = val
            }
        }
        let content = resultData.map { Self.decode($0) } ?? ""
        let out: [String: Any] = [
            "content": content,
            "headers": hdrs,
            "code": http?.statusCode ?? 0,
            "url": http?.url?.absoluteString ?? urlString
        ]
        if let d = try? JSONSerialization.data(withJSONObject: out), let s = String(data: d, encoding: .utf8) {
            return s
        }
        return empty
    }

    static func formEncode(_ dict: [String: Any]) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-_.~")
        return dict.map { k, v in
            let val = (v as? String) ?? "\(v)"
            return "\(k.addingPercentEncoding(withAllowedCharacters: allowed) ?? k)=\(val.addingPercentEncoding(withAllowedCharacters: allowed) ?? val)"
        }.joined(separator: "&")
    }
}

final class DrpyEngine {
    static let shared = DrpyEngine()

    private let queue = DispatchQueue(label: "com.comiccity.drpy", qos: .userInitiated)
    private var context: JSContext?
    private var loadedExt = ""
    private var host: DrpyHost?

    private static let shimJS = """
    var console = { log: function(){}, warn: function(){}, error: function(){}, info: function(){}, debug: function(){} };
    function req(url, obj) {
        var opts = obj || {};
        var payload = JSON.stringify({
            url: String(url),
            method: opts.method || 'GET',
            headers: opts.headers || {},
            body: opts.body === undefined ? null : opts.body,
            data: opts.data === undefined ? null : opts.data
        });
        try {
            return JSON.parse(__host.req(payload));
        } catch (e) {
            return { content: '', headers: {}, code: 0 };
        }
    }
    """

    private static func str(_ any: Any?) -> String {
        if let s = any as? String { return s }
        if let n = any as? NSNumber { return n.stringValue }
        return ""
    }

    private static func int(_ any: Any?) -> Int {
        if let n = any as? NSNumber { return n.intValue }
        if let s = any as? String { return Int(s) ?? 0 }
        return 0
    }

    private func bundleSource() -> String? {
        if let path = Bundle.main.path(forResource: "drpy_all", ofType: "js"),
           let src = try? String(contentsOfFile: path, encoding: .utf8) {
            return src
        }
        return nil
    }

    private func runOnQueue<T>(_ work: @escaping () throws -> T) async throws -> T {
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<T, Error>) in
            queue.async {
                do { cont.resume(returning: try work()) } catch { cont.resume(throwing: error) }
            }
        }
    }

    private func ensureContext(ext: String) throws -> JSContext {
        if let ctx = context, loadedExt == ext { return ctx }
        guard let src = bundleSource() else {
            throw AnimeError.message("JS 引擎资源 drpy_all.js 缺失")
        }
        guard let ctx = JSContext() else {
            throw AnimeError.message("无法创建 JavaScript 引擎上下文")
        }
        let host = DrpyHost()
        self.host = host
        ctx.setObject(host, forKeyedSubscript: "__host" as NSString)
        ctx.evaluateScript(Self.shimJS)
        ctx.evaluateScript(src)
        if let exc = ctx.exception {
            ctx.exception = nil
            throw AnimeError.message("JS 引擎加载失败：\(exc.toString() ?? "")")
        }
        guard let drpy = ctx.objectForKeyedSubscript("__drpy"), !drpy.isUndefined,
              let initFn = drpy.objectForKeyedSubscript("init"), !initFn.isUndefined else {
            throw AnimeError.message("JS 引擎初始化失败")
        }
        let extArg: Any = ext
        initFn.call(withArguments: [extArg])
        if let exc = ctx.exception {
            ctx.exception = nil
            throw AnimeError.message("drpy 规则初始化失败：\(exc.toString() ?? "")")
        }
        self.context = ctx
        self.loadedExt = ext
        return ctx
    }

    private func callJSON(ext: String, fn: String, args: [Any]) throws -> [String: Any] {
        let ctx = try ensureContext(ext: ext)
        guard let drpy = ctx.objectForKeyedSubscript("__drpy"),
              let fnValue = drpy.objectForKeyedSubscript(fn), !fnValue.isUndefined else {
            throw AnimeError.message("JS 引擎缺少方法 \(fn)")
        }
        let result = fnValue.call(withArguments: args)
        if let exc = ctx.exception {
            ctx.exception = nil
            throw AnimeError.message("规则执行失败（\(fn)）：\(exc.toString() ?? "")")
        }
        let text = result?.toString() ?? ""
        guard let data = text.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw AnimeError.message("规则未返回有效数据")
        }
        return obj
    }

    private func item(_ row: [String: Any], cid: String) -> AnimeItem? {
        let id = Self.str(row["vod_id"])
        guard !id.isEmpty, id != "no_data" else { return nil }
        return AnimeItem(id: id,
                         name: Self.str(row["vod_name"]),
                         pic: Self.str(row["vod_pic"]),
                         remark: Self.str(row["vod_remarks"]),
                         year: Self.str(row["vod_year"]),
                         area: Self.str(row["vod_area"]),
                         cid: cid)
    }

    // MARK: 对外接口

    func categories(site: TVBoxSite) async throws -> [AnimeChannel] {
        let ext = site.ext
        return try await runOnQueue {
            let obj = try self.callJSON(ext: ext, fn: "home", args: [true])
            let arr = obj["class"] as? [[String: Any]] ?? []
            return arr.compactMap { row -> AnimeChannel? in
                let id = Self.str(row["type_id"])
                let name = Self.str(row["type_name"])
                guard !id.isEmpty || !name.isEmpty else { return nil }
                return AnimeChannel(id: id.isEmpty ? name : id, name: name.isEmpty ? id : name, types: [], areas: [], years: [])
            }
        }
    }

    func videos(site: TVBoxSite, tid: String, page: Int) async throws -> (items: [AnimeItem], total: Int) {
        let ext = site.ext
        return try await runOnQueue {
            let obj = try self.callJSON(ext: ext, fn: "category", args: [tid, page, false, [String: Any]()])
            let list = obj["list"] as? [[String: Any]] ?? []
            let items = list.compactMap { self.item($0, cid: tid) }
            let total = max(Self.int(obj["total"]), items.count)
            return (items, total)
        }
    }

    func search(site: TVBoxSite, key: String, page: Int) async throws -> [AnimeItem] {
        let ext = site.ext
        return try await runOnQueue {
            let obj = try self.callJSON(ext: ext, fn: "search", args: [key, false, page])
            let list = obj["list"] as? [[String: Any]] ?? []
            return list.compactMap { self.item($0, cid: "") }
        }
    }

    func detail(site: TVBoxSite, id: String) async throws -> AnimeDetail {
        let ext = site.ext
        return try await runOnQueue {
            let obj = try self.callJSON(ext: ext, fn: "detail", args: [id])
            let list = obj["list"] as? [[String: Any]] ?? []
            guard let row = list.first else { throw AnimeError.message("规则未返回详情") }
            let froms = Self.str(row["vod_play_from"]).components(separatedBy: "$$$")
            let groups = Self.str(row["vod_play_url"]).components(separatedBy: "$$$")
            var parts: [AnimePart] = []
            for (index, group) in groups.enumerated() {
                let eps = group.components(separatedBy: "#").filter { !$0.isEmpty }
                var titles: [String] = []
                var ids: [String] = []
                for ep in eps {
                    let comps = ep.components(separatedBy: "$")
                    if comps.count >= 2 {
                        titles.append(comps[0].isEmpty ? "第\(titles.count + 1)集" : comps[0])
                        ids.append(comps[1])
                    } else if !ep.isEmpty {
                        titles.append("第\(titles.count + 1)集")
                        ids.append(ep)
                    }
                }
                guard !titles.isEmpty else { continue }
                let flag = index < froms.count && !froms[index].isEmpty ? froms[index] : "线路\(index + 1)"
                parts.append(AnimePart(play: flag, playZh: flag, episodes: titles, directURLs: ids))
            }
            return AnimeDetail(id: Self.str(row["vod_id"]).isEmpty ? id : Self.str(row["vod_id"]),
                               name: Self.str(row["vod_name"]),
                               pic: Self.str(row["vod_pic"]),
                               year: Self.str(row["vod_year"]),
                               area: Self.str(row["vod_area"]),
                               remark: Self.str(row["vod_remarks"]),
                               actor: Self.str(row["vod_actor"]),
                               director: Self.str(row["vod_director"]),
                               content: Self.str(row["vod_content"]),
                               parts: parts)
        }
    }

    /// 解析最终播放地址（drpy play：执行 lazy/js 免嗅）
    func playURL(ext: String, flag: String, id: String) async throws -> String {
        try await runOnQueue {
            let obj = try self.callJSON(ext: ext, fn: "play", args: [flag, id])
            let url = Self.str(obj["url"])
            guard !url.isEmpty else { throw AnimeError.message("规则未返回播放地址") }
            return url
        }
    }
}
