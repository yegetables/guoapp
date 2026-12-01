package core

import (
	"encoding/json"
	"errors"
	"net/url"
	"os"
	"path/filepath"
	"strings"
)

const moduleHostsFile = "module-hosts.json"

type moduleHostPolicy struct {
	AllowDynamic bool     `json:"allowDynamic"`
	Hosts        []string `json:"hosts,omitempty"`
	Site         string   `json:"site,omitempty"`
}

func (d *Downloader) moduleHostsPath() string {
	return filepath.Join(d.cfg.dataDir, moduleHostsFile)
}

func (d *Downloader) loadModuleHostsLocked() {
	if d.hostsLoaded {
		return
	}
	d.hostsLoaded = true
	raw, err := os.ReadFile(d.moduleHostsPath())
	if err != nil {
		return
	}
	var stored map[string]moduleHostPolicy
	if err := json.Unmarshal(raw, &stored); err != nil {
		return
	}
	d.hostPolicies = stored
}

func (d *Downloader) saveModuleHostsLocked() error {
	if d.hostPolicies == nil {
		d.hostPolicies = map[string]moduleHostPolicy{}
	}
	raw, err := json.MarshalIndent(d.hostPolicies, "", "  ")
	if err != nil {
		return err
	}
	path := d.moduleHostsPath()
	if err := os.MkdirAll(filepath.Dir(path), 0o700); err != nil {
		return err
	}
	temporary := path + ".tmp"
	if err := os.WriteFile(temporary, raw, 0o600); err != nil {
		return err
	}
	return os.Rename(temporary, path)
}

func (d *Downloader) ModuleHosts(source string) moduleHostPolicy {
	d.providerMu.Lock()
	defer d.providerMu.Unlock()
	d.loadModuleHostsLocked()
	return d.hostPolicies[source]
}

func (d *Downloader) SetModuleAllowDynamic(source string, allow bool) error {
	if strings.TrimSpace(source) == "" {
		return errors.New("站源无效")
	}
	d.providerMu.Lock()
	defer d.providerMu.Unlock()
	d.loadModuleHostsLocked()
	if d.hostPolicies == nil {
		d.hostPolicies = map[string]moduleHostPolicy{}
	}
	policy := d.hostPolicies[source]
	policy.AllowDynamic = allow
	d.hostPolicies[source] = policy
	return d.saveModuleHostsLocked()
}

func (d *Downloader) ClearModuleHosts(source string) error {
	d.providerMu.Lock()
	defer d.providerMu.Unlock()
	d.loadModuleHostsLocked()
	if d.hostPolicies == nil {
		return nil
	}
	policy := d.hostPolicies[source]
	policy.Hosts = nil
	d.hostPolicies[source] = policy
	return d.saveModuleHostsLocked()
}

func (d *Downloader) RememberModuleSite(source, address string) error {
	parsed, err := url.Parse(strings.TrimSpace(address))
	if err != nil || (parsed.Scheme != "https" && parsed.Scheme != "http") || parsed.Hostname() == "" {
		return errors.New("线路地址无效")
	}
	site := parsed.Scheme + "://" + parsed.Host
	d.providerMu.Lock()
	d.loadModuleHostsLocked()
	if d.providerHosts == nil {
		d.providerHosts = map[string]string{}
	}
	d.providerHosts[source] = site
	if d.hostPolicies == nil {
		d.hostPolicies = map[string]moduleHostPolicy{}
	}
	policy := d.hostPolicies[source]
	policy.Site = site
	d.hostPolicies[source] = policy
	err = d.saveModuleHostsLocked()
	d.providerMu.Unlock()
	return err
}

func (d *Downloader) RequestModuleHost(source, host string) bool {
	clean := normalizeModuleHost(host)
	if clean == "" {
		return false
	}
	d.providerMu.Lock()
	defer d.providerMu.Unlock()
	d.loadModuleHostsLocked()
	if d.hostPolicies == nil {
		d.hostPolicies = map[string]moduleHostPolicy{}
	}
	policy := d.hostPolicies[source]
	if !policy.AllowDynamic {
		return false
	}
	for _, existing := range policy.Hosts {
		if existing == clean {
			return true
		}
	}
	policy.Hosts = append(policy.Hosts, clean)
	d.hostPolicies[source] = policy
	_ = d.saveModuleHostsLocked()
	return true
}

func (d *Downloader) AllowsDynamicHost(source, host string) bool {
	clean := normalizeModuleHost(host)
	if clean == "" {
		return false
	}
	d.providerMu.Lock()
	defer d.providerMu.Unlock()
	d.loadModuleHostsLocked()
	policy := d.hostPolicies[source]
	if !policy.AllowDynamic {
		return false
	}
	for _, existing := range policy.Hosts {
		if existing == clean {
			return true
		}
	}
	return false
}

func normalizeModuleHost(raw string) string {
	value := strings.ToLower(strings.TrimSpace(raw))
	if value == "" {
		return ""
	}
	if strings.Contains(value, "://") {
		parsed, err := url.Parse(value)
		if err != nil {
			return ""
		}
		value = parsed.Hostname()
	}
	value = strings.Trim(value, ".")
	if !hgHubHostPattern.MatchString(value) {
		return ""
	}
	return value
}
