# HGHub 运行时清单

本文件把「HGhub（HPP 1.0）插件导入与运行」当作一个整体功能记录，便于上游提供同类能力时整体替换或移除。

## 组成

| 层 | 文件 | 作用 |
| --- | --- | --- |
| 转换器 | `native/core/hghub.go` | 解析 `meta`、改写 `export`、生成模块包、推导 baseUrl、保存原始源码 |
| 适配层 | `native/core/hghub_adapter.js` | 把 HPP API 映射到 guoapp host；每次导入时嵌入模块 |
| 运行时 | `native/core/module_globals.go` | `console`/`URL`/`atob`/`crypto`/`TextEncoder`/`setTimeout` 等全局对象 |
| 运行时 | `native/core/module_crypto.go` | HMAC 与 AES（cbc/ecb/ctr/gcm） |
| 运行时 | `native/core/module_host.go` | host 工具：log、hmac/aes、cacheKeys/cacheClear、取消状态 |
| 运行时 | `native/core/module_script.go` | fetch、Cookie 罐、调用 id、Promise 推进、中断实例复用 |
| 运行时 | `native/core/module_hosts.go` | 记录模块发现的访问域名（自动放行，不再作为授权开关） |
| 运行时 | `native/core/module_install.go` | 安装时保存 `source.js`、卸载时清理 |
| 运行时 | `native/core/network_browser.go` | 浏览器指纹传输；HGHub 默认启用，WAF 拦截时自动重试 |
| 运行时 | `native/core/hghub_source.go` | 适配层版本与启动自动重建 |
| 调试 | `native/core/module_probe.go`、`module_reload.go` | `module_debug`、热重载 |
| 核心钩子 | `native/core/app_runtime.go` | `moduleProbe`/`reloadModules` 分发、`staticHosts` |
| 核心钩子 | `native/core/app_categories.go` | 模块站源允许网址作为分类 id，内置站源保持严格 |
| 核心钩子 | `native/core/app_covers.go` | 封面按图片站点 Referer 回退、清理非法头 |
| 日志 | `native/core/diagnostics.go`、`provider_host.go` | 调用 id、耗时、字节数、查询串 |
| 媒体 | `native/core/app_stream.go`、`app_stream_diagnostics.go` | 证书过期放行一次、播放列表诊断（通用改进，可保留） |
| App | `lib/core_bridge.dart` | `moduleProbe` / `moduleHosts` / `reloadModules` 封装 |
| App | `lib/mcp/mcp_tools.dart` | `module_debug`/`module_logs`/`module_hosts`/`module_reload`/`module_import_plugin` |
| App | `lib/ui/modules/modules_page.dart` | 插件导入入口、已发现域名展示、重新加载、`_ModuleHostsSection` |
| App | `lib/source_catalog.dart` | 插件影片类型中文化与本地分类去重 |
| 测试 | `hghub_test.go`、`module_crypto_test.go`、`module_cookie_test.go`、`module_hosts_test.go` | 转换、crypto、Cookie、域名记录 |

## 适配层默认能力

HGHub 插件可以直接使用以下 `hg` 能力，不需要自己实现网络层：

| API | 作用 |
| --- | --- |
| `hg.url.origin()` / `absolute()` / `originOf()` / `join()` / `query()` | 当前线路和 URL 处理 |
| `hg.url.validHost()` | 域名合法性校验（拒绝内网后缀、字面 IP、非法 label） |
| `hg.text.clean()` / `str()` / `int()` | 文本清洗与类型转换 |
| `hg.cover.clean()` | 封面绝对地址与过期签名参数清理 |
| `hg.paging.pageOf()` / `nextPage()` | 页码游标处理 |
| `hg.errors.http(status)` | 标准 HTTP 错误 |
| `hg.endpoints.candidates` | 返回 `{fixed, hosts}`，由 App 探测、排序、缓存和失败切换 |
| `hg.endpoints.list` | 兼容旧插件，直接返回有序线路 |

默认请求会自动补 `Referer` 和 `Origin`；插件只需在跨站或特殊场景覆盖。
HGHub 导入默认 `browserFingerprint: true`，插件可通过 `meta.browserFingerprint: false` 关闭。
HGHub 导入默认 `allowEmptyCatalog: true`，空分类显示「这里还没有剧」并记录 `module.empty_catalog`；插件可通过 `meta.allowEmptyCatalog: false` 恢复严格报错。

## 与 core 的耦合点（移除时需回退）

1. `module_script.go`：`jsProvider.fetch` 的 Cookie 罐、`call` 的调用 id/Promise 处理、`installGlobals`。
2. `module_host.go`：`hostUtilities` 里的 hmac/aes/cacheKeys/cacheClear/aborted。
3. `app_runtime.go`：`moduleProbe`、`reloadModules`、`staticHosts`、`relaxedClient`。
4. `app_categories.go`：分类 id 允许 `/`。
5. `app_covers.go`：Referer 回退与头清理。
6. `app_stream.go`：证书过期放行（媒体通用）。
7. `diagnostics.go` / `provider_host.go`：请求追踪字段（通用）。

## 整体移除步骤

1. 删除上表「转换器/运行时/调试/测试」中的文件；
2. 回退上表的核心钩子（保留媒体通用改进）；
3. 删除 App 侧 MCP 工具与模块页入口；
4. 删除已安装的 HPP 模块（模块目录与 `hghub-sources`）；
5. `dart analyze`、`flutter test`、`go test -race ./...` 回归。

## 历史

- 首次随 `2.0.6-beta+119` 发布，后续在 `+123`～`+144` 期间补齐 HPP 运行时能力。
- 已发布版本无法回溯合并为单一提交；如需单提交形态，需从当前上游基线重建 fork 历史。

## 插件侧适配记录

站点适配优先在插件侧完成，逐次记录在仓库外的 `~/Work/guoapp-plugins/CHANGELOG.md`。

当前可下沉到适配层的候选：

- 列表分页：把 `rel="next"` 作为通用游标来源，插件不必各自拼页码；
- HTML 选择器：补齐 `[attr*=]`、`[attr^=]`、`[attr$=]` 等属性运算符；
- 详情封面：`og:image` 的通用回退。
