package core

import (
	"archive/zip"
	"bytes"
	_ "embed"
	"encoding/json"
	"errors"
	"fmt"
	"net/url"
	"regexp"
	"sort"
	"strings"

	"github.com/dop251/goja"
)

//go:embed hghub_adapter.js
var hgHubAdapterSource string

const hgHubSourceEntry = "source.js"

var (
	hgHubMetaExport     = regexp.MustCompile(`(?m)^(\s*)export\s+const\s+meta\s*=`)
	hgHubDefaultExport  = regexp.MustCompile(`(?m)^(\s*)export\s+default\s+`)
	hgHubLeftoverExport = regexp.MustCompile(`(?m)^\s*(?:export|import)\s`)
	hgHubURLHost        = regexp.MustCompile(`(https?)://([A-Za-z0-9][A-Za-z0-9._-]*)`)
	hgHubHostPattern    = regexp.MustCompile(`^[a-z0-9]([a-z0-9.-]*[a-z0-9])?$`)
)

type hgHubMeta struct {
	ID                 string            `json:"id"`
	Name               string            `json:"name"`
	Version            string            `json:"version"`
	Description        string            `json:"description"`
	Protocol           int               `json:"protocol"`
	Kind               string            `json:"kind"`
	Mature             bool              `json:"mature"`
	BaseURL            string            `json:"baseUrl"`
	LinkDomains        []string          `json:"linkDomains"`
	AllowInsecureHTTP  bool              `json:"allowInsecureHttp"`
	AllowEmptyCatalog  *bool             `json:"allowEmptyCatalog"`
	BrowserFingerprint *bool             `json:"browserFingerprint"`
	DefaultHeaders     map[string]string `json:"defaultHeaders"`
}

func (engine *nativeEngine) convertHgHub(source string) (nativeModuleInfo, error) {
	trimmed := strings.TrimSpace(source)
	if trimmed == "" {
		return nativeModuleInfo{}, errors.New("HGhub 插件源码为空")
	}
	if len(trimmed) > moduleEntryBytes {
		return nativeModuleInfo{}, fmt.Errorf("插件源码超过 %d MB", moduleEntryBytes>>20)
	}
	rewritten, err := rewriteHgHubSource(trimmed)
	if err != nil {
		return nativeModuleInfo{}, err
	}
	meta, capabilities, err := inspectHgHub(rewritten)
	if err != nil {
		return nativeModuleInfo{}, err
	}
	if meta.Protocol != 1 {
		return nativeModuleInfo{}, fmt.Errorf("HGhub 插件协议版本为 %d，当前只支持 1", meta.Protocol)
	}
	if meta.Kind != "" && meta.Kind != "source" {
		return nativeModuleInfo{}, fmt.Errorf("暂不支持 HGhub 插件类型 %q", meta.Kind)
	}
	if strings.TrimSpace(meta.Name) == "" || strings.TrimSpace(meta.Version) == "" {
		return nativeModuleInfo{}, errors.New("HGhub 插件缺少名称或版本")
	}
	if !containsAny(capabilities, "catalog", "search", "media") {
		return nativeModuleInfo{}, errors.New("HGhub 插件没有可用的内容能力（catalog/search/media）")
	}
	moduleID := hgHubModuleID(meta.ID, meta.Name)
	hosts, suffixes := hgHubHosts(trimmed, meta.LinkDomains)
	baseURL := strings.TrimRight(strings.TrimSpace(meta.BaseURL), "/")
	if baseURL == "" {
		baseURL = firstURLOrigin(trimmed)
	}
	adult := meta.Mature
	fingerprint := meta.BrowserFingerprint == nil || *meta.BrowserFingerprint
	allowEmpty := meta.AllowEmptyCatalog == nil || *meta.AllowEmptyCatalog
	description := strings.TrimSpace(meta.Description)
	if description == "" {
		description = "HGhub 导入：" + meta.Name
	}
	manifest := ModuleManifest{
		ID:                 moduleID,
		Name:               meta.Name,
		Version:            meta.Version,
		Description:        description,
		Runtime:            moduleRuntimeJS,
		API:                moduleAPIVersion,
		Adult:              &adult,
		Hosts:              hosts,
		HostSuffixes:       suffixes,
		BaseURL:            baseURL,
		Capabilities:       hgHubCapabilities(capabilities),
		AllowEmptyCatalog:  allowEmpty,
		BrowserFingerprint: fingerprint,
	}
	encoded, err := json.MarshalIndent(manifest, "", "  ")
	if err != nil {
		return nativeModuleInfo{}, err
	}
	var body strings.Builder
	body.WriteString(hgHubAdapterSource)
	body.WriteString("\n")
	body.WriteString(rewritten)
	if baseURL != "" {
		body.WriteString("\n__meta.baseUrl = ")
		encodedBase, _ := json.Marshal(baseURL)
		body.Write(encodedBase)
		body.WriteString(";\n")
	}
	body.WriteString("\nmodule.exports = __guoappHgHub(host, __meta, __factory);\n")
	raw, err := zipModulePackage(map[string][]byte{
		moduleManifest:   encoded,
		moduleEntry:      []byte(body.String()),
		hgHubSourceEntry: []byte(trimmed),
	})
	if err != nil {
		return nativeModuleInfo{}, err
	}
	return engine.stageModulePackage(raw, manifest)
}

func rewriteHgHubSource(source string) (string, error) {
	rewritten := hgHubMetaExport.ReplaceAllString(source, "${1}const __meta =")
	rewritten = hgHubDefaultExport.ReplaceAllString(rewritten, "${1}const __factory =")
	if hgHubLeftoverExport.MatchString(rewritten) {
		return "", errors.New("插件包含暂不支持的 ES 模块语法（import/export）")
	}
	if !strings.Contains(rewritten, "__factory") || !strings.Contains(rewritten, "__meta") {
		return "", errors.New("插件缺少 export const meta 或 export default")
	}
	return rewritten, nil
}

func inspectHgHub(rewritten string) (hgHubMeta, []string, error) {
	vm := goja.New()
	stub := `{PluginError:function(){},` +
		`codec:{utf8Encode:function(){return []},utf8Decode:function(){return ""},hexEncode:function(){return ""},hexDecode:function(){return []},base64Encode:function(){return ""},base64Decode:function(){return []}},` +
		`crypto:{digest:function(){return []},randomUUID:function(){return ""}},` +
		`storage:{get:function(){return null},set:function(){},remove:function(){}},` +
		`http:{fetch:function(){throw new Error("__conversion__")}},` +
		`html:{parse:function(){return null}},` +
		`url:{origin:function(){return ""},originOf:function(){return ""},absolute:function(){return ""},join:function(){return ""},query:function(){return ""},cleanQuery:function(){return ""},validHost:function(){return false}},` +
		`text:{clean:function(){return ""},str:function(){return null},int:function(){return 0}},` +
		`cover:{clean:function(){return ""}},` +
		`paging:{pageOf:function(){return 1},nextPage:function(){return 2}},` +
		`errors:{http:function(){return new Error("__conversion__")}},` +
		`endpoint:{current:null}}`
	program := "(function(){\n" + rewritten +
		"\nvar __keys=[];try{var __inst=__factory(" + stub + ");if(__inst)__keys=Object.keys(__inst);}catch(__error){}\n" +
		"return JSON.stringify({meta:__meta,keys:__keys});\n})()"
	value, err := vm.RunString(program)
	if err != nil {
		return hgHubMeta{}, nil, fmt.Errorf("插件无法解析：%v", err)
	}
	var payload struct {
		Meta hgHubMeta `json:"meta"`
		Keys []string  `json:"keys"`
	}
	if err := json.Unmarshal([]byte(value.String()), &payload); err != nil {
		return hgHubMeta{}, nil, fmt.Errorf("插件清单无法解析：%v", err)
	}
	return payload.Meta, payload.Keys, nil
}

func firstURLOrigin(source string) string {
	match := hgHubURLHost.FindStringSubmatch(source)
	if match == nil {
		return ""
	}
	return match[1] + "://" + match[2]
}

func hgHubModuleID(id, name string) string {
	raw := strings.ToLower(strings.TrimSpace(id))
	raw = strings.TrimPrefix(raw, "hghub.")
	raw = strings.TrimPrefix(raw, "hghub-")
	if raw == "" {
		raw = strings.ToLower(strings.TrimSpace(name))
	}
	var builder strings.Builder
	for _, char := range raw {
		switch {
		case char >= 'a' && char <= 'z', char >= '0' && char <= '9', char == '-', char == '_':
			builder.WriteRune(char)
		default:
			builder.WriteByte('-')
		}
	}
	cleaned := strings.Trim(builder.String(), "-")
	if cleaned == "" {
		cleaned = "plugin"
	}
	moduleID := "hghub-" + cleaned
	if len(moduleID) > 32 {
		moduleID = strings.TrimRight(moduleID[:32], "-")
	}
	return moduleID
}

func hgHubHosts(source string, linkDomains []string) ([]string, []string) {
	hosts := make([]string, 0, len(linkDomains)+8)
	seen := map[string]bool{}
	add := func(raw string) {
		host := normalizeHgHubHost(raw)
		if host == "" || seen[host] {
			return
		}
		seen[host] = true
		hosts = append(hosts, host)
	}
	for _, domain := range linkDomains {
		add(domain)
	}
	for _, match := range hgHubURLHost.FindAllStringSubmatch(source, -1) {
		add(match[2])
	}
	suffixes := make([]string, 0, len(linkDomains))
	seenSuffix := map[string]bool{}
	for _, domain := range linkDomains {
		host := normalizeHgHubHost(domain)
		if host == "" {
			continue
		}
		suffix := "." + host
		if seenSuffix[suffix] {
			continue
		}
		seenSuffix[suffix] = true
		suffixes = append(suffixes, suffix)
	}
	return hosts, suffixes
}

func normalizeHgHubHost(raw string) string {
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
	value = strings.TrimPrefix(value, "*.")
	value = strings.Trim(value, ".")
	if !hgHubHostPattern.MatchString(value) {
		return ""
	}
	return value
}

func hgHubCapabilities(keys []string) []string {
	capabilities := make([]string, 0, 1)
	if containsAny(keys, "search") {
		capabilities = append(capabilities, "search")
	}
	return capabilities
}

func containsAny(values []string, wanted ...string) bool {
	for _, value := range values {
		for _, target := range wanted {
			if value == target {
				return true
			}
		}
	}
	return false
}

func zipModulePackage(files map[string][]byte) ([]byte, error) {
	var buffer bytes.Buffer
	archive := zip.NewWriter(&buffer)
	names := []string{moduleManifest, moduleEntry}
	extra := make([]string, 0, len(files))
	for name := range files {
		if name != moduleManifest && name != moduleEntry {
			extra = append(extra, name)
		}
	}
	sort.Strings(extra)
	names = append(names, extra...)
	for _, name := range names {
		writer, err := archive.Create(name)
		if err != nil {
			return nil, err
		}
		if _, err := writer.Write(files[name]); err != nil {
			return nil, err
		}
	}
	if err := archive.Close(); err != nil {
		return nil, err
	}
	return buffer.Bytes(), nil
}
