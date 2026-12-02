package core

import "testing"

func TestModuleHostsGlobalAllow(t *testing.T) {
	downloader := &Downloader{cfg: Config{dataDir: t.TempDir()}, providerHosts: map[string]string{}}
	if downloader.RequestModuleHost("hghub-demo", "media.example.com") {
		t.Fatal("默认不应放行清单外域名")
	}
	if err := downloader.SetModuleAllowDynamicGlobal(true); err != nil {
		t.Fatal(err)
	}
	if !downloader.RequestModuleHost("hghub-demo", "media.example.com") {
		t.Fatal("全局允许后应放行")
	}
	if !downloader.AllowsDynamicHost("hghub-other", "cdn.example.com") {
		t.Fatal("全局允许应作用于所有模块")
	}
	if !downloader.ModuleHostsGlobal().AllowDynamic {
		t.Fatal("全局状态未保存")
	}
	if err := downloader.SetModuleAllowDynamicGlobal(false); err != nil {
		t.Fatal(err)
	}
	if downloader.AllowsDynamicHost("hghub-other", "cdn.example.com") {
		t.Fatal("关闭后不应再放行")
	}
}

func TestModuleHostsPerModule(t *testing.T) {
	downloader := &Downloader{cfg: Config{dataDir: t.TempDir()}, providerHosts: map[string]string{}}
	if err := downloader.SetModuleAllowDynamic("hghub-demo", true); err != nil {
		t.Fatal(err)
	}
	if !downloader.RequestModuleHost("hghub-demo", "media.example.com") {
		t.Fatal("模块允许后应放行")
	}
	if downloader.AllowsDynamicHost("hghub-demo", "cdn.example.com") {
		t.Fatal("未申请过的域名不应直接放行")
	}
}
