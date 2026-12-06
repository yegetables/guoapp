package core

import "testing"

func TestModuleHostDiscoveryRecordsHosts(t *testing.T) {
	downloader := &Downloader{cfg: Config{dataDir: t.TempDir()}, providerHosts: map[string]string{}}
	if !downloader.RequestModuleHost("hghub-demo", "media.example.com") {
		t.Fatal("未声明域名应自动放行")
	}
	if !downloader.RequestModuleHost("hghub-demo", "media.example.com") {
		t.Fatal("重复申请应继续放行")
	}
	policy := downloader.ModuleHosts("hghub-demo")
	if len(policy.Hosts) != 1 || policy.Hosts[0] != "media.example.com" {
		t.Fatalf("已发现域名 = %v", policy.Hosts)
	}

	reloaded := &Downloader{cfg: Config{dataDir: downloader.cfg.dataDir}, providerHosts: map[string]string{}}
	policy = reloaded.ModuleHosts("hghub-demo")
	if len(policy.Hosts) != 1 || policy.Hosts[0] != "media.example.com" {
		t.Fatalf("重启后已发现域名 = %v", policy.Hosts)
	}

	if err := downloader.ClearModuleHosts("hghub-demo"); err != nil {
		t.Fatal(err)
	}
	if hosts := downloader.ModuleHosts("hghub-demo").Hosts; len(hosts) != 0 {
		t.Fatalf("清除后仍有域名：%v", hosts)
	}
}
