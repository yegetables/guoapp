# guoapp 交接记录（青禾学堂外壳版）

> 最后更新：2026-12-07
> 代码状态：`main`（上游基线 `853e67c`），fork 提交：青禾学堂外壳、HPP 运行时、内置 MCP、域名/指纹/线路放宽、模块请求不注入默认头、多软件源、站源面板排序、fork 更新检测
> 版本：`2.0.7+124`（已发布 `app-v2.0.7-124`）
> 工具链：Flutter 3.47.9 / Dart 3.13.7 / Gradle 9.3.1 / AGP 9.1.0 / JDK 17（Gradle daemon 使用 JBR 25）
> 参考项目（**只读，不在本机保留**）：[qinghe-xuetang](https://github.com/yegetables/qinghe-xuetang)

本文档的目标：任何一个新接手的 AI 或开发者，读完 `CLAUDE.md` 和本文后，能直接继续开发、构建、签名、安装和维护这个 fork。

---

## 0. 接手前必须知道的硬规则

1. **先读 `CLAUDE.md`**，它是上游维护规范；本文是在它之上的项目交接说明。
2. **不要 revert 用户本地未提交的改动**。`git status` 里的修改就是本 fork 的核心伪装功能，详见 §2。
3. **任何对 qinghe-xuetang 的引用只能使用仓库链接**：
   <https://github.com/yegetables/qinghe-xuetang>
   本地不再保留该项目源码，不要去找本地目录。
4. **不要删除或重写**：
   - `lib/study/` 整个目录
   - `lib/ui/app.dart` 里的 `_studyUnlocked` / `StudyCoverPage` 逻辑
   - `MainActivity.kt` 里的 `duanju/lifecycle` 通道
   - `android/app/build.gradle.kts` 里的包名、应用名、签名读取逻辑
   - `~/.agents/secrets/qinghe-signing/`
5. **签名和包名是发布契约**。改包名、换 key 之前必须先问用户，并更新本文 §6。
6. **提交前必须通过**：
   ```bash
   dart format lib/study lib/ui/app.dart lib/app_build.dart
   dart analyze --fatal-infos lib test
   flutter test --dart-define=DISABLE_REMOTE_IMAGES=true
   ```
   只格式化本次改动的文件，不要全仓库 `dart format`（见 §7）。CI 还会跑 `go test -race ./...`。
7. 本仓库有两个 remote：
   - `origin`：个人 fork `git@github.com:yegetables/guoapp.git`，所有改动都推到这里；
   - `upstream`：上游 `https://github.com/Xanerix/guoapp.git`，只 fetch，不 push。
   不要往 `upstream` 推提交，也不要改写已经推到 `origin` 的历史。

---

## 1. 项目是什么

- **guoapp / 小果影视**：Flutter 多端影视应用，支持 Android、iOS、Windows、macOS、Linux、电视。
- **上游**：`https://github.com/Xanerix/guoapp`
- **本 fork 的目的**：把 **青禾学堂** 的学习封面作为启动外壳，输入课程码（未设密码时为 `888`，设了密码后为密码）才进入真正的小果影视界面。原青禾学堂是独立的 Android 原生项目，界面已用 Dart 1:1 重写进本项目，本项目**运行时不再依赖** qinghe-xuetang。
- **站源模型**：本体只内置「红果」站源；其他站源是运行时加载的 JS 模块，由 GitHub 组织 `guoapp-modules` 管理。不要把这些模块硬编码进仓库。
- **当前 Android 身份**：`com.pornshop.player`（沿用旧青禾学堂包名），应用名「青禾学堂」，新签名见 §6。

---

## 2. 当前交付状态（截至 2026-12-01）

### 2.1 Git 状态

- 分支：`main`
- 上游基线：`674ebe7`（Xanerix/guoapp，`2.0.7+119` 之后的 7 个提交），fork 提交依次为青禾学堂外壳、HPP 运行时、MCP、杂项与版本
- 本 fork 的核心改动已提交并推送到 `origin`：`git@github.com:yegetables/guoapp.git`
- `android/key.properties` 是 gitignored，不会出现在 `git status`，通过硬链接指向 secrets
- 如果 `git status` 里出现未提交改动，先问用户是不是正在改，不要直接 revert

本 fork 的核心改动文件：

| 文件 | 作用 |
|---|---|
| `lib/study/study_data.dart`（新增） | 课程、课时、小测、学习记录、入口状态模型 |
| `lib/study/study_store.dart`（新增） | `studyRecord.v1` / `studyGate.v1` 持久化（SharedPreferences） |
| `lib/study/study_gate.dart`（新增） | 课程入口状态机、一次性通行证窗口、失败节流 |
| `lib/study/gate_log.dart`（新增） | 入口日志落盘与轮转 |
| `lib/study/study_diagnostics.dart`（新增） | 诊断信息弹窗（长按版本号） |
| `lib/mcp/mcp_server.dart`（新增） | 内置 MCP：HTTP 传输 + JSON-RPC 协议 + 资源 |
| `lib/mcp/mcp_tools.dart`（新增） | MCP 工具实现（应用信息、日志、模块调试） |
| `lib/mcp/mcp_settings.dart`（新增） | MCP 开关、端口、令牌与启停 |
| `lib/mcp/zip_store.dart`（新增） | store 模式 ZIP 生成（manifest + script 直接打包） |
| `lib/ui/settings/mcp_card.dart`（新增） | 设置 › 诊断 里的 MCP 卡片 |
| `lib/study/study_cover.dart`（新增） | 青禾学堂封面完整 UI + 课程入口卡片 |
| `lib/ui/app.dart` | 启动闸门、回锁、立即锁定、生命周期通道、`title` |
| `lib/ui/app_scope.dart` | 新增 `onLock` 回调供设置页调用 |
| `lib/ui/users/users_view.dart` | 「立即锁定」替换原「启动时需要登录」 |
| `lib/local_store.dart` | 用户名不能重复校验（入口按姓名匹配） |
| `lib/app_build.dart` | `disguiseName = '青禾学堂'` |
| `MainActivity.kt` | `duanju/lifecycle` 通道 + `onUserLeaveHint` |
| `android/app/build.gradle.kts` | 默认包名 `com.pornshop.player`、`appLabel=青禾学堂` |
| `android/gradle.properties` | 低内存构建参数（2G / 1G / workers 1） |
| `android/app/src/main/res/**` | 青禾图标（自适应图标 + 各密度 PNG） |
| `CHANGELOG.md` | 在未发布的 `2.0.5+117` 下新增一条开发快照 |
| `README.md` | 开头增加个人 fork 改动说明 |
| `HANDOVER.md` | 本文档 |

`pubspec.lock` 在构建脚本执行 `flutter pub get` 后可能被改写（见 §5.6）；如果不是有意升级依赖，提交前 `git checkout -- pubspec.lock`。

### 2.2 已构建产物

```
~/Work/guoapp/dist/android/guoapp-2.0.7+120-arm64-v8a.apk
```

- 包名 `com.pornshop.player`
- versionCode `2119`（base 是 119，`2119` 是 arm64 split 的 ABI 偏移，见 §6.1），versionName `2.0.6-beta`
- minSdk 24，targetSdk 36
- 应用名「青禾学堂」
- 签名证书 SHA-256：`A9:22:6E:7E:5F:AE:F6:A2:7E:34:FA:5C:09:30:A5:9E:F0:B5:05:76:E3:F9:92:7C:2B:24:F5:0F:2B:E1:AE:1C`
- 已通过无线 adb 安装到两台测试机（Mi 10、23049RAD8C）

### 2.3 尚未完成 / 可选项

- 没有从旧青禾学堂迁移学习记录（用户明确选择不迁移）。
- iOS/macOS/Windows 的应用名仍是「小果影视」，本次伪装只改了 Android。
- 封面在所有平台都会出现；如果只想 Android 显示，在 `lib/ui/app.dart` 的 `home` 判断里加平台条件。
- 电视（d-pad）没有专门适配封面焦点。
- 没有实现旧青禾的 `FLAG_SECURE` 截屏保护；如需要要自己加。
- 回锁时会暂停播放（`MediaControls.instance.pause()`），后台播放功能因此受影响；PiP 状态例外。

---

## 3. 启动与隐藏模式设计

### 3.1 流程

```
冷启动
  └─ DuanjuApp.home
       ├─ _studyUnlocked == false → StudyCoverPage（青禾学堂封面）
       │     ├─ 课程 → 「+ / 加入新课程」→ 单一的「课程码」输入框（唯一的验证点）
       │     │     ├─ 未设密码          → 输入 888，加入「艺术鉴赏」
       │     │     ├─ 单用户有密码      → 第一遍直接输密码，加入课程
       │     │     └─ 多用户            → 先输用户名（一律提示课程不存在）
       │     │                            → 再输该用户密码，两者都对才加入
       │     │     └─ 成功后「艺术鉴赏」卡出现在课程列表最后，开始计时
       │     └─ 课程 → 点「艺术鉴赏」卡 → 直接进入，不再验证
       │           └─ onUnlock → _studyUnlocked = true
       └─ _studyUnlocked == true → 原有闸门
             ├─ store == null            → _BootScreen
             ├─ 未接受条款               → TermsPage
             ├─ 本地记录损坏             → UnlockPage（只剩恢复入口）
             └─ 正常                     → DeviceRegistrationGate → AppShell
```

关键点：**封面先于 guoapp 数据加载显示**，所以冷启动第一眼永远是学堂，不会先闪小果的启动界面。

### 3.2 关键实现位置

| 功能 | 位置 |
|---|---|
| 解锁状态 | `lib/ui/app.dart` → `_DuanjuAppState._studyUnlocked` |
| 解锁 | `_unlockStudy()` |
| 回锁 | `_lockStudy()` |
| 立即回锁并清认证 | `_lockStudyNow()`（`AppScope.onLock`，设置页「立即锁定」调用） |
| 封面 | `lib/study/study_cover.dart` → `StudyCoverPage` |
| 课程码状态机 | `lib/study/study_gate.dart` → `StudyGate` / `GateSession` |
| 课程码持久化 | `lib/study/study_store.dart` → `studyGate.v1` |
| 入口日志 | `lib/study/gate_log.dart` + `lib/study/study_diagnostics.dart` |
| Android 离开应用信号 | `MainActivity.onUserLeaveHint()` → `lifecycleChannel.invokeMethod("userLeaveHint")` |
| Dart 接收 | `_lifecycleChannel = MethodChannel('duanju/lifecycle')` → `_lifecycleMessage` |
| PiP 豁免 | `_lockStudy()` 里 `PictureInPicture.instance.shown` 为 true 时直接返回 |
| 任务标题 | `MaterialApp.title = disguiseName`（`lib/app_build.dart`） |

### 3.3 回锁行为细节

| 场景 | 是否回锁 | 说明 |
|---|---|---|
| 按 Home / 最近任务 / 切到其他应用（Android） | ✅ | 来自 `onUserLeaveHint` |
| 打开系统文件选择器、分享面板、权限弹窗 | ❌ | 不会触发 `onUserLeaveHint`，避免选文件回来被锁 |
| 熄屏 | ❌ | 与旧青禾一致，只有真正离开应用才回锁 |
| 画中画（PiP） | ❌ | 保留 PiP 播放体验 |
| iOS / Windows / macOS / Linux 切后台 | ✅ | 用 `AppLifecycleState.paused/detached` 兜底 |
| 点返回键 | 首页退出应用；封面内部的课程/阅读/笔记页会先回上一层 | `PopScope` + `_closeSubpage()` |

回锁动作：`MediaControls.instance.pause()` → `Navigator.popUntil(first)` → `_studyUnlocked = false`。

### 3.4 学习数据

- 存储：SharedPreferences，键 `studyRecord.v1`
- 格式：JSON，字段 `version/nickname/goal/completed/notes/seconds/lastLesson`
- 课程数据：`studyCourses`（3 门课、6 个课时），硬编码在 `study_data.dart`
- 学习时长：打开阅读页后每 5 秒累加一次，按 `YYYY-MM-DD` 存秒数，单日上限 86400
- 学习记录**不参与** guoapp 的备份/WebDAV 同步
- 没有读取旧青禾的 `qinghe_study_v1`，也没有迁移逻辑

### 3.5 课程入口闸门（888 / 密码）

只有一个输入框、一句错误文案（`未找到此课程，请核对课程码。`），有效输入随状态变：

| 状态 | 判定 | 这个框接受什么 | 结果 |
|---|---|---|---|
| A 未设密码 | `profiles.length == 1 && !protected` | `888` | 加入「艺术鉴赏」卡片 |
| B 单用户有密码 | `profiles.length == 1 && protected` | 该用户密码，一次输入 | 加入课程 |
| C 多用户 | `profiles.length > 1`（管理员必然已设密码） | 第 1 次：用户名（**一律报错**）；第 2 次：该用户密码 | 两次都对才加入 |

- 设了密码后 `888` 立即失效，不再是后门；取消密码后自动回到 A。
- 多用户第一步永远提示课程不存在，不区分“用户名错”和“密码错”，避免枚举。
- 未设密码的普通用户不能作为入口（`GateSession` 直接判定失败），需要先设密码。
- 密码校验复用 `LocalStore.switchProfile` → `_checkPin`，节流失败次数额外落盘到 `studyGate.v1`。
- **「艺术鉴赏」卡是一次性通行证**：只存在内存，加入成功和每次回封面时把窗口重置为设定时长（默认 5 分钟，可在「我的 › 课程保护」改 2/5/10/30）。窗口过期、杀进程或「立即锁定」后卡片消失，必须重新走「加入新课程」。
- **点卡片直接进入，不再有任何验证**；验证只发生在「加入新课程」。
- 卡片始终排在课程列表**最后一行**。
- 设置页「立即锁定」（`AppScope.onLock`）会清掉通行证并回到封面；按 Home 回封面则重新计时。
- 注意：未设密码时任何人都能用 `888` 重新加入，所以卡片过期只是缩短入口可见时间，真正的保护只有密码。

### 3.6 入口日志

- 文件：应用文档目录 `logs/gate.log`，≤64KB，满后轮转为 `gate.log.1`（只留一份）
- 同时写入 `DiaryService`，主应用「设置 › 日记」能看到本次会话的记录
- 字段：`gate <stage> <result> key=value`，stage 只有 `code` / `name` / `pin`；卡片事件为 `gate card join / open / expire`
- **绝不记录输入内容**，只记长度 `len`；`profile` 只写 id，不写用户名
- 查看/导出：封面「我的」页底部版本号**长按**打开「诊断信息」，可复制、清空
- `android:allowBackup="false"`，WebDAV 只同步快照 JSON，日志不会被备份或上传

### 3.7 设计取舍

- 封面文字全部是中文硬编码，**不走 `tr()`**，因为这是一个伪装页，不应跟随系统语言变成英文。
- 封面外观与 qinghe-xuetang 的 `StudyCoverScreen.kt` 对齐：
  <https://github.com/yegetables/qinghe-xuetang>
- 封面里的版本号使用 guoapp 的版本（`DuanjuApp.version`），不是旧青禾的 1.9.5。
- 封面颜色统一走 `_StudyPalette`（light/dark），亮度取 `Theme.of(context).brightness`，因此跟随应用主题（设置 › 外观）或系统深浅色；深色下背景 `#0E1417`、卡片 `#182226`、文字 `#E6EEF2`、主色 `#5FB59B`。

---

## 4. 代码地图

| 路径 | 说明 |
|---|---|
| `lib/main.dart` | 入口；Android 设置 edge-to-edge；桌面窗口初始化；`runApp(AppBootstrap)` |
| `lib/app_build.dart` | `appName`、`disguiseName`、`appSlug` |
| `lib/ui/app.dart` | `DuanjuApp`、启动闸门、封面/回锁、主题、键盘处理 |
| `lib/study/study_data.dart` | 课程/课时/小测数据 + `StudyRecord` + `StudyGateState` + 编解码 |
| `lib/study/study_store.dart` | `studyRecord.v1` 与 `studyGate.v1` 读写 |
| `lib/study/study_gate.dart` | 课程入口状态机（888/密码/多用户）、一次性通行证窗口、失败节流 |
| `lib/study/gate_log.dart` | 入口日志落盘与轮转 |
| `lib/study/study_diagnostics.dart` | 长按版本号打开的诊断信息弹窗 |
| `lib/mcp/` | 内置 MCP 服务（端口 8739，Tool 见 §15） |
| `lib/study/study_cover.dart` | 封面四个 Tab、课程详情、阅读、小测、笔记、目标、昵称、课程入口 |
| `lib/local_store.dart` | guoapp 本地文件存储、用户档案、`locked`/`forceLogin` |
| `lib/core_bridge.dart` | Go 核心 FFI（`libduanju_core.so`） |
| `lib/media_controls.dart` | 媒体通知/锁屏控制；回锁时调用 `pause()` |
| `lib/picture_in_picture.dart` | PiP/小窗状态；回锁时读取 `shown` |
| `lib/app_update.dart` + `native/core/app_update.go` | 更新检查；构建期可注入 `UPDATE_SERVER_URL`/`PROJECT_URL` |
| `android/app/src/main/kotlin/com/guoapp/MainActivity.kt` | Flutter 宿主、PiP、方向、`duanju/device`、`duanju/lifecycle` |
| `android/app/build.gradle.kts` | 包名、应用名、签名配置、NDK 版本 |
| `android/gradle.properties` | 构建内存参数 |
| `android/gradle/gradle-daemon-jvm.properties` | Gradle daemon 自动下载 JBR 25（不要删） |
| `scripts/build_native.py` | 用 Go 编译 `libduanju_core.so`（NDK CGO） |
| `scripts/build_android.py` | 构建入口：Go → `pub get` → `flutter build apk` → 打包 |
| `scripts/package_release.py` | 把 APK 拷到 `dist/android/` |
| `native/` | Go 核心、站源协议、更新、下载、缓存等 |
| `test/` | 252 个 Dart 测试（截至 2026-12-01 全部通过，含 `study_gate_test.dart`） |

### Android 平台通道

| 通道 | 用途 |
|---|---|
| `duanju/device` | 设备信息、电视模式、PiP、存储等 |
| `duanju/media` | 媒体控制/播放服务 |
| `duanju/lifecycle` | 本 fork 新增：`userLeaveHint` |

---

## 5. 构建环境（本机）

### 5.1 工具链与路径

| 组件 | 位置 / 版本 |
|---|---|
| Flutter | `~/.cache/flutter-sdk/flutter`，3.47.9（Dart 3.13.7） |
| JDK | `jdk17-openjdk`，`/usr/lib/jvm/java-17-openjdk`，系统默认 Java 17 |
| Gradle daemon JDK | 由 `android/gradle/gradle-daemon-jvm.properties` 自动下载 JBR **25** 到 `~/.gradle/jdks/`，这是上游配置，不是错误 |
| Android SDK | `/opt/android-sdk` |
| platforms | `android-36`、`android-35`（AGP 自动补装） |
| build-tools | `36.0.0` |
| platform-tools | `37.0.3` |
| NDK | `28.2.13676358`（**不要换版本**） |
| CMake | SDK 内 `3.22.1` |
| Go | `1.27.4` |
| aria2 | 用于手动下载 SDK/NDK 包 |
| swap | zram 7.1G + `/swapfile` 12G（已写入 `/etc/fstab`） |

Flutter 不要用 AUR 的 `flutter` 包（3.41.2，Dart 3.11，低于本项目的 `sdk >=3.12.0`）。

### 5.2 环境变量

每个新 shell / 构建脚本里需要：

```bash
export PATH="$HOME/.cache/flutter-sdk/flutter/bin:/opt/android-sdk/cmdline-tools/latest/bin:/opt/android-sdk/platform-tools:$PATH"
export ANDROID_HOME=/opt/android-sdk
export ANDROID_SDK_ROOT=/opt/android-sdk
export JAVA_HOME=/usr/lib/jvm/java-17-openjdk
export PUB_HOSTED_URL=https://pub.flutter-io.cn
export FLUTTER_STORAGE_BASE_URL=https://storage.flutter-io.cn
```

`/etc/profile.d/android-sdk-cmdline-tools-latest.sh` 只在 login shell 生效，且依赖 `/etc/profile` 里的 `append_path`；手工 `source` 会报 `append_path: command not found`，按上面的方式手动 export 即可。

### 5.3 构建命令

```bash
cd ~/Work/guoapp
BUNDLED_MODULES=bundled-modules/hongguo python3 scripts/build_android.py --abi arm64-v8a
```

内置模块：红果来自**私有仓库** `guoapp-modules/hongguo`，本机没有 deploy key，直接 clone 会失败；官方的安装包里带着同一份明文模块（`lib/arm64-v8a/libduanju_core.so` 的 `bundled/hongguo/{manifest.json,main.js}`，当前 1.0.9），可以从中提取后放进 `bundled-modules/hongguo/`（该目录已 gitignore，不会进仓库），再由 `BUNDLED_MODULES` 嵌入。不设这个环境变量时，本地包**不含红果**。

可选 ABI：`arm64-v8a`、`armeabi-v7a`、`x86_64`，可重复传多个 `--abi`。

脚本顺序：

1. `scripts/build_native.py --platform android`：编译 Go 核心到 `android/app/src/main/jniLibs/<abi>/libduanju_core.so`
2. `flutter pub get`
3. `flutter build apk --release --split-per-abi --no-pub ...`
4. `scripts/package_release.py`：产物复制到 `dist/android/guoapp-<version>-<abi>.apk`

中间产物：`build/app/outputs/flutter-apk/app-<abi>-release.apk`。

日常调试可以用 `flutter run -d <serial>`；它安装的是 `com.pornshop.player.debug`（debug 签名），和 release 包互不影响。注意它不会重新编译 Go 核心，改了 `native/` 仍要走 `scripts/build_native.py` 或完整构建脚本。

### 5.4 内存与 OOM

本机 4.8G 物理内存，第一次 3G Gradle + 3G Kotlin daemon 构建时被内核 OOM 杀掉过。当前 `android/gradle.properties` 已调低：

```properties
org.gradle.jvmargs=-Xmx2G -XX:MaxMetaspaceSize=512m -XX:ReservedCodeCacheSize=256m -Dfile.encoding=UTF-8
org.gradle.workers.max=1
kotlin.daemon.jvmargs=-Xmx1G
```

上游原值是 `-Xmx3G -XX:MaxMetaspaceSize=1G`、`org.gradle.workers.max=2`。内存更大的机器可以调回去。

如果再次失败：

```bash
journalctl -k --since "30 min ago" | grep -i "killed process"
cd ~/Work/guoapp/android && ./gradlew --stop
pkill -f KotlinCompileDaemon
pkill -f kotlin-build-tools
free -h
```

`free -h` 里 swap 空余不足、`journalctl` 出现 `Out of memory: Killed process ... java`，就是 OOM，不是代码错误。

### 5.5 依赖缓存与镜像

| 内容 | 位置 | 说明 |
|---|---|---|
| Gradle 发行版 | `~/.gradle/wrapper/dists` | 9.3.1，约 749M |
| Maven 依赖 | `~/.gradle/caches` | 首次约 2.4G；后续增量构建复用 |
| Dart 包 | `~/.pub-cache` | 全机共享，约 860M |
| Flutter 引擎 | `~/.cache/flutter-sdk/flutter/bin/cache` | 约 1.8G |
| Go 模块 | `~/go/pkg/mod` | `GOPROXY` 默认走 goproxy.cn |

首次构建慢主要是在下载 AGP/Kotlin/AndroidX/Media3 等 Maven 依赖；第二次开始通常 3–5 分钟。

SDK 的 zip 也可以用 aria2 手动下载后解压到 `/opt/android-sdk`：

- 镜像：`https://mirrors.cloud.tencent.com/AndroidSDK/`
- 官方：`https://dl.google.com/android/repository/`
- 文件名：`android-ndk-r28c-linux.zip`、`platform-36_r02.zip`、`build-tools_r36_linux.zip`、`platform-tools_r37.0.3-linux.zip`
- 解压后目录改名规则：`android-ndk-r28c → ndk/28.2.13676358`、`android-36 → platforms/android-36`、`android-16 → build-tools/36.0.0`、`platform-tools → platform-tools`

### 5.6 `pubspec.lock` 漂移

构建脚本会执行 `flutter pub get`；在当前的 pub 镜像/缓存组合下，它会把 `pubspec.lock` 改成约束内更新的版本（约 186 行差异）。本项目的约定是：

- 不打算升级依赖时，构建后执行 `git checkout -- pubspec.lock`
- 确实要升级时，单独提交 `pubspec.lock`，并在 CHANGELOG 说明

---

## 6. 签名、包名与升级

### 6.1 当前身份

| 项 | 值 |
|---|---|
| applicationId | `com.pornshop.player` |
| namespace | `com.guoapp`（不改） |
| 应用名 | 青禾学堂 |
| versionName | 2.0.6-beta |
| versionCode | 2119（arm64-v8a；base 119 = `2*1000+119`，旧青禾是 43） |
| minSdk / targetSdk | 24 / 36 |
| 签名证书 | `CN=Qinghe Xuetang, OU=SelfUse, O=Local, L=Local, ST=Local, C=CN` |
| 证书 SHA-256 | `A9:22:6E:7E:5F:AE:F6:A2:7E:34:FA:5C:09:30:A5:9E:F0:B5:05:76:E3:F9:92:7C:2B:24:F5:0F:2B:E1:AE:1C` |
| 有效期 | 2026-12-01 → 2054-04-18 |

包名默认值在 `android/app/build.gradle.kts`：

```kotlin
val appPackageName = System.getenv("PACKAGE_NAME")?.trim()?.takeIf { it.isNotEmpty() } ?: "com.pornshop.player"
```

临时换包名可以构建时加 `PACKAGE_NAME=...`，不要改文件。

### 6.2 keystore 与 secrets

签名材料统一放在：

```
~/.agents/secrets/qinghe-signing/
├── qinghe-release.jks   (600)
└── key.properties       (600)
```

使用位置是**硬链接**，和 secrets 里是同一个 inode：

| 使用位置 | 来源 |
|---|---|
| `~/.android/keys/qinghe-release.jks` | → secrets 的 `qinghe-release.jks` |
| `android/key.properties` | → secrets 的 `key.properties` |

`android/key.properties` 内容：

```properties
storeFile=/home/yegetables/.android/keys/qinghe-release.jks
storePassword=<在 secrets 文件里，不要写进仓库>
keyAlias=qinghe
keyPassword=<在 secrets 文件里，不要写进仓库>
```

维护规则：

- **不要用 `sed -i`、`git checkout`、某些编辑器的“备份写回”去改 `android/key.properties`**，会换 inode、断开硬链接；改 secrets 里的文件或改完重新 `ln -f`。
- 硬链接不是备份。把整个 `~/.agents/secrets/qinghe-signing/` 复制到外部存储或密码管理器。
- 丢失 jks 或密码 = 以后无法覆盖升级，只能换包名或让用户卸载重装。

### 6.3 构建时的签名行为

`android/app/build.gradle.kts`：

- 优先读 `android/key.properties`
- 没有该文件时读环境变量 `ANDROID_KEYSTORE_PATH / ANDROID_KEYSTORE_PASSWORD / ANDROID_KEY_ALIAS / ANDROID_KEY_PASSWORD`
- 两者都没有 → **debug 签名**

release 构建会启用 V1/V2/V3 签名。

### 6.4 升级规则

- 只有 **相同 applicationId + 相同签名证书** 才能覆盖安装。
- 旧青禾学堂的签名是 `CN=SelfUse Player`，对应私钥已丢失；因此：
  - 任何还装着旧青禾的设备，装本 APK 前必须卸载旧版（数据会丢）
  - 旧青禾的学习记录没有迁移
- 应用内更新默认读取本 fork 仓库的 GitHub Releases（`yegetables/guoapp`）；发布本 fork 的 release 后，更新提示会指向对应 tag。构建时注入 `UPDATE_SERVER_URL` 可改用自建更新服务器。
- debug 构建会加 `.debug` 包名后缀，和 release 互不覆盖。

### 6.5 换 key / 换包名

换之前必须问用户，并同步更新本文 §6 和 §2。换 key 后旧安装一律无法覆盖升级。换包名后应用数据目录也会变（`com.pornshop.player` 的数据不会跟过去）。

---

## 7. 开发规范与 CI

来自 `CLAUDE.md`：

- 不新增解释性代码注释；用清晰命名和模块边界表达意图。
- 版本更新要同时改 `pubspec.yaml` 的版本号和构建号；`CHANGELOG.md` 标题写完整版本号（如 `## 2.0.6+118`），每版不超过 3500 字，只写简单描述；未验证的改动标「开发快照」。
- 不为 UI 写单元测试，直接让用户看界面。
- 合并外部 PR 用 `git merge --no-ff` 保留原提交；不 cherry-pick / squash / amend PR 提交。
- 检查上游是否已发布对应版本；未发布就继续在当前版本下写 CHANGELOG。截至 2026-12-02 上游最新 release 是 `2.0.7+119`，仓库已在 `2.0.7`，所以 fork 版本用 `2.0.8-beta+N`。

CI（`.github/workflows/build.yml`）会跑：

```bash
dart format --output=none --set-exit-if-changed lib test
dart analyze --fatal-infos lib test
flutter test --dart-define=DISABLE_REMOTE_IMAGES=true
flutter test --dart-define=DISABLE_REMOTE_IMAGES=true --dart-define=ONLY_HONGGUO=true
go test -race ./...
```

注意：用本机 Flutter 3.47.9 的 formatter 对全仓库跑 `dart format`，会有约 22 个**既有文件**（如 `lib/core_bridge.dart`、`lib/webdav_sync.dart`）产生格式变化，这些不是本次改动。**只格式化你改过的文件**，不要顺手全仓库格式化。

---

## 8. 验证清单

### 8.1 静态检查

```bash
cd ~/Work/guoapp
dart format lib/study lib/ui/app.dart lib/app_build.dart
dart analyze --fatal-infos lib test
flutter test --dart-define=DISABLE_REMOTE_IMAGES=true
```

2026-12-01 的结果：analyze 无问题，252 个测试全部通过。

### 8.2 APK 静态验证

```bash
APK=dist/android/guoapp-2.0.7+120-arm64-v8a.apk
/opt/android-sdk/build-tools/36.0.0/aapt2 dump badging "$APK" | grep -E "^package|application-label:|targetSdk|native-code"
/opt/android-sdk/build-tools/36.0.0/apksigner verify --print-certs "$APK" | grep -E "DN|SHA-256"
```

预期：`com.pornshop.player`、`青禾学堂`、`arm64-v8a`、证书 SHA-256 与 §6.1 一致。

### 8.3 Android 手动验收

1. 冷启动 → 学堂封面（学习/课程/发现/我的）
2. 课程 → `+` 或「加入新课程」→ 输错码有错误提示，输入框保持原样
3. 未设密码时输入 `888` → 提示「已加入课程」→ 课程列表**最后一行**出现「艺术鉴赏」
4. 点「艺术鉴赏」→ 直接进入，无任何弹窗；按 Home 回来 → 卡还在，再点仍直接进入
5. 在封面停留超过设定时长（默认 5 分钟）→ 卡自动消失，点不到
6. 杀进程重开 → 没有卡片，必须重新走「加入新课程」
7. 在应用内给管理员设密码 → 回到封面后卡已消失，输入 `888` 提示课程不存在，改输密码才加入
8. 增加第二个用户后 → 先输用户名（提示不存在），再输该用户密码才出现卡片
9. 在影视里待超过 5 分钟再按 Home → 卡仍然出现（离开时重新计时）
10. 「我的 › 课程保护」改为 2 分钟 → 封面停留 3 分钟后卡消失
11. 设置 › 用户 ›「立即锁定」→ 回到封面且卡已消失
12. 长按「我的」底部版本号 → 诊断信息可复制
13. 阅读课时：小测、保存笔记、标记已学完、学习下一课
14. 「我的」：昵称、每日目标、统计数字
15. 播放视频时按 Home → 回锁且播放暂停
16. 进入 PiP 再返回 → 不回锁
17. 桌面图标、应用名、最近任务标题都是「青禾学堂」
18. 设置 › 诊断 › MCP 调试服务：开启后显示局域网地址与令牌，卡片能改端口
19. 电脑上用 `curl` POST `/mcp` 发 `initialize`、`tools/list`，不带领牌应返回 401
16. 文件选择器/分享面板返回 → 不回锁

### 8.4 安装/卸载

```bash
export PATH=/opt/android-sdk/platform-tools:$PATH
adb devices -l
adb -s <serial> install -r dist/android/guoapp-2.0.7+120-arm64-v8a.apk
adb -s <serial> uninstall com.pornshop.player
```

无线调试：手机开「无线调试」→「使用配对码配对设备」，`adb pair IP:配对端口 6位码`，再 `adb connect IP:连接端口`。配对端口和连接端口不是同一个。

---

## 9. 常见故障

| 现象 | 原因 / 处理 |
|---|---|
| `Gradle build daemon disappeared unexpectedly` | 多数是 OOM。看 `journalctl -k`，加 swap、降 `org.gradle.jvmargs`、停残留 daemon |
| 构建停在 `Running Gradle task 'assembleRelease'...` 很久 | Flutter 用 `-q` 隐藏了 Gradle 输出；看 `du -sh ~/.gradle/caches` 是否增长，或 `tail -f ~/.gradle/daemon/9.3.1/daemon-*.out.log` |
| `append_path: command not found` | 手工 `source /etc/profile.d/android-sdk-...sh` 时的正常现象，直接 export PATH |
| `AccessDeniedException: /opt/android-sdk/.sdk` | `/opt/android-sdk` 属主不对，`sudo chown -R $USER:$USER /opt/android-sdk` |
| `NDK not found / version mismatch` | 必须装 `28.2.13676358`，Flutter 和 `build.gradle.kts` 都写死了 |
| `SDK XML version 4` 警告 | cmdline-tools 比 AGP 解析器新，无害 |
| `source value 8 is obsolete` 警告 | 某个依赖用 Java 8 编译，无害 |
| `INSTALL_FAILED_UPDATE_INCOMPATIBLE` | 旧安装签名不同，先卸载 |
| `INSTALL_FAILED_USER_RESTRICTED`（MIUI） | 开发者选项里打开「USB 安装 / USB 调试（安全设置）」 |
| 无线 adb 连不上 | 检查同一网段、访客 Wi-Fi 隔离、代理是否劫持 192.168.x.x、端口是否用对 |

---

## 10. 远程仓库与上游同步

### 10.1 remote 约定

```
origin    git@github.com:yegetables/guoapp.git      # 个人 fork，所有改动推这里
upstream  https://github.com/Xanerix/guoapp.git     # 上游，只 fetch
```

不要向 `upstream` 推送，也不要改写已推到 `origin` 的历史。

### 10.2 日常任务：同步上游 release

当用户说「同步上游」「同步最新 release」「同步 2.0.x」时，按以下流程：

1. 确认工作区干净：`git status`。有本地改动先提交，或让用户决定。
2. 拉上游：`git fetch upstream --tags`。
3. 找目标版本：
   ```bash
   git tag --list 'app-v*' --sort=-v:refname | head
   ```
   与用户确认要同步的 tag；没有对应 tag 时用 `upstream/main`。
4. 合并：`git merge <tag 或 upstream/main>`。保留 merge commit，不用 rebase、squash、cherry-pick 或 amend 上游提交。
5. 解决冲突，热点文件：
   - `lib/ui/app.dart`（启动闸门、imports、生命周期）
   - `android/app/src/main/kotlin/com/guoapp/MainActivity.kt`（通道、`onUserLeaveHint`）
   - `android/app/build.gradle.kts`（包名、应用名）
   - `android/app/src/main/res/**`（图标）
   - `android/gradle.properties`（内存参数）
   - `README.md`、`CHANGELOG.md`、`HANDOVER.md`
   - `pubspec.lock`
6. 合并后逐项复查伪装功能：
   - [ ] `lib/study/` 三个文件还在
   - [ ] `lib/ui/app.dart` 的 `home` 仍是 `StudyCoverPage` 闸门，`_lockStudy` / `duanju/lifecycle` 还在
   - [ ] `MainActivity.kt` 的 `lifecycleChannel` 和 `onUserLeaveHint` 还在
   - [ ] 包名 `com.pornshop.player`、`appLabel=青禾学堂`、青禾图标还在
   - [ ] `android/key.properties` 和 keystore 的硬链接未断
   - [ ] `CHANGELOG.md` 里本 fork 的条目保留
   - [ ] `README.md` 的 fork 说明保留
7. 版本与日志：**fork 版本永远夹在上游最新版本和下一个版本之间，绝不占用上游的版本号**。约定：上游最新为 `X.Y.Z` 时，fork 用 `X.Y.(Z+1)-beta+N`（例：上游 `2.0.5+117` → fork `2.0.6-beta+118`；同步到上游 2.0.6 后改成 `2.0.7-beta+119`）。把同步内容和 fork 改动写进该版本的 CHANGELOG，未实机验证的标「开发快照」。
   - 上游 tag 与 fork 自己的 `app-v*` tag 同名时，`git fetch upstream --tags` 会报 `would clobber existing tag`，用 `git fetch upstream refs/tags/<tag>:refs/tags/upstream-<tag>` 取到临时名再合并（2026-12-01 的 `upstream-2.0.5-117` 就是这种情况）。
   - **release 说明（以及 CHANGELOG 里该版本的条目）只写 fork 相对上游的改动**：写“基于上游 X”，再列本 fork 的差异（外壳、课程入口、MCP、内置模块、打包方式），不要把上游自己的功能条目搬过来。
8. 检查：`dart format`（只动改动文件）、`dart analyze --fatal-infos lib test`、`flutter test`、`go test -race ./...`。
9. 构建并用 §8.2 校验包名、签名、label，再按 §8.3 在测试机上冒烟。
10. 提交 merge（必要时补修复提交），`git push origin main`。
11. 更新本文档的基线、版本和交付状态。

如果上游提高了 Flutter / Gradle / SDK / NDK 要求，先按 §5 更新工具链再构建，不要直接猜测版本。

---

## 11. qinghe-xuetang 参考对照

旧项目只通过链接引用：<https://github.com/yegetables/qinghe-xuetang>

| 旧项目（Kotlin/Compose） | 本 fork（Dart/Flutter） |
|---|---|
| `StudyCoverScreen.kt` | `lib/study/study_cover.dart` |
| `StudyLearning.kt`（课程/课时/记录/存储） | `lib/study/study_data.dart` + `study_store.dart` |
| `StudyCoverScreen.kt` 里的 `888` 判断 | `lib/study/study_gate.dart` 的 `_submitCode` |
| `MainActivity.kt` 的 `sessionUnlocked` 分支 | `lib/ui/app.dart` 的 `_studyUnlocked` |
| `MainActivity.kt` 的 `onUserLeaveHint` + `returnToStudyShell` | `MainActivity.onUserLeaveHint` + `duanju/lifecycle` + `_lockStudy` |
| 青禾图标（vector drawable） | `android/app/src/main/res/drawable/ic_launcher_foreground.xml` 等 |
| 应用名 `strings.xml` | `android/app/build.gradle.kts` 的 `appLabel` |

注意：旧项目是 Android 原生 + Jetpack Compose；本 fork 是 Flutter，两者没有共享代码。不要尝试把 Kotlin 代码直接搬进来。

---

## 12. 新 AI 接手 checklist

1. `cd ~/Work/guoapp && git status`；本 fork 的改动应已提交。如果看到未提交改动，先确认是不是用户正在做的，不要 revert。
2. 读 `CLAUDE.md` 和本文；任何 qinghe 引用只使用 <https://github.com/yegetables/qinghe-xuetang>。
3. 检查 secrets 硬链接：
   ```bash
   stat -c '%i %h %n' ~/.agents/secrets/qinghe-signing/qinghe-release.jks ~/.android/keys/qinghe-release.jks
   stat -c '%i %h %n' ~/.agents/secrets/qinghe-signing/key.properties android/key.properties
   ```
   两对的 inode 应分别相同、链接数都是 2。
4. 检查环境：
   ```bash
   flutter --version          # 3.47.9
   java -version              # 17
   ls /opt/android-sdk/ndk/28.2.13676358/source.properties
   swapon --show
   ```
5. 构建：
   ```bash
   BUNDLED_MODULES=bundled-modules/hongguo python3 scripts/build_android.py --abi arm64-v8a
   ```
6. 按 §8 验证，再安装到测试机。
7. 任何涉及包名、签名、CHANGELOG 版本号、删除 `lib/study` 的改动，先得到用户确认。
8. 如果本次改动改变了架构或流程，更新本文档对应章节。

---

## 13. 变更提示（给未来的自己）

- 隐藏入口现在是「课程码」状态机，见 §3.5。改 888 默认值要同时改 `lib/study/study_gate.dart` 的 `_submitCode`、`study_cover.dart` 的课程入口文案和 CHANGELOG。
- 入口与应用密码已经合并：封面闸门成功后才会渲染 `AppShell`，`UnlockPage` 只在本地记录损坏时作为恢复入口保留。`forceLogin` 不再控制启动页，只在后台用于状态与备份。
- 多用户时第一步永远提示“未找到此课程”，这是设计意图，不要改成区分用户名错误。
- 「艺术鉴赏」卡是内存里的通行证：`StudyGate.markJoined()` 只写在内存，`StudyGate.markLeft()` 在每次回封面时重置窗口，`forgetAuthentication()` 清空。**不要把它改成落盘**，否则“重启即消失”就失效了。
- 卡片的倒计时由 `_StudyCoverPageState._syncCardTimer()` 驱动，到期 `setState` 让它消失；改窗口时长只需要改 `StudyGate.graceChoices` 和「课程保护」弹窗文案。
- 卡片过期不等于安全：未设密码时 `888` 随时可以重新加入，真正的保护只有管理员密码。
- 封面显示在所有平台；如只想要 Android，在 `lib/ui/app.dart` 的 `home` 里加 `defaultTargetPlatform == TargetPlatform.android` 条件。
- 应用名/图标只改了 Android；iOS/macOS/Windows 仍是小果影视。
- 更新检查：未注入 `UPDATE_SERVER_URL` 时走 GitHub Releases（fork 仓库），下载的是本 fork 签名兼容的 APK。

---

## 14. 命令速查

```bash
# 环境
export PATH="$HOME/.cache/flutter-sdk/flutter/bin:/opt/android-sdk/cmdline-tools/latest/bin:/opt/android-sdk/platform-tools:$PATH"
export ANDROID_HOME=/opt/android-sdk ANDROID_SDK_ROOT=/opt/android-sdk
export JAVA_HOME=/usr/lib/jvm/java-17-openjdk

# 构建
cd ~/Work/guoapp
BUNDLED_MODULES=bundled-modules/hongguo python3 scripts/build_android.py --abi arm64-v8a

# 安装 / 卸载
adb devices -l
adb -s <serial> install -r dist/android/guoapp-2.0.7+120-arm64-v8a.apk
adb -s <serial> uninstall com.pornshop.player

# 无线调试
adb pair <ip>:<配对端口> <6位码>
adb connect <ip>:<连接端口>

# 静态检查
dart format lib/study lib/ui/app.dart lib/app_build.dart
dart analyze --fatal-infos lib test
flutter test --dart-define=DISABLE_REMOTE_IMAGES=true

# 停掉残留 daemon
cd ~/Work/guoapp/android && ./gradlew --stop
pkill -f KotlinCompileDaemon || true

# APK 校验
/opt/android-sdk/build-tools/36.0.0/aapt2 dump badging dist/android/guoapp-2.0.7+120-arm64-v8a.apk | head -3
/opt/android-sdk/build-tools/36.0.0/apksigner verify --print-certs dist/android/guoapp-2.0.7+120-arm64-v8a.apk | grep SHA-256

# 密钥链接检查
stat -c '%i %h %n' ~/.agents/secrets/qinghe-signing/qinghe-release.jks ~/.android/keys/qinghe-release.jks
stat -c '%i %h %n' ~/.agents/secrets/qinghe-signing/key.properties android/key.properties
```

---

## 15. MCP 调试服务（内置）

### 15.1 开关与连接

- 入口：`设置 › 诊断 › MCP 调试服务`
- 默认端口 **8739**，可改 1024–65535；改端口或重置令牌会自动重启服务
- 地址：`http://<局域网 IP>:<端口>/mcp`，只接受 `POST`，只返回 JSON（不实现 SSE），`GET` 返回 405
- 鉴权：首次启用自动生成 24 字节令牌，只接受两种写法
  - `Authorization: Bearer <token>`
  - `X-Mcp-Token: <token>`
  - `?token=` 已移除，使用它会返回 401
- 开关和令牌存在 SharedPreferences（`mcp.enabled` / `mcp.port` / `mcp.token`），重启应用后如果开着会自动启动
- 卡片里可复制地址、客户端配置 JSON（`mcpServers` 形式）和令牌

```bash
curl -s http://192.168.6.99:8739/mcp \
  -H 'Content-Type: application/json' \
  -H 'Authorization: Bearer <token>' \
  -d '{"jsonrpc":"2.0","id":1,"method":"tools/list"}'
```

### 15.2 工具

| 工具 | 作用 |
|---|---|
| `app_info` | 版本、平台、局域网地址、当前用户、站源与模块数量 |
| `log_list` | `kind=diary/gate/native/all` 的日志尾部 |
| `log_clear` | 清空日记 / 课程入口日志 |
| `network_log_list` | `module.request`、`module.host`、`module.loaded`、`module.empty_catalog`、`module.fingerprint`、`module_load`、`module`、`network.browser_request`、`stream.*` 事件 |
| `module_list` | 已安装模块与加载错误 |
| `module_get` | 读取模块的 `manifest.json` 与 `main.js` |
| `module_debug` | 直接调用站源能力（categories/catalog/search/detail/playback/cover），返回结果和本次请求的追踪事件；detail/playback 可直接传列表返回的带站源前缀 id，detail 额外返回 `chapterCount` 与 `hasCover`，缺封面时用列表缓存回填 |
| `module_logs` | 按站源过滤模块事件（请求、插件日志、封面失败） |
| `module_hosts` | 查看模块已发现的访问域名与当前线路，`clear` 清空记录 |
| `module_import_plugin` | 把 HPP 插件转换为本地模块并安装 |
| `module_validate` | 校验模块包（url / zip_base64 / manifest+script），返回 token |
| `module_save` | 安装或更新模块，默认安装后启用站源 |
| `module_remove` | 卸载模块 |
| `module_set_enabled` | 切换站源开关 |
| `module_search` | 用指定站源真实搜索一次，端到端验证 |
| `source_list` | 站源、分组、限制级、开关与权限 |

资源：`guoapp://api/mcp`（工具摘要）、`guoapp://schema/module`（模块包格式与调试流程）。

### 15.3 安全边界

- 没有 TLS，只应在可信局域网内开启；令牌泄露等于把调试接口交出去，用完可在卡片里重置
- 服务与课程入口解耦：应用启动后即运行，工具在 `LocalStore.runTrusted` 会话里执行；开启 MCP 即视为授权，未输入课程码也能读日志、安装和调试模块，锁屏时同样可操作；令牌是唯一凭证
- 写工具（安装/卸载/切换开关）仍要求管理员身份
- 日志不记录模块请求体或查询参数值；`module.request` 记录方法、路径、host、状态码、耗时、字节数、调用 id 和查询参数名；模块访问域名、模块加载信息、空分类和指纹切换分别记录为 `module.host`、`module.loaded`、`module.empty_catalog`、`module.fingerprint`
- 新增 `module.request` 的位置是 `native/core/provider_host.go` 的 `recordModuleRequest`，`FetchText` 和 `Fetch` 两条路径都会记录

### 15.4 排查模块加载不出来

1. `module_list` 看 `error` 字段（例如“模块未能加载”）
2. `network_log_list {"source":"<id>"}` 过滤该模块的请求与 `module_load`
3. `module_search {"source":"<id>","keyword":"…"}` 直接看引擎返回的错误
4. `module_get` 拉源码，改完 `module_validate` → `module_save` → 再 `module_search`

本地补丁版本用预发布后缀（如 `1.0.2-beta`）：版本比较按 semver 规则，`1.0.1 < 1.0.2-beta < 1.0.2`，上游正式版发布后会自动覆盖本地补丁，不会像同号版本那样挡住更新。Dart 侧在 `isNewerModuleVersion`，Go 侧在 `newerModuleVersion`，两处规则必须保持一致。

实例（2026-12-01）：`huangguoai` 1.0.1 的 `api()` 走 `POST /api/edge/request`，站点返回 `503 接口已停用`；直连 `/api/videos/category/...`、`/api/search`、`/api/ranks/...` 仍然返回 200（结构同为 `{data,status,msg}`），因此表现为“分类能看见、列表和搜索全空”。本机实测：`module_search huangguoai` 报“已尝试 16 个域名，最后错误 HTTP 503”，`network_log_list {"source":"huangguoai"}` 能看到 `TEXT /api/edge/request`。

修法（约 4 行，改 `main.js` 的 `api()`）：

```js
function api(path) {
  const address = siteBaseUrl + path;
  const response = host.fetchText({ url: address, referer: siteBaseUrl + "/", mirrors: urlCandidates(address) });
  return apiReply(response.body);
}
```

用 Go 核心对改后的包实测：`CatalogPage` 24 条、`Search("总裁")` 20 条，均无错误。本地包用 `module_save` 装成 1.0.2 会挡住上游同号更新，建议优先推 `guoapp-modules/huangguoai`，本地验证完再移除本地包。

---

## 16. HPP 插件导入（HPP 1.0）

外部插件仓库：<https://github.com/brady2037/hghub-plugin>、<https://github.com/CoderL98/hghub-plugins>。

### 16.1 入口与流程

- `模块 › 手动 › 导入 HPP 插件`，粘贴订阅清单（`manifest.json`）或单个 `.js` 地址
- 订阅清单格式：`{name, description, plugins:[{id,name,version,url}]}`，相对地址按清单 URL 解析
- 转换在 Go core 完成（action `convertHpp`），产物是普通 guoapp 模块（zip：`manifest.json` + `main.js`），走现有 `prepareModule`/`installModule` 流程
- 也可以用 MCP 的 `module_import_plugin {url|source}` 远程导入并立刻验证

### 16.2 转换规则

- ESM → CommonJS：`export const meta` → `const __meta`，`export default` → `const __factory`；出现其它 `import`/`export` 直接拒绝
- meta 由 goja 执行后取出（不写自定义解析器），能力键由 `__factory(stub)` 的返回值判断
- 模块 id：`hpp-` + 规范化后的插件 id（小写、非法字符转 `-`、最长 32）
- hosts：`meta.linkDomains` + 源码里的 URL 字面量；`linkDomains` 同时写进 `hostSuffixes`，为将来的线路发现预留
- 生成的 `main.js` = `hpp_adapter.js` + 改写后的插件源码 + `module.exports = __guoappHpp(host, __meta, __factory)`

### 16.3 适配层（`native/core/hpp_adapter.js`）

| HPP | guoapp host |
|---|---|
| `host.http.fetch` | `host.fetch`（默认头取 `meta.defaultHeaders`，支持 query/responseType json） |
| `host.storage.get/set/remove`（含 ttlSec） | `host.cacheGet/cacheSet` |
| `host.codec` | `host.utf8Encode/hexEncode/base64Encode` 等 |
| `host.crypto.digest` | 新增 `host.digest` |
| `host.crypto.hmac` | 新增 `host.hmac`（md5/sha1/sha256/sha512） |
| `host.crypto.aesEncrypt/aesDecrypt` | 新增 `host.aesEncrypt/aesDecrypt`（cbc/ecb/ctr/gcm，pkcs7/none） |
| `host.crypto.randomBytes` | `host.randomBytes` |
| `host.log.debug/info/warn/error` | 内部 `log()`，带级别前缀写入诊断日志 |
| `host.storage.delete/keys/clear` | `host.cacheKeys/cacheClear`，`delete` 同 `remove` |
| `host.crypto.randomUUID` | `host.randomBytes` |
| `host.html.parse` + `first/select/find/text/attr` | `host.parseHtml` 的树 + 适配层里的简易选择器（标签/id/class/属性、空格与 `>` 组合、逗号分组） |
| `host.url.origin/absolute/originOf/cleanQuery/validHost` | 当前线路、URL 处理、域名合法性校验 |
| `host.text.str` | 字符串清洗 |
| `host.cover.clean` | 封面绝对地址与 `auth_key` 清理 |
| `host.endpoint.current` | 线路列表中的当前线路；插件提供 `endpoints.list` 或 `endpoints.candidates`（`fixed` / `hosts` / `probe`），适配层负责探测、可用优先排序、10 分钟缓存和失败切换；没有线路能力时回退 `preferredSite()` |
| `host.PluginError` | 保留 code 的 Error |

默认请求会自动补 `Referer` 和 `Origin`，插件可显式覆盖。
HPP 导入默认 `browserFingerprint: true`、`allowEmptyCatalog: true`，插件可通过同名 `meta` 字段关闭。

能力映射：`catalog.getCategories/list` → `categories/catalogPage`，`search.search` → `search`，`media.getDetail` → `detail`，`media.resolvePlayback` → `resolveMedia`。分页游标按 `page → next` 缓存在适配层实例里。

传给插件的 `ctx` 是 `{requestId, deadline: null, signal: null}`：不少插件用 `ctx.deadline === null` 判断“无总预算”，传 0 会被当成已超时（黄果短剧就是这样）。

### 16.4 模块域名、指纹与线路

- **域名发现**：`native/core/module_hosts.go` 把模块申请过的域名记录到 `<dataDir>/module-hosts.json`；`host.requestHost(host)` 现在始终放行并记录，不再作为授权开关。
- **访问限制**：模块抓取不再校验 `manifest.hosts`，镜像、发布页、CDN 自动放行；播放凭证仍只按清单声明域名和 `mediaAuthPaths` 附加。
- **UI**：模块详情展示「已发现域名」和当前线路，可清除记录；不再有「允许访问新域名」开关。
- **MCP**：`module_hosts` 返回已发现域名和当前线路，不再提供 allow/global 参数。
- **浏览器指纹**：HPP 默认走 Chrome 指纹，覆盖模块所有域名和 GET/POST/HEAD；原生模块的 GET/HEAD 遇到 403/451/503 自动切指纹重试一次，POST 仅在带 Cloudflare 特征时重试；成功后记住 source+host。
- **请求头**：App 不再给模块请求自动补 `Referer`/`Origin`/`User-Agent`，也不在缺省时补站点 referer；模块请求原样发出，只有失败后才走指纹或线路兜底。红果的 `video_detail` 曾因此被塞入 `hongguoduanju.com` 的 Origin/Referer 而返回 403。
- **实测**：临时原生模块显式带 `User-Agent: Go-http-client/2.0` 请求 `https://hanime1.me/`，第一次 403，随后自动指纹返回 200，日志为 `module.fingerprint ... 检测到浏览器校验，改用浏览器指纹`；麻豆（`hpp-madou`）此前返回 451，属同一类客户端指纹拦截，改用指纹后分类与列表正常。
- **线路**：适配层优先询问 `endpoints.candidates`，按可用性排序并缓存 10 分钟；当前线路网络失败或 5xx 时自动切下一条。`preferredSite` 只作为没有线路能力时的兜底。
- **日志**：`module.host`、`module.loaded`、`module.empty_catalog`、`network.browser_request`、`module.fingerprint`、`endpoint` / `endpoint switch`。

### 16.5 已知限制

- 封面带 `transform`（AES-CBC）时保留地址，由 core 的 `nativeDecodeCover` 解密：里面已内置黄果的 key/iv（`f5d965df75336270` / `97b60394abc2fbe1`），并兼容 `Salted__`、文本 data URL 与 XOR 兜底
- 其他站点用不同 key 时仍需通用变换：要么让模块自己解密后返回 `data:` 地址（core 封面链路目前只接受 http/https），要么给 cover 增加声明式 transform
- `HPP 的 home/feed/comments` 不映射，只提供分类、搜索、详情、播放
- 插件执行在现有模块沙箱内，可访问任意 http(s) 地址；播放凭证仍只按清单声明域名附加
- 媒体流证书错误默认放行一次（用户明确接受），只影响媒体流，不放宽普通请求
- 旧视频 CDN 失效时，插件会先探测 stream 并返回「该视频线路已失效」；`t0.97img.com` 等 CDN 带宽不足时仍可能卡顿，这是站点/CDN 吞吐问题
- 个别站点在改用浏览器指纹后仍会按出口 IP 风控（实测 4kav 的搜索、hanime1 的首页；设备 curl 带浏览器 UA 也 403），属于站点策略，不是适配层问题
- 系统 DNS 失败时才回退 DoH，DoH 优先阿里、其次 Google；部分域名在阿里 DoH 上拿到的是被污染的 A 记录（如 `madou.club` 返回 `108.160.169.175`），这种回退只保证能连上，不保证地址正确
- 红果 `video_detail` 曾因模块请求被注入 `hongguoduanju.com` 的 Referer/Origin 而返回 403，只能回落网页详情；2.0.7+123 移除默认头注入后实测 200、播放正常
- 红果设备注册依赖 `log.snssdk.com`；代理规则拦截时注册失败、详情会回落网页，放行 `*.snssdk.com` 后正常

### 16.6 模块运行时变化

- `jsProvider.call` 现在会解包 Promise（`settleModuleValue`），所以模块函数可以是 async；原有同步模块不受影响
- 新增 host 工具 `digest(algorithm, bytes)`（md5/sha1/sha256）

### 16.7 红果“只有声音”（已由上游修复）

上游 `2.0.7+119` 的播放器修复已覆盖“有画面尺寸但不上报视频轨”的红果链路；本 fork 在 `2.0.8-beta+148` 移除了自己的 `_videoSize` 兜底，实机验证《咱家剑宗团宠小师妹》第 1 集正常出画面。历史实现仅作记录：
- `audio` getter 曾增加 `_videoSize == null` 条件；
- `PlayerVideo` 曾在拿到画面尺寸时优先渲染视频；
- 切换分集时重置画面尺寸。

### 16.8 适配层自动升级

- 导入时 `convertHpp` 把插件原始源码以 `source.js` 写进安装包，`installModule` 取出后存到 `<dataDir>/hpp-sources/<模块id>.js`，同时写 `<模块id>.version`
- 启动时 `upgradeHppModules` 比对版本：`version` 与 `hppAdapterVersion` 不一致就重新 `convertHpp` + `installModule`，并清掉该源分类/目录缓存
- 改适配层后把 `hppAdapterVersion` 加一，已安装插件下次启动自动更新
- 早期导入的模块没有 `source.js`，需要手动重新导入一次才会纳入自动升级

### 16.9 插件运行时全局对象

- `native/core/module_globals.go`：在每个 JS 实例创建模块包装器之前注入 `console`、`URL`、`URLSearchParams`、`atob`/`btoa`、`crypto.getRandomValues`/`randomUUID`、`TextEncoder`/`TextDecoder`、`queueMicrotask`、`setTimeout`/`clearTimeout`
- 实现基于宿主函数（`resolveUrl`、`parseUrl`、`base64Encode/Decode`、`utf8Encode/Decode`、`randomBytes`、`sleep`、`log`），注入后删除临时全局 `__host`
- `setTimeout` 用宿主 `sleep` 实现：回调在本线程同步执行，并受调用超时约束

### 16.10 插件 Cookie 罐

- 每个 `jsProvider` 自带 `net/http/cookiejar`；`jsProvider.fetch` 在请求前按 URL 附加 Cookie，响应后写入 `Set-Cookie`
- 对应 HPP 的 `credentials`：默认 `include`，`omit` 时跳过
- 适配层把 `credentials` 透传给 `host.fetch`；分类接口补传 `({}, context)`，避免插件读 `ctx.signal` 报错

### 16.11 插件兼容细节

- `host.storage.*` 统一返回 Promise（缺失键 resolve 为 `undefined`），兼容 `.catch/.then` 写法
- 调用上下文 `ctx.signal` 是带 `aborted` 只读属性的对象，值来自当前调用的取消状态
- 分集 `videoUrl` 编码为 `播放列表id::分集id`，`resolveMedia` 再拆开并把 `playlistId` 传给插件
- 没有 `catalog` 但提供 `home.getSections` 的插件，用首页内容填充“全部”

### 16.12 当前模块清单（2.0.7+124）

- 内置：`hongguo`（模块 1.0.11，内置 App 版本 7.4.7.32）
- 官方：`beabox`、`chaoliu`、`dsd`、`duanju-one`、`hanime1`、`heitao`、`huangdou`、`huangju`、`jinguoduanju`、`missav`、`yeguo`
- HPP：`hpp-huangguo`（本地增强版）、`hpp-avtoday`、`hpp-madou`、`hpp-pornhub`、`hpp-xhamster`
- 未安装：`sorani`（用户明确不处理）
- 官方模块安装：按 `guoapp-modules/index` 的 `repo` + `tag` 取 `manifest.json` / `main.js`，走 `module_save`

### 16.13 软件源（索引与 HGHub 订阅）

- 存储：`settings.json` 的 `moduleSources`（`[{id,name,url,type}]`）与 `moduleSourceCurrent`；内置源 id 为 `builtin`，url 为空时走原生内置的 8 个索引镜像。
- 添加源时用原生 `fetchText` 拉一次 JSON，按 `modules` / `plugins` 字段判定 `index` / `hpp`；索引地址只出现在添加对话框，列表只显示名称与类型。
- 加载：`index` 源走 `moduleIndex(url)`（原生 `moduleStore`），`hpp` 源走 `HppImporter.subscription`；`HppImporter.textFetcher` 在 `app.dart` 初始化时指向原生 `fetchText`，订阅与插件源码都不再走 Dart `HttpClient`。
- 安装：索引模块 `prepareModule(indexed, indexUrl)`；HPP 插件 `HppImporter.source` → `convertHpp` → `applyModuleInstall`。
- HPP 插件模块 id 与原生 `hppModuleID` 规则一致（`hpp-` + 规范化、最长 32）。
- 删除自定义源会回退官方源；当前源持久化，重启后保持。

### 16.14 全部站源面板

- 长按站源进入编辑：卡片抖动、右上角出现 ×、拖拽时其他卡片以 180ms 动画实时让位，松手保存 `sourceOrder`。
- × 是禁用（`setSourceEnabled(false)`），不是卸载；卸载仍在模块管理页。
- 内置红果不显示 ×；禁用当前站源后自动切回红果。
- 非编辑模式保持原 `GridView`；电视端不启用编辑。

### 16.15 应用更新检测

- 未配置 `UPDATE_SERVER_URL` 时读取 `https://api.github.com/repos/yegetables/guoapp/releases/latest`。
- tag `app-v2.0.7-124` 解析为版本 `2.0.7+124`，按构建号比较；跳过 draft / prerelease。
- 按平台后缀匹配资产（如 `-arm64-v8a.apk`），发布页必须属于 `https://github.com/yegetables/guoapp/releases/`。
- 已发布 `app-v2.0.7-124`；设备版本高于 latest 时显示已是最新。

### 16.16 2.0.7+124 同步上游

- 上游 `853e67c`（#328 Android 10+ ExoPlayer SurfaceView 直通输出、待机功耗）与 `2dec26a`（#323 下载切集预加载与无缝续播）。
- 冲突 `MainActivity.kt` 按并集解决：保留 `duanju/lifecycle` channel，同时注册 `ExoSurfaceViewFactory`。

## 17. 插件侧适配与记录

站点适配优先改插件（本地增强版存于 `~/Work/guoapp-plugins/`），每次改动记录在该目录的 `CHANGELOG.md`；可下沉到 App 适配层的候选同步到 `HPP.md`。
