package core

import (
	"strings"
	"testing"
)

func TestParseForkRelease(t *testing.T) {
	raw := `{
  "tag_name": "app-v2.0.7-123",
  "html_url": "https://github.com/yegetables/guoapp/releases/tag/app-v2.0.7-123",
  "draft": false,
  "prerelease": false,
  "assets": [
    {"name": "guoapp-2.0.7+123-arm64-v8a.apk", "browser_download_url": "https://github.com/yegetables/guoapp/releases/download/app-v2.0.7-123/guoapp-2.0.7+123-arm64-v8a.apk"}
  ]
}`
	update, err := parseForkRelease([]byte(raw), "android", "arm64", false)
	if err != nil {
		t.Fatal(err)
	}
	if !update.Available || update.Version != "2.0.7+123" {
		t.Fatalf("update = %+v", update)
	}
	if !strings.HasSuffix(update.DownloadURL, "guoapp-2.0.7+123-arm64-v8a.apk") {
		t.Fatalf("download = %q", update.DownloadURL)
	}
}

func TestParseForkReleasePrerelease(t *testing.T) {
	raw := `{"tag_name":"app-v2.0.7-124","html_url":"https://github.com/yegetables/guoapp/releases/tag/app-v2.0.7-124","prerelease":true,"assets":[]}`
	update, err := parseForkRelease([]byte(raw), "android", "arm64", false)
	if err != nil || update.Version != "" {
		t.Fatalf("update = %+v err = %v", update, err)
	}
}

func TestParseForkReleaseRejectsOtherRepo(t *testing.T) {
	raw := `{"tag_name":"app-v2.0.7-123","html_url":"https://github.com/other/repo/releases/tag/app-v2.0.7-123","assets":[]}`
	if _, err := parseForkRelease([]byte(raw), "android", "arm64", false); err == nil {
		t.Fatal("应拒绝其他仓库的发布页")
	}
}

func TestForkTagVersion(t *testing.T) {
	if version, ok := forkTagVersion("app-v2.0.7-123"); !ok || version != "2.0.7+123" {
		t.Fatalf("version = %q ok = %v", version, ok)
	}
	if _, ok := forkTagVersion("v2.0.7"); ok {
		t.Fatal("非 fork tag 不应解析成功")
	}
}
