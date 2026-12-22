var SZ = {
    host: 'https://sinzar.eotor.net',
    staticHost: 'https://sinzar-static.eotor.cn',
    appKey: '1daa2203982fd2150cff24c49fa385f8',
    xorKey: 'd02fb5f75d83464f76067d55f59b7001',
    /* 自定义 base64 字母表（第 65 个字符 '=' 为占位） */
    b64c: 'NMvwQf3HYpDu9USm4zaxiyXFj1orOsBWg5nVEAC70t86TKPlGZekchLRJbqd2I+/=',
    vodUser: '3325475',
    vodAppId: '8554',
    theToken: 'eyJ0eXAiOiJKV1QiLCJhbGciOiJSUzI1NiJ9.eyJpc3MiOiJzaW56YXIuYXBwIiwianRpIjoiYXBwOjQxOTQxMjUiLCJpYXQiOjE3OTc4NjE5MjIuMjY0NDUzLCJuYmYiOjE3OTc4NjE5MjIuMjY0NDUzLCJleHAiOjE4MDU3MjQzMjIuMjY0NDUzLCJzdWIiOiJmMDE1ODgwZGFmYTNjNDJhMTJmMThkN2JjYTllYzk5NCIsInN0b3JlIjoiYXBwIiwidXNlciI6eyJpZCI6NDE5NDEyNSwibmFtZSI6IkphY2siLCJhdmF0YXIiOiIvc3pVcGxvYWQvYXZhdGFyLzIwMjYwNjI1LzNiNzE0Nzg1MDk1YzQ5NTY5NmU4YjY1MmU2YWU0MmM4MDI4OTcwMjAucG5nIiwic2V4IjowLCJ0b2tlbiI6IiIsInBob25lIjoiIiwicnVsZSI6MywiamluY2FuIjowLCJpc19pbnNwZWN0b3IiOjAsImlzX3RlbXBvcmFyeSI6MCwicmVndGltZSI6IjE3NzUxNDA3MzUiLCJsZXZlbF9zY29yZSI6MCwibGFzdF9yZWdpb24iOiLkuK3lm7186L695a6BfOWkp-i_nnzkuK3lsbEiLCJsYXN0X2lwIjoiMTc1LjE2Mi42My4xMjkiLCJtc2dfbGFzdF9yZWFkX3RpbWUiOjE3OTc4MzE5NTIsIm1vYmlsZSI6IjE5MDQyOTU5OTQyIn19.C5qdOHMEVlFDJMa29M0qIOFQsFpWNwMia2AfpOj-b0DqTcR_UEIkL9n-kyDhZWOy_8lqH2UGxh--cjUENeOFPAWnvnO3ufppZq3x5a9wY5cZhi4tOQTUmWKs-qJD7FHtH1eH4hsC2Z66mFuh-yAwWyvXqypIfWPf8SoVjGq4USCHyiHsHP3syfRLScyLuJOU9ht3Z6PutWfIxwkfMvSjFVvlMmVA1_gLcFdpLjC2UU_W8hcuxVeZ9-5zn1D2jbJNn9DYrJUBDz_WXGwwtnmgUO-5k57BPa4yXuKZePMXaI0e89bgp-TftvPMFMaVSOz4Gfp5FuHooaKl1feTTl48NQ',
    ua: 'Mozilla/5.0 (Linux; Android 13; Pixel 7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36',
    quality: ['4K', '1080P', '720P', '480P']
};

/* 默认请求头（rule.headers 引用同一份；rule 尚未定义时加载筛选也能用） */
var SZ_BASE_HEADERS = {
    'User-Agent': SZ.ua,
    'token': SZ.theToken,
    'lang': 'ug',
    'x-appid': '20210625',
    'api-version': 'v2',
    'version': '1500',
    'terminal': 'mini',
    'X-Forwarded-For': '223.116.172.100',
    'X-Real-IP': '223.116.172.100'
};

/* ============================== 编码 / 加密 ============================== */

/* JS 字符串 → UTF-8 字节数组 */
globalThis.sz_utf8Bytes = function (str) {
    var out = [];
    str = String(str);
    for (var i = 0; i < str.length; i++) {
        var c = str.charCodeAt(i);
        if (c >= 0xD800 && c <= 0xDBFF && i + 1 < str.length) {
            var c2 = str.charCodeAt(i + 1);
            if (c2 >= 0xDC00 && c2 <= 0xDFFF) {
                c = 0x10000 + ((c - 0xD800) << 10) + (c2 - 0xDC00);
                i++;
            }
        }
        if (c < 0x80) {
            out.push(c);
        } else if (c < 0x800) {
            out.push(0xC0 | (c >> 6));
            out.push(0x80 | (c & 0x3F));
        } else if (c < 0x10000) {
            out.push(0xE0 | (c >> 12));
            out.push(0x80 | ((c >> 6) & 0x3F));
            out.push(0x80 | (c & 0x3F));
        } else {
            out.push(0xF0 | (c >> 18));
            out.push(0x80 | ((c >> 12) & 0x3F));
            out.push(0x80 | ((c >> 6) & 0x3F));
            out.push(0x80 | (c & 0x3F));
        }
    }
    return out;
};

/* 标准 Base64 → 字节数组 */
globalThis.sz_b64bytes = function (s) {
    var T = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';
    var out = [];
    var buf = 0;
    var bits = 0;
    s = String(s || '');
    for (var i = 0; i < s.length; i++) {
        var ch = s.charAt(i);
        if (ch === '=') break;
        var v = T.indexOf(ch);
        if (v < 0) continue;
        buf = (buf << 6) | v;
        bits += 6;
        if (bits >= 8) {
            bits -= 8;
            out.push((buf >> bits) & 0xFF);
        }
    }
    return out;
};

/* UTF-8 字节数组 → JS 字符串 */
globalThis.sz_utf8decode = function (bytes) {
    var s = '';
    var i = 0;
    while (i < bytes.length) {
        var c = bytes[i++];
        if (c < 0x80) {
            s += String.fromCharCode(c);
        } else if (c >= 0xC0 && c < 0xE0) {
            var c2 = bytes[i++];
            s += String.fromCharCode(((c & 0x1F) << 6) | (c2 & 0x3F));
        } else if (c >= 0xE0 && c < 0xF0) {
            var c3a = bytes[i++];
            var c3b = bytes[i++];
            s += String.fromCharCode(((c & 0x0F) << 12) | ((c3a & 0x3F) << 6) | (c3b & 0x3F));
        } else {
            var c4a = bytes[i++];
            var c4b = bytes[i++];
            var c4c = bytes[i++];
            var cp = (((c & 0x07) << 18) | ((c4a & 0x3F) << 12) | ((c4b & 0x3F) << 6) | (c4c & 0x3F)) - 0x10000;
            s += String.fromCharCode(0xD800 + (cp >> 10), 0xDC00 + (cp & 0x3FF));
        }
    }
    return s;
};

/* 自定义 Base64 编码（等价 PHP strtr(base64_encode($str), STD, CUS)） */
globalThis.sz_b64custom = function (str) {
    var b = sz_utf8Bytes(str);
    var T = SZ.b64c;
    var out = '';
    for (var i = 0; i < b.length; i += 3) {
        var b0 = b[i];
        var b1 = (i + 1 < b.length) ? b[i + 1] : 0;
        var b2 = (i + 2 < b.length) ? b[i + 2] : 0;
        out += T.charAt(b0 >> 2);
        out += T.charAt(((b0 & 3) << 4) | (b1 >> 4));
        out += (i + 1 < b.length) ? T.charAt(((b1 & 15) << 2) | (b2 >> 6)) : '=';
        out += (i + 2 < b.length) ? T.charAt(b2 & 63) : '=';
    }
    return out;
};

/* md5 十六进制小写：优先 drpy2 内置 md5，没有就用 CryptoJS */
globalThis.sz_md5 = function (str) {
    try {
        if (typeof md5 === 'function') return md5(str);
    } catch (e) {}
    return CryptoJS.MD5(str).toString();
};

/* 响应解密：base64 → XOR 32 字节循环 → JSON */
globalThis.sz_decrypt = function (enc) {
    var b = sz_b64bytes(enc);
    var k = SZ.xorKey;
    for (var i = 0; i < b.length; i++) {
        b[i] = b[i] ^ k.charCodeAt(i % k.length);
    }
    return JSON.parse(sz_utf8decode(b));
};

/* 解包接口响应：isJiami=1 时解密 data 字段 */
globalThis.sz_parseApi = function (raw) {
    var j = null;
    try {
        j = JSON.parse(raw);
    } catch (e) {
        return null;
    }
    if (j && j.isJiami && typeof j.data === 'string' && j.data.length > 0) {
        try {
            j.data = sz_decrypt(j.data);
        } catch (e2) {
            j.data = null;
        }
    }
    return j;
};

/* ============================== 网络请求 ============================== */

/* 请求头：rule.headers 拷贝后合并 extra（每次新对象，避免 drpy2 污染） */
globalThis.sz_headers = function (extra) {
    var h = {};
    var src = (typeof rule !== 'undefined' && rule && rule.headers) ? rule.headers : SZ_BASE_HEADERS;
    for (var k in src) {
        if (Object.prototype.hasOwnProperty.call(src, k)) h[k] = src[k];
    }
    if (extra) {
        for (var k2 in extra) {
            if (Object.prototype.hasOwnProperty.call(extra, k2)) h[k2] = extra[k2];
        }
    }
    return h;
};

/* GET 并解析 */
globalThis.sz_get = function (path) {
    var raw = request(SZ.host + path, {
        headers: sz_headers(),
        method: 'GET',
        timeout: 20000
    });
    return sz_parseApi(raw);
};

/* POST 表单并解析 */
globalThis.sz_postForm = function (path, body) {
    var raw = request(SZ.host + path, {
        headers: sz_headers({ 'Content-Type': 'application/x-www-form-urlencoded' }),
        method: 'POST',
        body: body,
        timeout: 20000
    });
    return sz_parseApi(raw);
};

/* ============================== 播放签名 ============================== */

/* getUrlV2 的 key 参数：md5 签名 + 自定义 Base64 */
globalThis.sz_videoKey = function (movieId) {
    var p = {
        ter: 'mini',
        version: 2002,
        mid: String(movieId),
        user: SZ.vodUser,
        appId: SZ.vodAppId,
        timeStamp: Math.floor(new Date().getTime() / 1000)
    };
    /* sign = md5(按 key 排序的 k=v 用 & 连接 + '&appKey=...') */
    var keys = Object.keys(p).sort();
    var parts = [];
    for (var i = 0; i < keys.length; i++) {
        if (p[keys[i]] !== '' && p[keys[i]] !== null && p[keys[i]] !== undefined) {
            parts.push(keys[i] + '=' + p[keys[i]]);
        }
    }
    p.sign = sz_md5(parts.join('&') + '&appKey=' + SZ.appKey);
    /* iv = 自定义 Base64( md5(按 key 排序后的 JSON) ) */
    keys = Object.keys(p).sort();
    var o1 = {};
    for (var j = 0; j < keys.length; j++) o1[keys[j]] = p[keys[j]];
    p.iv = sz_b64custom(sz_md5(JSON.stringify(o1)));
    /* 最终 key = 自定义 Base64( 再按 key 排序后的 JSON ) */
    keys = Object.keys(p).sort();
    var o2 = {};
    for (var k = 0; k < keys.length; k++) o2[keys[k]] = p[keys[k]];
    return sz_b64custom(JSON.stringify(o2));
};

/* 取指定画质的播放直链；失败返回 '' */
globalThis.sz_getPlayUrl = function (mid, idx, quality) {
    try {
        var body = JSON.stringify({
            movie_id: parseInt(mid, 10),
            set_index: parseInt(idx, 10),
            quality: quality,
            key: sz_videoKey(mid)
        });
        var raw = request(SZ.host + '/api/MovieController/getUrlV2', {
            headers: sz_headers({
                'Content-Type': 'application/json',
                'project': '1',
                'serial-id': 'web_client_' + (new Date().getTime()),
                /* 4K 需要 terminal=app 放行 */
                'terminal': 'app'
            }),
            method: 'POST',
            body: body,
            timeout: 20000
        });
        var j = sz_parseApi(raw);
        if (j && j.code == 1 && j.data && typeof j.data.url === 'string' && j.data.url) {
            return j.data.url;
        }
        return '';
    } catch (e) {
        return '';
    }
};

/* 校验返回直链是否真的是请求的画质：有的片子没 4K 时服务端会偷偷回 480p，要跳过继续试下一档 */
globalThis.sz_qualityOk = function (url, q) {
    if (!url) return false;
    var u = String(url).toLowerCase();
    if (q === '4K') {
        if (u.indexOf('/4k') >= 0 || u.indexOf('2160') >= 0) return true;
        if (/\/(1080|720|480)p/.test(u)) return false;
        return true;
    }
    var token = String(q).toLowerCase();
    if (token !== '' && u.indexOf(token) >= 0) return true;
    if (/\/(4k|2160p|1080p|720p|480p)/.test(u)) return false;
    return true;
};

/* 解析 cid = movieId_setIndex，按 4K → 1080P → 720P → 480P 逐级回退 */
globalThis.sz_play = function (cid) {
    var link = String(cid === undefined || cid === null ? '' : cid);
    if (link.indexOf('http') === 0) {
        /* 已经是直链，直接播 */
        return { parse: 0, jx: 0, url: link, header: { 'User-Agent': SZ.ua, 'Referer': SZ.host + '/' } };
    }
    var parts = link.split('_');
    if (parts.length < 2) {
        return { parse: 0, jx: 0, url: '' };
    }
    var mid = parts[0];
    var idx = parts[1];
    for (var i = 0; i < SZ.quality.length; i++) {
        var q = SZ.quality[i];
        var u = sz_getPlayUrl(mid, idx, q);
        if (u && sz_qualityOk(u, q)) {
            return {
                parse: 0,
                jx: 0,
                url: u,
                header: { 'User-Agent': SZ.ua, 'Referer': SZ.host + '/' }
            };
        }
    }
    return { parse: 0, jx: 0, url: '' };
};

/* ============================== 数据映射 ============================== */

/* 封面：相对路径 → 静态 CDN */
globalThis.sz_pic = function (p) {
    if (!p) return '';
    p = String(p);
    if (p.indexOf('http') === 0) return p;
    return SZ.staticHost + p;
};

/* 集数备注：更新中显示 已更新/总集数，完结显示总集数 */
globalThis.sz_setRemark = function (cur, max, isFinish) {
    cur = parseInt(cur || 0, 10) || 0;
    max = parseInt(max || 0, 10) || 0;
    if (max <= 1) return '';
    if (isFinish || cur <= 0 || cur >= max) return max + ' قىسىم';
    return cur + '/' + max + ' قىسىم';
};

/* 列表条目 → TVBox 字段 */
globalThis.sz_item = function (m) {
    var rem = [];
    if (m && m.is_toplam) rem.push('توپلام');
    var sr = sz_setRemark(m ? m.cur_set : 0, m ? m.max_set : 0, m ? m.is_finish : 0);
    if (sr !== '') rem.push(sr);
    if (m && m.score !== undefined && m.score !== null && String(m.score) !== '' && String(m.score) !== '0') {
        rem.push('评分 ' + m.score);
    }
    var pic = '';
    if (m && m.v_pos) pic = sz_pic(m.v_pos);
    return {
        vod_id: String(m && m.id !== undefined ? m.id : ''),
        vod_name: m && m.name ? m.name : '',
        vod_pic: pic,
        vod_remarks: rem.join(' · ')
    };
};

/* 是否合集（توپلام） */
globalThis.sz_isCollection = function (d) {
    if (d.name && String(d.name).indexOf('توپلام') >= 0) return true;
    if (d.is_toplam) return true;
    if (d.tags5_text_list && d.tags5_text_list.length) {
        for (var i = 0; i < d.tags5_text_list.length; i++) {
            var t = d.tags5_text_list[i];
            if (typeof t === 'string' && t.indexOf('توپلام') >= 0) return true;
        }
    }
    return false;
};

/* 简介：detail 文字优先；intro 多为 intro.mp4 视频 URL，含 http 开头的一律不用；附演员 */
globalThis.sz_content = function (d) {
    var c = '';
    var fields = ['detail', 'intro'];
    for (var i = 0; i < fields.length; i++) {
        var v = d[fields[i]];
        if (v && typeof v === 'string' && v.indexOf('http') !== 0) {
            c = v;
            break;
        }
    }
    if (d.actors && d.actors.length) {
        var names = [];
        for (var j = 0; j < d.actors.length; j++) {
            var a = d.actors[j];
            if (a && a.name && typeof a.name === 'string') names.push(a.name);
            if (names.length >= 8) break;
        }
        if (names.length) c += (c !== '' ? '\n\n' : '') + 'ئارتىسلار: ' + names.join('، ');
    }
    return c;
};

/* 线路名 / 集名清洗：TVBox 用 $ 分隔 集名$链接、# 分集、$$$ 分线路 */
globalThis.sz_cleanName = function (s) {
    return String(s === undefined || s === null ? '' : s).replace(/[#$]/g, ' ').replace(/\s+/g, ' ').trim();
};

/* ============================== 业务接口 ============================== */

/* 一级列表：tid=0..5 或 coll(合集)，pg=页码，fl=筛选 {f1,f2,f3} */
globalThis.sz_category = function (tid, pg, fl) {
    var t = String(tid === undefined || tid === null || tid === '' ? '1' : tid);
    var p = parseInt(pg, 10);
    if (!(p >= 1)) p = 1;
    if (typeof fl === 'string') {
        try { fl = JSON.parse(fl); } catch (e) { fl = {}; }
    }
    if (!fl || typeof fl !== 'object') fl = {};

    var q = 'page=' + p;
    if (t === 'coll') {
        q += '&tag_type_5=171';
    } else if (/^[0-5]$/.test(t)) {
        /* 0 = 全部 */
        q += '&type=' + t;
    } else {
        q += '&type=1';
    }
    /* f1 地区 / f2 类型 / f3 年代 / f5 标签 / f6 分级 / f8 评分 / fsort 排序 */
    var fk = [
        ['f1', 'tag_type_1', /^[0-9]+$/],
        ['f2', 'tag_type_2', /^[0-9]+$/],
        ['f3', 'tag_type_3', /^[0-9]+$/],
        ['f5', 'tag_type_5', /^[0-9]+$/],
        ['f6', 'tag_type_6', /^[0-9]+$/],
        ['f8', 'tag_type_8', /^[0-9]+$/],
        ['fsort', 'tag_type_sort', /^[a-z_]+$/]
    ];
    for (var i = 0; i < fk.length; i++) {
        var v = fl[fk[i][0]];
        if (v === undefined || v === null) continue;
        v = String(v);
        if (fk[i][2].test(v)) q += '&' + fk[i][1] + '=' + v;
    }

    var j = sz_get('/api/index/filterMovieV5?' + q);
    var out = [];
    var lst = (j && j.code == 1 && j.data && j.data.list) ? j.data.list : null;
    if (lst && lst.data && lst.data.length) {
        for (var k = 0; k < lst.data.length; k++) out.push(sz_item(lst.data[k]));
        if (lst.last_page && rule.pagecount) {
            try {
                var lp = parseInt(lst.last_page, 10) || 999;
                rule.pagecount[t] = Math.max(parseInt(rule.pagecount[t] || 0, 10) || 0, lp);
            } catch (e) {}
        }
    } else if (lst && lst.last_page && rule.pagecount) {
        try {
            var lp2 = parseInt(lst.last_page, 10) || 999;
            rule.pagecount[t] = Math.max(parseInt(rule.pagecount[t] || 0, 10) || 0, lp2);
        } catch (e) {}
    }
    return out;
};

/* 搜索：POST searchV2；命中演员(data_type=9)时按简介 «片名» 反查并并入关联影片 */
globalThis.sz_search = function (wd, pg) {
    var p = parseInt(pg, 10);
    if (!(p >= 1)) p = 1;
    var out = [];
    var kw = (wd === undefined || wd === null) ? '' : String(wd).trim();
    if (kw === '') return out;
    var j = null;
    try {
        j = sz_get('/api/index/searchV2?text=' + encodeURIComponent(kw) + '&list_page=' + p);
    } catch (e1) { j = null; }
    if (!(j && j.code == 1 && j.data && j.data.data)) {
        try {
            j = sz_postForm('/api/index/searchV2', 'text=' + encodeURIComponent(kw) + '&list_page=' + p);
        } catch (e2) { j = null; }
    }
    var root = (j && j.code == 1 && j.data && j.data.data) ? j.data.data : null;
    if (!root) return out;
    if (root.last_page && rule.pagecount) {
        try {
            var slp = parseInt(root.last_page, 10) || 999;
            rule.pagecount['search'] = Math.max(parseInt(rule.pagecount['search'] || 0, 10) || 0, slp);
        } catch (e) {}
    }
    if (!root.data || !root.data.length) return out;

    var actorExpanded = false;
    for (var i = 0; i < root.data.length; i++) {
        var m = root.data[i];
        if (m && m.data_type == 9) {
            if (!actorExpanded && p === 1 && m.detail && typeof m.detail === 'string') {
                actorExpanded = true;
                var re = /«([^»]+)»/g;
                var films = [];
                var mm;
                while ((mm = re.exec(m.detail)) !== null) {
                    if (films.indexOf(mm[1]) < 0) films.push(mm[1]);
                    if (films.length >= 3) break;
                }
                for (var fi = 0; fi < films.length; fi++) {
                    var f = films[fi];
                    var jr = sz_postForm('/api/index/searchV2', 'text=' + encodeURIComponent(f) + '&list_page=1');
                    var rr = (jr && jr.code == 1 && jr.data && jr.data.data && jr.data.data.data) ? jr.data.data.data : null;
                    if (!rr) continue;
                    for (var ri = 0; ri < rr.length; ri++) {
                        var r = rr[ri];
                        if (!r || r.data_type == 9) continue;
                        if (r.name && String(r.name).trim() === String(f).trim()) {
                            var it = sz_item(r);
                            var an = m.name ? String(m.name).trim() : '';
                            it.vod_remarks = ((it.vod_remarks && it.vod_remarks !== '') ? it.vod_remarks + ' · ' : '') + 'ئارتىس: ' + an;
                            out.push(it);
                            break;
                        }
                    }
                }
            }
            continue;
        }
        out.push(sz_item(m));
    }
    return out;
};

/* 二级详情：普通影片按 set_list/cur_set 展开可播集；合集按子影片分线路 */
globalThis.sz_detail = function (id) {
    var vid = String(id === undefined || id === null ? '' : id);
    if (vid.indexOf('$') >= 0) vid = vid.split('$').pop();
    vid = vid.split('@@')[0];

    var j = sz_postForm('/api/MovieController/getDetailV5', 'id=' + encodeURIComponent(vid));
    if (!j || j.code != 1 || !j.data) {
        return {
            vod_id: vid,
            vod_name: '',
            vod_pic: '',
            vod_content: '',
            vod_play_from: '',
            vod_play_url: ''
        };
    }
    var d = j.data;
    var name = d.name ? d.name : '';

    var turParts = [];
    if (d.cat_infos && typeof d.cat_infos === 'string') turParts.push(d.cat_infos);
    if (d.score && String(d.score) !== '0') turParts.push('评分' + d.score);
    var sr = sz_setRemark(d.cur_set, d.max_set, d.is_finish);
    if (sr !== '') turParts.push(sr);

    var froms = [];
    var urls = [];
    var isColl = sz_isCollection(d);

    if (isColl) {
        var rc = sz_postForm('/api/MovieController/getCollectionV4', 'id=' + encodeURIComponent(vid));
        var seasons = (rc && rc.code == 1 && rc.data && rc.data.child && rc.data.child.length) ? rc.data.child : [];
        var groups = [];
        var seenNames = {};
        for (var si = 0; si < seasons.length; si++) {
            var seasonName = seasons[si] && seasons[si].name ? String(seasons[si].name).trim() : '';
            var movies = (seasons[si] && seasons[si].data) ? seasons[si].data : [];
            for (var mi = 0; mi < movies.length; mi++) {
                var mv = movies[mi];
                if (!mv || !mv.id) continue;
                var mid = String(mv.id);
                var mname = mv.name ? mv.name : ('كىنو ' + mid);
                var eps = [];
                var ms = parseInt(mv.cur_set || 0, 10) || parseInt(mv.max_set || 0, 10) || 1;
                if (ms <= 1) {
                    eps.push(sz_cleanName(mname) + '$' + mid + '_1');
                } else {
                    for (var si2 = 1; si2 <= ms; si2++) {
                        eps.push(sz_cleanName(mname) + ' ' + si2 + '-قىسىم$' + mid + '_' + si2);
                    }
                }
                var gname = sz_cleanName(seasonName !== '' ? (seasonName + ' · ' + mname) : mname);
                var dupKey = gname + '|' + mid;
                if (seenNames[dupKey]) continue;
                seenNames[dupKey] = true;
                groups.push({ name: gname, url: eps.join('#') });
            }
        }
        if (groups.length) {
            for (var gi = 0; gi < groups.length; gi++) {
                froms.push(groups[gi].name);
                urls.push(groups[gi].url);
            }
        } else {
            isColl = false;
        }
    }

    if (!isColl) {
        var cnt = 0;
        if (d.set_list && d.set_list.length) cnt = d.set_list.length;
        else if (d.cur_set) cnt = parseInt(d.cur_set, 10) || 0;
        else if (d.max_set) cnt = parseInt(d.max_set, 10) || 0;
        var eps2 = [];
        if (cnt <= 1) {
            eps2.push('فىلىم$' + vid + '_1');
        } else {
            for (var s = 1; s <= cnt; s++) eps2.push(s + '-قىسىم$' + vid + '_' + s);
        }
        froms.push('Sinzar');
        urls.push(eps2.join('#'));
    }

    var actors = [];
    if (d.actors && d.actors.length) {
        for (var ai = 0; ai < d.actors.length; ai++) {
            if (d.actors[ai] && d.actors[ai].name) actors.push(d.actors[ai].name);
        }
    }

    return {
        vod_id: vid,
        vod_name: name,
        vod_pic: sz_pic(d.v_pos),
        type_name: turParts.join(' · '),
        vod_year: d.year_text ? String(d.year_text) : '',
        vod_area: '',
        vod_remarks: (isColl ? 'توپلام' : '') + ((isColl && sr) ? ' · ' : '') + (sr || ''),
        vod_actor: actors.join('، '),
        vod_director: '',
        vod_content: sz_content(d),
        vod_play_from: froms.join('$$$'),
        vod_play_url: urls.join('$$$')
    };
};

/* ============================== 筛选数据（实时读取接口 filter_data） ============================== */
var SZ_FILTER_TITLES = {
    1: 'رايونى',
    2: 'تۈرى',
    3: 'يىلى',
    8: 'نومۇرى',
    6: 'دەرىجىسى',
    5: 'خاسلىقى',
    'sort': 'تەرتىپى'
};

globalThis.sz_buildFilters = function () {
    var out = [];
    try {
        var j = null;
        try {
            j = sz_get('/api/index/filterMovieV5?page=1&type=1');
        } catch (e1) {
            var raw = fetch(SZ.host + '/api/index/filterMovieV5?page=1&type=1', { headers: sz_headers() });
            j = sz_parseApi(raw);
        }
        var fd = (j && j.code == 1 && j.data && j.data.filter_data) ? j.data.filter_data : [];
        for (var i = 0; i < fd.length; i++) {
            var g = fd[i];
            if (!g || !g.length) continue;
            var gtype = g[0].type;
            if (gtype === undefined || gtype === null) continue;
            var key = (gtype === 'sort') ? 'fsort' : ('f' + gtype);
            var title = SZ_FILTER_TITLES[gtype] || String(gtype);
            var vals = [];
            for (var k = 0; k < g.length; k++) {
                var it = g[k];
                if (!it || it.path) continue;
                if (it.is_all) {
                    vals.push({ n: it.name, v: '' });
                    continue;
                }
                if (it.id === undefined || it.id === null || it.id === -1) continue;
                vals.push({ n: it.name, v: String(it.id) });
            }
            if (vals.length) out.push({ key: key, name: title, value: vals });
        }
    } catch (e) {}
    return out;
};

var SZ_FILTERS = sz_buildFilters();
var SZ_FILTER_MAP = {};
(function () {
    var ids = ['0', '1', '2', '3', '4', '5', 'coll'];
    for (var i = 0; i < ids.length; i++) SZ_FILTER_MAP[ids[i]] = SZ_FILTERS;
})();

/* ============================== 规则入口 ============================== */
var rule = {
    title: 'Sinzar',
    host: SZ.host,
    homeUrl: '/api/index/filterMovieV5?page=1&type=1',
    url: '/api/index/filterMovieV5?page=fypage&type=fyclass',
    searchUrl: '/api/index/searchV2?text=**&list_page=fypage',
    searchable: 2,
    quickSearch: 0,
    filterable: 1,
    headers: SZ_BASE_HEADERS,
    timeout: 20000,
    play_parse: true,
    play_json: [{ re: '*', json: { jx: 0, parse: 0 } }],
    lazy: $js.toString(() => {
        input = sz_play(input);
    }),
    limit: 18,
    double: false,
    class_name: 'بارلىق&كىنو&تىياتىر&پروگرامما&ئانىماتسىيە&قىسقا تىياتىر&توپلام',
    class_url: '0&1&2&3&4&5&coll',
    filter: SZ_FILTER_MAP,
    pagecount: {},
    推荐: 'js:VODS = sz_category("1", 1, null);',
    一级: 'js:VODS = sz_category(MY_CATE, MY_PAGE, MY_FL);',
    二级: $js.toString(() => {
        VOD = sz_detail(orId);
    }),
    搜索: 'js:VODS = sz_search(KEY, MY_PAGE);'
};

/* ===== 内置兼容补丁：跳过 5 分钟试看片段 clip.mp4，优先完整 video.mp4 ===== */
(function () {
    if (typeof globalThis === 'undefined') return;
    globalThis.sz_isPreviewUrl = function (url) {
        if (!url) return false;
        var u = String(url).toLowerCase();
        return u.indexOf('/clip.mp4') >= 0 || u.indexOf('clip.mp4?') >= 0;
    };
    globalThis.sz_qualityOk = function (url, q) {
        if (!url) return false;
        if (sz_isPreviewUrl(url)) return false;
        var u = String(url).toLowerCase();
        if (q === '4K') {
            if (u.indexOf('/4k') >= 0 || u.indexOf('2160') >= 0) return true;
            if (/\/(1080|720|480)p/.test(u)) return false;
            return true;
        }
        var token = String(q).toLowerCase();
        if (token !== '' && u.indexOf(token) >= 0) return true;
        if (/\/(4k|2160p|1080p|720p|480p)/.test(u)) return false;
        return true;
    };
    globalThis.sz_play = function (cid) {
        var link = String(cid === undefined || cid === null ? '' : cid);
        if (link.indexOf('http') === 0) {
            return { parse: 0, jx: 0, url: link, header: { 'User-Agent': SZ.ua, 'Referer': SZ.host + '/' } };
        }
        var parts = link.split('_');
        if (parts.length < 2) return { parse: 0, jx: 0, url: '' };
        var mid = parts[0];
        var idx = parts[1];
        var previewUrl = '';
        for (var i = 0; i < SZ.quality.length; i++) {
            var q = SZ.quality[i];
            var u = sz_getPlayUrl(mid, idx, q);
            if (!u) continue;
            if (sz_isPreviewUrl(u)) {
                if (!previewUrl) previewUrl = u;
                continue;
            }
            if (sz_qualityOk(u, q)) {
                return { parse: 0, jx: 0, url: u, header: { 'User-Agent': SZ.ua, 'Referer': SZ.host + '/' } };
            }
        }
        if (previewUrl) {
            return { parse: 0, jx: 0, url: previewUrl, header: { 'User-Agent': SZ.ua, 'Referer': SZ.host + '/' } };
        }
        return { parse: 0, jx: 0, url: '' };
    };
})();
