
var S4 = 'https://bbs.tizkornews.top';
var S4_STATIC = 'https://sinzar-static.eotor.cn';
var S4_HEADERS = { 'User-Agent': 'Mozilla/5.0 (Linux; Android 10) AppleWebKit/537.36 Mobile Safari/537.36' };

function s4_http(path) {
    try {
        var raw = request(S4 + path, { method: 'GET', headers: S4_HEADERS, timeout: 20000 });
        return raw ? JSON.parse(raw) : null;
    } catch (e) { return null; }
}
function s4_pic(p) {
    if (!p) return '';
    p = String(p);
    if (p.indexOf('http') === 0) return p;
    return S4_STATIC + (p.charAt(0) === '/' ? p : '/' + p);
}
function s4_clean(s) {
    return String(s === undefined || s === null ? '' : s).replace(/[#$]/g, ' ').replace(/\s+/g, ' ').trim();
}
function s4_item(m) {
    if (!m) return null;
    var rem = [];
    if (m.is_toplam) rem.push('توپلام');
    var cur = parseInt(m.cur_set || 0, 10) || 0, max = parseInt(m.max_set || 0, 10) || 0;
    if (max > 1) rem.push((m.is_finish || cur <= 0 || cur >= max) ? (max + ' قىسىم') : (cur + '/' + max + ' قىسىم'));
    if (m.score && String(m.score) !== '0') rem.push('نومۇر ' + m.score);
    return {
        vod_id: String(m.id !== undefined && m.id !== null ? m.id : ''),
        vod_name: m.name ? String(m.name) : '',
        vod_pic: s4_pic(m.v_pos || m.pic || m.img || ''),
        vod_remarks: rem.join(' · ')
    };
}
function s4_listFrom(j) {
    if (!j) return [];
    if (j.data && j.data.data) {
        if (Array.isArray(j.data.data)) return j.data.data;
        if (j.data.data.data && Array.isArray(j.data.data.data)) return j.data.data.data;
    }
    if (j.data && j.data.list) {
        var l = j.data.list;
        if (Array.isArray(l)) return l;
        if (l.data && Array.isArray(l.data)) return l.data;
    }
    if (j.data && Array.isArray(j.data)) return j.data;
    return [];
}
function s4_pageFrom(j) {
    try {
        var l = j && j.data && j.data.list ? j.data.list : (j && j.data ? j.data : null);
        if (l && l.data && l.data.last_page) return parseInt(l.data.last_page, 10) || 1;
        if (l && l.last_page) return parseInt(l.last_page, 10) || 1;
        if (j && j.data && j.data.last_page) return parseInt(j.data.last_page, 10) || 1;
    } catch (e) {}
    return 0;
}
globalThis.s4_home = function () {
    return s4_category('1', 1);
};
globalThis.s4_category = function (cid, pg, fl) {
    var t = String(cid === undefined || cid === null || cid === '' ? '1' : cid);
    var p = parseInt(pg, 10); if (!(p >= 1)) p = 1;
    var path = '/sin4/filter?page=' + p + '&lang=ug&type=' + (t === 'coll' ? '1' : t);
    if (t === 'coll') path += '&tag_type_5=171';
    if (fl && typeof fl === 'object') {
        var map = [['f1','tag_type_1'],['f2','tag_type_2'],['f3','tag_type_3'],['f5','tag_type_5'],['f6','tag_type_6'],['f7','tag_type_7'],['f8','tag_type_8']];
        for (var i = 0; i < map.length; i++) {
            var v = fl[map[i][0]];
            if (v !== undefined && v !== null && String(v) !== '') path += '&' + map[i][1] + '=' + encodeURIComponent(String(v));
        }
    }
    var j = s4_http(path);
    var arr = s4_listFrom(j), out = [];
    for (var i = 0; i < arr.length; i++) { var c = s4_item(arr[i]); if (c && c.vod_id) out.push(c); }
    var lp = s4_pageFrom(j);
    try { rule.pagecount = rule.pagecount || {}; if (lp > 0) rule.pagecount[t] = lp; } catch (e) {}
    return out;
};
globalThis.s4_search = function (wd, pg) {
    var kw = String(wd === undefined || wd === null ? '' : wd).trim();
    if (kw === '') return [];
    var p = parseInt(pg, 10); if (!(p >= 1)) p = 1;
    var j = s4_http('/sin4/search?text=' + encodeURIComponent(kw) + '&page=' + p + '&lang=ug');
    var arr = s4_listFrom(j), out = [];
    for (var i = 0; i < arr.length; i++) {
        var m = arr[i];
        if (m && m.data_type == 9) continue;
        var c = s4_item(m); if (c && c.vod_id) out.push(c);
    }
    var lp = s4_pageFrom(j);
    try { rule.pagecount = rule.pagecount || {}; if (lp > 0) rule.pagecount['search'] = lp; } catch (e) {}
    return out;
};
function s4_isColl(d) {
    if (!d) return false;
    if (d.is_toplam) return true;
    if (d.name && String(d.name).indexOf('توپلام') >= 0) return true;
    if (d.tags5_text_list && d.tags5_text_list.length) {
        for (var i = 0; i < d.tags5_text_list.length; i++) if (String(d.tags5_text_list[i]).indexOf('توپلام') >= 0) return true;
    }
    return false;
}
globalThis.s4_detail = function (id) {
    var vid = String(id === undefined || id === null ? '' : id).split('$').pop();
    var j = s4_http('/sin4/detail?id=' + encodeURIComponent(vid) + '&lang=ug');
    if (!j || j.code != 1 || !j.data) return { vod_id: vid, vod_name: '', vod_pic: '', vod_content: '', vod_play_from: 'Sinzar', vod_play_url: '' };
    var d = j.data, eps = [], from = 'Sinzar';
    if (s4_isColl(d)) {
        var cj = s4_http('/sin4/collection-list?id=' + encodeURIComponent(vid) + '&lang=ug');
        var list = cj && cj.code == 1 && cj.data && cj.data.episodes ? cj.data.episodes : [];
        for (var i = 0; i < list.length; i++) {
            var e = list[i];
            var mid = String(e.movie_id !== undefined ? e.movie_id : '');
            var ep = String(e.episode_index !== undefined ? e.episode_index : '1');
            if (!mid) continue;
            eps.push(s4_clean(e.title || ('第' + ep + '集')) + '$' + mid + '_' + ep);
        }
    } else {
        var cnt = 0;
        if (d.set_list && d.set_list.length) cnt = d.set_list.length;
        else if (d.cur_set) cnt = parseInt(d.cur_set, 10) || 0;
        else if (d.max_set) cnt = parseInt(d.max_set, 10) || 0;
        if (cnt <= 1) eps.push('فىلىم$' + vid + '_1');
        else for (var s = 1; s <= cnt; s++) eps.push(s + '-قىسىم$' + vid + '_' + s);
    }
    var actors = [];
    if (d.actors && d.actors.length) for (var a = 0; a < d.actors.length; a++) if (d.actors[a] && d.actors[a].name) actors.push(d.actors[a].name);
    var content = d.detail || (d.intro && String(d.intro).indexOf('http') !== 0 ? d.intro : '') || '';
    return {
        vod_id: vid,
        vod_name: d.name ? String(d.name) : '',
        vod_pic: s4_pic(d.v_pos || ''),
        vod_year: d.year_text ? String(d.year_text) : '',
        vod_actor: actors.join('، '),
        vod_content: content,
        vod_remarks: s4_isColl(d) ? 'توپلام' : '',
        vod_play_from: from,
        vod_play_url: eps.join('#')
    };
};
globalThis.s4_play = function (cid) {
    var s = String(cid === undefined || cid === null ? '' : cid);
    if (s.indexOf('$') >= 0) s = s.split('$').pop();
    if (s.indexOf('http') === 0) return { parse: 0, jx: 0, url: s, header: { 'User-Agent': S4_HEADERS['User-Agent'], 'Referer': S4 + '/' } };
    var k = s.lastIndexOf('_');
    if (k < 0) return { parse: 0, jx: 0, url: '' };
    var mid = s.substring(0, k), idx = s.substring(k + 1);
    var qs = ['1080P', '720P', '480P'];
    for (var i = 0; i < qs.length; i++) {
        var j = s4_http('/sin4/video?movie_id=' + encodeURIComponent(mid) + '&set_index=' + encodeURIComponent(idx) + '&quality=' + qs[i] + '&lang=ug&direct=1');
        if (j && j.code == 1 && j.data && j.data.url) {
            return { parse: 0, jx: 0, url: String(j.data.url), header: { 'User-Agent': S4_HEADERS['User-Agent'], 'Referer': S4 + '/' } };
        }
    }
    return { parse: 0, jx: 0, url: '' };
};

/* 动态生成筛选项（结构与原 sin4.js 的 S4_FILTERS/S4_FILTER_MAP 等价） */
var S4_FILTER_TITLES = { 1: 'رايونى', 2: 'تۈرى', 3: 'يىلى', 8: 'نومۇرى', 6: 'دەرىجىسى', 5: 'خاسلىقى', 7: 'تەرتىپى', 'sort': 'تەرتىپى' };
function s4_buildFilters() {
    var out = [];
    try {
        var raw = request('https://sinzar.eotor.net/api/index/filterMovieV5?page=1&type=1', { headers: S4_HEADERS, method: 'GET', timeout: 15000 });
        var j = raw ? JSON.parse(raw) : null;
        var fd = (j && j.data && j.data.filter_data) ? j.data.filter_data : [];
        for (var i = 0; i < fd.length; i++) {
            var g = fd[i];
            if (!g || !g.length) continue;
            var gtype = g[0].type;
            if (gtype === undefined || gtype === null) continue;
            var key = (gtype === 'sort' || gtype === 7) ? 'f7' : ('f' + gtype);
            var title = S4_FILTER_TITLES[gtype] || String(gtype);
            var vals = [];
            for (var k = 0; k < g.length; k++) {
                var it = g[k];
                if (!it || it.path) continue;
                if (it.is_all) { vals.push({ n: it.name, v: '' }); continue; }
                if (it.id === undefined || it.id === null || it.id === -1) continue;
                vals.push({ n: it.name, v: String(it.id) });
            }
            if (vals.length) out.push({ key: key, name: title, value: vals });
        }
    } catch (e) {}
    return out;
}
var S4_FILTERS = s4_buildFilters();
var S4_FILTER_MAP = {};
(function () {
    var ids = ['0', '1', '2', '3', '4', '5', 'coll'];
    for (var i = 0; i < ids.length; i++) S4_FILTER_MAP[ids[i]] = S4_FILTERS;
})();

var rule = {
    title: 'Sinzar(سىنزار)',
    host: S4,
    homeUrl: '/sin4/home',
    url: '/sin4/filter',
    searchUrl: '/sin4/search',
    headers: S4_HEADERS,
    timeout: 20000,
    searchable: 1,
    quickSearch: 0,
    filterable: 1,
    filter: S4_FILTER_MAP,
    play_parse: true,
    play_json: [{ re: '*', json: { jx: 0, parse: 0 } }],
    lazy: $js.toString(() => { input = s4_play(input); }),
    class_name: 'بارلىق&كىنو&تىياتىر&پروگرامما&ئانىماتسىيە&قىسقا تىياتىر&توپلام',
    class_url: '0&1&2&3&4&5&coll',
    pagecount: {},
    推荐: 'js:VODS = s4_home();',
    一级: 'js:VODS = s4_category(MY_CATE, MY_PAGE, MY_FL);',
    二级: $js.toString(() => { VOD = s4_detail(orId); }),
    搜索: 'js:VODS = s4_search(KEY, MY_PAGE);'
};
