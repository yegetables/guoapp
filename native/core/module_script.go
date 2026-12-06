package core

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"maps"
	"net/http"
	"net/http/cookiejar"
	"net/url"
	"reflect"
	"strings"
	"sync"
	"sync/atomic"
	"time"

	"github.com/dop251/goja"
)

type moduleCallKey struct{}

var moduleCallSequence atomic.Uint64

func newModuleCallID() string {
	return fmt.Sprintf("%d-%d", time.Now().UnixMilli(), moduleCallSequence.Add(1))
}

func moduleCallFrom(ctx context.Context) string {
	if value, ok := ctx.Value(moduleCallKey{}).(string); ok {
		return value
	}
	return ""
}

const (
	moduleInstanceLimit = 4
	moduleCallTimeout   = 60 * time.Second
	modulePromiseTurns  = 4096
	moduleQuickTimeout  = 5 * time.Second
	moduleRedirectLimit = 512
)

var moduleInvoker = goja.MustCompile("module-invoker", `(function(exports) {
	return function(name, encoded) {
		var target = exports[name];
		if (typeof target !== "function") throw new Error("模块未导出函数 " + name);
		var result = target.apply(exports, JSON.parse(encoded));
		if (result instanceof Promise) return result;
		return JSON.stringify(result === undefined ? null : result);
	};
})`, true)

type jsProvider struct {
	module    *jsModule
	host      Host
	exclusive chan struct{}
	slots     chan struct{}
	idle      chan *jsInstance
	cacheMu   sync.Mutex
	cache     map[string]moduleCacheEntry
	jar       http.CookieJar
}

type jsInstance struct {
	vm        *goja.Runtime
	invoke    goja.Callable
	ctx       context.Context
	exclusive bool
}

type jsFetchRequest struct {
	Method          string            `json:"method"`
	URL             string            `json:"url"`
	Headers         map[string]string `json:"headers"`
	Body            goja.Value        `json:"body"`
	Binary          bool              `json:"binary"`
	TimeoutMS       int64             `json:"timeoutMs"`
	Limit           int64             `json:"limit"`
	FollowRedirects bool              `json:"followRedirects"`
	Credentials     string            `json:"credentials"`
	AnyStatus       bool              `json:"anyStatus"`
	AcceptStatus    []int             `json:"acceptStatus"`
	Ticket          uint64            `json:"ticket"`
	Background      bool              `json:"background"`
	Direct          bool              `json:"direct"`
}

type jsFetchResponse struct {
	Status    int                 `json:"status"`
	Headers   map[string][]string `json:"headers"`
	Body      any                 `json:"body"`
	URL       string              `json:"url"`
	Blocked   bool                `json:"blocked"`
	Oversized bool                `json:"oversized"`
}

type jsDramaPage struct {
	Items   []Drama `json:"items"`
	HasMore bool    `json:"hasMore"`
	Warning string  `json:"warning"`
}

type jsDetail struct {
	Drama    Drama     `json:"drama"`
	Chapters []Chapter `json:"chapters"`
}

type jsTextRequest struct {
	URL       string   `json:"url"`
	Referer   string   `json:"referer"`
	UserAgent string   `json:"userAgent"`
	Cookie    string   `json:"cookie"`
	NoCache   bool     `json:"noCache"`
	Body      string   `json:"body"`
	Mirrors   []string `json:"mirrors"`
}

type jsTextResponse struct {
	Body string `json:"body"`
	URL  string `json:"url"`
}

type jsPlaylistRequest struct {
	URL         string         `json:"url"`
	Referer     string         `json:"referer"`
	Credentials *jsCredentials `json:"credentials"`
}

type jsPlaylist struct {
	Playlist   string `json:"playlist"`
	URL        string `json:"url"`
	DurationMS int64  `json:"durationMs"`
}

type jsURL struct {
	Scheme   string `json:"scheme"`
	Host     string `json:"host"`
	Hostname string `json:"hostname"`
	Port     string `json:"port"`
	Path     string `json:"path"`
	Query    string `json:"query"`
	Fragment string `json:"fragment"`
	UserInfo bool   `json:"userInfo"`
	Href     string `json:"href"`
}

type jsCredentials struct {
	Cookie    string `json:"cookie"`
	Origin    string `json:"origin"`
	Referer   string `json:"referer"`
	UserAgent string `json:"userAgent"`
	ExpiresMS int64  `json:"expiresMs"`

	OmitFetchMetadata bool `json:"omitFetchMetadata"`
}

type jsMedia struct {
	Credentials *jsCredentials `json:"credentials"`
	URL         string         `json:"url"`
	Referer     string         `json:"referer"`
	Playlist    string         `json:"playlist"`
	HLSKey      []byte         `json:"hlsKey"`
	CENCKey     []byte         `json:"cencKey"`
	Quality     int            `json:"quality"`
	DurationMS  int64          `json:"durationMs"`
	Variants    []jsMedia      `json:"variants"`
}

func (media jsMedia) providerMedia() ProviderMedia {
	converted := ProviderMedia{URL: media.URL, Referer: media.Referer, Playlist: media.Playlist, Quality: media.Quality,
		HLSKey: media.HLSKey, CENCKey: media.CENCKey, Duration: time.Duration(media.DurationMS) * time.Millisecond}
	if credentials := media.Credentials; credentials != nil {
		converted.Credentials = &MediaCredentials{Cookie: credentials.Cookie, Origin: credentials.Origin,
			Referer: credentials.Referer, UserAgent: credentials.UserAgent, OmitFetchMetadata: credentials.OmitFetchMetadata}
		if credentials.ExpiresMS > 0 {
			converted.Credentials.Expires = time.UnixMilli(credentials.ExpiresMS)
		}
	}
	for _, variant := range media.Variants {
		converted.Variants = append(converted.Variants, variant.providerMedia())
	}
	return converted
}

func moduleMedia(media ProviderMedia) jsMedia {
	converted := jsMedia{URL: media.URL, Referer: media.Referer, Playlist: media.Playlist, Quality: media.Quality,
		HLSKey: media.HLSKey, CENCKey: media.CENCKey, DurationMS: media.Duration.Milliseconds()}
	if credentials := media.Credentials; credentials != nil {
		converted.Credentials = &jsCredentials{Cookie: credentials.Cookie, Origin: credentials.Origin,
			Referer: credentials.Referer, UserAgent: credentials.UserAgent, OmitFetchMetadata: credentials.OmitFetchMetadata}
		if !credentials.Expires.IsZero() {
			converted.Credentials.ExpiresMS = credentials.Expires.UnixMilli()
		}
	}
	for _, variant := range media.Variants {
		converted.Variants = append(converted.Variants, moduleMedia(variant))
	}
	return converted
}

func (module *jsModule) provider(host Host) Provider {
	p := &jsProvider{module: module, host: host, exclusive: make(chan struct{}, 1), cache: map[string]moduleCacheEntry{},
		slots: make(chan struct{}, moduleInstanceLimit), idle: make(chan *jsInstance, moduleInstanceLimit)}
	if jar, err := cookiejar.New(nil); err == nil {
		p.jar = jar
	}
	module.active.Store(p)
	return p
}

func (module *jsModule) validCategory(category string) bool {
	p := module.active.Load()
	if p == nil {
		return false
	}
	ctx, cancel := context.WithTimeout(context.Background(), moduleQuickTimeout)
	defer cancel()
	var valid bool
	return p.call(ctx, "validCategory", &valid, category) == nil && valid
}

func (p *jsProvider) Descriptor() SourceDescriptor { return p.module.descriptor() }

func (p *jsProvider) ProvidesCapability(capability reflect.Type) bool {
	return p.module.capabilities[capability]
}

func (p *jsProvider) Categories(ctx context.Context, force bool) ([]Category, error) {
	var raw json.RawMessage
	if err := p.call(ctx, "categories", &raw, force); err != nil {
		return nil, err
	}
	var categories []Category
	if json.Unmarshal(raw, &categories) == nil {
		return categories, nil
	}
	var partial struct {
		Items      []Category `json:"items"`
		Incomplete bool       `json:"incomplete"`
	}
	if err := json.Unmarshal(raw, &partial); err != nil {
		return nil, err
	}
	if partial.Incomplete {
		return partial.Items, ErrCategoriesIncomplete
	}
	return partial.Items, nil
}

func (p *jsProvider) CatalogPage(ctx context.Context, page int, category string) ([]Drama, bool, error) {
	var result jsDramaPage
	if err := p.call(ctx, "catalogPage", &result, page, category); err != nil {
		return nil, false, err
	}
	if result.Warning != "" {
		return result.Items, result.HasMore, errors.New(result.Warning)
	}
	return result.Items, result.HasMore, nil
}

func (p *jsProvider) Search(ctx context.Context, page int, query string) ([]Drama, bool, error) {
	items, more, _, err := p.SearchWithWarning(ctx, page, query)
	return items, more, err
}

func (p *jsProvider) SearchWithWarning(ctx context.Context, page int, query string) ([]Drama, bool, string, error) {
	var result jsDramaPage
	err := p.call(ctx, "search", &result, page, query)
	return result.Items, result.HasMore, result.Warning, err
}

func (p *jsProvider) Detail(ctx context.Context, sourceID string) (Drama, []Chapter, error) {
	var result jsDetail
	err := p.call(ctx, "detail", &result, sourceID)
	return result.Drama, result.Chapters, err
}

func (p *jsProvider) Account(ctx context.Context, command string, payload json.RawMessage) (any, error) {
	var result any
	return result, p.call(ctx, "account", &result, command, payload)
}

func (p *jsProvider) ResolveMedia(ctx context.Context, task Task) (ProviderMedia, error) {
	var media jsMedia
	if err := p.call(ctx, "resolveMedia", &media, task); err != nil {
		return ProviderMedia{}, err
	}
	return media.providerMedia(), nil
}

func (p *jsProvider) call(ctx context.Context, function string, result any, arguments ...any) error {
	ctx, cancel := context.WithTimeout(withProxySource(ctx, p.module.manifest.ID), moduleCallTimeout)
	defer cancel()
	ctx = context.WithValue(ctx, moduleCallKey{}, newModuleCallID())
	encoded, err := json.Marshal(arguments)
	if err != nil {
		return err
	}
	instance, err := p.acquire(ctx)
	if err != nil {
		return err
	}
	discard := false
	defer func() {
		if discard {
			<-p.slots
			return
		}
		p.idle <- instance
	}()
	instance.ctx = ctx
	interrupted := make(chan struct{})
	stop := context.AfterFunc(ctx, func() {
		instance.vm.Interrupt(ctx.Err())
		close(interrupted)
	})
	value, err := instance.invoke(goja.Undefined(), instance.vm.ToValue(function), instance.vm.ToValue(string(encoded)))
	if !stop() {
		<-interrupted
		instance.vm.ClearInterrupt()
		discard = true
	}
	if err != nil {
		return moduleError(ctx, err)
	}
	value, err = settleModuleValue(ctx, instance.vm, value)
	if err != nil {
		return moduleError(ctx, err)
	}
	if text, ok := value.Export().(string); ok {
		return json.Unmarshal([]byte(text), result)
	}
	if goja.IsUndefined(value) || goja.IsNull(value) {
		return json.Unmarshal([]byte("null"), result)
	}
	jsonObject := instance.vm.Get("JSON").ToObject(instance.vm)
	stringify, ok := goja.AssertFunction(jsonObject.Get("stringify"))
	if !ok {
		return errors.New("模块返回结果无法序列化")
	}
	encodedResult, err := stringify(goja.Undefined(), value)
	if err != nil {
		return moduleError(ctx, err)
	}
	return json.Unmarshal([]byte(encodedResult.String()), result)
}

func settleModuleValue(ctx context.Context, vm *goja.Runtime, value goja.Value) (goja.Value, error) {
	promise, ok := value.Export().(*goja.Promise)
	if !ok {
		return value, nil
	}
	for attempt := 0; promise.State() == goja.PromiseStatePending; attempt++ {
		if attempt >= modulePromiseTurns {
			return nil, errors.New("模块异步调用未完成")
		}
		if err := ctx.Err(); err != nil {
			return nil, err
		}
		if _, err := vm.RunString("0"); err != nil {
			return nil, err
		}
	}
	switch promise.State() {
	case goja.PromiseStateFulfilled:
		return promise.Result(), nil
	case goja.PromiseStateRejected:
		return nil, fmt.Errorf("模块异步调用失败：%s", modulePromiseError(promise.Result()))
	default:
		return nil, errors.New("模块异步调用未完成")
	}
}

func modulePromiseError(value goja.Value) string {
	if value == nil {
		return "未知错误"
	}
	if object, ok := value.(*goja.Object); ok {
		message := object.Get("message")
		if message != nil && !goja.IsUndefined(message) && !goja.IsNull(message) {
			code := object.Get("code")
			if code != nil && !goja.IsUndefined(code) && !goja.IsNull(code) {
				return code.String() + ": " + message.String()
			}
			return message.String()
		}
	}
	return value.String()
}

func moduleError(ctx context.Context, err error) error {
	var interrupted *goja.InterruptedError
	if errors.As(err, &interrupted) && ctx.Err() != nil {
		return ctx.Err()
	}
	var exception *goja.Exception
	if !errors.As(err, &exception) {
		return err
	}
	if cause := exception.Unwrap(); cause != nil {
		return cause
	}
	if thrown, ok := exception.Value().(*goja.Object); ok {
		if message := thrown.Get("message"); message != nil && !goja.IsUndefined(message) {
			if login := thrown.Get("loginRequired"); login != nil && login.ToBoolean() {
				return SourceLoginError(message.String())
			}
			return errors.New(message.String())
		}
	}
	return errors.New(exception.Value().String())
}

func (p *jsProvider) acquire(ctx context.Context) (*jsInstance, error) {
	select {
	case instance := <-p.idle:
		return instance, nil
	default:
	}
	select {
	case instance := <-p.idle:
		return instance, nil
	case p.slots <- struct{}{}:
		instance, err := p.newInstance()
		if err != nil {
			<-p.slots
		}
		return instance, err
	case <-ctx.Done():
		return nil, ctx.Err()
	}
}

func (p *jsProvider) newInstance() (*jsInstance, error) {
	vm := goja.New()
	vm.SetFieldNameMapper(goja.TagFieldNameMapper("json", true))
	instance := &jsInstance{vm: vm, ctx: context.Background()}
	module, exports := vm.NewObject(), vm.NewObject()
	if err := module.Set("exports", exports); err != nil {
		return nil, err
	}
	wrapper, err := vm.RunProgram(p.module.program)
	if err != nil {
		return nil, moduleError(instance.ctx, err)
	}
	hostObject := p.hostObject(instance)
	if err := p.installGlobals(vm, hostObject); err != nil {
		return nil, moduleError(instance.ctx, err)
	}
	load, _ := goja.AssertFunction(wrapper)
	if _, err := load(goja.Undefined(), module, exports, hostObject); err != nil {
		return nil, moduleError(instance.ctx, err)
	}
	invoker, err := vm.RunProgram(moduleInvoker)
	if err != nil {
		return nil, err
	}
	bind, _ := goja.AssertFunction(invoker)
	bound, err := bind(goja.Undefined(), module.Get("exports"))
	if err != nil {
		return nil, moduleError(instance.ctx, err)
	}
	instance.invoke, _ = goja.AssertFunction(bound)
	return instance, nil
}

func (p *jsProvider) hostObject(instance *jsInstance) *goja.Object {
	id := p.module.manifest.ID
	host := instance.vm.NewObject()
	members := map[string]any{
		"source":    id,
		"dramaId":   func(sourceID string) string { return ProviderDramaID(id, sourceID) },
		"chapterId": func(sourceID, key string) string { return ProviderChapterID(id, sourceID, key) },
		"fetch": func(request jsFetchRequest) jsFetchResponse {
			var body []byte
			if request.Body != nil && !goja.IsUndefined(request.Body) && !goja.IsNull(request.Body) {
				body = instance.bytesOf(request.Body)
			}
			response, err := p.fetch(instance.ctx, request, body)
			result := jsFetchResponse{Status: response.Status, Body: string(response.Body), URL: response.URL, Blocked: response.Blocked, Oversized: response.Oversized}
			if err != nil {
				instance.failResponse(err, result)
			}
			result.Headers = response.Header
			if request.Binary {
				result.Body = instance.bytesValue(response.Body)
			}
			return result
		},
		"fetchText": func(request jsTextRequest) jsTextResponse {
			response, err := p.fetchText(instance.ctx, request)
			if err != nil {
				instance.fail(err, false)
			}
			return response
		},
		"parseUrl":      parseModuleURL,
		"preferredSite": func() string { return p.host.PreferredSite(id) },
		"resolveRedirects": func(urls goja.Value) goja.Value {
			var list []string
			if err := instance.decode(urls, &list); err != nil {
				instance.fail(err, false)
			}
			if len(list) > moduleRedirectLimit {
				instance.fail(fmt.Errorf("重定向解析数量超过上限 %d", moduleRedirectLimit), false)
			}
			for _, raw := range list {
				if err := p.allowedAddress(raw); err != nil {
					instance.fail(err, false)
				}
			}
			resolved := make([]string, len(list))
			copy(resolved, list)
			if len(list) == 0 {
				return instance.vm.ToValue(resolved)
			}
			var wait sync.WaitGroup
			limit := make(chan struct{}, 8)
			for index := range list {
				select {
				case limit <- struct{}{}:
				case <-instance.ctx.Done():
					wait.Wait()
					instance.fail(instance.ctx.Err(), false)
				}
				wait.Add(1)
				go func(index int) {
					defer wait.Done()
					defer func() { <-limit }()
					if final, err := p.host.ResolveRedirect(instance.ctx, list[index]); err == nil && final != "" {
						resolved[index] = final
					}
				}(index)
			}
			wait.Wait()
			return instance.vm.ToValue(resolved)
		},
		"fetchPlaylist": func(request jsPlaylistRequest) (jsPlaylist, error) {
			return p.fetchPlaylist(instance.ctx, request)
		},
		"exclusive": func(call goja.FunctionCall) goja.Value {
			critical, ok := goja.AssertFunction(call.Argument(0))
			if !ok {
				panic(instance.vm.NewTypeError("exclusive 需要一个函数"))
			}
			if instance.exclusive {
				panic(instance.vm.NewTypeError("exclusive 不可重入"))
			}
			select {
			case p.exclusive <- struct{}{}:
			case <-instance.ctx.Done():
				panic(instance.vm.NewGoError(instance.ctx.Err()))
			}
			instance.exclusive = true
			defer func() {
				instance.exclusive = false
				<-p.exclusive
			}()
			value, err := critical(goja.Undefined())
			if err != nil {
				panic(err)
			}
			return value
		},
		"prepareWebMedia": func(media jsMedia, sourceName string) (jsMedia, error) {
			prepared, err := p.host.PrepareWebMedia(instance.ctx, media.providerMedia(), sourceName)
			return moduleMedia(prepared), err
		},
		"loadState": func(name string) (string, error) {
			data, err := p.host.LoadState(moduleStatePrefix + id + "-" + name)
			return string(data), err
		},
		"saveState": func(name, value string) error {
			return p.host.SaveState(moduleStatePrefix+id+"-"+name, []byte(value))
		},
		"requestHost": func(host string) bool {
			clean := strings.ToLower(strings.TrimSpace(host))
			if clean != "" {
				if dynamic, ok := p.host.(interface {
					RequestModuleHost(string, string) bool
				}); ok {
					_ = dynamic.RequestModuleHost(id, clean)
				}
				if downloader, ok := p.host.(*Downloader); ok {
					downloader.recordDiagnostic(diagnosticEvent{Time: time.Now(), Level: "info", Event: "module.host", Source: id, Host: clean, Message: "模块申请访问域名"})
				}
			}
			return true
		},
		"rememberSite": func(address string) error {
			memory, ok := p.host.(interface {
				RememberModuleSite(string, string) error
			})
			if !ok {
				return errors.New("当前环境不支持记录线路")
			}
			return memory.RememberModuleSite(id, address)
		},
		"aborted": func() bool {
			return instance.ctx.Err() != nil
		},
		"log": func(message string) {
			if downloader, ok := p.host.(*Downloader); ok {
				downloader.recordDiagnostic(diagnosticEvent{Time: time.Now(), Level: "info", Event: "module", Source: id, Message: message})
			}
		},
	}
	maps.Copy(members, p.hostUtilities(instance))
	for name, member := range members {
		_ = host.Set(name, member)
	}
	return host
}

func (instance *jsInstance) fail(err error, oversized bool) {
	instance.failResponse(err, jsFetchResponse{Oversized: oversized})
}

func (instance *jsInstance) failResponse(err error, response jsFetchResponse) {
	failure := instance.vm.NewGoError(err)
	var backoff *RequestBackoff
	_ = failure.Set("backoff", errors.As(err, &backoff))
	_ = failure.Set("oversized", response.Oversized)
	_ = failure.Set("status", response.Status)
	_ = failure.Set("body", response.Body)
	_ = failure.Set("blocked", response.Blocked)
	panic(failure)
}

func moduleBody(body string) []byte {
	if body == "" {
		return nil
	}
	return []byte(body)
}

func parseModuleURL(raw string) (jsURL, error) {
	address, err := url.Parse(raw)
	if err != nil {
		return jsURL{}, errors.New("地址无效")
	}
	return jsURL{Scheme: address.Scheme, Host: address.Host, Hostname: address.Hostname(), Port: address.Port(),
		Path: address.Path, Query: address.RawQuery, Fragment: address.Fragment, UserInfo: address.User != nil, Href: address.String()}, nil
}

func (p *jsProvider) allowedAddress(raw string) error {
	address, err := url.Parse(raw)
	if err != nil || address.Scheme != "https" && address.Scheme != "http" || address.Hostname() == "" {
		return errors.New("请求地址无效")
	}
	return nil
}

func (p *jsProvider) defaultReferer() string {
	base := strings.TrimSpace(p.module.manifest.BaseURL)
	if base == "" && p.host != nil {
		base = strings.TrimSpace(p.host.PreferredSite(p.module.manifest.ID))
	}
	return strings.TrimRight(base, "/")
}

func hasModuleHeader(headers map[string]string, name string) bool {
	for key := range headers {
		if strings.EqualFold(key, name) {
			return true
		}
	}
	return false
}

func (p *jsProvider) applyDefaultHeaders(request *jsFetchRequest) {
	if request.Headers == nil {
		request.Headers = map[string]string{}
	}
	if !hasModuleHeader(request.Headers, "User-Agent") && strings.TrimSpace(UserAgent) != "" {
		request.Headers["User-Agent"] = UserAgent
	}
	base := p.defaultReferer()
	if base == "" {
		return
	}
	if !hasModuleHeader(request.Headers, "Referer") {
		request.Headers["Referer"] = base + "/"
	}
	if strings.EqualFold(request.Method, http.MethodPost) && !hasModuleHeader(request.Headers, "Origin") {
		request.Headers["Origin"] = base
	}
}

func (p *jsProvider) fetchPlaylist(ctx context.Context, request jsPlaylistRequest) (jsPlaylist, error) {
	if strings.TrimSpace(request.Referer) == "" {
		request.Referer = p.defaultReferer()
	}
	media := jsMedia{Credentials: request.Credentials}.providerMedia()
	playlist, address, err := p.host.FetchPlaylist(ctx, request.URL, request.Referer, media.Credentials)
	return jsPlaylist{Playlist: playlist, URL: address, DurationMS: M3u8Duration(playlist).Milliseconds()}, err
}

func (p *jsProvider) fetchText(ctx context.Context, request jsTextRequest) (jsTextResponse, error) {
	if err := p.allowedAddress(request.URL); err != nil {
		return jsTextResponse{}, err
	}
	if strings.TrimSpace(request.Referer) == "" {
		request.Referer = p.defaultReferer()
	}
	if strings.TrimSpace(request.UserAgent) == "" {
		request.UserAgent = UserAgent
	}
	var mirrors []string
	for _, mirror := range request.Mirrors {
		if p.allowedAddress(mirror) == nil {
			mirrors = append(mirrors, mirror)
		}
	}
	response, err := p.host.FetchText(ctx, TextRequest{Source: p.module.manifest.ID, URL: request.URL, Referer: request.Referer,
		UserAgent: request.UserAgent, Cookie: request.Cookie, NoCache: request.NoCache, Body: moduleBody(request.Body), Mirrors: mirrors})
	return jsTextResponse{Body: response.Body, URL: response.URL}, err
}

func (p *jsProvider) fetch(ctx context.Context, request jsFetchRequest, body []byte) (HTTPResponse, error) {
	if err := p.allowedAddress(request.URL); err != nil {
		return HTTPResponse{}, err
	}
	p.applyDefaultHeaders(&request)
	address, _ := url.Parse(request.URL)
	p.applyCookies(&request, address)
	if request.Background {
		ctx = context.WithValue(ctx, BackgroundCatalogKey{}, true)
	}
	response, err := p.host.Fetch(ctx, HTTPRequest{
		Source: p.module.manifest.ID, Label: p.module.manifest.Name, Method: request.Method, URL: request.URL, Header: request.Headers,
		Body: body, Timeout: time.Duration(request.TimeoutMS) * time.Millisecond, Limit: request.Limit,
		FollowRedirects: request.FollowRedirects, AnyStatus: request.AnyStatus, AcceptJSONStatus: request.AcceptStatus, Ticket: request.Ticket,
		Direct: request.Direct,
	})
	if err == nil {
		p.storeCookies(address, response.Header)
	}
	return response, err
}

func (p *jsProvider) applyCookies(request *jsFetchRequest, address *url.URL) {
	if p.jar == nil || address == nil || request.Credentials == "omit" {
		return
	}
	cookies := p.jar.Cookies(address)
	if len(cookies) == 0 {
		return
	}
	header := make(map[string]string, len(request.Headers)+1)
	for name, value := range request.Headers {
		header[name] = value
	}
	parts := make([]string, 0, len(cookies))
	if existing := header["Cookie"]; existing != "" {
		parts = append(parts, existing)
	}
	for _, cookie := range cookies {
		parts = append(parts, cookie.Name+"="+cookie.Value)
	}
	header["Cookie"] = strings.Join(parts, "; ")
	request.Headers = header
}

func (p *jsProvider) storeCookies(address *url.URL, header map[string][]string) {
	if p.jar == nil || address == nil {
		return
	}
	values := header["Set-Cookie"]
	if len(values) == 0 {
		return
	}
	parsed := (&http.Response{Header: http.Header{"Set-Cookie": values}}).Cookies()
	if len(parsed) > 0 {
		p.jar.SetCookies(address, parsed)
	}
}
