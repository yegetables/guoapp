package core

import (
	"os"
	"path/filepath"
	"strings"
)

const (
	hppAdapterVersion = "10"
	hppSourceFolder   = "hpp-sources"
)

func (engine *nativeEngine) hppSourceDirectory() string {
	return filepath.Join(engine.directory, hppSourceFolder)
}

func (engine *nativeEngine) storeHppSource(id, source string) {
	if id == "" || source == "" {
		return
	}
	dir := engine.hppSourceDirectory()
	if err := os.MkdirAll(dir, 0o700); err != nil {
		return
	}
	if err := os.WriteFile(filepath.Join(dir, id+".js"), []byte(source), 0o600); err != nil {
		return
	}
	_ = os.WriteFile(filepath.Join(dir, id+".version"), []byte(hppAdapterVersion), 0o600)
}

func (engine *nativeEngine) removeHppSource(id string) {
	if id == "" {
		return
	}
	dir := engine.hppSourceDirectory()
	_ = os.Remove(filepath.Join(dir, id+".js"))
	_ = os.Remove(filepath.Join(dir, id+".version"))
}

func (engine *nativeEngine) upgradeHppModules() {
	dir := engine.hppSourceDirectory()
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
		if strings.TrimSpace(string(version)) == hppAdapterVersion {
			continue
		}
		source, err := os.ReadFile(filepath.Join(dir, name))
		if err != nil {
			continue
		}
		info, err := engine.convertHpp(string(source))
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
