package core

import (
	"os/exec"
	"path/filepath"
	"runtime"
	"testing"
)

func TestHgHubAdapterHelpersAndEndpoints(t *testing.T) {
	node, err := exec.LookPath("node")
	if err != nil {
		t.Skip("node 未安装，跳过适配层测试")
	}
	_, file, _, ok := runtime.Caller(0)
	if !ok {
		t.Fatal("无法定位测试文件")
	}
	script := filepath.Join(filepath.Dir(file), "..", "..", "scripts", "tests", "hghub_adapter.test.mjs")
	output, err := exec.Command(node, script).CombinedOutput()
	if err != nil {
		t.Fatalf("适配层测试失败：%v\n%s", err, output)
	}
}
