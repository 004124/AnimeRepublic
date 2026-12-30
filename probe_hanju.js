/* 韩剧TV TVBox drpy2 规则 —— https://hanju-vod.com
 * 适配官网改版：新旧 MacCMS 路由自动回退
 * - 列表：/ajax/data.html、/index.php/ajax/data、/api.php/provide/vod/
 * - 搜索：/ajax/suggest.html、/index.php/ajax/suggest、API、HTML 搜索页
 * - 详情：/nf-detail/{id}.html、/voddetail/{id}.html 等
 * - 播放：player_aaaa（encrypt 0/1/2 均支持）
 * - 分类：内置分类（避免规则加载阶段联网超时），另有 hj_class 动态解析函数备用
 */
var HJ = {
    host: 'https://hanju-vod.com',
    backup: 'https://hanju-1.com',
    ua: 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0 Safari/537.36',
    spiderUa: 'Mozilla/5.0 (compatible; Baiduspider/2.0; +http://www.baidu.com/search/spider.html)',
    mid: '1',
    segMax: 1900,
    cache: {},
    base: 'https://hanju-vod.com',
    timeout: 6000,
    warmed: false
};
var HJ_NEW = '__new__';
var HJ_CATS = [
    ['1', '电影'], ['2', '电视剧'], ['3', '综艺'], ['4', '动漫']
];

function hj_text(v) { return (v === undefined || v === null) ? '' : String(v).trim(); }
function hj_int(v, d) { var n = parseInt(v, 10); return isNaN(n) ? (d || 0) : n; }
function hj_has(s, sub) { return String(s || '').indexOf(sub) >= 0; }
function hj_clean(s) {
    s = hj_text(s);
    if (!s) return '';
    s = s.replace(/<script[\s\S]*?<\/script>/gi, ' ');
    s = s.replace(/<style[\s\S]*?<\/style>/gi, ' ');
    s = s.replace(/<[^>]+>/g, ' ');
    s = s.replace(/&nbsp;/gi, ' ').replace(/&amp;/gi, '&').replace(/&quot;/gi, '"')
        .replace(/&#39;/g, "'").replace(/&lt;/gi, '<').replace(/&gt;/gi, '>')
        .replace(/&#(\d+);/g, function (m, d) { try { return String.fromCharCode(parseInt(d, 10)); } catch (e) { return ' '; } });
    return s.replace(/\s+/g, ' ').trim();
}
function hj_abs(u) {
    u = hj_text(u).replace(/&amp;/gi, '&');
    if (!u) return '';
    if (u.indexOf('//') === 0) return 'https:' + u;
    if (u.indexOf('http') === 0) return u;
    return HJ.host + (u.charAt(0) === '/' ? u : '/' + u);
}
function hj_url_abs(u, base) {
    u = hj_text(u).replace(/&amp;/gi, '&');
    if (!u) return '';
    if (u.indexOf('//') === 0) return 'https:' + u;
    if (u.indexOf('http') === 0) return u;
    var origin = base || HJ.host;
    return origin + (u.charAt(0) === '/' ? u : '/' + u);
}
function hj_utf8len(s) {
    var n = 0, str = String(s);
    for (var i = 0; i < str.length; i++) {
        var c = str.charCodeAt(i);
        if (c < 0x80) n += 1;
        else if (c < 0x800) n += 2;
        else if (c >= 0xD800 && c <= 0xDBFF) { n += 4; i++; }
        else n += 3;
    }
    return n;
}
function hj_headers(ajax) {
    var h = {
        'User-Agent': HJ.ua,
        'Accept': ajax ? 'application/json, text/javascript, */*; q=0.01' : 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
        'Accept-Language': 'zh-CN,zh;q=0.9',
        'Referer': HJ.host + '/'
    };
    if (ajax) h['X-Requested-With'] = 'XMLHttpRequest';
    return h;
}
function hj_request_raw(url, ajax, ua) {
    var headers = hj_headers(ajax);
    if (ua) headers['User-Agent'] = ua;
    try {
        var r = request(url, { method: 'GET', headers: headers, timeout: HJ.timeout });
        if (r === undefined || r === null) return '';
        return String(r);
    } catch (e) { return ''; }
}
function hj_unquote(raw) {
    if (!raw) return '';
    if (raw.charAt(0) === '"') {
        try {
            var s = JSON.parse(raw);
            if (typeof s === 'string') return s;
        } catch (e) {}
    }
    return raw;
}
function hj_response_ok(raw, ajax) {
    if (!raw) return false;
    var text = String(raw).replace(/^\s+/, '');
    if (text.length < 120) return false;
    if (text.indexOf('301 Moved') >= 0 || text.indexOf('302 Found') >= 0
        || text.indexOf('Moved Permanently') >= 0 || text.indexOf('Moved Temporarily') >= 0) return false;
    if (ajax) {
        var first = text.charAt(0);
        if (first !== '{' && first !== '[') return false;
    }
    return true;
}
/* 请求：自动校验 301/风控空页，并在主备域名 + Chrome/Baiduspider UA 间回退 */
function hj_get(url, ajax) {
    var c = HJ.cache[url];
    var now = Date.now();
    if (c && now - c.t < 120000) return c.v;
    var candidates = [url];
    if (url.indexOf(HJ.host) === 0) candidates.push(HJ.backup + url.substring(HJ.host.length));
    else if (url.indexOf(HJ.backup) === 0) candidates.push(HJ.host + url.substring(HJ.backup.length));
    var raw = '';
    for (var i = 0; i < candidates.length; i++) {
        var u = candidates[i];
        raw = hj_request_raw(u, ajax);
        if (hj_response_ok(raw, ajax)) break;
        raw = hj_request_raw(u, ajax, HJ.spiderUa);
        if (hj_response_ok(raw, ajax)) break;
        raw = '';
    }
    if (!raw && !HJ.warmed) {
        HJ.warmed = true;
        hj_request_raw(HJ.host + '/', false);
        for (var j = 0; j < candidates.length; j++) {
            raw = hj_request_raw(candidates[j], ajax);
            if (hj_response_ok(raw, ajax)) break;
            raw = hj_request_raw(candidates[j], ajax, HJ.spiderUa);
            if (hj_response_ok(raw, ajax)) break;
            raw = '';
        }
    }
    raw = hj_unquote(raw);
    if (!hj_response_ok(raw, ajax)) return '';
    HJ.cache[url] = { t: now, v: raw };
    return raw;
}
function hj_json(url, ajax) {
    var raw = hj_get(url, ajax);
    if (!raw) return null;
    try { return JSON.parse(raw); } catch (e) { return null; }
}
function hj_pick(obj, keys) {
    if (!obj) return '';
    for (var i = 0; i < keys.length; i++) {
        var v = obj[keys[i]];
        if (v === undefined || v === null) continue;
        var tp = typeof v;
        if (tp !== 'string' && tp !== 'number' && tp !== 'boolean') continue;
        if (String(v).trim() !== '') return v;
    }
    return '';
}
function hj_item(v) {
    if (!v) return null;
    var id = hj_text(hj_pick(v, ['vod_id', 'id', 'id_str', 'vodid']));
    if (!id) return null;
    var pic = hj_pick(v, ['vod_pic', 'pic', 'vod_pic_thumb', 'cover', 'img', 'thumb']);
    var name = hj_pick(v, ['vod_name', 'name', 'title']);
    var rem = hj_pick(v, ['vod_remarks', 'remarks', 'note', 'vod_status', 'vod_tag']);
    if (!name) return null;
    return {
        vod_id: id,
        vod_name: hj_clean(name),
        vod_pic: hj_abs(pic),
        vod_remarks: hj_clean(rem),
        vod_year: hj_text(hj_pick(v, ['vod_year', 'year'])),
        type_name: hj_text(hj_pick(v, ['type_name', 'type']))
    };
}
function hj_parse_list_json(j) {
    var out = [];
    if (!j || typeof j !== 'object') return out;
    var arr = null;
    if (Array.isArray(j)) arr = j;
    else if (Array.isArray(j.list)) arr = j.list;
    else if (Array.isArray(j.data)) arr = j.data;
    else if (j.data && Array.isArray(j.data.list)) arr = j.data.list;
    else if (j.data && j.data.data && Array.isArray(j.data.data.list)) arr = j.data.data.list;
    if (!arr) return out;
    for (var i = 0; i < arr.length; i++) {
        var x = hj_item(arr[i]);
        if (x) out.push(x);
    }
    return out;
}
function hj_pagecount(j) {
    if (!j || typeof j !== 'object') return 0;
    var pc = hj_int(hj_pick(j, ['pagecount', 'page_count', 'pages', 'totalpages']), 0);
    if (pc > 0) return pc;
    if (j.data && typeof j.data === 'object') {
        pc = hj_int(hj_pick(j.data, ['pagecount', 'page_count', 'pages', 'totalpages']), 0);
    }
    return pc;
}
function hj_already(list, id) {
    for (var i = 0; i < list.length; i++) if (String(list[i].vod_id) === String(id)) return true;
    return false;
}
/* 从 HTML 卡片列表里兜底提取影片 */
function hj_parse_cards(html, limit) {
    var out = [];
    if (!html) return out;
    var re = /href="([^"]*(?:\/(?:nf-detail|voddetail|detail|vod\/detail\/id)\/)(\d+)(?:\.html)?[^"]*)"/g, m;
    while ((m = re.exec(html)) && out.length < (limit || 40)) {
        var id = m[2];
        if (hj_already(out, id)) continue;
        var start = Math.max(0, m.index - 600);
        var win = html.substring(start, Math.min(html.length, m.index + 1400));
        var pic = (win.match(/<img[^>]+(?:data-original|data-src|src)="([^"]+)"/i) || [])[1] || '';
        var name = (win.match(/<div[^>]*class="[^"]*(?:title|name|vod-name|module-poster-item-title)[^"]*"[^>]*>([\s\S]{1,120}?)<\/div>/i) || [])[1]
            || (win.match(/title="([^"]{1,80})"/i) || [])[1]
            || (win.match(/alt="([^"]{1,80})"/i) || [])[1] || '';
        var rem = (win.match(/<div[^>]*class="[^"]*(?:role|note|remarks|module-item-note)[^"]*"[^>]*>([\s\S]{1,60}?)<\/div>/i) || [])[1] || '';
        if (!name) continue;
        out.push({ vod_id: id, vod_name: hj_clean(name), vod_pic: hj_abs(pic), vod_remarks: hj_clean(rem) });
    }
    return out;
}
/* ---------------- 首页 / 分类 ---------------- */
globalThis.hj_home = function () {
    var urls = [
        HJ.host + '/ajax/data.html?mid=' + HJ.mid + '&page=1',
        HJ.host + '/index.php/ajax/data?mid=' + HJ.mid + '&page=1&limit=20',
        HJ.host + '/api.php/provide/vod/?ac=videolist&pg=1&pagesize=20'
    ];
    for (var i = 0; i < urls.length; i++) {
        var j = hj_json(urls[i], true);
        var arr = hj_parse_list_json(j);
        if (arr.length) return arr;
    }
    var home = hj_get(HJ.host + '/', false);
    return hj_parse_cards(home, 24);
};
globalThis.hj_cat = function (cid, pg) {
    var c = hj_text(cid || HJ_NEW);
    var page = parseInt(pg, 10); if (!(page >= 1)) page = 1;
    var urls = [];
    if (c && c !== HJ_NEW && c.indexOf('__') !== 0) {
        urls.push(HJ.host + '/ajax/data.html?mid=' + HJ.mid + '&page=' + page + '&tid=' + encodeURIComponent(c));
        urls.push(HJ.host + '/index.php/ajax/data?mid=' + HJ.mid + '&tid=' + encodeURIComponent(c) + '&page=' + page + '&limit=20');
        urls.push(HJ.host + '/api.php/provide/vod/?ac=videolist&t=' + encodeURIComponent(c) + '&pg=' + page + '&pagesize=20');
        urls.push(HJ.host + '/vodtype/' + encodeURIComponent(c) + '.html');
    } else {
        urls.push(HJ.host + '/ajax/data.html?mid=' + HJ.mid + '&page=' + page);
        urls.push(HJ.host + '/index.php/ajax/data?mid=' + HJ.mid + '&page=' + page + '&limit=20');
        urls.push(HJ.host + '/api.php/provide/vod/?ac=videolist&pg=' + page + '&pagesize=20');
    }
    for (var i = 0; i < urls.length; i++) {
        var u = urls[i];
        var raw = hj_get(u, true);
        var j = null;
        if (raw) { try { j = JSON.parse(raw); } catch (e) {} }
        var arr = hj_parse_list_json(j);
        if (arr.length) {
            var pc = hj_pagecount(j);
            if (pc > 0) {
                try { rule.pagecount = rule.pagecount || {}; rule.pagecount[c] = pc; } catch (e2) {}
            }
            return arr;
        }
        if (raw && raw.indexOf('<') >= 0) {
            var cards = hj_parse_cards(raw, 40);
            if (cards.length) return cards;
        }
    }
    return [];
};
/* ---------------- 搜索 ---------------- */
globalThis.hj_search = function (wd, pg) {
    var kw = hj_text(wd);
    var page = parseInt(pg, 10) || 1;
    if (!kw) return [];
    var enc = encodeURIComponent(kw);
    if (page === 1) {
        var suggestUrls = [
            HJ.host + '/ajax/suggest.html?mid=' + HJ.mid + '&wd=' + enc,
            HJ.host + '/index.php/ajax/suggest?mid=' + HJ.mid + '&wd=' + enc + '&limit=10'
        ];
        for (var si = 0; si < suggestUrls.length; si++) {
            var j = hj_json(suggestUrls[si], true);
            var arr = hj_parse_list_json(j);
            if (arr.length) return arr;
        }
    }
    var api = HJ.host + '/api.php/provide/vod/?ac=videolist&wd=' + enc + '&pg=' + page + '&pagesize=20';
    var ja = hj_json(api, true);
    var fromApi = hj_parse_list_json(ja);
    if (fromApi.length) return fromApi;
    if (page > 1) return [];
    var htmlUrls = [
        HJ.host + '/vodsearch/' + enc + '----------' + page + '---.html',
        HJ.host + '/search/' + enc + '----------' + page + '---.html',
        HJ.host + '/vodsearch/' + enc + '/page/' + page + '.html',
        HJ.host + '/search/' + enc + '/page/' + page + '.html',
        HJ.host + '/s/' + enc + '.html'
    ];
    for (var hi = 0; hi < htmlUrls.length; hi++) {
        var body = hj_get(htmlUrls[hi], false);
        if (!body) continue;
        var cards = hj_parse_cards(body, 30);
        if (cards.length) return cards;
    }
    return [];
};
/* ---------------- 分类动态解析 ---------------- */
globalThis.hj_class = function () {
    var out = [{ type_id: HJ_NEW, type_name: '🆕 最新更新' }];
    var seen = {};
    seen[HJ_NEW] = 1;
    function add(id, name) {
        id = hj_text(id);
        name = hj_clean(name);
        if (!id || !name || seen[id]) return;
        if (name.length > 16) return;
        if (/^(首页|更多|登录|注册|排行|专题|全部|留言|APP|客户端|热搜|首页推荐)$/.test(name)) return;
        seen[id] = 1;
        out.push({ type_id: id, type_name: name });
    }
    function scan(html) {
        if (!html) return;
        var re = /<a[^>]+href="([^"]*)"[^>]*>([\s\S]{1,40}?)<\/a>/gi, m;
        while ((m = re.exec(html))) {
            var href = hj_text(m[1]);
            var name = hj_clean(m[2]);
            if (!name) continue;
            var id = '';
            var pats = [
                /\/nf-list\/(\d+)(?:-\d+)?\.html/i,
                /\/vodtype\/(\d+)(?:\.html|\/)/i,
                /\/type\/(\d+)(?:\.html|\/)/i,
                /\/vodshow\/(\d+)(?:[-/]|\.html)/i,
                /\/list\/(\d+)(?:[-/]|\.html)/i,
                /[?&]tid=(\d+)/i
            ];
            for (var pi = 0; pi < pats.length; pi++) {
                var pm = href.match(pats[pi]);
                if (pm) { id = pm[1]; break; }
            }
            if (id) add(id, name);
        }
    }
    scan(hj_get(HJ.host + '/', false));
    /* 首页无分类链接时尝试分类块 */
    if (out.length <= 1) {
        var html2 = hj_get(HJ.host + '/index.php/ajax/data?mid=' + HJ.mid + '&page=1&limit=1', true);
        try {
            var j = JSON.parse(html2);
            var cls = (j && (j.class || j.classes)) || [];
            for (var i = 0; i < cls.length; i++) add(hj_pick(cls[i], ['type_id', 'id']), hj_pick(cls[i], ['type_name', 'name']));
        } catch (e) {}
    }
    if (out.length <= 1) {
        for (var k = 0; k < HJ_CATS.length; k++) add(HJ_CATS[k][0], HJ_CATS[k][1]);
    }
    return out;
};
/* ---------------- 详情 ---------------- */
function hj_lines(vid, body) {
    var eps = {}, baseMap = {}, sidList = [];
    var escaped = String(vid).replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
    var re = new RegExp('(/(?:nf-play|vodplay|play)/' + escaped + '-(\\d+)-(\\d+)\\.html)', 'g'), m;
    while ((m = re.exec(body))) {
        var fullPath = m[1], sid = m[2], ep = parseInt(m[3], 10);
        if (!eps[sid]) eps[sid] = {};
        eps[sid][ep] = 1;
        if (!baseMap[sid]) baseMap[sid] = fullPath.replace(/-\d+-\d+\.html$/i, '');
    }
    /* MacCMS 标准路由 /index.php/vod/play/id/xxx/sid/1/nid/1.html */
    if (!Object.keys(eps).length) {
        var re2 = new RegExp('/index\\.php/vod/play/id/' + escaped + '/sid/(\\d+)/nid/(\\d+)\\.html', 'g');
        while ((m = re2.exec(body))) {
            var sid2 = m[1], ep2 = parseInt(m[2], 10);
            if (!eps[sid2]) eps[sid2] = {};
            eps[sid2][ep2] = 1;
            baseMap[sid2] = '/index.php/vod/play/id/' + vid + '/sid/' + sid2 + '/nid/';
        }
    }
    for (var s in eps) if (Object.prototype.hasOwnProperty.call(eps, s)) sidList.push(s);
    if (!sidList.length) return { labels: [], urls: [] };
    var names = {}, order = [];
    var tre = /href="#playlist(\d+)"[^>]*class="[^"]*(?:swiper-slide-text|module-tab-item)[^"]*"[^>]*>([^<]{1,16})</g, tm;
    while ((tm = tre.exec(body))) {
        names[tm[1]] = hj_clean(tm[2]);
        if (eps[tm[1]] && order.indexOf(tm[1]) < 0) order.push(tm[1]);
    }
    sidList.sort(function (a, b) { return parseInt(a, 10) - parseInt(b, 10); });
    for (var i = 0; i < sidList.length; i++) if (order.indexOf(sidList[i]) < 0) order.push(sidList[i]);
    var labels = [], urls = [];
    for (var oi = 0; oi < order.length; oi++) {
        var sid = order[oi], label = names[sid] || ('线路' + sid);
        var epKeys = Object.keys(eps[sid]).map(function (x) { return parseInt(x, 10); }).sort(function (a, b) { return a - b; });
        var chunks = [], cur = [], size = 0;
        for (var ei = 0; ei < epKeys.length; ei++) {
            var ep = epKeys[ei];
            var nn = ep < 10 ? '0' + ep : '' + ep;
            var link = baseMap[sid] && baseMap[sid].indexOf('/index.php/vod/play') === 0
                ? baseMap[sid] + ep + '.html'
                : baseMap[sid] + '-' + sid + '-' + ep + '.html';
            var piece = '第' + nn + '集$' + link;
            var cost = hj_utf8len(piece) + 1;
            if (cur.length && size + cost > HJ.segMax) { chunks.push(cur); cur = []; size = 0; }
            cur.push(piece); size += cost;
        }
        if (cur.length) chunks.push(cur);
        for (var ci = 0; ci < chunks.length; ci++) {
            labels.push(ci === 0 ? label : (label + '(' + (ci + 1) + ')'));
            urls.push(chunks[ci].join('#'));
        }
    }
    return { labels: labels, urls: urls };
}
function hj_meta(body, k) {
    var m = body.match(new RegExp('<meta[^>]+(?:property|name)=["\']og:' + k + '["\'][^>]+content=["\']([^"\']*)["\']', 'i'))
        || body.match(new RegExp('<meta[^>]+content=["\']([^"\']*)["\'][^>]+(?:property|name)=["\']og:' + k + '["\']', 'i'));
    return m ? m[1] : '';
}
function hj_detail_from_html(vid, body) {
    var empty = { vod_id: vid, vod_name: '', vod_pic: '', vod_content: '', vod_play_from: '', vod_play_url: '' };
    if (!body) return empty;
    var rawTitle = hj_text(hj_meta(body, 'title'));
    if (!rawTitle) rawTitle = hj_text((body.match(/<title[^>]*>([^<]*)<\/title>/i) || [])[1] || '');
    var name = rawTitle;
    if (name.charAt(0) === '《') name = name.replace(/^《/, '').split('》')[0];
    else name = name.split('-')[0].split('_')[0].trim();
    var year = '';
    var ym = rawTitle.match(/(\d{4})\s*年/); if (ym) year = ym[1];
    if (!year) {
        var ym2 = body.match(/vod_year[^>]*>\s*(\d{4})/i) || body.match(/(\d{4})\s*年/);
        if (ym2) year = ym2[1];
    }
    var info = {};
    var ire = /<div class="item-top">([^<]{1,40})<\/div><div class="item-bottom">([^<]{1,20})<\/div>/g, im;
    while ((im = ire.exec(body))) info[hj_clean(im[2])] = hj_clean(im[1]);
    var desc = hj_clean(hj_meta(body, 'description'));
    if (!desc) desc = hj_clean((body.match(/<meta[^>]+name=["\']description["\'][^>]+content=["\']([^"\']*)["\']/i) || [])[1] || '');
    if (desc.indexOf('剧情简介：') >= 0) desc = desc.split('剧情简介：').pop();
    var actor = '';
    var am = body.match(/(?:主演|演员)[：:<][^>]*>([^<]{2,200})/) || body.match(/(?:主演|演员)[：:]\s*([^<\n]{2,160})/);
    if (am) actor = hj_clean(am[1]);
    var director = '';
    var dm = body.match(/导演[：:<][^>]*>([^<]{2,80})/) || body.match(/导演[：:]\s*([^<\n]{2,80})/);
    if (dm) director = hj_clean(dm[1]);
    if (!info['状态']) { var sm = body.match(/状态[：:]\s*([^<\s]{1,10})/); if (sm) info['状态'] = hj_clean(sm[1]); }
    if (!info['地区']) { var rm = body.match(/地区[：:]\s*([^<\s]{1,10})/); if (rm) info['地区'] = hj_clean(rm[1]); }
    if (!info['语言']) { var lm = body.match(/语言[：:]\s*([^<\s]{1,10})/); if (lm) info['语言'] = hj_clean(lm[1]); }
    var pic = hj_meta(body, 'image');
    if (!pic) pic = (body.match(/<img[^>]+(?:data-original|data-src|src)="([^"]+)"/i) || [])[1] || '';
    var lines = hj_lines(vid, body);
    if (!lines.labels.length) return empty;
    return {
        vod_id: vid,
        vod_name: name,
        vod_pic: hj_abs(pic),
        vod_remarks: info['状态'] || '',
        vod_year: year,
        vod_area: info['地区'] || '',
        vod_lang: info['语言'] || '',
        vod_actor: actor.substring(0, 120),
        vod_director: director.substring(0, 60),
        vod_content: desc || '',
        vod_play_from: lines.labels.join('$$$'),
        vod_play_url: lines.urls.join('$$$')
    };
}
function hj_detail_from_api(vid) {
    var empty = { vod_id: vid, vod_name: '', vod_pic: '', vod_content: '', vod_play_from: '', vod_play_url: '' };
    var j = hj_json(HJ.host + '/api.php/provide/vod/?ac=videolist&ids=' + encodeURIComponent(vid), true);
    var list = hj_parse_list_json(j);
    if (!list.length) return empty;
    var rawList = (j && Array.isArray(j.list)) ? j.list : [];
    if (!rawList.length && j && j.data && Array.isArray(j.data.list)) rawList = j.data.list;
    var v = rawList[0] || {};
    var item = list[0];
    var pf = hj_text(hj_pick(v, ['vod_play_from']));
    var pu = hj_text(hj_pick(v, ['vod_play_url']));
    if (!pu) return empty;
    return {
        vod_id: String(item.vod_id || vid),
        vod_name: item.vod_name || '',
        vod_pic: item.vod_pic || '',
        vod_remarks: item.vod_remarks || '',
        vod_year: hj_text(hj_pick(v, ['vod_year'])),
        vod_area: hj_text(hj_pick(v, ['vod_area'])),
        vod_lang: hj_text(hj_pick(v, ['vod_lang'])),
        vod_actor: hj_clean(hj_pick(v, ['vod_actor'])).substring(0, 120),
        vod_director: hj_clean(hj_pick(v, ['vod_director'])).substring(0, 60),
        vod_content: hj_clean(hj_pick(v, ['vod_content', 'vod_blurb'])),
        vod_play_from: pf || '韩剧TV',
        vod_play_url: pu
    };
}
globalThis.hj_detail = function (id) {
    var vid = hj_text(id).split('$').pop().split('.')[0];
    var empty = { vod_id: vid, vod_name: '', vod_pic: '', vod_content: '', vod_play_from: '', vod_play_url: '' };
    if (!vid) return empty;
    var paths = [
        '/nf-detail/' + vid + '.html',
        '/voddetail/' + vid + '.html',
        '/voddetail/' + vid + '/',
        '/index.php/vod/detail/id/' + vid + '.html'
    ];
    for (var i = 0; i < paths.length; i++) {
        var body = hj_get(HJ.host + paths[i], false);
        if (!body || body.length < 200) continue;
        var d = hj_detail_from_html(vid, body);
        if (d.vod_play_url) return d;
    }
    return hj_detail_from_api(vid);
};
/* ---------------- 播放 ---------------- */
function hj_unescape(s) {
    s = String(s || '');
    try { if (typeof unescape === 'function' && s.indexOf('%') >= 0) return unescape(s); } catch (e) {}
    return s.replace(/%u([0-9a-fA-F]{4})/g, function (m, h) { return String.fromCharCode(parseInt(h, 16)); })
            .replace(/%([0-9a-fA-F]{2})/g, function (m, h) { return String.fromCharCode(parseInt(h, 16)); });
}
function hj_b64decode(s) {
    try {
        var chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/=';
        s = String(s || '').replace(/[^A-Za-z0-9+/=]/g, '');
        var out = '', i = 0;
        while (i < s.length) {
            var c1 = chars.indexOf(s.charAt(i++));
            var c2 = chars.indexOf(s.charAt(i++));
            var c3 = chars.indexOf(s.charAt(i++));
            var c4 = chars.indexOf(s.charAt(i++));
            var n = (c1 << 18) | (c2 << 12) | (c3 << 6) | c4;
            out += String.fromCharCode((n >> 16) & 255);
            if (c3 !== 64) out += String.fromCharCode((n >> 8) & 255);
            if (c4 !== 64) out += String.fromCharCode(n & 255);
        }
        try { return decodeURIComponent(escape(out)); } catch (e) { return out; }
    } catch (e) { return ''; }
}
function hj_fix_url(u) {
    u = hj_text(u).split('\\/').join('/').replace(/&amp;/g, '&').replace(/\\u0026/g, '&');
    if (!u) return '';
    if (u.indexOf('//') === 0) u = 'https:' + u;
    if (u.indexOf('/') === 0 && u.indexOf('//') !== 0) u = HJ.host + u;
    return u;
}
function hj_find_m3u8(body) {
    var m = body.match(/https?:\\?\/\\?\/[^"'\s<>]+?\.(?:m3u8|mp4)[^"'\s<>]*/i);
    if (m) return hj_fix_url(m[0]);
    return '';
}
globalThis.hj_play = function (cid) {
    var s = hj_text(cid);
    if (s.indexOf('$') >= 0) s = s.split('$').pop();
    s = s.replace(/&amp;/g, '&');
    if (!s) return { parse: 1, jx: 0, url: '' };
    if (/\.(m3u8|mp4)(\?|$)/i.test(s) && s.indexOf('player_aaaa') < 0 && s.indexOf('/nf-play/') < 0 && s.indexOf('/vodplay/') < 0) {
        return { parse: 0, jx: 0, url: hj_fix_url(s), header: { 'User-Agent': HJ.ua, 'Referer': HJ.host + '/' } };
    }
    var url = s.indexOf('http') === 0 ? s : (HJ.host + (s.charAt(0) === '/' ? s : '/' + s));
    var body = hj_get(url, false);
    if (!body) return { parse: 1, jx: 0, url: url, header: { 'User-Agent': HJ.ua, 'Referer': HJ.host + '/' } };
    var m = body.match(/var\s+player_aaaa\s*=\s*(\{[\s\S]*?\})\s*;?\s*<\/script>/i)
        || body.match(/player_aaaa\s*=\s*(\{[\s\S]*?\})\s*;?\s*<\/script>/i)
        || body.match(/player_aaaa\s*=\s*(\{[\s\S]*?\})\s*;/i);
    if (m) {
        var cfg = null;
        try { cfg = JSON.parse(m[1]); } catch (e) {}
        if (!cfg) {
            try { cfg = JSON.parse(hj_unescape(m[1])); } catch (e2) {}
        }
        if (cfg) {
            var enc = hj_int(cfg.encrypt, 0);
            var u = hj_text(cfg.url);
            if (enc === 1) u = hj_unescape(u);
            else if (enc === 2) u = hj_b64decode(u);
            u = hj_fix_url(u);
            if (u) return { parse: 0, jx: 0, url: u, header: { 'User-Agent': HJ.ua, 'Referer': HJ.host + '/' } };
        }
    }
    var m3u8 = hj_find_m3u8(body);
    if (m3u8) return { parse: 0, jx: 0, url: m3u8, header: { 'User-Agent': HJ.ua, 'Referer': HJ.host + '/' } };
    return { parse: 1, jx: 0, url: url, header: { 'User-Agent': HJ.ua, 'Referer': HJ.host + '/' } };
};

var hjClassNames = [];
var hjClassUrls = [];
for (var hci = 0; hci < HJ_CATS.length; hci++) { hjClassNames.push(HJ_CATS[hci][1]); hjClassUrls.push(HJ_CATS[hci][0]); }
var rule = {
    title: '韩剧TV',
    host: HJ.host,
    homeUrl: '',
    url: '',
    searchUrl: '/search?wd=**&page=fypage',
    headers: { 'User-Agent': HJ.ua, 'Referer': HJ.host + '/' },
    timeout: 8000,
    searchable: 1,
    quickSearch: 0,
    filterable: 0,
    play_parse: true,
    play_json: [{ re: '*', json: { jx: 0, parse: 0 } }],
    lazy: $js.toString(() => { input = hj_play(input); }),
    class_name: hjClassNames.join('&'),
    class_url: hjClassUrls.join('&'),
    推荐: 'js:VODS = hj_home();',
    一级: 'js:VODS = hj_cat(MY_CATE, MY_PAGE);',
    二级: $js.toString(() => { VOD = hj_detail(orId); }),
    搜索: 'js:VODS = hj_search(KEY, MY_PAGE);'
};
