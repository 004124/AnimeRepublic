enum DrpyShim {
    static let js = #"""
var console = { log: function(){}, warn: function(){}, error: function(){}, info: function(){}, debug: function(){} };
(function(g) {
  if (typeof g.globalThis === 'undefined') {
    try { g.globalThis = g; } catch (e) {}
  }

  // ---- Timers（JavaScriptCore 没有事件循环，用微任务模拟）
  if (typeof g.setTimeout !== 'function') {
    var __timerSeq = 0;
    var __timers = {};
    var __runTimer = function(id, fn, args) {
      if (!__timers[id]) return;
      delete __timers[id];
      try {
        if (typeof fn === 'function') fn.apply(g, args);
        else if (typeof fn === 'string') (0, eval)(fn);
      } catch (e) {
        try { console.error('timer callback error: ' + (e && e.message ? e.message : e)); } catch (_) {}
      }
    };
    g.setTimeout = function(fn, delay) {
      var id = ++__timerSeq;
      var args = Array.prototype.slice.call(arguments, 2);
      __timers[id] = true;
      if (typeof Promise === 'function') {
        Promise.resolve().then(function() { __runTimer(id, fn, args); });
      } else {
        __runTimer(id, fn, args);
      }
      return id;
    };
    g.clearTimeout = function(id) { delete __timers[id]; };
    g.setInterval = function(fn, delay) {
      var id = ++__timerSeq;
      var args = Array.prototype.slice.call(arguments, 2);
      __timers[id] = true;
      var delayMs = Math.max(0, Number(delay) || 0);
      var tick = function() {
        if (!__timers[id]) return;
        try {
          if (typeof fn === 'function') fn.apply(g, args);
          else if (typeof fn === 'string') (0, eval)(fn);
        } catch (e) {
          try { console.error('interval callback error: ' + (e && e.message ? e.message : e)); } catch (_) {}
        }
        if (__timers[id]) {
          if (typeof Promise === 'function') {
            Promise.resolve().then(function() { g.setTimeout(tick, delayMs); });
          } else {
            g.setTimeout(tick, delayMs);
          }
        }
      };
      g.setTimeout(tick, delayMs);
      return id;
    };
    g.clearInterval = function(id) { delete __timers[id]; };
  }

  if (typeof g.queueMicrotask !== 'function') {
    g.queueMicrotask = function(cb) {
      if (typeof Promise === 'function') Promise.resolve().then(cb);
      else g.setTimeout(cb, 0);
    };
  }

  if (typeof g.performance === 'undefined') {
    g.performance = { now: function() { return Date.now(); } };
  }

  // ---- Base64 fallback
  if (typeof g.btoa !== 'function' || typeof g.atob !== 'function') {
    var __b64 = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';
    var __b64map = {};
    for (var __i = 0; __i < __b64.length; __i++) __b64map[__b64.charAt(__i)] = __i;
    if (typeof g.btoa !== 'function') {
      g.btoa = function(input) {
        var str = String(input == null ? '' : input);
        var out = '';
        for (var i = 0; i < str.length; i += 3) {
          var c1 = str.charCodeAt(i) & 255;
          var c2 = i + 1 < str.length ? str.charCodeAt(i + 1) & 255 : NaN;
          var c3 = i + 2 < str.length ? str.charCodeAt(i + 2) & 255 : NaN;
          out += __b64.charAt(c1 >> 2);
          out += __b64.charAt(((c1 & 3) << 4) | (isNaN(c2) ? 0 : c2 >> 4));
          out += isNaN(c2) ? '=' : __b64.charAt(((c2 & 15) << 2) | (isNaN(c3) ? 0 : c3 >> 6));
          out += isNaN(c3) ? '=' : __b64.charAt(c3 & 63);
        }
        return out;
      };
    }
    if (typeof g.atob !== 'function') {
      g.atob = function(input) {
        var str = String(input == null ? '' : input).replace(/[^A-Za-z0-9+/=]/g, '');
        var out = '';
        for (var i = 0; i < str.length; i += 4) {
          var e1 = __b64map[str.charAt(i)];
          var e2 = __b64map[str.charAt(i + 1)];
          var e3 = __b64map[str.charAt(i + 2)];
          var e4 = __b64map[str.charAt(i + 3)];
          if (e1 === undefined || e2 === undefined) break;
          out += String.fromCharCode((e1 << 2) | (e2 >> 4));
          if (e3 !== undefined) out += String.fromCharCode(((e2 & 15) << 4) | (e3 >> 2));
          if (e4 !== undefined) out += String.fromCharCode(((e3 & 3) << 6) | e4);
        }
        return out;
      };
    }
  }

  // ---- TextEncoder / TextDecoder
  if (typeof g.TextEncoder === 'undefined') {
    g.TextEncoder = function TextEncoder() {};
    g.TextEncoder.prototype.encoding = 'utf-8';
    g.TextEncoder.prototype.encode = function(str) {
      str = String(str == null ? '' : str);
      var out = [];
      for (var i = 0; i < str.length; i++) {
        var code = str.charCodeAt(i);
        if (code >= 0xD800 && code <= 0xDBFF && i + 1 < str.length) {
          var next = str.charCodeAt(i + 1);
          if (next >= 0xDC00 && next <= 0xDFFF) {
            code = 0x10000 + ((code - 0xD800) << 10) + (next - 0xDC00);
            i++;
          }
        }
        if (code < 0x80) out.push(code);
        else if (code < 0x800) out.push(0xC0 | (code >> 6), 0x80 | (code & 63));
        else if (code < 0x10000) out.push(0xE0 | (code >> 12), 0x80 | ((code >> 6) & 63), 0x80 | (code & 63));
        else out.push(0xF0 | (code >> 18), 0x80 | ((code >> 12) & 63), 0x80 | ((code >> 6) & 63), 0x80 | (code & 63));
      }
      return new Uint8Array(out);
    };
  }
  if (typeof g.TextDecoder === 'undefined') {
    g.TextDecoder = function TextDecoder(encoding) { this.encoding = encoding || 'utf-8'; };
    g.TextDecoder.prototype.decode = function(input) {
      if (!input) return '';
      var bytes = input instanceof Uint8Array ? input : new Uint8Array(input.buffer || input);
      var out = '';
      var i = 0;
      while (i < bytes.length) {
        var b = bytes[i++];
        if (b < 0x80) {
          out += String.fromCharCode(b);
        } else if (b >= 0xC2 && b <= 0xDF && i < bytes.length) {
          var b2 = bytes[i++];
          out += String.fromCharCode(((b & 31) << 6) | (b2 & 63));
        } else if (b >= 0xE0 && b <= 0xEF && i + 1 < bytes.length) {
          var b3 = bytes[i++], b4 = bytes[i++];
          out += String.fromCharCode(((b & 15) << 12) | ((b3 & 63) << 6) | (b4 & 63));
        } else if (b >= 0xF0 && b <= 0xF4 && i + 2 < bytes.length) {
          var b5 = bytes[i++], b6 = bytes[i++], b7 = bytes[i++];
          var cp = ((b & 7) << 18) | ((b5 & 63) << 12) | ((b6 & 63) << 6) | (b7 & 63);
          cp -= 0x10000;
          out += String.fromCharCode(0xD800 | (cp >> 10), 0xDC00 | (cp & 1023));
        } else {
          out += '\uFFFD';
        }
      }
      return out;
    };
  }

  // ---- URLSearchParams
  if (typeof g.URLSearchParams === 'undefined') {
    var __dec = function(s) {
      s = String(s).replace(/\+/g, ' ');
      try { return decodeURIComponent(s); } catch (e) { return s; }
    };
    var __enc = function(s) {
      s = String(s == null ? '' : s);
      return encodeURIComponent(s).replace(/%20/g, '+').replace(/[!'()~]/g, function(c) {
        return '%' + c.charCodeAt(0).toString(16).toUpperCase();
      });
    };
    var URLSearchParams = function URLSearchParams(init) {
      if (!(this instanceof URLSearchParams)) return new URLSearchParams(init);
      this._pairs = [];
      if (init instanceof URLSearchParams) {
        for (var i = 0; i < init._pairs.length; i++) this._pairs.push([init._pairs[i][0], init._pairs[i][1]]);
      } else if (typeof init === 'string') {
        var str = init.charAt(0) === '?' ? init.slice(1) : init;
        if (str) {
          var parts = str.split('&');
          for (var j = 0; j < parts.length; j++) {
            var p = parts[j];
            if (!p) continue;
            var eq = p.indexOf('=');
            if (eq < 0) this._pairs.push([__dec(p), '']);
            else this._pairs.push([__dec(p.slice(0, eq)), __dec(p.slice(eq + 1))]);
          }
        }
      } else if (init && typeof init === 'object') {
        if (Array.isArray(init)) {
          for (var k = 0; k < init.length; k++) {
            if (init[k] && init[k].length >= 2) this._pairs.push([String(init[k][0]), String(init[k][1])]);
          }
        } else {
          var keys = Object.keys(init);
          for (var m = 0; m < keys.length; m++) this._pairs.push([String(keys[m]), String(init[keys[m]])]);
        }
      }
    };
    URLSearchParams.prototype.append = function(name, value) { this._pairs.push([String(name), String(value == null ? '' : value)]); };
    URLSearchParams.prototype['delete'] = function(name) {
      name = String(name);
      this._pairs = this._pairs.filter(function(p) { return p[0] !== name; });
    };
    URLSearchParams.prototype.get = function(name) {
      name = String(name);
      for (var i = 0; i < this._pairs.length; i++) if (this._pairs[i][0] === name) return this._pairs[i][1];
      return null;
    };
    URLSearchParams.prototype.getAll = function(name) {
      name = String(name);
      var out = [];
      for (var i = 0; i < this._pairs.length; i++) if (this._pairs[i][0] === name) out.push(this._pairs[i][1]);
      return out;
    };
    URLSearchParams.prototype.has = function(name) {
      name = String(name);
      for (var i = 0; i < this._pairs.length; i++) if (this._pairs[i][0] === name) return true;
      return false;
    };
    URLSearchParams.prototype.set = function(name, value) {
      name = String(name);
      var val = String(value == null ? '' : value);
      var out = [];
      var done = false;
      for (var i = 0; i < this._pairs.length; i++) {
        if (this._pairs[i][0] === name) {
          if (!done) { out.push([name, val]); done = true; }
        } else out.push(this._pairs[i]);
      }
      if (!done) out.push([name, val]);
      this._pairs = out;
    };
    URLSearchParams.prototype.sort = function() {
      this._pairs.sort(function(a, b) { return a[0] < b[0] ? -1 : (a[0] > b[0] ? 1 : 0); });
    };
    URLSearchParams.prototype.toString = function() {
      var out = [];
      for (var i = 0; i < this._pairs.length; i++) out.push(__enc(this._pairs[i][0]) + '=' + __enc(this._pairs[i][1]));
      return out.join('&');
    };
    URLSearchParams.prototype.forEach = function(cb, thisArg) {
      for (var i = 0; i < this._pairs.length; i++) cb.call(thisArg, this._pairs[i][1], this._pairs[i][0], this);
    };
    URLSearchParams.prototype.entries = function() {
      var arr = [];
      for (var i = 0; i < this._pairs.length; i++) arr.push([this._pairs[i][0], this._pairs[i][1]]);
      return typeof Symbol !== 'undefined' && Symbol.iterator ? arr[Symbol.iterator]() : arr;
    };
    URLSearchParams.prototype.keys = function() {
      var arr = [];
      for (var i = 0; i < this._pairs.length; i++) arr.push(this._pairs[i][0]);
      return typeof Symbol !== 'undefined' && Symbol.iterator ? arr[Symbol.iterator]() : arr;
    };
    URLSearchParams.prototype.values = function() {
      var arr = [];
      for (var i = 0; i < this._pairs.length; i++) arr.push(this._pairs[i][1]);
      return typeof Symbol !== 'undefined' && Symbol.iterator ? arr[Symbol.iterator]() : arr;
    };
    if (typeof Symbol !== 'undefined' && Symbol.iterator) {
      URLSearchParams.prototype[Symbol.iterator] = URLSearchParams.prototype.entries;
    }
    g.URLSearchParams = URLSearchParams;
  }

  // ---- URL
  if (typeof g.URL === 'undefined') {
    var __urlRegex = /^([a-zA-Z][a-zA-Z0-9+.-]*:)(\/\/)?([^\/?#]*)([^?#]*)(\?[^#]*)?(#.*)?$/;
    var __parseBase = function(raw) {
      var m = __urlRegex.exec(String(raw));
      if (!m) return null;
      return {
        protocol: m[1].toLowerCase(),
        slashes: m[2] || '',
        authority: m[3] || '',
        path: m[4] || '',
        search: m[5] || '',
        hash: m[6] || ''
      };
    };
    var __stripDotSegments = function(path) {
      var parts = path.split('/');
      var out = [];
      for (var i = 0; i < parts.length; i++) {
        var p = parts[i];
        if (p === '.') continue;
        if (p === '..') {
          if (out.length > 1) out.pop();
        } else out.push(p);
      }
      var result = out.join('/');
      if (result.charAt(0) !== '/') result = '/' + result;
      return result;
    };
    var __resolveURL = function(input, base) {
      if (/^[a-zA-Z][a-zA-Z0-9+.-]*:/.test(input)) return input;
      var b = __parseBase(base);
      if (!b) return input;
      if (input === '') return base;
      if (input.charAt(0) === '#') return b.protocol + b.slashes + b.authority + b.path + b.search + input;
      if (input.charAt(0) === '?') return b.protocol + b.slashes + b.authority + b.path + input;
      if (input.indexOf('//') === 0) return b.protocol + input;
      var rest = input;
      var hash = '';
      var search = '';
      var hi = rest.indexOf('#');
      if (hi >= 0) { hash = rest.slice(hi); rest = rest.slice(0, hi); }
      var qi = rest.indexOf('?');
      if (qi >= 0) { search = rest.slice(qi); rest = rest.slice(0, qi); }
      var path;
      if (rest.charAt(0) === '/') {
        path = __stripDotSegments(rest);
      } else {
        var basePath = b.path || '/';
        var dir = basePath.replace(/[^\/]*$/, '');
        path = __stripDotSegments(dir + rest);
      }
      return b.protocol + b.slashes + b.authority + path + search + hash;
    };
    var __encodePath = function(p) {
      var chunks = String(p).split(/(%[0-9A-Fa-f]{2})/g);
      var out = [];
      for (var i = 0; i < chunks.length; i++) {
        var chunk = chunks[i];
        if (/^%[0-9A-Fa-f]{2}$/.test(chunk)) {
          out.push(chunk);
        } else {
          try {
            out.push(encodeURI(chunk).replace(/#/g, '%23').replace(/\?/g, '%3F'));
          } catch (e) {
            out.push(chunk);
          }
        }
      }
      return out.join('');
    };
    var URL = function URL(input, base) {
      if (!(this instanceof URL)) throw new TypeError("Failed to construct 'URL': Please use the 'new' operator");
      var raw = String(input == null ? '' : input).trim();
      if (!/^[a-zA-Z][a-zA-Z0-9+.-]*:/.test(raw)) {
        if (base == null) throw new TypeError('Invalid URL');
        raw = __resolveURL(raw, String(base));
      }
      var m = __urlRegex.exec(raw);
      if (!m) throw new TypeError('Invalid URL: ' + raw);
      this._protocol = m[1].toLowerCase();
      this._hasAuthority = !!m[2];
      var authority = m[3] || '';
      this._username = '';
      this._password = '';
      var at = authority.lastIndexOf('@');
      if (at >= 0) {
        var userinfo = authority.slice(0, at);
        authority = authority.slice(at + 1);
        var colon = userinfo.indexOf(':');
        if (colon >= 0) { this._username = userinfo.slice(0, colon); this._password = userinfo.slice(colon + 1); }
        else this._username = userinfo;
      }
      this._hostname = authority;
      this._port = '';
      if (authority.charAt(0) === '[') {
        var close = authority.indexOf(']');
        if (close >= 0) {
          this._hostname = authority.slice(0, close + 1);
          if (authority.charAt(close + 1) === ':') this._port = authority.slice(close + 2);
        }
      } else {
        var portColon = authority.lastIndexOf(':');
        if (portColon > 0 && authority.indexOf(':') === portColon) {
          this._hostname = authority.slice(0, portColon);
          this._port = authority.slice(portColon + 1);
        }
      }
      this._pathname = __encodePath(m[4] || (this._hasAuthority ? '/' : ''));
      this._searchRaw = m[5] || '';
      this._hash = m[6] || '';
      this.searchParams = new g.URLSearchParams(this._searchRaw.charAt(0) === '?' ? this._searchRaw.slice(1) : this._searchRaw);
    };
    var __auth = function(self) {
      var auth = '';
      if (self._username || self._password) {
        auth = self._username + (self._password ? ':' + self._password : '') + '@';
      }
      return auth + self.host;
    };
    var __href = function(self) {
      var query = self.searchParams ? self.searchParams.toString() : '';
      return self._protocol + (self._hasAuthority ? '//' + __auth(self) : '') + self._pathname + (query ? '?' + query : '') + self._hash;
    };
    Object.defineProperties(URL.prototype, {
      protocol: {
        get: function() { return this._protocol; },
        set: function(v) {
          var s = String(v);
          if (s.charAt(s.length - 1) !== ':') s += ':';
          this._protocol = s.toLowerCase();
        }
      },
      username: {
        get: function() { return this._username; },
        set: function(v) { this._username = String(v); }
      },
      password: {
        get: function() { return this._password; },
        set: function(v) { this._password = String(v); }
      },
      hostname: {
        get: function() { return this._hostname; },
        set: function(v) { this._hostname = String(v); }
      },
      port: {
        get: function() { return this._port; },
        set: function(v) { this._port = String(v); }
      },
      host: {
        get: function() { return this._hostname + (this._port ? ':' + this._port : ''); },
        set: function(v) {
          var s = String(v);
          var at = s.lastIndexOf('@');
          if (at >= 0) s = s.slice(at + 1);
          this._hostname = s;
          this._port = '';
          if (s.charAt(0) === '[') {
            var c = s.indexOf(']');
            if (c >= 0) {
              this._hostname = s.slice(0, c + 1);
              if (s.charAt(c + 1) === ':') this._port = s.slice(c + 2);
            }
          } else {
            var pc = s.lastIndexOf(':');
            if (pc > 0 && s.indexOf(':') === pc) {
              this._hostname = s.slice(0, pc);
              this._port = s.slice(pc + 1);
            }
          }
        }
      },
      origin: {
        get: function() {
          if (/^(https?|wss?|ftp):$/.test(this._protocol) && this._hostname) return this._protocol + '//' + this.host;
          return 'null';
        }
      },
      pathname: {
        get: function() { return this._pathname; },
        set: function(v) { this._pathname = __encodePath(String(v)); }
      },
      search: {
        get: function() {
          var s = this.searchParams ? this.searchParams.toString() : '';
          return s ? '?' + s : '';
        },
        set: function(v) {
          var s = String(v);
          if (s.charAt(0) === '?') s = s.slice(1);
          this.searchParams = new g.URLSearchParams(s);
        }
      },
      hash: {
        get: function() { return this._hash; },
        set: function(v) {
          var s = String(v);
          if (s && s.charAt(0) !== '#') s = '#' + s;
          this._hash = s;
        }
      },
      href: {
        get: function() { return __href(this); },
        set: function(v) {
          var u = new g.URL(String(v));
          this._protocol = u._protocol;
          this._hasAuthority = u._hasAuthority;
          this._hostname = u._hostname;
          this._port = u._port;
          this._username = u._username;
          this._password = u._password;
          this._pathname = u._pathname;
          this._hash = u._hash;
          this.searchParams = u.searchParams;
        }
      }
    });
    URL.prototype.toString = function() { return __href(this); };
    URL.prototype.toJSON = function() { return __href(this); };
    g.URL = URL;
  }
})(typeof globalThis !== 'undefined' ? globalThis : this);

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

"""#
}
