import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import vm from 'node:vm';
import { fileURLToPath } from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..', '..');
const source = fs.readFileSync(path.join(root, 'native', 'core', 'hghub_adapter.js'), 'utf8');
const context = { console, URL, URLSearchParams };
vm.createContext(context);
const adapterFactory = vm.runInNewContext(`${source}\n;__guoappHgHub`, context);

const cache = new Map();
const calls = [];
let failFirstList = false;
let captured = null;

const host = {
  source: 'hghub-test',
  log: () => {},
  cacheGet: (key) => (cache.has(key) ? cache.get(key) : null),
  cacheSet: (key, value) => {
    if (value === null || value === undefined) cache.delete(key);
    else cache.set(key, value);
  },
  cacheKeys: () => [...cache.keys()],
  cacheClear: () => cache.clear(),
  fetch: (request) => {
    const url = String(request.url);
    calls.push(url);
    if (url.includes('a.example.com/list')) {
      if (failFirstList) {
        failFirstList = false;
        return { status: 500, url, headers: {}, body: 'error' };
      }
      return {
        status: 200,
        url,
        headers: {},
        body: JSON.stringify({ items: [{ id: 1, title: '作品', cover: '/c.jpg?auth_key=1' }], next: null }),
      };
    }
    if (url.includes('main.example.com/list')) {
      return {
        status: 200,
        url,
        headers: {},
        body: JSON.stringify({ items: [{ id: 2, title: '主站', cover: '/m.jpg' }], next: null }),
      };
    }
    if (url.includes('a.example.com/api/videos')) return { status: 200, url, headers: {}, body: '{}' };
    if (url.includes('dead.example.com/api/videos')) return { status: 404, url, headers: {}, body: '' };
    return { status: 200, url, headers: {}, body: '{}' };
  },
  parseHtml: () => ({ tag: '#document', children: [] }),
  dramaId: (id) => `hghub-test:${id}`,
  requestHost: () => true,
  preferredSite: () => '',
  rememberSite: () => {},
  aborted: () => false,
};

const meta = {
  id: 'hghub-test',
  name: '测试',
  version: '1.0.0',
  baseUrl: 'https://main.example.com',
  defaultHeaders: {},
  linkDomains: [],
};

const module = adapterFactory(host, meta, (hg) => {
  captured = hg;
  return {
    endpoints: {
      candidates: () => ({
        fixed: [{ id: 'main', label: '主站', url: 'https://main.example.com' }],
        hosts: ['https://a.example.com', 'https://dead.example.com'],
        probe: { path: '/api/videos', query: { page: 1, size: 1 } },
      }),
    },
    catalog: {
      getCategories: () => [{ id: 'all', label: '全部' }],
      list: async () => {
        const response = await hg.http.fetch({
          url: `${hg.endpoint.current.url}/list`,
          responseType: 'json',
        });
        return response.data;
      },
    },
  };
});

await module.categories();
assert.ok(captured, 'factory 应收到 hg');
assert.equal(captured.url.validHost('a.example.com'), true);
assert.equal(captured.url.validHost('localhost'), false);
assert.equal(captured.url.validHost('192.168.1.10'), false);
assert.equal(captured.url.validHost('bad_host'), false);
assert.equal(captured.url.originOf('https://A.Example.com/x'), 'https://a.example.com');
assert.equal(captured.url.join('https://a.example.com/', '/x'), 'https://a.example.com/x');
assert.equal(captured.url.query({ a: 1, b: 'x y' }), '?a=1&b=x%20y');
assert.equal(
  captured.url.cleanQuery('https://a.example.com/x?auth_key=1&keep=2', ['auth_key']),
  'https://a.example.com/x?keep=2',
);
assert.equal(captured.text.clean('  a\n b  '), 'a b');
assert.equal(captured.text.str('  '), null);
assert.equal(captured.text.str(' x '), 'x');
assert.equal(captured.text.int('12px'), 12);
assert.equal(captured.text.int('', 7), 7);
assert.equal(
  captured.cover.clean('https://a.example.com/c.jpg?auth_key=1&x=2'),
  'https://a.example.com/c.jpg?x=2',
);
assert.equal(captured.cover.clean('/c.jpg?auth_key=1'), 'https://main.example.com/c.jpg');
assert.equal(captured.paging.pageOf('3'), 3);
assert.equal(captured.paging.pageOf('0', 5), 5);
assert.equal(captured.paging.nextPage(3), 4);

const first = await module.catalogPage(1, 'all');
assert.equal(first.items.length, 1);
assert.equal(first.items[0].cover, 'https://a.example.com/c.jpg');
assert.equal(captured.endpoint.current.url, 'https://a.example.com');
assert.ok(calls.some((url) => url.includes('a.example.com/api/videos')));
assert.ok(calls.some((url) => url.includes('dead.example.com/api/videos')));

const probeCalls = calls.filter((url) => url.includes('/api/videos')).length;
assert.ok(probeCalls >= 2);
await module.catalogPage(2, 'all');
assert.equal(
  calls.filter((url) => url.includes('/api/videos')).length,
  probeCalls,
  '第二次加载应使用线路缓存，不再探测',
);

failFirstList = true;
const rotated = await module.catalogPage(3, 'all');
assert.equal(rotated.items.length, 1);
assert.equal(captured.endpoint.current.url, 'https://main.example.com');
assert.equal(rotated.items[0].cover, 'https://main.example.com/m.jpg');

console.log('hghub adapter tests passed');
