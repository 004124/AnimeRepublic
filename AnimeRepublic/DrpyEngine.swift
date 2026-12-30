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
        config.timeoutIntervalForRequest = 10
        config.timeoutIntervalForResource = 16
        config.httpShouldSetCookies = true
        config.httpCookieAcceptPolicy = .always
        return URLSession(configuration: config, delegate: AnimeSessionDelegate.shared, delegateQueue: nil)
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
              let url = AnimeURL.make(urlString) else {
            return empty
        }
        // 单次请求超时：尊重规则里的 timeout，但限制在 4~15 秒，避免慢源长时间占住运行时
        var requestTimeout: TimeInterval = 10
        if let t = obj["timeout"] as? NSNumber, t.doubleValue > 0 {
            requestTimeout = min(max(t.doubleValue / 1000.0, 4), 15)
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
        if headers.keys.first(where: { $0.lowercased() == "accept" }) == nil {
            headers["Accept"] = "application/json, text/plain, */*"
        }
        if headers.keys.first(where: { $0.lowercased() == "accept-language" }) == nil {
            headers["Accept-Language"] = "zh-CN,zh;q=0.9,en;q=0.8"
        }

        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = requestTimeout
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
            } else if let a = data as? [Any] {
                bodyData = try? JSONSerialization.data(withJSONObject: a)
            }
        }
        if let bodyData {
            request.httpBody = bodyData
            if request.httpMethod == "GET" { request.httpMethod = "POST" }
        }

        func perform(_ req: URLRequest) -> (Data?, URLResponse?) {
            let sem = DispatchSemaphore(value: 0)
            var dataOut: Data?
            var responseOut: URLResponse?
            let task = session.dataTask(with: req) { data, response, _ in
                dataOut = data
                responseOut = response
                sem.signal()
            }
            task.resume()
            _ = sem.wait(timeout: .now() + requestTimeout + 3)
            return (dataOut, responseOut)
        }

        var (resultData, resultResponse) = perform(request)
        let firstStatus = (resultResponse as? HTTPURLResponse)?.statusCode ?? 0
        // 某些接口对客户端 UA 返回 403/412；GET 失败时用浏览器 UA 再试一次
        if method == "GET", firstStatus == 403 || firstStatus == 412 {
            var retry = request
            retry.setValue(AnimeAPI.ua, forHTTPHeaderField: "User-Agent")
            let (data2, response2) = perform(retry)
            let status2 = (response2 as? HTTPURLResponse)?.statusCode ?? 0
            if data2 != nil, status2 < 400 || (resultData?.isEmpty ?? true) {
                resultData = data2
                resultResponse = response2
            }
        }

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

// MARK: - 每个规则独立的 JS 运行时（独立线程队列 + 独立 JSContext）

private final class DrpyRuntime {
    let ext: String
    let queue: DispatchQueue
    var context: JSContext?
    var busy = false
    var lastUsed = Date()

    init(ext: String, index: Int) {
        self.ext = ext
        self.queue = DispatchQueue(label: "com.comiccity.drpy.runtime.\(index)", qos: .userInitiated)
    }
}

/// 运行时池：不同规则在各自 JSContext 中并发执行（不再全部挤在一条串行队列上），
/// 同一规则复用已初始化的上下文；超过容量时淘汰最久未用的空闲运行时。
private final class DrpyRuntimePool {
    private let lock = NSLock()
    private let capacity: Int
    private var runtimes: [String: DrpyRuntime] = [:]
    private var waiters: [(ext: String, completion: (DrpyRuntime) -> Void)] = []
    private var seq = 0

    init(capacity: Int) {
        self.capacity = capacity
    }

    func acquire(_ ext: String, completion: @escaping (DrpyRuntime) -> Void) {
        lock.lock()
        if let rt = runtimes[ext], !rt.busy {
            rt.busy = true
            rt.lastUsed = Date()
            lock.unlock()
            completion(rt)
            return
        }
        if runtimes[ext] == nil {
            if runtimes.count < capacity {
                let rt = makeLocked(ext)
                lock.unlock()
                completion(rt)
                return
            }
            if let victim = idleVictimLocked() {
                runtimes.removeValue(forKey: victim.ext)
                let rt = makeLocked(ext)
                lock.unlock()
                completion(rt)
                return
            }
        }
        waiters.append((ext, completion))
        lock.unlock()
    }

    func release(_ rt: DrpyRuntime) {
        var pending: [(DrpyRuntime, (DrpyRuntime) -> Void)] = []
        lock.lock()
        rt.busy = false
        rt.lastUsed = Date()
        var i = 0
        while i < waiters.count {
            let w = waiters[i]
            var granted: DrpyRuntime?
            if let existing = runtimes[w.ext] {
                if !existing.busy {
                    existing.busy = true
                    existing.lastUsed = Date()
                    granted = existing
                }
            } else if runtimes.count < capacity {
                granted = makeLocked(w.ext)
            } else if let victim = idleVictimLocked() {
                runtimes.removeValue(forKey: victim.ext)
                granted = makeLocked(w.ext)
            }
            if let g = granted {
                waiters.remove(at: i)
                pending.append((g, w.completion))
            } else {
                i += 1
            }
        }
        lock.unlock()
        for (g, cb) in pending { cb(g) }
    }

    private func makeLocked(_ ext: String) -> DrpyRuntime {
        seq += 1
        let rt = DrpyRuntime(ext: ext, index: seq)
        rt.busy = true
        rt.lastUsed = Date()
        runtimes[ext] = rt
        return rt
    }

    private func idleVictimLocked() -> DrpyRuntime? {
        runtimes.values.filter { !$0.busy }.min { $0.lastUsed < $1.lastUsed }
    }
}

final class DrpyEngine {
    static let shared = DrpyEngine()

    private let host = DrpyHost()
    private let pool = DrpyRuntimePool(capacity: 8)
    private let filterMapLock = NSLock()
    /// site.key|tid -> [f1/f2/f3: [显示名: 实际值]]
    private var drpyFilterMaps: [String: [String: [String: String]]] = [:]

    private static let shimJS = DrpyShim.js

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

    private static func preview(_ obj: [String: Any]) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: obj),
              let text = String(data: data, encoding: .utf8) else { return "{}" }
        return String(text.prefix(400))
    }

    private func bundleSource() -> String? {
        if let path = Bundle.main.path(forResource: "drpy_all", ofType: "js"),
           let src = try? String(contentsOfFile: path, encoding: .utf8) {
            return src
        }
        return nil
    }

    private func acquireRuntime(ext: String) async -> DrpyRuntime {
        await withCheckedContinuation { continuation in
            pool.acquire(ext) { rt in
                continuation.resume(returning: rt)
            }
        }
    }

    private func withRuntime<T>(ext: String, _ work: @escaping (DrpyRuntime) throws -> T) async throws -> T {
        let rt = await acquireRuntime(ext: ext)
        if Task.isCancelled {
            pool.release(rt)
            throw CancellationError()
        }
        do {
            let value: T = try await withCheckedThrowingContinuation { continuation in
                rt.queue.async {
                    do { continuation.resume(returning: try work(rt)) }
                    catch { continuation.resume(throwing: error) }
                }
            }
            pool.release(rt)
            return value
        } catch {
            pool.release(rt)
            throw error
        }
    }

    private struct DrpyCallError: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    private static func ruleLabel(_ ext: String) -> String {
        let value = ext.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.isEmpty { return "空规则" }
        if value.lowercased().hasPrefix("http"), let url = AnimeURL.make(value) {
            let name = AnimeURL.fileStem(url)
            if !name.isEmpty { return name }
        }
        let oneLine = value.replacingOccurrences(of: "\n", with: " ")
        return String(oneLine.prefix(120))
    }

    private static func errorMessage(_ error: Error) -> String {
        if let localized = error as? LocalizedError, let description = localized.errorDescription {
            return description
        }
        return error.localizedDescription
    }

    private static func jsString(_ value: JSValue?) -> String {
        guard let value, !value.isUndefined, !value.isNull else { return "" }
        return value.toString() ?? ""
    }

    private func describeJSException(_ exception: JSValue?) -> String {
        guard let exception else { return "未知 JS 异常" }
        var detail = exception.toString() ?? "未知 JS 异常"
        if exception.isObject {
            let name = Self.jsString(exception.objectForKeyedSubscript("name"))
            let message = Self.jsString(exception.objectForKeyedSubscript("message"))
            if !message.isEmpty, !detail.contains(message) {
                detail = (name.isEmpty ? "" : name + ": ") + message
            }
            let line = Self.jsString(exception.objectForKeyedSubscript("line"))
            let column = Self.jsString(exception.objectForKeyedSubscript("column"))
            let source = Self.jsString(exception.objectForKeyedSubscript("sourceURL"))
            var location: [String] = []
            if !line.isEmpty { location.append("line \(line)") }
            if !column.isEmpty { location.append("col \(column)") }
            if !source.isEmpty { location.append(source) }
            if !location.isEmpty { detail += " @ " + location.joined(separator: " ") }
            let stack = Self.jsString(exception.objectForKeyedSubscript("stack"))
            if !stack.isEmpty { detail += "\nstack: " + String(stack.prefix(1200)) }
        }
        return detail
    }

    private static func jsArguments(_ args: [Any], in ctx: JSContext) -> [Any] {
        args.map { arg -> Any in
            if let dict = arg as? [String: Any], dict.isEmpty {
                if let object = JSValue(newObjectIn: ctx) { return object }
            }
            return arg
        }
    }

    private func resetRuntime(_ rt: DrpyRuntime) {
        rt.context = nil
    }

    private func ensureContext(_ rt: DrpyRuntime) throws -> JSContext {
        if let ctx = rt.context { return ctx }
        let ext = rt.ext
        guard let src = bundleSource() else {
            throw AnimeError.message("JS 引擎资源 drpy_all.js 缺失")
        }
        guard let ctx = JSContext() else {
            throw AnimeError.message("无法创建 JavaScript 引擎上下文")
        }
        ctx.setObject(host, forKeyedSubscript: "__host" as NSString)
        ctx.evaluateScript(Self.shimJS)
        if let exc = ctx.exception {
            ctx.exception = nil
            throw AnimeError.message("JS polyfill 初始化失败：\(describeJSException(exc))")
        }
        ctx.evaluateScript(src)
        if let exc = ctx.exception {
            ctx.exception = nil
            throw AnimeError.message("JS 引擎加载失败（\(Self.ruleLabel(ext))）：\(describeJSException(exc))")
        }
        guard let drpy = ctx.objectForKeyedSubscript("__drpy"), !drpy.isUndefined, !drpy.isNull,
              let initFn = drpy.objectForKeyedSubscript("init"), !initFn.isUndefined, !initFn.isNull else {
            throw AnimeError.message("JS 引擎初始化失败（\(Self.ruleLabel(ext))）：缺少 __drpy.init")
        }
        let extArg: Any = ext
        ctx.exception = nil
        initFn.call(withArguments: [extArg])
        if let exc = ctx.exception {
            ctx.exception = nil
            throw AnimeError.message("drpy 规则初始化失败（\(Self.ruleLabel(ext))）：\(describeJSException(exc))")
        }
        rt.context = ctx
        return ctx
    }

    private func callJSONOnce(_ rt: DrpyRuntime, fn: String, args: [Any]) throws -> [String: Any] {
        let ctx = try ensureContext(rt)
        guard let drpy = ctx.objectForKeyedSubscript("__drpy"), !drpy.isUndefined, !drpy.isNull else {
            throw DrpyCallError(message: "JS 引擎缺少 __drpy 对象")
        }
        guard let fnValue = drpy.objectForKeyedSubscript(fn), !fnValue.isUndefined, !fnValue.isNull else {
            throw DrpyCallError(message: "JS 引擎缺少方法 \(fn)")
        }
        let jsArgs = Self.jsArguments(args, in: ctx)
        ctx.exception = nil
        let result = fnValue.call(withArguments: jsArgs)
        if let exc = ctx.exception {
            ctx.exception = nil
            throw DrpyCallError(message: "规则执行失败（\(fn)）：\(describeJSException(exc))")
        }
        guard let result, !result.isUndefined, !result.isNull else {
            throw DrpyCallError(message: "规则 \(fn) 返回空值（undefined/null）")
        }
        let text = result.toString() ?? ""
        guard let data = text.data(using: .utf8) else {
            throw DrpyCallError(message: "规则 \(fn) 返回值无法编码为 UTF-8")
        }
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw DrpyCallError(message: "规则 \(fn) 未返回有效 JSON：\(String(text.prefix(300)))")
        }
        return obj
    }

    private func callJSON(_ rt: DrpyRuntime, fn: String, args: [Any]) throws -> [String: Any] {
        let label = Self.ruleLabel(rt.ext)
        var firstFailure: String?
        for attempt in 0..<2 {
            if attempt == 1 { resetRuntime(rt) }
            do {
                return try callJSONOnce(rt, fn: fn, args: args)
            } catch {
                let message = Self.errorMessage(error)
                if attempt == 0 {
                    firstFailure = message
                    continue
                }
                let first = firstFailure.map { "｜首次：\($0)" } ?? ""
                throw AnimeError.message("规则[\(label)] 调用 \(fn) 失败（已重建 JSContext 重试）｜重试：\(message)\(first)")
            }
        }
        throw AnimeError.message("规则[\(label)] 调用 \(fn) 失败")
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

    private static func parseFilterOptions(_ groups: [[String: Any]], key: String) -> ([String], [String: String]) {
        var labels: [String] = []
        var map: [String: String] = [:]
        for g in groups where Self.str(g["key"]) == key {
            let vals = g["value"] as? [[String: Any]] ?? []
            for v in vals {
                let label = Self.str(v["n"]).trimmingCharacters(in: .whitespacesAndNewlines)
                let value = Self.str(v["v"]).trimmingCharacters(in: .whitespacesAndNewlines)
                guard !label.isEmpty, !value.isEmpty else { continue }
                if map[label] == nil {
                    labels.append(label)
                    map[label] = value
                }
            }
            break
        }
        return (labels, map)
    }

    func categories(site: TVBoxSite) async throws -> [AnimeChannel] {
        let ext = site.ext
        let siteKey = site.key
        return try await withRuntime(ext: ext) { rt in
            let obj = try self.callJSON(rt, fn: "home", args: [true])
            let arr = obj["class"] as? [[String: Any]] ?? []
            let filtersRoot = obj["filters"] as? [String: Any] ?? [:]
            var maps: [String: [String: [String: String]]] = [:]
            let channels: [AnimeChannel] = arr.compactMap { row -> AnimeChannel? in
                let rawID = Self.str(row["type_id"])
                let name = Self.str(row["type_name"])
                guard !rawID.isEmpty || !name.isEmpty else { return nil }
                let id = rawID.isEmpty ? name : rawID
                let groups = filtersRoot[id] as? [[String: Any]] ?? filtersRoot[rawID] as? [[String: Any]] ?? []
                let (areas, areaMap) = Self.parseFilterOptions(groups, key: "f1")
                let (types, typeMap) = Self.parseFilterOptions(groups, key: "f2")
                let (years, yearMap) = Self.parseFilterOptions(groups, key: "f3")
                if !areaMap.isEmpty || !typeMap.isEmpty || !yearMap.isEmpty {
                    maps["\(siteKey)|\(id)"] = ["f1": areaMap, "f2": typeMap, "f3": yearMap]
                }
                return AnimeChannel(id: id, name: name.isEmpty ? id : name, types: types, areas: areas, years: years)
            }
            self.filterMapLock.lock()
            for (k, v) in maps { self.drpyFilterMaps[k] = v }
            self.filterMapLock.unlock()
            return channels
        }
    }

    private func buildExtend(siteKey: String, tid: String, filters: AnimeFilters) -> [String: Any] {
        var extend: [String: Any] = [:]
        filterMapLock.lock()
        let maps = drpyFilterMaps["\(siteKey)|\(tid)"]
        filterMapLock.unlock()
        guard let maps else { return extend }
        if let v = maps["f1"]?[filters.area], !v.isEmpty { extend["f1"] = v }
        if let v = maps["f2"]?[filters.type], !v.isEmpty { extend["f2"] = v }
        if let v = maps["f3"]?[filters.year], !v.isEmpty { extend["f3"] = v }
        return extend
    }

    func videos(site: TVBoxSite, tid: String, page: Int, filters: AnimeFilters = AnimeFilters()) async throws -> (items: [AnimeItem], total: Int) {
        let ext = site.ext
        let extend = buildExtend(siteKey: site.key, tid: tid, filters: filters)
        return try await withRuntime(ext: ext) { rt in
            let obj = try self.callJSON(rt, fn: "category", args: [tid, page, false, extend])
            let list = obj["list"] as? [[String: Any]] ?? []
            let items = list.compactMap { self.item($0, cid: tid) }
            let total = max(Self.int(obj["total"]), items.count)
            return (items, total)
        }
    }

    func search(site: TVBoxSite, key: String, page: Int) async throws -> [AnimeItem] {
        let ext = site.ext
        return try await withRuntime(ext: ext) { rt in
            let obj = try self.callJSON(rt, fn: "search", args: [key, false, page])
            let list = obj["list"] as? [[String: Any]] ?? []
            return list.compactMap { self.item($0, cid: "") }
        }
    }

    func detail(site: TVBoxSite, id: String) async throws -> AnimeDetail {
        let ext = site.ext
        return try await withRuntime(ext: ext) { rt in
            let obj = try self.callJSON(rt, fn: "detail", args: [id])
            let list = obj["list"] as? [[String: Any]] ?? []
            guard let row = list.first else {
                throw AnimeError.message("规则[\(Self.ruleLabel(ext))] detail 未返回详情（list 为空）：\(Self.preview(obj))")
            }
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
        try await withRuntime(ext: ext) { rt in
            let obj = try self.callJSON(rt, fn: "play", args: [flag, id])
            let url = Self.str(obj["url"])
            guard !url.isEmpty else {
                let msg = Self.str(obj["msg"]).trimmingCharacters(in: .whitespacesAndNewlines)
                if !msg.isEmpty {
                    throw AnimeError.message(msg)
                }
                throw AnimeError.message("规则[\(Self.ruleLabel(ext))] play 未返回播放地址：\(Self.preview(obj))")
            }
            let audio = Self.str(obj["audio"])
            if !audio.isEmpty {
                return url + AnimeURLResolver.audioSeparator + audio
            }
            return url
        }
    }
}
