package core

import (
	"os"
	"path/filepath"
	"strings"
)

const (
	hgHubAdapterVersion = "10"
	hgHubSourceFolder   = "hghub-sources"
)

func (engine *nativeEngine) hgHubSourceDirectory() string {
	return filepath.Join(engine.directory, hgHubSourceFolder)
}

func (engine *nativeEngine) storeHgHubSource(id, source string) {
	if id == "" || source == "" {
		return
	}
	dir := engine.hgHubSourceDirectory()
	if err := os.MkdirAll(dir, 0o700); err != nil {
		return
	}
	if err := os.WriteFile(filepath.Join(dir, id+".js"), []byte(source), 0o600); err != nil {
		return
	}
	_ = os.WriteFile(filepath.Join(dir, id+".version"), []byte(hgHubAdapterVersion), 0o600)
}

func (engine *nativeEngine) removeHgHubSource(id string) {
	if id == "" {
		return
	}
	dir := engine.hgHubSourceDirectory()
	_ = os.Remove(filepath.Join(dir, id+".js"))
	_ = os.Remove(filepath.Join(dir, id+".version"))
}

func (engine *nativeEngine) upgradeHgHubModules() {
	dir := engine.hgHubSourceDirectory()
	entries, err := os.ReadDir(dir)
	if err != nil {
		return
	}
	d := engine.downloader
	for _, entry := range entries {
		name := entry.Name()
		if entry.IsDir() || !strings.HasSuffix(name, ".js") {
			continue
		}
		id := strings.TrimSuffix(name, ".js")
		if id == "" || !filepath.IsLocal(id) || filepath.Base(id) != id {
			continue
		}
		if _, err := os.Stat(filepath.Join(d.moduleRoot(), id)); err != nil {
			continue
		}
		version, _ := os.ReadFile(filepath.Join(dir, id+".version"))
		if strings.TrimSpace(string(version)) == hgHubAdapterVersion {
			continue
		}
		source, err := os.ReadFile(filepath.Join(dir, name))
		if err != nil {
			continue
		}
		info, err := engine.convertHgHub(string(source))
		if err != nil {
			d.recordModuleFailure(id, err)
			continue
		}
		if _, err := engine.installModule(info.Token); err != nil {
			d.recordModuleFailure(id, err)
			continue
		}
		engine.dropModuleCaches(id)
	}
}
