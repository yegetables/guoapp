package core

import (
	"context"
	"net/http"
	"net/url"
	"os"
	"path/filepath"
	"testing"
)

func TestBrowserUpgradesModule403WithoutCloudflare(t *testing.T) {
	transport := &browserTransport{}
	request := func(method, source string) *http.Request {
		req, err := http.NewRequest(method, "https://api.example.invalid/x", nil)
		if err != nil {
			t.Fatal(err)
		}
		if source != "" {
			req = req.WithContext(context.WithValue(req.Context(), proxySourceKey{}, source))
		}
		return req
	}
	response := func(status int, header http.Header) *http.Response {
		return &http.Response{StatusCode: status, Header: header}
	}
	if !transport.shouldUpgrade(request(http.MethodGet, "module"), response(403, http.Header{})) {
		t.Fatal("模块 GET 403 应尝试浏览器指纹")
	}
	if !transport.shouldUpgrade(request(http.MethodHead, "module"), response(503, http.Header{})) {
		t.Fatal("模块 HEAD 503 应尝试浏览器指纹")
	}
	if !transport.shouldUpgrade(request(http.MethodGet, "module"), response(451, http.Header{})) {
		t.Fatal("模块 GET 451 应尝试浏览器指纹")
	}
	if transport.shouldUpgrade(request(http.MethodPost, "module"), response(451, http.Header{})) {
		t.Fatal("模块 POST 451 不应自动重试")
	}
	if transport.shouldUpgrade(request(http.MethodPost, "module"), response(403, http.Header{})) {
		t.Fatal("模块 POST 403 不应自动重试")
	}
	cloudflare := http.Header{"Cf-Ray": {"test"}}
	if !transport.shouldUpgrade(request(http.MethodPost, "module"), response(403, cloudflare)) {
		t.Fatal("带 Cloudflare 特征的 POST 403 应重试")
	}
	if transport.shouldUpgrade(request(http.MethodGet, ""), response(403, http.Header{})) {
		t.Fatal("没有模块来源时不应重试")
	}
	if transport.shouldUpgrade(request(http.MethodGet, "module"), response(401, http.Header{})) {
		t.Fatal("401 不应重试")
	}
}

func TestBrowserFingerprintFollowsLoadedModules(t *testing.T) {
	data := t.TempDir()
	directory := filepath.Join(data, moduleDirectory, "fingerprinttest")
	if err := os.MkdirAll(directory, 0o700); err != nil {
		t.Fatal(err)
	}
	manifest := `{"id":"fingerprinttest","name":"指纹测试","version":"1.0.0","runtime":"js","api":1,"adult":false,
"hosts":["fp.example.invalid","www.fp.example.invalid"],"aliases":["www.fp.example.invalid"],
"baseUrl":"https://fp.example.invalid","browserFingerprint":true}`
	if err := os.WriteFile(filepath.Join(directory, moduleManifest), []byte(manifest), 0o600); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(directory, moduleEntry), []byte(`module.exports = {};`), 0o600); err != nil {
		t.Fatal(err)
	}
	engine, err := newNativeEngine(data, t.TempDir(), "")
	if err != nil {
		t.Fatal(err)
	}
	defer Unregister("fingerprinttest")
	transport := engine.downloader.client.Transport.(*browserTransport)
	for _, host := range []string{"fp.example.invalid", "www.fp.example.invalid", "fp.example.invalid:443"} {
		if source := transport.source(&url.URL{Scheme: "https", Host: host}); source != "fingerprinttest" {
			t.Fatalf("%s 未走浏览器指纹，得到 %q", host, source)
		}
	}
	if source := transport.source(&url.URL{Scheme: "https", Host: "other.example.invalid"}); source != "" {
		t.Fatalf("未声明的域名走了浏览器指纹：%q", source)
	}
	Unregister("fingerprinttest")
	if source := transport.source(&url.URL{Scheme: "https", Host: "fp.example.invalid"}); source != "" {
		t.Fatalf("卸载后的模块仍走浏览器指纹：%q", source)
	}
}
