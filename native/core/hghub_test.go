package core

import (
	"context"
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func TestHgHubModuleIDAndHosts(t *testing.T) {
	if got := hgHubModuleID("hghub.huangguo", ""); got != "hghub-huangguo" {
		t.Fatalf("module id = %q", got)
	}
	if got := hgHubModuleID("", "4k-av"); got != "hghub-4k-av" {
		t.Fatalf("module id from name = %q", got)
	}
	hosts, suffixes := hgHubHosts(
		`const SITE = "https://c.xpgtv.net"; const IMG = "http://pic.example.com/a.jpg";`,
		[]string{"xpgcom.com", "*.example.org"},
	)
	joined := strings.Join(hosts, ",")
	for _, want := range []string{"xpgcom.com", "example.org", "c.xpgtv.net", "pic.example.com"} {
		if !strings.Contains(joined, want) {
			t.Fatalf("hosts %v 缺少 %s", hosts, want)
		}
	}
	if strings.Join(suffixes, ",") != ".xpgcom.com,.example.org" {
		t.Fatalf("suffixes = %v", suffixes)
	}
}

const hgTestPlugin = `
export const meta = {
  id: 'hghub.test',
  name: '测试源',
  version: '1.0.0',
  protocol: 1,
  kind: 'source',
  linkDomains: ['api.example.com'],
  defaultHeaders: { 'User-Agent': 'HG-Test' },
};

export default function (hg) {
  async function hops(value, count) {
    let current = value;
    for (let index = 0; index < count; index++) current = await Promise.resolve(current);
    return current;
  }
  function check(res, label) {
    if (!res.ok) throw new Error(label + ' HTTP ' + res.status);
    return res.data;
  }
  return {
    endpoints: { list() { return [{ id: 'main', url: 'https://api.example.com' }]; } },
    catalog: {
      async getCategories() { return [{ id: 'movie', label: '电影' }]; },
      async list(params, ctx) {
        const data = await hops(check(await hg.http.fetch({
          url: 'https://api.example.com/list',
          method: 'POST',
          body: { json: { page: params.cursor || '1' } },
          responseType: 'json',
        }), '列表'), 16);
        return {
          items: data.items.map(function (row) {
            return { id: row.id, title: row.name, cover: { url: row.pic, transform: { type: 'aes-cbc' } } };
          }),
          next: data.next,
        };
      },
    },
    search: {
      async search(params) {
        const html = (await hg.http.fetch({ url: 'https://api.example.com/html' }).catch(error => { throw error; })).data;
        const doc = hg.html.parse(html);
        const page = doc.first('#nav .page');
        const rows = doc.select('li.item');
        const first = rows[0];
        const parentTag = first && first.parent() ? first.parent().tag : '';
        const inner = first ? first.html() : '';
        const own = first && first.first('a') ? first.first('a').ownText() : '';
        const inlineScripts = doc.select('script:not([src])').length;
        const u = new URL('/a/b?x=1', 'https://api.example.com');
        const globals =
          u.pathname + '|' + u.searchParams.get('x') + '|' +
          (atob(btoa('hi')) === 'hi' ? 'b64' : 'no') + '|' +
          (crypto.randomUUID().length === 36 ? 'uuid' : 'no');
        return {
          items: rows.map(function (row) {
            const link = row.first('a');
            return {
              id: link.attr('data-id'),
              title:
                link.text() + '|' + parentTag + '|' +
                (inner.indexOf('<a') === 0 ? 'inner' : 'no') + '|' +
                inlineScripts + '|' + own + '|' + globals,
              note: page ? page.text() : '',
            };
          }),
          next: null,
        };
      },
    },
    media: {
      async getDetail(params) {
        return {
          id: params.id,
          title: '详情 ' + params.id,
          playlists: [
            { id: 'main', episodes: [
              { id: 'e1', title: '第一集', episodeNumber: 1 },
              { id: 'e2', title: '第二集', episodeNumber: 2 },
            ] },
          ],
        };
      },
      async resolvePlayback(params) {
        return { streams: [{ url: 'https://api.example.com/' + params.episodeId + '.m3u8', headers: { Referer: 'https://api.example.com/' } }] };
      },
    },
  };
};
`

type hgTestHost struct {
	Host
	requests []HTTPRequest
	states   map[string][]byte
}

func (host *hgTestHost) Retries() int  { return 1 }
func (host *hgTestHost) MaxPages() int { return 50 }

func (host *hgTestHost) RequestModuleHost(string, string) bool { return true }

func (host *hgTestHost) RememberModuleSite(string, string) error { return nil }

func (host *hgTestHost) AllowsDynamicHost(string, string) bool { return true }

func (host *hgTestHost) Fetch(_ context.Context, request HTTPRequest) (HTTPResponse, error) {
	host.requests = append(host.requests, request)
	body := ""
	switch {
	case strings.HasSuffix(request.URL, "/list"):
		var payload struct {
			Page string `json:"page"`
		}
		_ = json.Unmarshal(request.Body, &payload)
		next := ""
		if payload.Page == "1" {
			next = "2"
		}
		body = `{"items":[{"id":"v1","name":"作品一","pic":"https://pic.example.com/1.jpg"}],"next":"` + next + `"}`
	case strings.HasSuffix(request.URL, "/html"):
		body = `<html><body><div id="nav"><span class="page">1/9</span></div>
<ul><li class="item"><a data-id="a1" href="/a1">标题一</a></li>
<li class="item"><a data-id="a2" href="/a2">标题二</a></li></ul>
<script>var a = 1;</script><script src="/x.js"></script></body></html>`
	default:
		body = `{}`
	}
	return HTTPResponse{Status: 200, Body: []byte(body)}, nil
}

func (host *hgTestHost) LoadState(name string) ([]byte, error) { return host.states[name], nil }

func (host *hgTestHost) SaveState(name string, data []byte) error {
	if host.states == nil {
		host.states = map[string][]byte{}
	}
	host.states[name] = data
	return nil
}

func (host *hgTestHost) PreferredSite(string) string { return "" }

func (host *hgTestHost) RememberSite(string, string) {}

func (host *hgTestHost) PrepareWebMedia(_ context.Context, media ProviderMedia, _ string) (ProviderMedia, error) {
	return media, nil
}

func (host *hgTestHost) FinishMedia(_ context.Context, media ProviderMedia, _ string) (ProviderMedia, error) {
	return media, nil
}

func TestUpgradeHgHubSource(t *testing.T) {
	engine := &nativeEngine{
		downloader:     &Downloader{cfg: Config{dataDir: t.TempDir()}, providerHosts: map[string]string{}},
		directory:      t.TempDir(),
		cacheDirectory: t.TempDir(),
	}
	info, err := engine.convertHgHub(hgTestPlugin)
	if err != nil {
		t.Fatalf("convert: %v", err)
	}
	if _, err := engine.installModule(info.Token); err != nil {
		t.Fatalf("install: %v", err)
	}
	sourcePath := filepath.Join(engine.hgHubSourceDirectory(), info.ID+".js")
	if _, err := os.Stat(sourcePath); err != nil {
		t.Fatalf("插件源码未保存: %v", err)
	}
	mainPath := filepath.Join(engine.downloader.moduleRoot(), info.ID, moduleEntry)
	if err := os.WriteFile(mainPath, []byte("// stale"), 0o600); err != nil {
		t.Fatal(err)
	}
	versionPath := filepath.Join(engine.hgHubSourceDirectory(), info.ID+".version")
	if err := os.WriteFile(versionPath, []byte("0"), 0o600); err != nil {
		t.Fatal(err)
	}
	engine.upgradeHgHubModules()
	body, err := os.ReadFile(mainPath)
	if err != nil {
		t.Fatal(err)
	}
	if !strings.Contains(string(body), "__guoappHgHub") {
		t.Fatal("模块未按新适配层重新生成")
	}
	version, err := os.ReadFile(versionPath)
	if err != nil || strings.TrimSpace(string(version)) != hgHubAdapterVersion {
		t.Fatalf("适配层版本未更新: %q, %v", version, err)
	}
}

func TestConvertHgHubFingerprintAndHelpers(t *testing.T) {
	source := `
export const meta = {
  id: 'hghub.helper',
  name: '助手',
  version: '1.0.0',
  protocol: 1,
  kind: 'source',
  linkDomains: ['helper.example.com'],
};
export default function (hg) {
  const clean = hg.text.clean;
  const absolute = hg.url.absolute;
  const cover = hg.cover.clean;
  const pageOf = hg.paging.pageOf;
  const httpError = hg.errors.http;
  return {
    catalog: {
      getCategories() { return []; },
      async list() { return { items: [], next: null }; },
    },
  };
};
`
	engine := &nativeEngine{
		downloader:     &Downloader{cfg: Config{dataDir: t.TempDir()}, providerHosts: map[string]string{}},
		cacheDirectory: t.TempDir(),
	}
	manifestOf := func(text string) ModuleManifest {
		info, err := engine.convertHgHub(text)
		if err != nil {
			t.Fatalf("convert: %v", err)
		}
		raw, err := os.ReadFile(filepath.Join(engine.cacheDirectory, modulePackageFolder, info.Token+".zip"))
		if err != nil {
			t.Fatal(err)
		}
		manifest, _, err := modulePackageFiles(raw)
		if err != nil {
			t.Fatal(err)
		}
		var parsed ModuleManifest
		if err := json.Unmarshal(manifest, &parsed); err != nil {
			t.Fatal(err)
		}
		return parsed
	}
	if manifest := manifestOf(source); !manifest.BrowserFingerprint {
		t.Fatal("HGHub 默认应启用浏览器指纹")
	}
	if manifest := manifestOf(source); !manifest.AllowEmptyCatalog {
		t.Fatal("HGHub 默认应允许空分类")
	}
	disabled := strings.Replace(source, "linkDomains:", "browserFingerprint: false,\n  linkDomains:", 1)
	if manifest := manifestOf(disabled); manifest.BrowserFingerprint {
		t.Fatal("显式关闭后不应启用浏览器指纹")
	}
	emptyDisabled := strings.Replace(source, "linkDomains:", "allowEmptyCatalog: false,\n  linkDomains:", 1)
	if manifest := manifestOf(emptyDisabled); manifest.AllowEmptyCatalog {
		t.Fatal("显式关闭后不应允许空分类")
	}
}

func TestFirstURLOrigin(t *testing.T) {
	cases := map[string]string{
		"": "",
		"const SITE = 'https://a.example.com/x'; const NEXT = 'http://b.example.com';": "https://a.example.com",
		"Referer: 'https://4kmp.com/'": "https://4kmp.com",
		"no url here":                  "",
	}
	for source, want := range cases {
		if got := firstURLOrigin(source); got != want {
			t.Fatalf("firstURLOrigin(%q) = %q, want %q", source, got, want)
		}
	}
}

func TestConvertHgHubEndToEnd(t *testing.T) {
	engine := &nativeEngine{
		downloader:     &Downloader{cfg: Config{dataDir: t.TempDir()}},
		cacheDirectory: t.TempDir(),
	}
	info, err := engine.convertHgHub(hgTestPlugin)
	if err != nil {
		t.Fatalf("convert: %v", err)
	}
	if info.ID != "hghub-test" || info.Version != "1.0.0" {
		t.Fatalf("info = %+v", info)
	}
	raw, err := os.ReadFile(filepath.Join(engine.cacheDirectory, modulePackageFolder, info.Token+".zip"))
	if err != nil {
		t.Fatal(err)
	}
	manifest, code, err := modulePackageFiles(raw)
	if err != nil {
		t.Fatal(err)
	}
	module, err := parseModule(manifest, code)
	if err != nil {
		t.Fatalf("parseModule: %v", err)
	}
	if got := strings.Join(module.manifest.Hosts, ","); got != "api.example.com" {
		t.Fatalf("hosts = %q", got)
	}
	if module.manifest.BaseURL != "https://api.example.com" {
		t.Fatalf("baseUrl = %q", module.manifest.BaseURL)
	}
	host := &hgTestHost{}
	provider := module.provider(host)
	ctx := context.Background()

	categories, err := provider.Categories(ctx, false)
	if err != nil || len(categories) != 1 || categories[0].Name != "电影" {
		t.Fatalf("categories = %v, %v", categories, err)
	}

	if !module.validCategory("movie") {
		t.Fatal("validCategory 应接受已知分类")
	}
	if module.validCategory("bogus") {
		t.Fatal("validCategory 应拒绝未知分类")
	}

	items, more, err := provider.CatalogPage(ctx, 1, "movie")
	if err != nil || len(items) != 1 || items[0].Title != "作品一" || !more {
		t.Fatalf("catalog = %+v, %v, %v", items, more, err)
	}
	if items[0].Cover != "https://pic.example.com/1.jpg" {
		t.Fatalf("封面地址应保留，得到 %q", items[0].Cover)
	}
	if len(host.requests) == 0 || !strings.Contains(string(host.requests[0].Body), `"page":"1"`) {
		t.Fatalf("请求体 = %s", host.requests[0].Body)
	}
	if host.requests[0].Header["User-Agent"] != "HG-Test" {
		t.Fatalf("默认请求头未生效: %v", host.requests[0].Header)
	}
	if host.requests[0].Header["Content-Type"] != "application/json" {
		t.Fatalf("json 请求体未设置 Content-Type: %v", host.requests[0].Header)
	}

	_, _, err = provider.CatalogPage(ctx, 2, "movie")
	if err != nil {
		t.Fatal(err)
	}
	if !strings.Contains(string(host.requests[len(host.requests)-1].Body), `"page":"2"`) {
		t.Fatalf("第二页游标 = %s", host.requests[len(host.requests)-1].Body)
	}

	searcher, ok := providerAs[Searcher](provider)
	if !ok {
		t.Fatal("缺少搜索能力")
	}
	found, _, err := searcher.Search(ctx, 1, "标题")
	if err != nil || len(found) != 2 {
		t.Fatalf("search = %+v, %v", found, err)
	}
	if found[0].Title != "标题一|ul|inner|1|标题一|/a/b|1|b64|uuid" || found[0].SourceID != "a1" {
		t.Fatalf("search first = %+v", found[0])
	}

	drama, chapters, err := provider.Detail(ctx, "v1")
	if err != nil || len(chapters) != 2 || chapters[0].VideoURL != "main::e1" {
		t.Fatalf("detail = %+v, %v", chapters, err)
	}
	if drama.Title != "详情 v1" || fmt.Sprint(drama.TotalEpisode) != "2" {
		t.Fatalf("drama = %+v", drama)
	}

	media, err := provider.ResolveMedia(ctx, Task{
		DramaID: hostDramaID(module.manifest.ID, "v1"),
		Chapter: Chapter{VideoURL: chapters[0].VideoURL},
	})
	if err != nil || media.URL != "https://api.example.com/e1.m3u8" {
		t.Fatalf("media = %+v, %v", media, err)
	}
	if media.Credentials == nil || media.Credentials.Referer != "https://api.example.com/" {
		t.Fatalf("media credentials = %+v", media.Credentials)
	}
}

func hostDramaID(source, sourceID string) string { return ProviderDramaID(source, sourceID) }

func TestConvertHgHubRejectsUnsupported(t *testing.T) {
	engine := &nativeEngine{downloader: &Downloader{cfg: Config{dataDir: t.TempDir()}}, cacheDirectory: t.TempDir()}
	cases := map[string]string{
		"import":   `import x from "y"; export const meta = {}; export default function(){}`,
		"empty":    `const x = 1;`,
		"protocol": `export const meta = {id:"a",name:"a",version:"1.0.0",protocol:2,kind:"source"}; export default function(){return {};}`,
	}
	for name, source := range cases {
		if _, err := engine.convertHgHub(source); err == nil {
			t.Fatalf("%s 应当被拒绝", name)
		}
	}
}
