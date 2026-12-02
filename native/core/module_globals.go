package core

import "github.com/dop251/goja"

const moduleGlobalsPrelude = `(function (host) {
  function valueText(value) {
    if (value === undefined) return 'undefined';
    if (value === null) return 'null';
    if (typeof value === 'string') return value;
    if (typeof value === 'number' || typeof value === 'boolean') return String(value);
    if (typeof value === 'object') {
      try {
        if (Object.prototype.toString.call(value) === '[object Uint8Array]') {
          return '<' + value.length + ' bytes>';
        }
        return JSON.stringify(value);
      } catch (error) {
        return String(value);
      }
    }
    return String(value);
  }

  function logLine(level, args) {
    var parts = [];
    for (var index = 0; index < args.length; index++) parts.push(valueText(args[index]));
    try {
      host.log('[' + level + '] ' + parts.join(' '));
    } catch (error) {
      /* 日志失败不影响调用 */
    }
  }

  var console = {};
  ['debug', 'log', 'info', 'warn', 'error'].forEach(function (level) {
    console[level] = function () {
      logLine(level, arguments);
    };
  });

  function URLSearchParams(init) {
    this._items = [];
    if (typeof init === 'string') {
      var text = init.charAt(0) === '?' ? init.slice(1) : init;
      if (text) {
        var pairs = text.split('&');
        for (var index = 0; index < pairs.length; index++) {
          var part = pairs[index];
          if (!part) continue;
          var at = part.indexOf('=');
          var key = at < 0 ? part : part.slice(0, at);
          var value = at < 0 ? '' : part.slice(at + 1);
          this.append(
            decodeURIComponent(key.replace(/\+/g, ' ')),
            decodeURIComponent(value.replace(/\+/g, ' ')),
          );
        }
      }
    } else if (init && typeof init === 'object') {
      var keys = Object.keys(init);
      for (var cursor = 0; cursor < keys.length; cursor++) {
        this.append(keys[cursor], init[keys[cursor]]);
      }
    }
  }
  URLSearchParams.prototype.append = function (key, value) {
    this._items.push([String(key), String(value)]);
  };
  URLSearchParams.prototype.set = function (key, value) {
    this.delete(key);
    this.append(key, value);
  };
  URLSearchParams.prototype.get = function (key) {
    for (var index = 0; index < this._items.length; index++) {
      if (this._items[index][0] === String(key)) return this._items[index][1];
    }
    return null;
  };
  URLSearchParams.prototype.getAll = function (key) {
    var out = [];
    for (var index = 0; index < this._items.length; index++) {
      if (this._items[index][0] === String(key)) out.push(this._items[index][1]);
    }
    return out;
  };
  URLSearchParams.prototype.has = function (key) {
    return this.get(key) !== null;
  };
  URLSearchParams.prototype.delete = function (key) {
    var target = String(key);
    this._items = this._items.filter(function (item) {
      return item[0] !== target;
    });
  };
  URLSearchParams.prototype.toString = function () {
    return this._items
      .map(function (item) {
        return encodeURIComponent(item[0]) + '=' + encodeURIComponent(item[1]);
      })
      .join('&');
  };
  URLSearchParams.prototype.forEach = function (callback, thisArg) {
    for (var index = 0; index < this._items.length; index++) {
      callback.call(thisArg, this._items[index][1], this._items[index][0], this);
    }
  };
  Object.defineProperty(URLSearchParams.prototype, 'size', {
    get: function () {
      return this._items.length;
    },
  });

  function URL(input, base) {
    var href = String(input == null ? '' : input);
    if (base !== undefined && base !== null) {
      try {
        href = host.resolveUrl(String(base), href);
      } catch (error) {
        /* 保持原值 */
      }
    }
    var info;
    try {
      info = host.parseUrl(href);
    } catch (error) {
      info = { href: href, scheme: '', host: '', hostname: '', port: '', path: '', query: '', fragment: '' };
    }
    this.href = info.href || href;
    this.protocol = info.scheme ? info.scheme + ':' : '';
    this.host = info.host || '';
    this.hostname = info.hostname || '';
    this.port = info.port ? String(info.port) : '';
    this.pathname = info.path || '/';
    this.search = info.query ? '?' + info.query : '';
    this.hash = info.fragment ? '#' + info.fragment : '';
    this.origin = info.scheme && info.host ? info.scheme + '://' + info.host : '';
    this.username = '';
    this.password = '';
    this._search = new URLSearchParams(info.query || '');
  }
  Object.defineProperty(URL.prototype, 'searchParams', {
    get: function () {
      return this._search;
    },
  });
  URL.prototype.toString = function () {
    return this.href;
  };
  URL.prototype.toJSON = function () {
    return this.href;
  };
  URL.canParse = function (value) {
    try {
      new URL(String(value));
      return true;
    } catch (error) {
      return false;
    }
  };

  function atob(text) {
    var bytes = host.base64Decode(String(text));
    var out = '';
    for (var index = 0; index < bytes.length; index++) out += String.fromCharCode(bytes[index]);
    return out;
  }

  function btoa(text) {
    var source = String(text);
    var bytes = new Uint8Array(source.length);
    for (var index = 0; index < source.length; index++) bytes[index] = source.charCodeAt(index) & 0xff;
    return host.base64Encode(bytes);
  }

  var crypto = {
    getRandomValues: function (array) {
      var bytes = host.randomBytes(array.length);
      for (var index = 0; index < bytes.length; index++) array[index] = bytes[index];
      return array;
    },
    randomUUID: function () {
      var bytes = host.randomBytes(16);
      bytes[6] = (bytes[6] & 0x0f) | 0x40;
      bytes[8] = (bytes[8] & 0x3f) | 0x80;
      var hex = host.hexEncode(bytes);
      return (
        hex.slice(0, 8) + '-' + hex.slice(8, 12) + '-' + hex.slice(12, 16) +
        '-' + hex.slice(16, 20) + '-' + hex.slice(20)
      );
    },
  };

  function setTimeout(callback, milliseconds) {
    var delay = Number(milliseconds);
    if (!(delay > 0)) delay = 0;
    if (delay > 0) {
      try {
        host.sleep(delay);
      } catch (error) {
        /* 取消或超时 */
      }
    }
    if (typeof callback === 'function') {
      try {
        callback();
      } catch (error) {
        /* 回调错误不向外抛 */
      }
    }
    return 0;
  }

  function clearTimeout() {}

  function queueMicrotask(callback) {
    Promise.resolve().then(callback);
  }

  function TextEncoder() {}
  TextEncoder.prototype.encode = function (text) {
    return host.utf8Encode(String(text));
  };
  TextEncoder.prototype.encodeInto = function (text, target) {
    var bytes = host.utf8Encode(String(text));
    var length = Math.min(bytes.length, target.length);
    for (var index = 0; index < length; index++) target[index] = bytes[index];
    return { read: String(text).length, written: length };
  };

  function TextDecoder() {}
  TextDecoder.prototype.decode = function (data) {
    return data == null ? '' : host.utf8Decode(data);
  };

  globalThis.console = console;
  globalThis.URL = URL;
  globalThis.URLSearchParams = URLSearchParams;
  globalThis.atob = atob;
  globalThis.btoa = btoa;
  globalThis.crypto = crypto;
  globalThis.setTimeout = setTimeout;
  globalThis.clearTimeout = clearTimeout;
  globalThis.queueMicrotask = queueMicrotask;
  globalThis.TextEncoder = TextEncoder;
  globalThis.TextDecoder = TextDecoder;
})(__host);`

func (p *jsProvider) installGlobals(vm *goja.Runtime, host *goja.Object) error {
	if err := vm.Set("__host", host); err != nil {
		return err
	}
	if _, err := vm.RunString(moduleGlobalsPrelude); err != nil {
		return err
	}
	return vm.GlobalObject().Delete("__host")
}
