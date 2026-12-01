/*
 * HGhub（HPP 1.0）插件兼容层。
 *
 * 由 convertHgHub 注入到生成的 guoapp 模块里：把插件的 `hg` 宿主 API 映射到
 * guoapp 的 host，并把 HPP 的 capabilities 转成 guoapp 的模块导出。
 */

function __guoappHgHub(host, meta, factory) {
  const state = { instance: null, endpoint: null, cursors: {} };
  const context = { requestId: 'guoapp', deadline: null, signal: null };

  function plugin() {
    if (state.instance === null) state.instance = factory(hg);
    return state.instance;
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

  function hostOf(address) {
    const match = /^[a-z]+:\/\/([^\/:?#]+)/i.exec(String(address || ''));
    return match ? match[1] : '';
  }

  async function ensureEndpoint() {
    if (state.endpoint !== null) return;
    const site = preferredSite();
    if (site) {
      state.endpoint = { id: 'preferred', label: '当前线路', url: site };
      return;
    }
    const caps = plugin();
    if (!caps || !caps.endpoints || typeof caps.endpoints.list !== 'function') return;
    try {
      const list = await caps.endpoints.list({}, context);
      if (!Array.isArray(list) || !list.length) return;
      const entry = list[0];
      if (!entry || typeof entry.url !== 'string' || !entry.url) return;
      let allowed = false;
      try {
        allowed = host.requestHost(hostOf(entry.url));
      } catch (error) {
        allowed = false;
      }
      if (!allowed) return;
      state.endpoint = entry;
      try {
        host.rememberSite(entry.url);
      } catch (error) {
        /* 记录失败不影响本次使用 */
      }
    } catch (error) {
      /* 拿不到线路时交给插件自己的兜底地址 */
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

  const crypto = {
    digest: function (algorithm, data) {
      return host.digest(String(algorithm), data);
    },
    randomUUID: randomUUID,
  };

  /* ---------- HTML（把 host.parseHtml 的树包成 first/select/text/attr） ---------- */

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

  function parseCompound(text) {
    const compound = { tag: '', id: '', classes: [], attrs: [] };
    let index = 0;
    const readName = (start, stop) => {
      let end = start;
      while (end < text.length && stop.indexOf(text[end]) < 0 && text[end] !== '[') {
        end += 1;
      }
      return text.slice(start, end);
    };
    if (index < text.length && /[A-Za-z0-9_-]/.test(text[index])) {
      compound.tag = readName(index, '.#[').toLowerCase();
      index += compound.tag.length;
    }
    while (index < text.length) {
      const marker = text[index];
      if (marker === '#') {
        const name = readName(index + 1, '.#[');
        compound.id = name;
        index += 1 + name.length;
      } else if (marker === '.') {
        const name = readName(index + 1, '.#[');
        compound.classes.push(name);
        index += 1 + name.length;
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
    const wrapper = {
      text: function () {
        return textOf(node);
      },
      attr: function (name) {
        const attrs = node.attrs || {};
        return name in attrs ? attrs[name] : null;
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
    return wrapper;
  }

  const html = {
    parse: function (text) {
      return wrapNode(host.parseHtml(String(text || '')));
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

  function httpFetch(request, attempt) {
    const options = request || {};
    let url = String(options.url || '');
    if (!url) throw new Error('HGhub 插件缺少请求地址');
    const query = queryString(options.query);
    if (query) url += (url.indexOf('?') < 0 ? '?' : '&') + query;
    const hasBody = options.body !== undefined && options.body !== null;
    const response = host.fetch({
      url: url,
      method: String(options.method || (hasBody ? 'POST' : 'GET')),
      headers: headerMap(options.headers),
      body: options.body,
      timeoutMs: Number(options.timeoutMs) > 0 ? Number(options.timeoutMs) : 15000,
      limit: Number(options.limit) > 0 ? Number(options.limit) : 4 * 1024 * 1024,
      anyStatus: true,
      followRedirects: true,
    });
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
      return httpFetch(request, 0);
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

  const hg = {
    PluginError: PluginError,
    codec: codec,
    crypto: crypto,
    storage: {
      get: function (key) {
        return storeGet(key);
      },
      set: function (key, value, options) {
        storeSet(key, value, options && options.ttlSec);
      },
      remove: function (key) {
        storeRemove(key);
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
      category: String((card && card.type) || ''),
      cover: coverUrl(card),
      totalEpisode:
        Number(card && (card.episodes || card.episodeCount || card.totalEpisode)) || 0,
    };
    return drama;
  }

  function coverUrl(card) {
    const cover = card && card.cover;
    if (!cover) return '';
    if (typeof cover === 'string') return cover;
    // 带 transform 的封面仍交给 guoapp：core 的封面链路会按内置规则解密
    return typeof cover.url === 'string' ? cover.url : '';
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
    const list = await caps.catalog.getCategories();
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

  async function catalogPage(page, category) {
    await ensureEndpoint();
    const caps = plugin();
    if (!caps.catalog || typeof caps.catalog.list !== 'function') {
      return { items: [], hasMore: false };
    }
    const key = 'catalog:' + String(category || '');
    const result = await caps.catalog.list(
      { categoryId: String(category || ''), cursor: cursorFor(key, page) },
      context,
    );
    rememberCursor(key, page, result && result.next);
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
        const key = String(episode.id !== undefined ? episode.id : number);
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
    if (caps.media && typeof caps.media.resolvePlayback === 'function') {
      const result = await caps.media.resolvePlayback(
        { mediaId: sourceId, episodeId: episodeId, codecs: ['h264', 'hevc'] },
        context,
      );
      const streams = (result && result.streams) || [];
      for (let index = 0; index < streams.length; index++) {
        const stream = streams[index];
        if (!stream || typeof stream.url !== 'string' || !stream.url) continue;
        const headers = stream.headers || {};
        const referer = headers.Referer || headers.referer || '';
        const userAgent = headers['User-Agent'] || headers['user-agent'] || '';
        const media = { url: stream.url };
        if (referer) media.referer = referer;
        if (referer || userAgent) {
          media.credentials = { referer: referer, userAgent: userAgent };
        }
        return media;
      }
    }
    if (/^https?:\/\//i.test(episodeId)) return { url: episodeId };
    throw new Error('HGhub 插件没有返回可播放地址');
  }

  return {
    categories: categories,
    catalogPage: catalogPage,
    search: search,
    detail: detail,
    resolveMedia: resolveMedia,
  };
}
