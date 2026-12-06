/*
 * HGhub（HPP 1.0）插件兼容层。
 *
 * 由 convertHgHub 注入到生成的 guoapp 模块里：把插件的 `hg` 宿主 API 映射到
 * guoapp 的 host，并把 HPP 的 capabilities 转成 guoapp 的模块导出。
 */

function __guoappHgHub(host, meta, factory) {
  const state = {
    instance: null,
    endpoint: null,
    endpointList: [],
    endpointIndex: 0,
    endpointCache: null,
    cursors: {},
    categories: null,
    emptyFallback: '',
  };
  const abortSignal = { addEventListener: function () {}, removeEventListener: function () {} };
  Object.defineProperty(abortSignal, 'aborted', {
    get: function () {
      try {
        return host.aborted();
      } catch (error) {
        return false;
      }
    },
  });
  const context = { requestId: 'guoapp', deadline: null, signal: abortSignal };

  function plugin() {
    if (state.instance === null) state.instance = factory(hg);
    return state.instance;
  }

  function log(message) {
    try {
      host.log(String(message));
    } catch (error) {
      /* 日志失败不影响调用 */
    }
  }

  function pathOf(address) {
    const match = /^[a-z]+:\/\/[^\/]+(\/[^?#]*)?/i.exec(String(address || ''));
    return match && match[1] ? match[1] : '/';
  }

  /* ---------- 存储 ---------- */

  function storeKey(key) {
    return 'hghub.' + String(key);
  }

  function storeGet(key) {
    const raw = host.cacheGet(storeKey(key));
    if (raw === null || raw === undefined) return null;
    let record;
    try {
      record = JSON.parse(raw);
    } catch (error) {
      return null;
    }
    if (!record || typeof record !== 'object') return null;
    if (record.exp && Date.now() > record.exp) {
      host.cacheSet(storeKey(key), null, 0);
      return null;
    }
    return record.value === undefined ? null : record.value;
  }

  function storeSet(key, value, ttlSec) {
    const ttl = Number(ttlSec) > 0 ? Number(ttlSec) * 1000 : 0;
    host.cacheSet(
      storeKey(key),
      JSON.stringify({ value: value, exp: ttl > 0 ? Date.now() + ttl : 0 }),
      ttl,
    );
  }

  function storeRemove(key) {
    host.cacheSet(storeKey(key), null, 0);
  }

  /* ---------- 线路 ---------- */

  function preferredSite() {
    try {
      const site = host.preferredSite();
      return typeof site === 'string' ? site : '';
    } catch (error) {
      return '';
    }
  }

  function origin() {
    const base = meta && typeof meta.baseUrl === 'string' ? meta.baseUrl : '';
    return base.replace(/\/+$/, '');
  }

  function currentOrigin() {
    const current = state.endpoint;
    if (current && typeof current.url === 'string' && current.url) {
      return current.url.replace(/\/+$/, '');
    }
    return origin();
  }

  function absoluteUrl(address) {
    const value = String(address == null ? '' : address);
    if (!value) return '';
    if (/^https?:\/\//i.test(value)) return value;
    if (value.startsWith('//')) return 'https:' + value;
    const base = currentOrigin();
    if (!base) return value;
    return value.startsWith('/') ? base + value : base + '/' + value;
  }

  function hostOf(address) {
    const match = /^[a-z]+:\/\/([^\/:?#]+)/i.exec(String(address || ''));
    return match ? match[1] : '';
  }

  const ENDPOINT_CACHE_KEY = 'endpoints:v2';
  const ENDPOINT_TTL_SEC = 600;
  const ENDPOINT_PROBE_TIMEOUT_MS = 2500;
  const ENDPOINT_PROBE_LIMIT = 8;

  function endpointObject(entry) {
    if (!entry) return null;
    if (typeof entry === 'string') {
      const url = entry.trim().replace(/\/+$/, '');
      if (!url || !/^https?:\/\//i.test(url) || !validHost(hostOf(url))) return null;
      return { id: url, label: hostOf(url), url: url };
    }
    if (typeof entry.url !== 'string' || !entry.url.trim()) return null;
    const url = entry.url.trim().replace(/\/+$/, '');
    if (!/^https?:\/\//i.test(url) || !validHost(hostOf(url))) return null;
    return {
      id: String(entry.id || url),
      label: String(entry.label || hostOf(url)),
      url: url,
    };
  }

  function dedupeEndpoints(list) {
    const seen = new Set();
    const out = [];
    (list || []).forEach(function (entry) {
      if (!entry || seen.has(entry.url)) return;
      seen.add(entry.url);
      out.push(entry);
    });
    return out;
  }

  function normalizeEndpointList(list) {
    if (!Array.isArray(list)) return [];
    return dedupeEndpoints(list.map(endpointObject).filter(function (entry) { return entry !== null; }));
  }

  function originOfAddress(address) {
    const match = /^(https?):\/\/([^\/?#]+)/i.exec(String(address || ''));
    return match ? match[1].toLowerCase() + '://' + match[2].toLowerCase() : '';
  }

  function validDnsLabel(value) {
    return value.length >= 1 && value.length <= 63 && /^[a-z0-9]([a-z0-9-]*[a-z0-9])?$/i.test(value);
  }

  function validHost(value) {
    const host = String(value || '').trim().toLowerCase().replace(/\.$/, '');
    if (!host || host.length > 253 || host.indexOf(':') >= 0 || host.indexOf('[') >= 0) return false;
    if (/^(\d{1,3}\.){3}\d{1,3}$/.test(host)) return false;
    if (!host.includes('.')) return false;
    const labels = host.split('.');
    for (let index = 0; index < labels.length; index++) {
      if (!validDnsLabel(labels[index])) return false;
    }
    const blocked = ['localhost', 'local', 'internal', 'home.arpa', 'lan', 'invalid', 'test'];
    for (let index = 0; index < blocked.length; index++) {
      const suffix = blocked[index];
      if (host === suffix || host.endsWith('.' + suffix)) return false;
    }
    return true;
  }

  function probeEndpoint(entry, ctx, probe) {
    try {
      const path = probe && typeof probe.path === 'string' && probe.path ? probe.path : '/';
      const base = String(entry.url).replace(/\/+$/, '');
      const url = path === '/' ? base + '/' : base + (path.startsWith('/') ? path : '/' + path);
      const response = httpFetch({
        url: url,
        query: probe && probe.query && typeof probe.query === 'object' ? probe.query : undefined,
        headers: { Accept: 'text/html,application/xhtml+xml,application/json,*/*;q=0.8' },
        timeoutMs: ENDPOINT_PROBE_TIMEOUT_MS,
        maxBytes: 4096,
        responseType: 'text',
        endpointRotate: false,
      }, 0);
      return !!(response && response.status >= 200 && response.status < 400);
    } catch (error) {
      return false;
    }
  }

  async function pluginEndpointList() {
    const caps = plugin();
    const endpoints = caps && caps.endpoints;
    if (!endpoints) return [];
    if (typeof endpoints.list === 'function') {
      return normalizeEndpointList(await endpoints.list({}, context));
    }
    if (typeof endpoints.candidates !== 'function') return [];
    const cached = state.endpointCache || (await hg.storage.get(ENDPOINT_CACHE_KEY));
    if (cached && Array.isArray(cached.list) && cached.expiresAt > Date.now() && cached.list.length) {
      state.endpointCache = cached;
      return normalizeEndpointList(cached.list);
    }
    const raw = await endpoints.candidates({}, context);
    const fixed = normalizeEndpointList(raw && raw.fixed);
    const hosts = normalizeEndpointList(raw && raw.hosts);
    const probe = raw && raw.probe && typeof raw.probe === 'object' ? raw.probe : null;
    const seen = new Set();
    const candidates = [];
    fixed.concat(hosts).forEach(function (entry) {
      if (seen.has(entry.url)) return;
      seen.add(entry.url);
      candidates.push(entry);
    });
    const fixedUrls = new Set(fixed.map(function (entry) { return entry.url; }));
    const hostOnly = candidates.filter(function (entry) { return !fixedUrls.has(entry.url); });
    const available = [];
    const probes = hostOnly.slice(0, ENDPOINT_PROBE_LIMIT);
    for (let index = 0; index < probes.length; index++) {
      if (probeEndpoint(probes[index], context, probe)) available.push(probes[index]);
    }
    const availableUrls = new Set(available.map(function (entry) { return entry.url; }));
    const ordered = dedupeEndpoints(
      available.concat(
        fixed,
        hostOnly.filter(function (entry) { return !availableUrls.has(entry.url); }),
      ),
    );
    state.endpointCache = { list: ordered, expiresAt: Date.now() + ENDPOINT_TTL_SEC * 1000 };
    await hg.storage.set(ENDPOINT_CACHE_KEY, state.endpointCache, { ttlSec: ENDPOINT_TTL_SEC });
    return ordered;
  }

  function selectEndpoint(index, label) {
    const list = state.endpointList || [];
    if (!list.length) return false;
    const entry = list[Math.max(0, Math.min(index, list.length - 1))];
    if (!entry) return false;
    state.endpointIndex = index;
    state.endpoint = entry;
    try {
      host.requestHost(hostOf(entry.url));
    } catch (error) {
      /* 记录失败不影响本次使用 */
    }
    log(label + hostOf(entry.url));
    try {
      host.rememberSite(entry.url);
    } catch (error) {
      /* 记录失败不影响本次使用 */
    }
    return true;
  }

  function rotateEndpoint() {
    const list = state.endpointList || [];
    if (list.length <= 1) return false;
    const next = (Number(state.endpointIndex) + 1) % list.length;
    if (next === state.endpointIndex) return false;
    return selectEndpoint(next, 'endpoint switch ');
  }

  function switchEndpointUrl(address, fromOrigin, toOrigin) {
    const value = String(address || '');
    if (!fromOrigin || !toOrigin || fromOrigin === toOrigin) return value;
    if (value.indexOf(fromOrigin) !== 0) return value;
    return toOrigin + value.slice(fromOrigin.length);
  }

  async function ensureEndpoint() {
    if (state.endpoint !== null) return;
    try {
      const list = await pluginEndpointList();
      if (list.length) {
        state.endpointList = list;
        selectEndpoint(0, 'endpoint ');
        return;
      }
    } catch (error) {
      /* 拿不到线路时继续用记录线路或插件兜底地址 */
    }
    const site = preferredSite();
    if (site) {
      state.endpoint = { id: 'preferred', label: '当前线路', url: site };
    }
  }

  /* ---------- 编解码 / 摘要 ---------- */

  const codec = {
    utf8Encode: function (text) {
      return host.utf8Encode(String(text));
    },
    utf8Decode: function (data) {
      return host.utf8Decode(data);
    },
    hexEncode: function (data) {
      return host.hexEncode(data);
    },
    hexDecode: function (text) {
      return host.hexDecode(String(text));
    },
    base64Encode: function (data) {
      return host.base64Encode(data);
    },
    base64Decode: function (text) {
      return host.base64Decode(String(text));
    },
  };

  function randomUUID() {
    const bytes = host.randomBytes(16);
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    const hex = host.hexEncode(bytes);
    return (
      hex.slice(0, 8) +
      '-' +
      hex.slice(8, 12) +
      '-' +
      hex.slice(12, 16) +
      '-' +
      hex.slice(16, 20) +
      '-' +
      hex.slice(20)
    );
  }

  function logValue(value) {
    if (value === undefined) return 'undefined';
    if (value === null) return 'null';
    if (typeof value === 'string') return value;
    if (typeof value === 'number' || typeof value === 'boolean') {
      return String(value);
    }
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

  function logText(args) {
    const parts = [];
    for (let index = 0; index < args.length; index++) {
      parts.push(logValue(args[index]));
    }
    return parts.join(' ');
  }

  const pluginLog = {};
  ['debug', 'info', 'warn', 'error'].forEach(function (level) {
    pluginLog[level] = function () {
      try {
        host.log('[' + level + '] ' + logText(arguments));
      } catch (error) {
        /* 日志失败不影响调用 */
      }
    };
  });

  function aesCall(name, params, data) {
    const options = params || {};
    const iv = options.iv === undefined ? null : options.iv;
    const aad = options.aad === undefined ? null : options.aad;
    const padding = options.padding === undefined ? '' : String(options.padding);
    return host[name](
      String(options.mode || 'cbc'),
      options.key,
      iv,
      aad,
      padding,
      data,
    );
  }

  const crypto = {
    digest: function (algorithm, data) {
      return host.digest(String(algorithm), data);
    },
    hmac: function (algorithm, key, data) {
      return host.hmac(String(algorithm), key, data);
    },
    aesEncrypt: function (params, data) {
      return aesCall('aesEncrypt', params, data);
    },
    aesDecrypt: function (params, data) {
      return aesCall('aesDecrypt', params, data);
    },
    randomBytes: function (length) {
      return host.randomBytes(Number(length));
    },
    randomUUID: randomUUID,
  };

  /* ---------- HTML（把 host.parseHtml 的树包成 first/select/text/attr） ---------- */

  function collapseText(value) {
    return String(value == null ? '' : value).replace(/\s+/g, ' ').trim();
  }

  function textOf(node) {
    if (!node) return '';
    if (typeof node.text === 'string' && !node.children) return node.text;
    let text = typeof node.text === 'string' ? node.text : '';
    const children = node.children || [];
    for (let index = 0; index < children.length; index++) {
      text += textOf(children[index]);
    }
    return text;
  }

  const voidTags = {
    area: 1, base: 1, br: 1, col: 1, embed: 1, hr: 1, img: 1, input: 1,
    link: 1, meta: 1, param: 1, source: 1, track: 1, wbr: 1,
  };

  function serializeNode(node) {
    if (!node) return '';
    if (!node.tag) return node.text || '';
    const attrs = node.attrs || {};
    let out = '<' + node.tag;
    const names = Object.keys(attrs);
    for (let index = 0; index < names.length; index++) {
      out += ' ' + names[index] + '="' + String(attrs[names[index]]) + '"';
    }
    out += '>';
    if (voidTags[node.tag.toLowerCase()]) return out;
    const children = node.children || [];
    for (let index = 0; index < children.length; index++) {
      out += serializeNode(children[index]);
    }
    return out + '</' + node.tag + '>';
  }

  function attachParents(node, parent) {
    node.parent = parent || null;
    const children = node.children || [];
    for (let index = 0; index < children.length; index++) {
      attachParents(children[index], node);
    }
  }

  function parseCompound(text) {
    const compound = { tag: '', id: '', classes: [], attrs: [], not: [] };
    let index = 0;
    const readName = (start, stop) => {
      let end = start;
      while (end < text.length && stop.indexOf(text[end]) < 0 && text[end] !== '[') {
        end += 1;
      }
      return text.slice(start, end);
    };
    if (index < text.length && /[A-Za-z0-9_-]/.test(text[index])) {
      compound.tag = readName(index, '.#[:').toLowerCase();
      index += compound.tag.length;
    }
    while (index < text.length) {
      const marker = text[index];
      if (marker === '#') {
        const name = readName(index + 1, '.#[:');
        compound.id = name;
        index += 1 + name.length;
      } else if (marker === '.') {
        const name = readName(index + 1, '.#[:');
        compound.classes.push(name);
        index += 1 + name.length;
      } else if (marker === ':') {
        const open = text.indexOf('(', index);
        if (open > index) {
          let depth = 0;
          let close = -1;
          for (let cursor = open; cursor < text.length; cursor++) {
            if (text[cursor] === '(') depth += 1;
            if (text[cursor] === ')') {
              depth -= 1;
              if (depth === 0) {
                close = cursor;
                break;
              }
            }
          }
          if (close > open) {
            const name = text.slice(index + 1, open).trim().toLowerCase();
            if (name === 'not') {
              compound.not.push(text.slice(open + 1, close).trim());
            }
            index = close + 1;
            continue;
          }
        }
        index += 1;
      } else if (marker === '[') {
        const close = text.indexOf(']', index);
        if (close < 0) break;
        const body = text.slice(index + 1, close).trim();
        const equals = body.indexOf('=');
        if (equals < 0) {
          compound.attrs.push({ name: body, value: null });
        } else {
          let value = body.slice(equals + 1).trim();
          if (
            (value.startsWith('"') && value.endsWith('"')) ||
            (value.startsWith("'") && value.endsWith("'"))
          ) {
            value = value.slice(1, -1);
          }
          compound.attrs.push({ name: body.slice(0, equals).trim(), value: value });
        }
        index = close + 1;
      } else {
        index += 1;
      }
    }
    return compound;
  }

  function matchesCompound(node, compound) {
    if (!node || !node.tag) return false;
    if (compound.tag && node.tag.toLowerCase() !== compound.tag) return false;
    const attrs = node.attrs || {};
    if (compound.id && attrs.id !== compound.id) return false;
    if (compound.classes.length) {
      const classes = String(attrs.class || '').split(/\s+/);
      for (let index = 0; index < compound.classes.length; index++) {
        if (classes.indexOf(compound.classes[index]) < 0) return false;
      }
    }
    for (let index = 0; index < compound.attrs.length; index++) {
      const rule = compound.attrs[index];
      if (!(rule.name in attrs)) return false;
      if (rule.value !== null && attrs[rule.name] !== rule.value) return false;
    }
    for (let index = 0; index < compound.not.length; index++) {
      if (matchesCompound(node, parseCompound(compound.not[index]))) {
        return false;
      }
    }
    return true;
  }

  function splitGroups(selector) {
    const groups = [];
    let depth = 0;
    let current = '';
    let quote = '';
    for (let index = 0; index < selector.length; index++) {
      const char = selector[index];
      if (quote) {
        current += char;
        if (char === quote) quote = '';
        continue;
      }
      if (char === '[' || char === '(') depth += 1;
      if (char === ']' || char === ')') depth -= 1;
      if ((char === '"' || char === "'") && depth > 0) {
        quote = char;
        current += char;
        continue;
      }
      if (char === ',' && depth === 0) {
        if (current.trim()) groups.push(current.trim());
        current = '';
        continue;
      }
      current += char;
    }
    if (current.trim()) groups.push(current.trim());
    return groups;
  }

  function splitChain(group) {
    const parts = [];
    let current = '';
    let depth = 0;
    let pendingChild = false;
    for (let index = 0; index < group.length; index++) {
      const char = group[index];
      if (char === '[' || char === '(') depth += 1;
      if (char === ']' || char === ')') depth -= 1;
      if (depth === 0 && (char === '>' || /\s/.test(char))) {
        if (current.trim()) {
          parts.push({ compound: parseCompound(current.trim()), child: pendingChild });
          current = '';
        }
        if (char === '>') pendingChild = true;
        continue;
      }
      current += char;
    }
    if (current.trim()) {
      parts.push({ compound: parseCompound(current.trim()), child: pendingChild });
    }
    return parts;
  }

  function parentOf(node, parents) {
    return parents.length ? parents[parents.length - 1] : null;
  }

  function matchesChain(node, parts, index, parents) {
    if (!matchesCompound(node, parts[index].compound)) return false;
    if (index === 0) return true;
    if (parts[index].child) {
      const parent = parentOf(node, parents);
      return parent ? matchesChain(parent, parts, index - 1, parents.slice(0, -1)) : false;
    }
    for (let cursor = parents.length - 1; cursor >= 0; cursor--) {
      if (matchesChain(parents[cursor], parts, index - 1, parents.slice(0, cursor))) {
        return true;
      }
    }
    return false;
  }

  function collectMatches(root, selector) {
    const found = [];
    const groups = splitGroups(String(selector || '')).map(splitChain);
    if (!groups.length) return found;
    const visit = function (node, parents) {
      const children = node.children || [];
      for (let index = 0; index < children.length; index++) {
        const child = children[index];
        if (!child.tag) continue;
        for (let group = 0; group < groups.length; group++) {
          if (matchesChain(child, groups[group], groups[group].length - 1, parents)) {
            found.push(child);
            break;
          }
        }
        visit(child, parents.concat([child]));
      }
    };
    visit(root, []);
    return found;
  }

  function wrapNode(node) {
    if (!node) return null;
    return {
      tag: node.tag ? String(node.tag).toLowerCase() : '#document',
      text: function () {
        return collapseText(textOf(node));
      },
      ownText: function () {
        const children = node.children || [];
        let text = '';
        for (let index = 0; index < children.length; index++) {
          if (!children[index].tag) text += children[index].text || '';
        }
        return collapseText(text);
      },
      attr: function (name) {
        const attrs = node.attrs || {};
        return name in attrs ? attrs[name] : null;
      },
      attrs: function () {
        const attrs = node.attrs || {};
        const copy = {};
        const names = Object.keys(attrs);
        for (let index = 0; index < names.length; index++) {
          copy[names[index]] = attrs[names[index]];
        }
        return copy;
      },
      html: function () {
        const children = node.children || [];
        let out = '';
        for (let index = 0; index < children.length; index++) {
          out += serializeNode(children[index]);
        }
        return out;
      },
      outerHtml: function () {
        return serializeNode(node);
      },
      parent: function () {
        return node.parent ? wrapNode(node.parent) : null;
      },
      children: function () {
        const children = node.children || [];
        const out = [];
        for (let index = 0; index < children.length; index++) {
          if (children[index].tag) out.push(wrapNode(children[index]));
        }
        return out;
      },
      first: function (selector) {
        const matches = collectMatches(node, selector);
        return matches.length ? wrapNode(matches[0]) : null;
      },
      select: function (selector) {
        return collectMatches(node, selector).map(wrapNode);
      },
      find: function (selector) {
        return collectMatches(node, selector).map(wrapNode);
      },
    };
  }

  const html = {
    parse: function (text) {
      const tree = host.parseHtml(String(text || ''));
      attachParents(tree, null);
      return wrapNode(tree);
    },
  };

  /* ---------- HTTP ---------- */

  function queryString(query) {
    if (!query || typeof query !== 'object') return '';
    const parts = [];
    Object.keys(query).forEach(function (key) {
      const value = query[key];
      if (value === undefined || value === null) return;
      parts.push(encodeURIComponent(key) + '=' + encodeURIComponent(String(value)));
    });
    return parts.join('&');
  }

  function headerValue(headers, name) {
    const lower = String(name).toLowerCase();
    const keys = Object.keys(headers);
    for (let index = 0; index < keys.length; index++) {
      if (keys[index].toLowerCase() === lower) return headers[keys[index]];
    }
    return '';
  }

  function isBinary(value) {
    return (
      Object.prototype.toString.call(value) === '[object Uint8Array]' ||
      Object.prototype.toString.call(value) === '[object ArrayBuffer]'
    );
  }

  function requestBody(value) {
    if (value === undefined || value === null) return { body: value, type: '' };
    if (typeof value !== 'object' || isBinary(value)) {
      return { body: value, type: '' };
    }
    if (Object.prototype.hasOwnProperty.call(value, 'json')) {
      return {
        body: value.json === undefined ? '' : JSON.stringify(value.json),
        type: 'application/json',
      };
    }
    if (Object.prototype.hasOwnProperty.call(value, 'form')) {
      return {
        body: queryString(value.form),
        type: 'application/x-www-form-urlencoded',
      };
    }
    return { body: value, type: '' };
  }

  function headerMap(extra) {
    const headers = {};
    const base = meta.defaultHeaders || {};
    Object.keys(base).forEach(function (key) {
      headers[key] = String(base[key]);
    });
    if (extra && typeof extra === 'object') {
      Object.keys(extra).forEach(function (key) {
        headers[key] = String(extra[key]);
      });
    }
    return headers;
  }

  function rotateRequestUrl(address) {
    const list = state.endpointList || [];
    if (list.length <= 1) return '';
    const from = currentOrigin();
    if (!from || String(address).indexOf(from) !== 0) return '';
    if (!rotateEndpoint()) return '';
    return switchEndpointUrl(address, from, currentOrigin());
  }

  function httpFetch(request, attempt) {
    const options = request || {};
    let url = String(options.url || '');
    if (!url) throw new Error('HGhub 插件缺少请求地址');
    const query = queryString(options.query);
    if (query) url += (url.indexOf('?') < 0 ? '?' : '&') + query;
    const hasBody = options.body !== undefined && options.body !== null;
    const encoded = requestBody(options.body);
    const headers = headerMap(options.headers);
    const method = String(options.method || (hasBody ? 'POST' : 'GET'));
    if (encoded.type && !headerValue(headers, 'Content-Type')) {
      headers['Content-Type'] = encoded.type;
    }
    const base = currentOrigin();
    if (base && !headerValue(headers, 'Referer')) headers['Referer'] = base + '/';
    if (base && method === 'POST' && !headerValue(headers, 'Origin')) headers['Origin'] = base;
    const targetHost = hostOf(url);
    try {
      host.requestHost(targetHost);
    } catch (error) {
      /* 记录失败不影响本次请求 */
    }
    const limit = Number(options.maxBytes) > 0 ? Number(options.maxBytes) : Number(options.limit);
    let response = null;
    let failure = null;
    try {
      response = host.fetch({
        url: url,
        method: method,
        headers: headers,
        body: encoded.body,
        timeoutMs: Number(options.timeoutMs) > 0 ? Number(options.timeoutMs) : 15000,
        limit: limit > 0 ? limit : 4 * 1024 * 1024,
        anyStatus: true,
        followRedirects: options.redirect !== 'manual',
        credentials: options.credentials === 'omit' ? 'omit' : 'include',
      });
    } catch (error) {
      failure = error;
    }
    if (Number(attempt) < 1 && options.endpointRotate !== false &&
        (failure || (response && response.status >= 500))) {
      const nextUrl = rotateRequestUrl(url);
      if (nextUrl) {
        const retry = {};
        Object.keys(options).forEach(function (key) {
          if (key !== 'url' && key !== 'query') retry[key] = options[key];
        });
        retry.url = nextUrl;
        retry.endpointRotate = false;
        return httpFetch(retry, 1);
      }
    }
    if (failure) throw failure;
    log(
      method +
        ' ' +
        pathOf(url) +
        ' -> ' +
        response.status +
        ' ' +
        String(response.body == null ? 0 : response.body.length) +
        'B',
    );
    let data = response.body;
    if (options.responseType === 'json') {
      try {
        data = data ? JSON.parse(data) : null;
      } catch (error) {
        data = null;
      }
    }
    return {
      ok: response.status >= 200 && response.status < 300,
      status: response.status,
      url: url,
      data: data,
      headers: response.headers || {},
    };
  }

  const http = {
    fetch: function (request) {
      return new Promise(function (resolve, reject) {
        try {
          resolve(httpFetch(request, 0));
        } catch (error) {
          reject(error);
        }
      });
    },
  };

  function PluginError(code, message) {
    Error.call(this, message);
    this.code = code;
    this.message = message === undefined ? String(code) : String(message);
    this.name = 'PluginError';
  }
  PluginError.prototype = Object.create(Error.prototype);
  PluginError.prototype.constructor = PluginError;

  function collapseTextValue(value) {
    return String(value == null ? '' : value).replace(/\s+/g, ' ').trim();
  }

  function stripQuery(address, names) {
    const value = String(address == null ? '' : address);
    if (!value) return '';
    try {
      const parsed = new URL(value);
      const lower = (names || []).map(function (name) {
        return String(name).toLowerCase();
      });
      const keys = [];
      parsed.searchParams.forEach(function (_, key) {
        keys.push(key);
      });
      keys.forEach(function (key) {
        if (lower.indexOf(String(key).toLowerCase()) >= 0) parsed.searchParams.delete(key);
      });
      return parsed.toString();
    } catch (error) {
      return value;
    }
  }

  const COVER_QUERY_KEYS = [
    'auth_key', 'authkey', 'expires', 'expire', 'signature', 'sign', 'x-signature', 'x-expires',
  ];

  const urlTools = {
    origin: currentOrigin,
    originOf: originOfAddress,
    absolute: absoluteUrl,
    join: function (base, path) {
      const left = String(base || '').replace(/\/+$/, '');
      const right = String(path == null ? '' : path).replace(/^\/+/, '');
      if (!left) return right;
      if (!right) return left;
      return left + '/' + right;
    },
    query: function (params) {
      const encoded = queryString(params);
      return encoded ? '?' + encoded : '';
    },
    cleanQuery: stripQuery,
    validHost: validHost,
  };

  const textTools = {
    clean: collapseTextValue,
    str: function (value) {
      return typeof value === 'string' && value.trim() ? value.trim() : null;
    },
    int: function (value, fallback) {
      const parsed = parseInt(String(value == null ? '' : value).replace(/[^0-9-]/g, ''), 10);
      return Number.isFinite(parsed) ? parsed : (Number.isFinite(fallback) ? fallback : 0);
    },
  };

  const coverTools = {
    clean: function (address, extraKeys) {
      const absolute = absoluteUrl(address);
      if (!absolute) return '';
      return stripQuery(absolute, COVER_QUERY_KEYS.concat(extraKeys || []));
    },
  };

  const pagingTools = {
    pageOf: function (cursor, fallback) {
      const parsed = parseInt(String(cursor == null ? '' : cursor), 10);
      return Number.isFinite(parsed) && parsed > 0 ? parsed : (fallback || 1);
    },
    nextPage: function (page) {
      return Math.max(1, Number(page) || 1) + 1;
    },
  };

  const errorTools = {
    http: function (status) {
      return new PluginError('UPSTREAM_ERROR', '页面暂时不可用（HTTP ' + status + '）');
    },
  };

  const hg = {
    PluginError: PluginError,
    codec: codec,
    crypto: crypto,
    log: pluginLog,
    url: urlTools,
    text: textTools,
    cover: coverTools,
    paging: pagingTools,
    errors: errorTools,
    storage: {
      get: function (key) {
        return Promise.resolve(storeGet(key)).then(function (value) {
          return value === null ? undefined : value;
        });
      },
      set: function (key, value, options) {
        return Promise.resolve().then(function () {
          storeSet(key, value, options && options.ttlSec);
        });
      },
      remove: function (key) {
        return Promise.resolve().then(function () {
          storeRemove(key);
        });
      },
      delete: function (key) {
        return Promise.resolve().then(function () {
          storeRemove(key);
        });
      },
      keys: function (prefix) {
        const base = 'hghub.' + String(prefix === undefined ? '' : prefix);
        const keys = host.cacheKeys(base) || [];
        const out = [];
        for (let index = 0; index < keys.length; index++) {
          out.push(String(keys[index]).slice('hghub.'.length));
        }
        return out;
      },
      clear: function () {
        return Promise.resolve().then(function () {
          host.cacheClear();
        });
      },
    },
    http: http,
    html: html,
    endpoint: {},
  };
  Object.defineProperty(hg.endpoint, 'current', {
    get: function () {
      return state.endpoint;
    },
  });

  /* ---------- 能力映射 ---------- */

  function itemsOf(result) {
    const list = result && Array.isArray(result.items) ? result.items : [];
    return {
      items: list.map(dramaOf).filter(function (drama) {
        return drama.sourceId !== '';
      }),
      hasMore:
        result && result.next !== undefined && result.next !== null && result.next !== '',
    };
  }

  function categoryOf(card) {
    const raw = String((card && (card.type || card.category)) || '').trim();
    if (!raw) return '';
    const labels = {
      movie: '电影',
      film: '电影',
      series: '电视剧',
      tv: '电视剧',
      variety: '综艺',
      anime: '动漫',
      animation: '动漫',
      documentary: '纪录片',
      other: '',
    };
    const key = raw.toLowerCase();
    return Object.prototype.hasOwnProperty.call(labels, key) ? labels[key] : raw;
  }

  function dramaOf(card) {
    const sourceId = card && card.id !== undefined && card.id !== null ? String(card.id) : '';
    const title = String((card && (card.title || card.name)) || sourceId);
    const drama = {
      id: host.dramaId(sourceId),
      source: host.source,
      sourceId: sourceId,
      title: title,
      name: title,
      desc: String((card && (card.description || card.desc)) || ''),
      category: categoryOf(card),
      cover: coverUrl(card),
      totalEpisode:
        Number(card && (card.episodes || card.episodeCount || card.totalEpisode)) || 0,
    };
    return drama;
  }

  function coverUrl(card) {
    const cover = card && card.cover;
    if (!cover) return '';
    if (typeof cover === 'string') return coverTools.clean(cover);
    // 带 transform 的封面仍交给 guoapp：core 的封面链路会按内置规则解密
    return typeof cover.url === 'string' ? coverTools.clean(cover.url) : '';
  }

  function cursorFor(key, page) {
    const number = Number(page);
    if (!(number > 1)) return undefined;
    return state.cursors[key + '#' + number];
  }

  function rememberCursor(key, page, next) {
    const number = Number(page);
    if (!(number >= 1)) return;
    if (next === undefined || next === null || next === '') {
      delete state.cursors[key + '#' + (number + 1)];
      return;
    }
    state.cursors[key + '#' + (number + 1)] = next;
  }

  async function categories() {
    const caps = plugin();
    if (!caps.catalog || typeof caps.catalog.getCategories !== 'function') return [];
    const list = await caps.catalog.getCategories({}, context);
    log('categories=' + (Array.isArray(list) ? list.length : 0));
    return (Array.isArray(list) ? list : [])
      .map(function (entry) {
        return {
          id: String((entry && entry.id) !== undefined ? entry.id : ''),
          name: String((entry && (entry.label || entry.name || entry.id)) || ''),
        };
      })
      .filter(function (entry) {
        return entry.id !== '';
      });
  }

  async function validCategory(category) {
    const value = String(category == null ? '' : category);
    if (!value) return true;
    try {
      const caps = plugin();
      if (!caps.catalog || typeof caps.catalog.getCategories !== 'function') {
        return true;
      }
      const list = await caps.catalog.getCategories({}, context);
      return (Array.isArray(list) ? list : []).some(function (item) {
        return String(item && item.id) === value;
      });
    } catch (error) {
      return false;
    }
  }

  async function defaultCategoryId(caps) {
    try {
      if (!state.categories) {
        state.categories =
          caps.catalog && typeof caps.catalog.getCategories === 'function'
            ? await caps.catalog.getCategories({}, context)
            : [];
      }
      const list = Array.isArray(state.categories) ? state.categories : [];
      for (let index = 0; index < list.length; index++) {
        if (String(list[index] && list[index].id) === 'all') return 'all';
      }
      return list.length ? String(list[0] && list[0].id) : '';
    } catch (error) {
      return '';
    }
  }

  async function catalogPage(page, category) {
    await ensureEndpoint();
    const caps = plugin();
    if (!caps.catalog || typeof caps.catalog.list !== 'function') {
      if (caps.home && typeof caps.home.getSections === 'function' && Number(page) <= 1) {
        const data = await caps.home.getSections({}, context);
        const sections = data && Array.isArray(data.items) ? data.items : [];
        const cards = [];
        for (let index = 0; index < sections.length; index++) {
          const list = sections[index] && Array.isArray(sections[index].items) ? sections[index].items : [];
          for (let cursor = 0; cursor < list.length; cursor++) cards.push(list[cursor]);
        }
        log('home items=' + cards.length);
        return itemsOf({ items: cards });
      }
      return { items: [], hasMore: false };
    }
    const raw = String(category || '');
    const key = 'catalog:' + raw;
    const list = function (id) {
      return caps.catalog.list({ categoryId: id, cursor: cursorFor(key, page) }, context);
    };
    let result;
    if (raw === '' && state.emptyFallback) {
      result = await list(state.emptyFallback);
    } else {
      try {
        result = await list(raw);
      } catch (error) {
        if (raw !== '' || !error || error.code !== 'INVALID_ARGUMENT') throw error;
        const fallback = await defaultCategoryId(caps);
        if (!fallback) throw error;
        state.emptyFallback = fallback;
        result = await list(fallback);
      }
    }
    rememberCursor(key, page, result && result.next);
    log(
      'catalog ' + String(category || '') + ' items=' +
        String(result && result.items ? result.items.length : 0) +
        ' next=' + String(result && result.next != null ? '1' : '0'),
    );
    return itemsOf(result);
  }

  async function search(page, query) {
    await ensureEndpoint();
    const text = String(query || '').trim();
    if (!text) return { items: [], hasMore: false };
    const caps = plugin();
    if (!caps.search || typeof caps.search.search !== 'function') {
      return { items: [], hasMore: false };
    }
    const key = 'search:' + text;
    const result = await caps.search.search(
      { query: text, cursor: cursorFor(key, page) },
      context,
    );
    rememberCursor(key, page, result && result.next);
    log(
      'search items=' + String(result && result.items ? result.items.length : 0) +
        ' next=' + String(result && result.next != null ? '1' : '0'),
    );
    return itemsOf(result);
  }

  async function detail(sourceId) {
    await ensureEndpoint();
    const caps = plugin();
    if (!caps.media || typeof caps.media.getDetail !== 'function') {
      throw new Error('HGhub 插件不支持详情');
    }
    const data = await caps.media.getDetail({ id: String(sourceId) }, context);
    const playlists =
      data && Array.isArray(data.playlists) && data.playlists.length
        ? data.playlists
        : [{ id: 'main', episodes: Array.isArray(data && data.episodes) ? data.episodes : [] }];
    const chapters = [];
    for (let p = 0; p < playlists.length; p++) {
      const episodes = playlists[p] && Array.isArray(playlists[p].episodes) ? playlists[p].episodes : [];
      for (let index = 0; index < episodes.length; index++) {
        const episode = episodes[index] || {};
        const number =
          Number(episode.episodeNumber || episode.index) > 0
            ? Number(episode.episodeNumber || episode.index)
            : index + 1;
        const baseKey = String(episode.id !== undefined ? episode.id : number);
        const key = playlists[p] && playlists[p].id !== undefined
          ? String(playlists[p].id) + '::' + baseKey
          : baseKey;
        chapters.push({
          id: host.chapterId(String(sourceId), key),
          source: host.source,
          title: String(episode.title || episode.label || '第 ' + number + ' 集'),
          currentEpisode: number,
          videoUrl: key,
        });
      }
    }
    const drama = dramaOf(data);
    drama.desc = String((data && (data.description || data.desc)) || drama.desc);
    drama.cover = coverUrl(data) || drama.cover;
    drama.totalEpisode = chapters.length || drama.totalEpisode;
    log('detail chapters=' + chapters.length);
    return { drama: drama, chapters: chapters };
  }

  async function resolveMedia(task) {
    await ensureEndpoint();
    const caps = plugin();
    const chapter = (task && task.chapter) || {};
    const dramaId = String((task && task.dramaId) || '');
    const separator = dramaId.indexOf(':');
    const sourceId = separator >= 0 ? dramaId.slice(separator + 1) : dramaId;
    let episodeId = String(chapter.videoUrl || '');
    if (!episodeId && chapter.id) {
      const index = String(chapter.id).lastIndexOf(':');
      episodeId = index >= 0 ? String(chapter.id).slice(index + 1) : String(chapter.id);
    }
    let playlistId = '';
    const split = episodeId.indexOf('::');
    if (split >= 0) {
      playlistId = episodeId.slice(0, split);
      episodeId = episodeId.slice(split + 2);
    }
    if (caps.media && typeof caps.media.resolvePlayback === 'function') {
      const params = { mediaId: sourceId, episodeId: episodeId, codecs: ['h264', 'hevc'] };
      if (playlistId) params.playlistId = playlistId;
      const result = await caps.media.resolvePlayback(params, context);
      const streams = (result && result.streams) || [];
      for (let index = 0; index < streams.length; index++) {
        const stream = streams[index];
        if (!stream || typeof stream.url !== 'string' || !stream.url) continue;
        const headers = stream.headers || {};
        const referer = headers.Referer || headers.referer || '';
        const userAgent = headers['User-Agent'] || headers['user-agent'] || '';
        const streamUrl = absoluteUrl(stream.url);
        log('playback stream ' + (stream.codec || '') + ' ' + hostOf(streamUrl));
        const media = { url: streamUrl };
        if (referer) media.referer = referer;
        if (referer || userAgent) {
          media.credentials = { referer: referer, userAgent: userAgent };
        }
        return media;
      }
    }
    if (/^https?:\/\//i.test(episodeId)) {
      log('playback direct ' + hostOf(episodeId));
      return { url: episodeId };
    }
    log('playback failed episode=' + episodeId);
    throw new Error('插件没有返回可播放地址');
  }

  return {
    categories: categories,
    validCategory: validCategory,
    catalogPage: catalogPage,
    search: search,
    detail: detail,
    resolveMedia: resolveMedia,
  };
}
