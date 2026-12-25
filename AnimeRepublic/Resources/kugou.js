/* 酷狗音乐 drpy2 JS 规则 */
var KG_PS = 30, KG_BRAND = '斑斑', KG_SITE = 'https://www.kugou.com';
var KG_UA = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 Chrome/120.0 Safari/537.36';
var KG_MUA = 'Mozilla/5.0 (Linux; Android 10; SM-G975F) AppleWebKit/537.36 Chrome/120.0 Mobile Safari/537.36';
var KG_CDN = ['mobilecdnbj.kugou.com', 'mobilecdn.kugou.com'];
var KG_RKS = '8888,TOP500;31308,内地榜;6666,飙升榜;74534,新歌榜;85897,国潮音乐榜;100530,视频号热歌榜;51341,民谣榜;59900,纯音乐榜;33160,电音榜;82831,网络热歌榜;52144,短视频热歌榜;59896,摇滚榜;24971,DJ热歌榜;80025,国乐榜;85432,百万收藏榜;52767,短视频收藏人气榜;84235,名品堂;33165,粤语金曲榜;31310,欧美榜;51340,伤感榜;31311,韩国榜;31312,日本榜;31313,香港地区榜;42807,JOOX香港热歌榜;49225,80后热歌榜;54848,台湾地区榜;59895,R＆B榜;44412,说唱先锋榜;49223,90后热歌榜;42808,KKBOX风云榜;49224,00后热歌榜;33162,ACG新歌榜;35811,会员热歌榜;33166,欧美金曲榜;33163,影视金曲榜;59897,爵士榜;59898,乡村音乐榜;65234,儿歌榜;60170,闽南语榜;46910,综艺新歌榜;30972,酷狗音乐人原创榜;37361,酷狗识曲榜;59899,古典榜;4681,美国BillBoard榜;108332,粤剧榜;25028,Beatport电子舞曲榜;108333,京剧榜;4680,英国单曲榜;108335,南音榜;38623,韩国Melon音乐榜;4673,日本公信榜;46868,日本SS榜;36107,小语种热歌榜;60171,越南语榜;60172,泰语榜';
var KG_ACS = 'ac-1-1,华语男,1,1;ac-1-2,华语女,1,2;ac-1-3,华语组合,1,3;ac-2-1,欧美男,2,1;ac-2-2,欧美女,2,2;ac-2-3,欧美组合,2,3;ac-3-1,日韩男,3,1;ac-3-2,日韩女,3,2;ac-3-3,日韩组合,3,3;ac-5-1,日本男,5,1;ac-5-2,日本女,5,2;ac-5-3,日本组合,5,3;ac-4-0,其他歌手,4,0';
var KG_RANKS = [], KG_ACATS = [], KG_CN = [], KG_CU = [];
(function () {
    var r = KG_RKS.split(';');
    for (var i = 0; i < r.length; i++) { var p = r[i].split(','); KG_RANKS.push([p[0], p[1]]); KG_CU.push('rank-' + p[0]); KG_CN.push(p[1]); }
    var a = KG_ACS.split(';');
    for (var j = 0; j < a.length; j++) { var q = a[j].split(','); KG_ACATS.push({ id: q[0], name: q[1], type: parseInt(q[2], 10), sex: parseInt(q[3], 10) }); KG_CU.push(q[0]); KG_CN.push(q[1]); }
})();
var KG_RC = {}, KG_SC = {}, KG_GC = {}, KG_GS = {}, KG_FC = {};
function kgT(v) { return String(v === undefined || v === null ? '' : v).replace(/^\s+|\s+$/g, ''); }
function kgS(v) { return kgT(String(v === undefined || v === null ? '' : v).replace(/<[^>]*>/g, '')); }
function kgQ(v) { return encodeURIComponent(String(v === undefined || v === null ? '' : v)); }
function kgQs(o) { var a = []; for (var k in o) if (Object.prototype.hasOwnProperty.call(o, k) && o[k] !== null && o[k] !== undefined) a.push(kgQ(k) + '=' + kgQ(o[k])); return a.join('&'); }
function kgRem(m) { m = kgT(String(m || '').replace(/[\r\n\t]+/g, ' ')); return m ? KG_BRAND + ' | ' + m : KG_BRAND; }
function kgCover(u, s) { return String(u || '').split('{size}').join(String(s || 400)); }
function kgArt(ns) { var o = []; for (var i = 0; i < (ns || []).length; i++) { var c = kgS(ns[i]); if (c) o.push(c); } return o.join('、'); }
function kgJ(url, ua, ref) {
    var h = { 'User-Agent': ua || KG_UA };
    if (ref) h['Referer'] = ref;
    try {
        var t = request(url, { method: 'GET', headers: h, timeout: 8000 }) || '';
        if (!t) return null;
        if (typeof t !== 'string') return t;
        try { return JSON.parse(t); } catch (e) {}
        try { return JSON.parse(t.replace(/^\uFEFF/, '')); } catch (e2) { return null; }
    } catch (e3) { return null; }
}
function kgCdn(path) {
    for (var i = 0; i < KG_CDN.length; i++) {
        var d = kgJ('http://' + KG_CDN[i] + path, KG_MUA, 'http://m.kugou.com/');
        if (d && typeof d === 'object' && String(d.errcode === undefined ? 0 : d.errcode) === '0') return d;
    }
    return null;
}
function kgTier(s) {
    if (s.hash_super) return '母带';
    if (s.hash_high) return 'Hi-Res';
    if (s.sqhash) return '无损';
    if (s['320hash']) return '320k';
    return '128k';
}
function kgRef(b, ctx) {
    var r = { hash: b.hash || '', name: b.name || '', artist: b.artist || '', album: b.album || '', albumId: b.albumId !== undefined && b.albumId !== null ? String(b.albumId) : '', pic: b.pic || '', duration: parseInt(b.duration || 0, 10) || 0, fee: b.fee ? 1 : 0, q: b.q || '' };
    if (ctx) {
        if (ctx.src) r.src = ctx.src;
        if (ctx.srcId !== undefined && ctx.srcId !== null) r.srcId = String(ctx.srcId);
        if (ctx.kw) r.kw = ctx.kw;
        if (ctx.page) r.page = ctx.page;
        if (typeof ctx.idx === 'number') r.idx = ctx.idx;
    }
    return r;
}
function kgCard(r) {
    var m = kgT((r.q || '') + (r.fee ? ' · 付费' : ''));
    return { vod_id: JSON.stringify(r), vod_name: r.name || '', vod_pic: r.pic || '', vod_remarks: kgRem(m) };
}
function kgCdnRef(s, ctx) {
    var ns = [], as = s.authors || [];
    for (var i = 0; i < as.length; i++) ns.push(as[i].author_name || '');
    var any = false;
    for (var j = 0; j < ns.length; j++) if (ns[j]) any = true;
    var fn = kgS(s.filename || '');
    if (!any && fn.indexOf(' - ') >= 0) ns = [kgT(fn.split(' - ')[0])];
    var tr = s.trans_param || {};
    var name = s.songname || '';
    if (!name) { var sp = fn.split(' - '); name = sp.slice(1).join(' - '); }
    var priv = parseInt(s.privilege || 0, 10) || 0;
    return kgRef({ hash: s.hash || '', name: name, artist: kgArt(ns), album: s.album_name || '', albumId: s.album_id, pic: kgCover(s.album_sizable_cover || tr.union_cover || '', 400), duration: s.duration, fee: priv >= 10 ? 1 : 0, q: kgTier(s) }, ctx);
}
function kgSortFree(rows) {
    var out = [];
    for (var i = 0; i < rows.length; i++) if ((parseInt(rows[i].privilege || 0, 10) || 0) < 10 && rows[i].hash) out.push(rows[i]);
    return out;
}
function kgRank(rankid, page) {
    var key = String(rankid) + ':' + String(page);
    if (KG_RC[key]) return KG_RC[key];
    var d = kgCdn('/api/v3/rank/song?' + kgQs({ rankid: rankid, page: page, pagesize: KG_PS, plat: 0, version: 9108 }));
    var rows = d && d.data ? (d.data.info || []) : [];
    var total = d && d.data ? (parseInt(d.data.total || 0, 10) || 0) : 0;
    var free = kgSortFree(rows);
    var refs = [];
    for (var i = 0; i < free.length; i++) refs.push(kgCdnRef(free[i], { src: 'rank', srcId: rankid, page: page, idx: refs.length }));
    var res = { refs: refs, raw: rows.length, total: total };
    KG_RC[key] = res;
    return res;
}
function kgSearchPage(kw, page) {
    var key = String(kw) + ':' + String(page);
    if (KG_SC[key]) return KG_SC[key];
    var d = kgCdn('/api/v3/search/song?' + kgQs({ keyword: kw, page: page, pagesize: KG_PS, showtype: 1 }));
    var rows = d && d.data ? (d.data.info || []) : [];
    var total = d && d.data ? (parseInt(d.data.total || 0, 10) || 0) : 0;
    var free = kgSortFree(rows);
    var refs = [];
    for (var i = 0; i < free.length; i++) {
        var s = free[i], ns = [], ss = s.Singers || [];
        for (var j = 0; j < ss.length; j++) ns.push(ss[j].name || '');
        var tr = s.trans_param || {};
        refs.push(kgRef({ hash: s.hash || s.FileHash || '', name: kgS(s.SongName || s.OriSongName || ''), artist: kgArt(ns) || kgS(s.SingerName || ''), album: s.AlbumName || '', albumId: s.AlbumID, pic: kgCover(tr.union_cover || '', 400), duration: s.Duration, fee: 0, q: kgTier(s) }, { src: 'search', kw: kw, page: page, idx: refs.length }));
    }
    var res = { refs: refs, raw: rows.length, total: total };
    KG_SC[key] = res;
    return res;
}
function kgSingerSongs(sid) {
    sid = String(sid);
    if (KG_GC[sid]) return KG_GC[sid];
    var rows = [], total = 0, state = 'ok';
    var d = kgCdn('/api/v3/singer/song?' + kgQs({ singerid: sid, page: 1, pagesize: 100, plat: 0, version: 9108 }));
    if (d === null) state = 'fail';
    else if (String(d.status) === '0' || !d.data) state = 'notfound';
    else { rows = (d.data.info || []).slice(); total = parseInt(d.data.total || 0, 10) || 0; }
    if (rows.length) {
        var pages = Math.min(3, Math.ceil(Math.min(total || rows.length, 300) / 100));
        for (var p = 2; p <= pages; p++) {
            var d2 = kgCdn('/api/v3/singer/song?' + kgQs({ singerid: sid, page: p, pagesize: 100, plat: 0, version: 9108 }));
            if (d2 && d2.data) rows = rows.concat(d2.data.info || []);
        }
    }
    rows = kgSortFree(rows.slice(0, 300));
    var refs = [];
    for (var i = 0; i < rows.length; i++) refs.push(kgCdnRef(rows[i], { src: 'artist', srcId: sid, idx: refs.length }));
    KG_GC[sid] = refs;
    KG_GS[sid] = { state: state, raw: rows.length, total: total };
    return refs;
}
function kgHome() {
    var r = kgRank('8888', 1), c = [];
    for (var i = 0; i < r.refs.length; i++) c.push(kgCard(r.refs[i]));
    return c;
}
function kgCat(tid, pg) {
    tid = String(tid || '');
    var page = parseInt(pg, 10); if (isNaN(page) || page < 1) page = 1;
    if (tid.indexOf('rank-') === 0) {
        var r = kgRank(tid.substring(5), page), c = [];
        for (var i = 0; i < r.refs.length; i++) c.push(kgCard(r.refs[i]));
        return c;
    }
    for (var a = 0; a < KG_ACATS.length; a++) {
        var ac = KG_ACATS[a];
        if (ac.id !== tid) continue;
        var d = kgCdn('/api/v3/singer/list?' + kgQs({ plat: 0, version: 9108, type: ac.type, sextype: ac.sex, musician: 0, page: page, pagesize: KG_PS }));
        var rows = d && d.data ? (d.data.info || []) : [], out = [];
        for (var j = 0; j < rows.length; j++) {
            var it = rows[j], sid = String(it.singerid || ''), pic = kgCover(it.imgurl || '', 400);
            var ref = { aid: sid, aname: it.singername || '', apic: pic };
            var fans = parseInt(it.fanscount || 0, 10) || 0, ft = '';
            if (fans > 0) {
                ft = fans >= 10000 ? (fans / 10000).toFixed(1).replace(/\.?0+$/, '') + '万' : String(fans);
                ft += ' 粉丝';
            }
            out.push({ vod_id: JSON.stringify(ref), vod_name: it.singername || '', vod_pic: pic, vod_remarks: kgRem(ft) });
        }
        return out;
    }
    return [];
}
function kgSearch(key, pg) {
    var page = parseInt(pg, 10); if (isNaN(page) || page < 1) page = 1;
    var kw = kgT(key || '');
    if (!kw) return [];
    var r = kgSearchPage(kw, page), c = [];
    for (var i = 0; i < r.refs.length; i++) c.push(kgCard(r.refs[i]));
    return c;
}
function kgEpName(n) { return kgT(String(n || '').split('$').join('').split('#').join('').replace(/\s+/g, ' ')); }
function kgEps(items, withArtist) {
    var seen = {}, eps = [];
    for (var i = 0; i < items.length; i++) {
        var r = items[i], h = r.hash || '';
        if (!h) continue;
        var eid = h;
        if (seen[eid]) eid = h + '-' + i;
        seen[eid] = true;
        var nm = r.name || '', ar = r.artist || '';
        if (withArtist && ar) nm = (nm ? nm + ' - ' : '') + ar;
        nm = kgEpName(nm) || ('第' + (eps.length + 1) + '首');
        eps.push(nm + '$' + eid);
    }
    return eps;
}
function kgParseRef(raw) {
    var t = kgT(raw || '');
    if (t.charAt(0) === '{') { try { var o = JSON.parse(t); if (o && typeof o === 'object') return o; } catch (e) {} }
    if (t.indexOf('ar') === 0 && /^\d+$/.test(t.substring(2))) return { aid: t.substring(2) };
    return t ? { hash: t } : {};
}
function kgQueue(ref) {
    try {
        if (ref.src === 'rank' && ref.srcId) {
            var pg = parseInt(ref.page || 1, 10) || 1;
            var f = kgRank(ref.srcId, pg), items = f.refs.slice();
            if (f.refs.length >= KG_PS) { try { items = items.concat(kgRank(ref.srcId, pg + 1).refs); } catch (e) {} }
            return items;
        }
        if (ref.src === 'search' && ref.kw) {
            var p2 = parseInt(ref.page || 1, 10) || 1;
            var f2 = kgSearchPage(ref.kw, p2), items2 = f2.refs.slice();
            if (f2.refs.length >= KG_PS) { try { items2 = items2.concat(kgSearchPage(ref.kw, p2 + 1).refs); } catch (e2) {} }
            return items2;
        }
        if (ref.src === 'artist' && ref.srcId) return kgSingerSongs(ref.srcId);
    } catch (e3) {}
    return null;
}
function kgDetail(id) {
    var rawId = String(id || '');
    var ref = kgParseRef(rawId);
    if (ref.aid) {
        var aid = String(ref.aid), songs = kgSingerSongs(aid), st = KG_GS[aid] || { state: 'fail', raw: 0 };
        if (st.state !== 'ok' || st.raw === 0 || !songs.length) return { list: [] };
        var eps = kgEps(songs, true);
        if (!eps.length) return { list: [] };
        var an = ref.aname || '歌手', ap = ref.apic || '';
        return { list: [{ vod_id: rawId, vod_name: an, vod_pic: ap, vod_actor: an, vod_remarks: kgRem(''), vod_content: KG_BRAND + '\n分类：歌手\n编号：' + aid, vod_play_from: '热门歌曲', vod_play_url: eps.join('#'), type_name: '歌手' }] };
    }
    var hash = String(ref.hash || '');
    if (!hash) return { list: [] };
    var info = kgJ('https://m.kugou.com/app/i/getSongInfo.php?cmd=playInfo&hash=' + kgQ(hash), KG_MUA, 'https://m.kugou.com/');
    if (!info || typeof info !== 'object') info = {};
    var title = ref.name || kgS(info.songName || '') || ('歌曲 ' + hash);
    var artist = ref.artist || kgS(info.singerName || '');
    var album = ref.album || '';
    var dur = parseInt(ref.duration || 0, 10) || parseInt(info.timeLength || 0, 10) || 0;
    var fee = (ref.fee || parseInt(info.privilege || 0, 10) >= 10) ? 1 : 0;
    var q = kgQueue(ref), sliced = null;
    if (q && q.length) {
        var pos = -1;
        if (typeof ref.idx === 'number' && ref.idx >= 0 && ref.idx < q.length && String(q[ref.idx].hash) === hash) pos = ref.idx;
        if (pos < 0) for (var i = 0; i < q.length; i++) if (String(q[i].hash) === hash) { pos = i; break; }
        if (pos >= 0) sliced = q.slice(pos);
    }
    var items = sliced || [kgRef({ hash: hash, name: title, artist: artist, album: album, albumId: ref.albumId, pic: ref.pic || '', duration: dur, fee: fee, q: ref.q || '' }, null)];
    var eps2 = kgEps(items, !!(sliced && sliced.length >= 2));
    if (!eps2.length) return { list: [] };
    var pic = ref.pic || kgCover(info.album_img || info.imgUrl || '', 400);
    var desc = KG_BRAND + '\n标题：' + title + (artist ? '\n歌手：' + artist : '') + (album ? '\n专辑：' + album : '') + (ref.q ? '\n音质：' + ref.q : '') + (fee ? '\n付费' : '');
    return { list: [{ vod_id: rawId, vod_name: title, vod_pic: pic, vod_actor: artist, vod_remarks: kgRem(ref.q || ''), vod_content: desc, vod_play_from: '标准', vod_play_url: eps2.join('#'), type_name: '音乐' }] };
}
function kgState(d) {
    if (!d || typeof d !== 'object') return 'fail';
    var u = String(d.url || d.backup_url || '');
    if (u.indexOf('http') === 0) return 'playable';
    if (String(d.errcode || '') === '1002' || String(d.error || '').indexOf('频繁') >= 0) return 'ratelimit';
    var priv = parseInt(d.privilege || 0, 10) || 0, err = String(d.error || '');
    if (priv >= 10 || /付费|购买|会员/.test(err)) return 'paid';
    var ec = String(d.errcode || '');
    if (ec === '2' || ec === '30001' || err === '请求参数无效' || err === 'data not found') return 'notfound';
    if (d.songName || d.fileName || d.hash) return 'exists';
    return 'unknown';
}
function kgPlay(id) {
    var hash = String(id || '').split('-')[0];
    if (!hash) return { parse: 0, jx: 0, url: '', msg: '播放参数无效' };
    var h = { 'User-Agent': KG_MUA, 'Referer': 'https://m.kugou.com/' }, last = 'fail';
    for (var a = 0; a < 2; a++) {
        var d = kgJ('https://m.kugou.com/app/i/getSongInfo.php?cmd=playInfo&hash=' + kgQ(hash), KG_MUA, 'https://m.kugou.com/');
        var st = kgState(d); last = st;
        if (st === 'playable') return { parse: 0, jx: 0, url: String(d.url || d.backup_url || ''), header: h };
        if (st === 'paid') return { parse: 0, jx: 0, url: '', msg: '该歌曲需要付费' };
    }
    if (last === 'ratelimit') return { parse: 0, jx: 0, url: '', msg: '酷狗接口限流，请稍后再试' };
    if (last === 'notfound') return { parse: 0, jx: 0, url: '', msg: '未找到该歌曲' };
    if (last === 'exists') return { parse: 0, jx: 0, url: '', msg: '暂无可播放地址' };
    return { parse: 0, jx: 0, url: '', msg: '播放地址获取失败' };
}
var __G = (typeof globalThis !== 'undefined') ? globalThis : this;
__G.kgHome = kgHome; __G.kgCat = kgCat; __G.kgSearch = kgSearch; __G.kgDetail = kgDetail; __G.kgPlay = kgPlay;
var __JS = (typeof $js !== 'undefined' && $js && $js.toString) ? $js : { toString: function (f) { return f.toString().replace(/^\(\)(\s+)?=>(\s+)?\{/, 'js:').replace(/\}$/, ''); } };
var rule = {
    title: '酷狗音乐', host: KG_SITE, homeUrl: '/', url: '/', searchUrl: '/',
    headers: { 'User-Agent': KG_UA, 'Referer': KG_SITE + '/' }, timeout: 12000,
    searchable: 1, quickSearch: 0, filterable: 0, play_parse: true,
    play_json: [{ re: '*', json: { jx: 0, parse: 0 } }],
    class_name: KG_CN.join('&'), class_url: KG_CU.join('&'), pagecount: {},
    '推荐': 'js:VODS = kgHome();',
    '一级': 'js:VODS = kgCat(MY_CATE, MY_PAGE);',
    '二级': __JS.toString(() => { VOD = kgDetail(orId); if (VOD && VOD.list) VOD = VOD.list[0] || {}; }),
    '搜索': 'js:VODS = kgSearch(KEY, MY_PAGE);',
    lazy: __JS.toString(() => { input = kgPlay(input); })
};
