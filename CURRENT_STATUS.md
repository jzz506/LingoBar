# CURRENT_STATUS

版本：Phase 0.1 / P0-019 / 2026-11-30
日期：2026-11-30
阶段：Phase 0.1（Specification Hardening）+ P0-001 至 P0-017B-R2 + P0-018（简体中文界面与权限刷新）+ P0-019（划词读取与截图覆盖层修复）
状态：**已归档（2026-11-30，tag `archive-v1.0`）——不再维护**；作者已改用 EasyDict。详见 [FINAL_ARCHIVE_REPORT.md](FINAL_ARCHIVE_REPORT.md)。
结论：**P0-019 修复两条核心工作流：划词读取改为 app-scoped AX 优先（system-wide 兼容回退），截图覆盖层改为幂等延迟 teardown。425 tests、Release 3.8 MB、arm64、Info.plist、ad-hoc 签名与 stable-local DR 均通过；真实划词/截图拖拽/GUI 验收仍 USER GUI VERIFIED NOT RUN。P0-013 CoreKit 覆盖率 78.19%（llvm-cov 单二进制口径）< 80% 仍为 BLOCKED。**

历史结论（P0-018）：**P0-018 完成全应用简体中文化（菜单栏、六页设置、输入窗、翻译面板、OCR 结果、权限说明、日志与错误）与 Accessibility 权限刷新修复。403 tests、Release 3.7 MB、arm64、ad-hoc 签名通过；权限状态区分 authorized/denied/notDetermined/unknown，从系统设置返回时自动刷新，不自动申请、不伪造授权。真实 TCC 授权/撤销、六页中文布局、菜单/设置页交互仍 USER GUI VERIFIED NOT RUN；仅输入翻译曾通过。P0-013 CoreKit 79.31% < 80% 仍为 BLOCKED。**

## 1. 已完成

### 1.1 Bob 功能盘点

- 读取 Bob.app 1.22.0（build 265）的 `Info.plist`、`Bob.sdef`、`en.lproj/Localizable.strings`（863 条）与公开帮助文档，未启动 GUI、未操作键鼠、未读取用户私有数据。
- 覆盖翻译、OCR、原图翻译、Provider、插件、系统集成、历史/收藏/词典/朗读、设置与权限。
- 形成 96 项功能矩阵，全部映射到 P0–P3 或明确标记为不复制项；见 [FEATURE_MATRIX.md](FEATURE_MATRIX.md)。

### 1.2 官方文档证据

- 版本与变更：<https://bobtranslate.com/general/changelog.html>
- 翻译指南：<https://bobtranslate.com/guide/quickstart/translate.html>
- OCR 指南：<https://bobtranslate.com/guide/quickstart/ocr.html>
- 服务清单：<https://bobtranslate.com/service/>
- 服务管理：<https://bobtranslate.com/guide/advance/service.html>
- 插件规范：<https://bobtranslate.com/plugin/quickstart/translate.html>、<https://bobtranslate.com/plugin/quickstart/ocr.html>、<https://bobtranslate.com/plugin/quickstart/info.html>
- AppleScript：<https://bobtranslate.com/guide/integration/applescript.html>
- Raycast：<https://bobtranslate.com/guide/integration/raycast.html>
- BobHelper：<https://bobtranslate.com/guide/advance/bobhelper.html>
- FAQ：<https://bobtranslate.com/faq/>

### 1.3 Provider 合规调查

- 已核查 OpenAI、Anthropic、Google Gemini、DeepSeek、Kimi、智谱 GLM、阿里 Qwen/DashScope、Ollama、LM Studio、GitHub Copilot。
- 结论：消费级会员（ChatGPT Plus、Claude Pro/Max、Gemini CLI/Code Assist、Qwen Code、GLM Coding Plan、Kimi 会员、Copilot）均不能作为第三方应用的通用 API；官方路径是 API Key 或本地模型。OpenAI 的 “Sign in with ChatGPT” 额度共享是否向 LingoBar 开放为 `UNVERIFIED`。
- 见 [PROVIDER_COMPATIBILITY.md](PROVIDER_COMPATIBILITY.md)。

### 1.4 技术可行性

已通过本机 SDK 头文件/`swiftinterface` 与无头探针验证：

- SwiftUI/AppKit、Vision、ScreenCaptureKit、Accessibility、NaturalLanguage、AVFoundation、Security、JavaScriptCore、Translation、Carbon 框架存在且可导入。
- Vision `RecognizeDocumentsRequest`（macOS 26+）可返回段落与 bounding box；`VNRecognizeTextRequest` 中英 OCR 可返回归一化坐标。
- ScreenCaptureKit `SCScreenshotManager.captureImage`、`SCContentFilter` 可编译。
- Carbon `RegisterEventHotKey`、AX `AXUIElementCopyAttributeValue`、`AXIsProcessTrustedWithOptions`、`NSPasteboard`、`SecItemCopyMatching`、`NSPanel` 可编译。
- 仅 CLT 可编译 SwiftUI 可执行文件；SwiftData 宏不可用；XCTest 不可用，Swift Testing 可用。
- 未实测：真实屏幕录制、真实全局快捷键注册、真实 NSPanel 显示/点外部关闭/跨桌面钉住、原图翻译渲染。这些需要 P0 运行或人工 GUI 验收。Keychain 写入已在 P0-002 用独立测试 service 验证；生产 service 未被测试触碰。P0-003 只验证 Carbon API 可编译及 Mock 行为，未调用 `RegisterEventHotKey`。P0-005 用离屏 `NSHostingView` 验证布局，用 Mock `PanelDismissEventSource` 验证关闭策略；未创建 `NSPanel`，未安装 NSEvent monitor。

### 1.5 Phase 0.1 修订（2026-11-24）

- **定位**：LingoBar 是个人使用优先的 macOS 菜单栏翻译与 OCR 工具；第一用户是软件所有者本人；Bob 1.22.0 是长期参考基线，不是逐项复制合同。
- **P0 范围**：只承诺四条核心旅程（跨应用划词、输入框翻译、截图翻译、截图 OCR）+ SwiftPM/AppKit/SwiftUI、SQLite/Keychain、全局快捷键、AX 取词、悬浮窗、Provider 抽象/Mock/OpenAI-compatible/Ollama/LM Studio、Vision OCR、基础结果展示、权限检测、日志脱敏。
- **阶段调整**：历史完整功能、收藏 UI、ECDICT、TTS、二维码 → P1；智能段落完整算法、多列/表格、原图翻译、JS 插件、AppleScript/Shortcuts/Raycast → P2；Anthropic/Gemini 原生适配器 → P1。
- **矩阵计数**：96 项不变；阶段计数改为 **P0 33 / P1 43 / P2 19 / P3 1**。矩阵是长期参考，不代表 96 项都要在 P0 完成。
- **Provider**：P0 的适配器为 5 个：Mock、通用 OpenAI-compatible、Ollama、LM Studio、可选 Apple Translation；矩阵 P0 Provider 功能行为 5 条（PRV-59/60/68/69/72），其中 PRV-72 是通用连接/错误/流式能力，不是独立适配器；OpenAI/DeepSeek/Kimi/GLM/Qwen 的命名预设与原生适配、PRV-71 企业代理/网关放 P1；四态 C/D/M/V 分开记录。
- **剪贴板**：回退默认关闭；先完整快照再发 `⌘C`；无法快照则放弃且不清空；覆盖多类型/多 item；changeCount 并发保护；secure input 不发送；不承诺字节级恢复。
- **性能**：150ms 只定义 `hotkey_to_panel_visible`；`selection_acquisition`、`provider_first_token`、`provider_completion`、`ocr_total` 分别记录。
- **科研 OCR**：新增合成 fixture 专项，记录 CER/WER、关键 token、阅读顺序、bbox；不把公式语义理解作为承诺，不自动修正冒充正确。
- **插件**：明确 XPC ≠ OS 沙盒；Entitlements/API 白名单/Keychain/文件/网络/资源限制/负向测试未验证前，R-12 保持 Open。
- **验证边界**：区分 `ENGINEERING VERIFIED` 与 `USER GUI VERIFIED`；未批准的 GUI 测试标 `NOT RUN`。

### 1.6 P0-001 可构建骨架（2026-11-24）

- 分支：`feature/p0-001-app-skeleton`；提交信息：`feat: add buildable macOS app skeleton`。
- 目标图：`LingoBarApp → CoreKit`；`CoreKitTests → CoreKit`；无外部依赖、无 XCTest、无 SwiftData。
- `swift build --scratch-path .build`：通过。
- `swift test`（CLT Swift Testing）：1 个测试通过；`-F` 之外还需 `-load-plugin-library .../TestingMacros.dylib`，命令见 README。
- `bash scripts/build-app.sh`：产出 `build/LingoBar.app`；`plutil -lint` 通过；`file` 为 `Mach-O 64-bit executable arm64`；`lipo -archs` 为 `arm64`；ad-hoc 签名 `codesign --verify --deep --strict` 通过。
- 脚本从 `/tmp` 调用仍能定位项目根并重建，验证了 cwd 独立性；未启动 App。
- 临时 Bundle ID：`com.lingobar.LingoBar`，分发前必须确认。
- 未实现：翻译、OCR、SQLite、Keychain、日志框架、全局快捷键、权限请求、真实 Provider。

### 1.7 P0-002 核心基础设施（2026-11-24）

- 分支：`feature/p0-002-core-infrastructure`；基于 P0-001 HEAD `8acfd8f`；提交信息：`feat: add core models and secure storage foundation`。
- 模型：`TranslationRequest/Result`、`PromptConfig`、`Usage`、`ProviderConfig`、`AppSettings`、`HistoryItem`；全部 Codable/Sendable，`description` 不含原文、译文、Prompt 或 Key。
- 存储：SQLite3 + WAL + 外键 + busy timeout；`schema_migrations` 记录版本；每个 migration 在 `BEGIN IMMEDIATE`/`COMMIT`/`ROLLBACK` 中执行；默认 v1 只建 `history`、`favorites` 与索引；`NSLock` 串行化；close 后操作报 `.closed`。
- 历史默认关闭：`AppSettings.historyEnabled=false`；本轮没有任何 history 写入 API，App 启动不创建数据库。
- Keychain：`KeychainStore` 支持可注入 service、upsert/get/update/delete、`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`、不同步 iCloud、错误只含 OSStatus。
- 日志：`LogRedactor` 对 URL query、`sk-`、`Bearer`、Cookie/Authorization 等脱敏；OSLog 以 `privacy: .private` 输出；不记录原文/译文。
- 测试：22 个 Swift Testing 全部通过；覆盖迁移幂等/回滚/Schema、8 路并发读、Codable、Keychain CRUD/隔离、脱敏与 description 隐私。
- 构建：`swift build` 通过；`bash scripts/build-app.sh` 产出 412K `build/LingoBar.app`，Info.plist lint、arm64、ad-hoc 签名校验通过；未启动 App。
- 未实现：Provider 网络请求、翻译编排、UI、快捷键、OCR、历史/收藏 UI、真实 API 调用。

### 1.8 P0-003 全局快捷键基础设施（2026-11-24）

- 分支：`feature/p0-003-hotkeys`；基于 P0-002 HEAD `b457776`；提交信息：`feat: add global hotkey and shortcut recording infrastructure`。
- `KeyCombo`：物理 macOS key code + Command/Option/Control/Shift；Codable/Equatable/Hashable/Sendable；支持 `Option+D`、`⌥D`、`⇧⌥S` 等 canonical 解析；`display` 输出固定顺序；拒绝 modifier-only、无 modifier、未知键与未知 flag。
- 默认映射：selection `⌥D`、input `⌥A`、screenshot `⌥S`、screenshot OCR `⇧⌥S`、silent screenshot OCR `⌥C`；仅配置值，不自动注册。
- `HotkeyManager`：`HotkeyRegistrar` 注入；内部重复组合检测；同物理键不同 modifier 允许；替换先注册新 token，成功后注销旧 token；旧注销失败则回滚新 token 并保留旧映射；注销幂等；Carbon 错误映射为 typed error。
- `CarbonHotkeyRegistrar`：signature `LGBR`；`RegisterEventHotKey`/`UnregisterEventHotKey`/`InstallEventHandler`/`GetApplicationEventTarget`；`eventHotKeyExistsErr` → `.carbonConflict`；已编译但本轮从未构造或调用。
- `ShortcutRecorder`：纯状态机 + `ShortcutEventSource` 注入；显式 begin/end/cancel；Escape 取消；modifier-only、无 modifier、未知键拒绝；带 modifier 的 Return/Enter 可录制；被拒事件保持录制。
- `AppKitShortcutEventSource`：`NSEvent.addLocalMonitorForEvents(matching:.keyDown)` 适配器，`stop()` 可靠移除 monitor；已编译但本轮从未 start，无真实键盘事件被捕获。
- 测试：**53 tests passed，0 failures**（22 个回归 + 31 个新增）；含五默认、解析/显示/Codable、内部重复、Carbon 冲突、替换失败保留旧、回滚、注销幂等、错误映射、录制生命周期与清理。
- 构建：`swift build` 通过；`bash scripts/build-app.sh` 产出 596K `build/LingoBar.app`，Info.plist lint、arm64、ad-hoc 签名校验通过；未启动 App。
- 未实现：真实全局快捷键注册、SettingsView/录制 UI、快捷键持久化、BobHelper、P0-004 取词。

### 1.9 P0-004 跨应用取词与剪贴板快照（2026-11-24）

- 分支：`feature/p0-004-selection-capture`；基于 P0-003 HEAD `c9f1abb`；提交信息：`feat: add safe cross-app selection capture`。
- `SelectionReader`：AX 优先；先记录 frontmost PID，再用 `AXIsProcessTrustedWithOptions(prompt:false)` 检查信任；读取 focused element 的 `kAXSelectedTextAttribute`，不可用时用 `kAXSelectedTextRangeAttribute` + `kAXValueAttribute`，按 UTF-16 `NSRange` 校验并截取；前后各检查一次 frontmost PID；保留 Unicode 与换行，仅以空白字符判断 noSelection。
- `AccessibilitySelecting` 为可注入协议；生产 `SystemAccessibilityClient` 使用 `AXUIElementCreateSystemWide`、`AXUIElementCopyAttributeValue`、`AXUIElementSetMessagingTimeout(0.1)`；不弹权限框、不访问剪贴板。AX 错误映射：`kAXErrorAPIDisabled` → permissionDenied，`kAXErrorCannotComplete` → timeout，缺失/不支持属性继续 range+value，invalid element 重新检查焦点后才决定 noSelection。
- `PasteboardSnapshot`：遍历全部 `NSPasteboardItems` 与每个 item 的全部可用 type，逐项 `Data` 保存；保持 item/type 顺序；记录 `changeCount` 并在读取后复核；任何 item/type 读取返回 nil 即 abort，不 clear、不发复制；覆盖 text、RTF、HTML、PNG、file URL、多 item 与空剪贴板。
- `PasteboardSnapshotter.restore`：只在 `changeCount` 等于复制后观测值时恢复；构建全部 NSPasteboardItem 成功后才 `clearContents` + `writeObjects`；用户新复制不被旧快照覆盖；不宣称原子事务。
- `ClipboardFallback`：默认 `.disabled`；显式启用后依次检查 AX 信任、secure input、frontmost PID、快照、焦点与 changeCount，再调用注入的复制命令；150ms 超时/10ms 轮询；读取文本后复核焦点与剪贴板所有权，仅在仍属于本次复制时恢复；读取不到文本（可能是非文本的新写入）时不恢复，避免覆盖用户新内容；超时、读失败、空白文本、焦点变化、并发新复制、复制失败均有 typed error。`CGEventCopyCommandSender` 已编译但从未调用。
- 测试：**85 tests passed，0 failures**（53 个回归 + 32 个新增）；覆盖 AX 成功/range+value/空/无权限/超时/焦点变化/无效 element、多 item 多类型字节级快照、变更检测、abort、恢复顺序、并发不覆盖、回退默认关闭/secure input/成功/超时/读失败/空白/复制失败/部分复制清理，以及非文本新写入不被恢复覆盖。
- 构建：`swift build` 通过；`bash scripts/build-app.sh` 产出 696K `build/LingoBar.app`，Info.plist lint、arm64、ad-hoc 签名校验通过；未启动 App。
- 未实现/未验证：真实 AX 取词、真实 NSPasteboard 快照与恢复、真实 CGEvent 复制、GUI 验收；惰性/私有/超大类型仍可能快照失败；恢复与外部写入之间仍有不可消除的竞态。

### 1.10 P0-005 悬浮翻译面板基础设施（2026-11-24）

- 分支：`feature/p0-005-floating-panel`；基于 P0-004 HEAD `ece24f4`；提交信息：`feat: add floating translation panel`。
- `PanelPositioner`：纯函数，注入 `PanelScreenGeometry`、鼠标点、模式与上一位置；支持 nearMouse/center/top/bottom/left/right/previous；按鼠标所在屏选择，鼠标在全部屏幕外回退首屏居中；负坐标副屏正常；最终夹取到 `visibleFrame`。
- 尺寸：宽度 320–900，默认 420；高度自适应内容；默认上限 70% 可见高度，可切 100%；显示器窄于 320 时以显示器为准；空屏返回 `.zero`。
- `TranslationPanelState`：isVisible/isPinned/width/maximumHeightMode/fontScale 0.8–1.6/positioningMode/content/source/target/provider；show/hide/close 清 pin；宽度与字号边界夹取；`PanelKeyboardMapper` 仅映射 Esc、⌘W、⌘P、⌘R、⌘=/⌘⇧=/keypad+、⌘-/keypad-，不含 ⌘S。
- `FloatingPanel`：NSPanel `.nonactivatingPanel/.borderless/.resizable`、`.floating`、`.canJoinAllSpaces/.fullScreenAuxiliary`、hidesOnDeactivate=false、becomesKeyOnlyIfNeeded=true、背景可拖动、a11y label/role；键盘命令在面板本地处理。
- `FloatingPanelController`：懒创建单实例；show/hide/close/update；内容/字号变化通过 `onLayoutChange` 重新适配；`store.onClose` 与 panel/dismiss 回调均弱引用，避免循环；deinit 在 MainActor 清理。
- 关闭：`PanelDismissEventSource` 协议 + `PanelDismissCoordinator`；未钉住时 outsideClick/resignActive 可关闭，钉住时忽略；生产 `AppKitPanelDismissEventSource` 使用 global/local NSEvent monitor + didResignActive selector，已编译但从未安装。
- 视图：`TranslationView` 包含 header（源/目标/provider/pin/close）、主区 empty/loading/results/error、footer（状态/重试/复制）；多 provider 卡片、流式标记、长文本 `ScrollView`、`textSelection`；无回调时按钮禁用，不伪造 provider 结果。
- 测试：**113 tests passed，0 failures**（P0-001–004 共 85 个回归 + 28 个面板新增）；覆盖位置模式/边缘夹取/负坐标/多屏/鼠标屏幕外/超尺寸/窄屏、状态初始化/显示隐藏/钉住/关闭/字号边界/键盘映射、Mock 关闭协调器、NSHostingView 离屏空/加载/结果/错误/多卡/长文本/字号布局。
- 构建：`swift build` 通过；`bash scripts/build-app.sh` 产出 **832K** `build/LingoBar.app`，Info.plist lint、arm64、ad-hoc 签名校验通过；未启动 App，未创建 NSPanel。
- 未实现/未验证：真实 NSPanel 显示、跨桌面钉住、点外部关闭、键盘焦点、层级增强（P1）、真实 GUI 布局；面板偏好仅内存；`⌘S` 收藏仍为 P1。

### 1.11 P0-006 Provider 抽象与首批适配器（2026-11-24）

- 分支：`feature/p0-006-provider-abstraction`；基于 P0-005 HEAD `7618142`；提交信息：`feat: add provider abstraction and initial adapters`。
- 新 target：`TranslationKit`，依赖 `CoreKit`；`TranslationKitTests` 依赖 `TranslationKit` + `CoreKit`；不引入第三方依赖。
- `TranslationProvider`：`ProviderDescriptor`/`ProviderCapabilities`、`validate`、`translate`、`stream -> AsyncThrowingStream<ProviderEvent, Error>`；`ProviderEvent.delta/usage/completed`；typed `ProviderError` 覆盖配置、端点、认证、限流、服务端、超时、取消、连接、解码、空响应、流不完整等；`ProviderCredentialStore` 可注入（生产 Keychain，测试 InMemory）。
- `ProviderRegistry`：注册/按 ID 查找/能力发现/配置解析/启用状态/确定性排序；重复 ID、未知类型、禁用、缺 model、缺 Base URL 均返回 typed error。
- `OpenAICompatibleProvider`：默认 `https://api.openai.com/v1`，POST `/chat/completions`；可选 Bearer；模型、system/user Prompt、源/目标语言、stream；非流式与 SSE 共用解析；401/403/429（含 Retry-After）/5xx/4xx 映射；不自动重试；错误不含响应体。
- `LocalOpenAIProvider`：Ollama `http://localhost:11434/v1`、LM Studio `http://localhost:1234/v1`；无 Key；只允许 loopback；本地未启动时返回可读 `.connection` 错误，不崩溃。
- `MockProvider`：确定性 `[MOCK TRANSLATION]` 输出，支持流式/非流式/延迟/错误/取消，零网络、零凭证；`AsyncThrowingStream(unfolding:)` 响应 consumer cancellation。
- HTTP/SSE：`URLSessionConfiguration.ephemeral`、无 cache/cookies、8MB 响应上限、跨源 redirect 拒绝、TLS/超时/取消映射；SSE 处理 UTF-8 跨 chunk、CRLF/LF、multiline data、`[DONE]`、delta、usage、畸形事件与缓冲上限。
- 安全：API Key 只通过 `ProviderCredentialStore` 读取；`ProviderConfig` Codable 不含 Key；不写 SQLite；不打印原文/译文/Authorization/Cookie；错误只含状态码/请求 ID/脱敏 URL；拒绝 `file://`/`javascript:`/userinfo/远程明文 HTTP/URL query 凭证；不实现 OAuth 或会员凭证复用。
- 首次启动：`ProviderPresets.firstRun()` 只启用 Mock；Ollama/LM Studio 为本地 preset、默认关闭、无 model、无 Key；远程付费 Provider 不创建、不自动调用。
- 测试：**173 tests passed，0 failures**（CoreKit 113 + TranslationKit 60）；覆盖非流式/SSE/Unicode 分块/CRLF/multiline/`[DONE]`/缺 `[DONE]`/401/403/429/Retry-After/5xx/空响应/畸形 JSON/超时/取消/本地连接拒绝/非法 URL/凭证脱敏/重复 ID/缺 model/缺 Base URL/Mock 确定性/端点规范化/redirect 策略。
- 构建：`swift build` 通过；`bash scripts/build-app.sh` 产出 **832K** `build/LingoBar.app`，Info.plist lint、arm64、ad-hoc 签名校验通过；未启动 App、未发送真实网络请求、未读取生产 Keychain。
- 未实现/未验证：TranslationOrchestrator（P0-007）、Apple Translation（P0-008）、真实 Provider 网络请求/真实 Key、Provider 配置持久化、Provider 管理 UI。

### 1.12 P0-007 并行翻译编排（2026-11-24）

- 分支：`feature/p0-007-orchestration`；基于 P0-006 HEAD `36d95be`；提交信息：`feat: add parallel translation orchestration`。
- `TranslationOrchestrator`：单次最多 12 个 Provider；按 `sortOrder`/ID 分批并发；每 Provider 独立超时（默认 30s）；部分成功保留；结果按配置顺序返回。
- `ProviderRun`：记录 `id/providerID/displayName/sortOrder/state/result/error/duration`；状态为 `succeeded/failed/timedOut/cancelled`；错误为 `configuration/provider/timeout/cancelled`，不含原文/译文/凭证。
- 取消：调用方取消会取消所有在途子任务；已完成/已取消的 run 返回，不留下 detached task。超时只标记该 run，不拖垮整体。
- 边界：空集合、重复配置 ID、超过 12 个 Provider 返回 typed `OrchestrationError`；配置无效/未知 Provider 记为单 run 失败，不影响其他 Provider。
- 测试：**179 tests passed，0 failures**（CoreKit 113 + TranslationKit 66）；新增 6 个编排测试：快/慢/失败三 Provider 部分成功与排序、超时隔离、取消无悬挂、无效配置单点失败、空/超限拒绝、重复 ID 拒绝。
- 构建：`swift build` 通过；未启动 App、未发送真实网络请求、未读取生产 Keychain。
- 未实现：流式结果聚合到 UI、Provider 管理、重试策略、真实 Provider 验证。

### 1.13 P0-008 Apple Translation 适配器（2026-11-24）

- 分支：`feature/p0-008-apple-translation`；基于 P0-007 HEAD `26242e1`；提交信息：`feat: add Apple Translation adapter`。
- 新增 `Sources/TranslationKit/Providers/AppleTranslationProvider.swift`：`AppleTranslationProvider`（`@available(macOS 15.0, *)`）、`AppleLanguageAvailabilityChecking`、`AppleTranslationSessionFactory`、`AppleTranslationSession`。
- 可用性三态：`installed`（可翻译）、`supported`（语言对支持但语言包未安装）、`unsupported`。`supported` 与 `unsupported` 都返回 typed `.unsupported`，**绝不自动下载语言包**；文案提示用户到系统设置安装。
- 系统实现：`SystemAppleLanguageAvailability` 使用 `LanguageAvailability.status(from:to:)`（macOS 15+）；`SystemAppleTranslationSessionFactory` 使用 `TranslationSession(installedSource:target:)`（macOS 26+）；15–25 的生产 headless session 需由宿主用 SwiftUI `.translationTask` 注入，当前未实现，因此 15–25 只提供可用性检查与可注入工厂。
- 请求边界：必须显式提供 source language，否则 `.invalidConfiguration`；空译文 `.emptyResponse`；取消映射 `.cancelled`；其他系统错误映射为不含原文/译文的 `.unsupported`。
- 流式：协议要求的 `stream` 通过一次 `translate` 产生单个 `.completed` 事件；不伪造增量。
- 测试：**187 tests passed，0 failures**（CoreKit 113 + TranslationKit 74）；新增 8 个 Apple 测试：installed 成功、supported 不创建 session/不下载、unsupported、缺 source、空输出、取消、单 completed 流、错误 kind。
- 构建：`swift build` 通过；未调用真实系统翻译、未下载语言包、未读取真实 Key、未启动 GUI。
- 未验证：真实 Apple Translation 译文质量、语言包下载流程、macOS 15–25 `.translationTask` 宿主桥接、GUI 中的禁用/隐藏状态。

### 1.14 P0-009 截图与选区基础设施（2026-11-24）

- 分支：`feature/p0-009-screen-capture`；基于 P0-008 HEAD `47f9585`。
- 新增 `Sources/CoreKit/Capture/ScreenCoordinateMapper.swift`：`ScreenDescriptor`（displayID、全局 Quartz 点 frame、像素宽高、独立 scaleX/scaleY）；点→屏查找；选区裁剪到屏；全局点→局部像素（`.integral`）；像素→全局点往返；负坐标屏、Retina 与混合缩放均支持。
- 新增 `Sources/CoreKit/Capture/SelectionOverlay.swift`：`SelectionOverlayModel` 无头状态机（idle/selecting/completed/cancelled）；begin 必须落在某屏，update 夹取到起始屏，finish 产 `ScreenSelection`（含像素矩形），单击/零面积自动取消，`cancel`/`reset` 清理。AppKit 覆盖层本身未创建。
- 新增 `Sources/CoreKit/Capture/WindowDetector.swift`：`ShareableWindow` 只保留 id/frame/layer/isOnScreen/title?/ownerBundleID?；策略为 `layer == 0`、on-screen、非空 frame、包含鼠标点、排除自身 bundle；同点多窗按面积升序、id 兜底；`SystemShareableContentProvider` 映射 `SCShareableContent.windows`（未调用）。
- 新增 `Sources/CoreKit/Capture/ScreenCaptureService.swift`：`ScreenCapturing` 协议；`SystemScreenCaptureService` 先 `CGPreflightScreenCaptureAccess`，枚举 SCDisplay，配置像素宽高、隐藏光标/音频，`SCScreenshotManager.captureImage` 后按像素矩形 `CGImage.cropping`；typed `.permissionDenied/.noDisplay/.invalidSelection/.captureFailed`。
- 测试：新增 14 个（总计 **201**：CoreKit 127 + TranslationKit 74）；覆盖 Retina、负原点、裁剪、空/屏外拒绝、像素往返、屏幕查找、选区完成/夹取/取消/单击/屏外、窗口层/可见/面积/owner 排除。
- 构建：`swift build` 通过；`swift test` 201 passed；`bash scripts/build-app.sh` 产出 **928K** `.app`，arm64、Info.plist lint、ad-hoc codesign 通过。
- **未执行**：真实屏幕录制权限、真实 ScreenCaptureKit 捕获、真实多显示器覆盖层 NSPanel、鼠标拖拽、Esc 事件、跨屏拼接（P1）、窗口截图（仅检测策略）。以上需人工 GUI 验收。
- 安全：未请求屏幕录制权限、未创建覆盖层、未读取屏幕内容；`SystemShareableContentProvider`/`SystemScreenCaptureService` 仅编译。

### 1.15 P0-010 Vision OCR 与基础段落（2026-11-24）

- 分支：`feature/p0-010-vision-ocr`；基于 P0-009 HEAD `0bb58bb`。
- 新增 `Sources/OCRKit/OCRModels.swift`：`NormalizedRect`（归一化、top-left 原点、裁剪、union/intersection/IoU）、`OCRRegion`（原文、bbox、confidence、`isLowConfidence`）、`OCRParagraph`、`OCRResult`、`OCRConfiguration`、`OCRError`、`OCRRecognizing`。
- 新增 `Sources/OCRKit/VisionOCRProvider.swift`：`VNRecognizeTextRequest`；`recognitionLevel`、语言校正、自动语言检测、语言列表；Vision bottom-left → OCRKit top-left 转换集中在 `VisionOCRMapping`；空图返回空结果；失败抛 typed `recognitionFailed`，不包含识别文本。
- 新增 `Sources/OCRKit/ParagraphBuilder.swift`：原始 region 按 top-left 阅读顺序排序；垂直重叠 > 50% 归同一行、行内按 x 排序；段落合并要求水平重叠 > 30%、top-to-top 行距 < 1.8×中位行高、字高差 < 40%；拉丁加空格、CJK 不加；默认保留行尾连字符（不删除字符）；空文本忽略；低置信度保留并标记。
- 新增 `Sources/OCRKit/OCRQualityMetrics.swift`：CER、WER、关键 token 命中率、阅读顺序 LCS、bbox IoU、归一化中心误差、`OCRQualityReport`。
- 测试：新增 23 个（总计 **224**：CoreKit 127 + OCRKit 23 + TranslationKit 74）；包含合成 fixture：中英混排、空图、低对比度、旋转 90°、科研样本。
- 中英混排结果：3 段、顺序正确，包含 `LingoBar`、`离线`、`quick`；bbox 全部在 [0,1]。
- **合成科研 fixture（1400×700，非真实论文）**：CER **0.1034**、WER **0.3571**、关键 token **0.75**、几何阅读顺序 **1.0**、bbox 平均 IoU **0.8329**、归一化中心误差 **0.00384**、低置信度 0。
  - 原始识别：`NiTi B2 B19' Ti89.5Cr3Sn7.5` / `20 K 300 °C MPa J•kg 1 • K1` / `Figure 1. Stress-strain response`。
  - 失败：`B19′`→`B19'`；`J·kg⁻¹·K⁻¹` 的上下标与间隔号被破坏为 `J•kg 1 • K1`；未自动修正。
  - 文本行 LCS 仅 0.333，是因为两行存在字符错误；几何顺序（按 bbox 匹配）为 1.0。报告同时记录两者，不把字符错误误报为阅读顺序错误。
- 构建：`swift build` 通过；`swift test` 224 passed；`bash scripts/build-app.sh` 产出 **928K** `.app`（OCRKit 尚未被 App UI 链接）；arm64、Info.plist lint、ad-hoc codesign 通过。
- **未验证**：真实论文截图、真实低质量扫描、手写/竖排/多列/表格、复杂公式语义、真机 GUI；OCRKit 未接入 App。以上为 `USER GUI VERIFIED — NOT RUN`。
- 安全：未申请屏幕录制/辅助功能权限、未捕获真实屏幕、未读取外部文件、未调用网络/API。


### 1.16 P0-011 OCR 结果窗口与自动复制（2026-11-24）

- 分支：`feature/p0-011-ocr-window`；基于 P0-010 HEAD `0935e36`。
- 接入：`LingoBarApp` 依赖 `OCRKit`；`OCRKit` 新增 `OCRSession`，App 层新增 `OCRPanelCoordinator`、`OCRResultView`、`SystemOCRTextWriter`。OCR 结果复用 P0-005 的 `FloatingPanelController`/`TranslationPanelState`/`TranslationPanelStore`，通过 `.ocr(OCRPanelContent)` 内容分支展示，不新建第二套窗口。
- 原始/后处理分离：`OCRPanelContent.rawText` 保留 recognizer 顺序与字符；`paragraphs` 只做行分组/段落合并，不删除或修正字符。面板提供 Paragraphs / Raw OCR 切换；Raw 模式复制与显示均为原始文本，段落模式使用 `\n\n` 连接。低置信度 region 数量保留并显示徽标。
- 自动复制：`AppSettings.ocrAutoCopyEnabled` 默认 **true**，缺失字段解码也回退 true；`OCRSession` 仅在识别成功且非空时，按当前模式经注入的 `OCRTextWriting` 写入纯文本。写失败保留 OCR 内容并显示 typed 提示，不清空结果。默认行为替换剪贴板为纯文本，不承诺恢复原剪贴板其他类型；UI 明示这一点。
- 手动复制：`OCRResultView` 的 Copy 通过 `TranslationPanelStore.onCopy` 调用 `OCRPanelCoordinator.copyCurrent()`，使用同一个注入 writer 与当前模式；空文本拒绝。
- 状态：loading / results / empty / failure / cancelled 均映射；空结果显示 `No text was recognized in this image.` 且不自动复制；失败以 `TranslationPanelFailure` 在 OCR 面板内展示（不落到通用翻译错误页），可重试；取消显示 `OCR was cancelled.` 且不复制。
- 测试：新增 19 个（OCRSession 10、OCRPanelCoordinator 6、OCR 面板/状态/布局 3；settings 断言并入现有测试）；总计 **243**（CoreKit 136 + OCRKit 33 + TranslationKit 74）。覆盖中英混排、长文本、空结果、失败、取消、自动复制开关、raw/段落、写失败、手动复制、默认开关。
- 构建：`swift build` 通过；`bash scripts/build-app.sh` 产出 **1.2M** `.app`；Info.plist lint、arm64、ad-hoc codesign 通过。未启动 App。
- **未验证**：真实 NSPanel 显示、真实截图/快捷键入口触发 OCR、GUI 布局/焦点/点外部关闭、真实剪贴板写入；均为 `USER GUI VERIFIED — NOT RUN`。OCR 面板目前只由注入的 coordinator 驱动，尚未接入真实截图流程。
- 安全：测试全部使用 Mock writer，未构造生产 `SystemOCRTextWriter`，未读写真实 `NSPasteboard`；未申请权限、未截屏、未调用 API。


### 1.17 P0-012 菜单栏、设置、权限引导与脱敏日志（2026-11-25）

- 分支：`feature/p0-012-menu-settings-permissions`；基于 P0-011 HEAD `c2bf3cb`。
- 设置持久化：`SettingsStore`/`UserDefaultsSettingsStore` 用 `UserDefaults` + JSON 编码 `AppSettings`（key `LingoBar.AppSettings.v1`），缺失或损坏数据回退 `.defaults`；`InMemorySettingsStore` 用于测试。未新增 SQLite schema，未建立第二套配置系统。
- `SettingsModel`：注入 store/permissions/logs；`@Published private(set)` 设置、权限状态、日志筛选与保存错误；字段更新立即持久化；恢复默认、刷新权限、刷新/清空日志、导出、打开系统设置。
- 设置窗口：六页 General/Providers/Shortcuts/OCR/Permissions/Diagnostics；语言、OCR 自动复制、剪贴板回退、历史开关（禁用，P1）；Providers 只读展示 Mock/Ollama/LM Studio 预设；Shortcuts 只读展示五默认键与 macOS 15 提示；Permissions 显示用途/引导/状态与“打开系统设置”；Diagnostics 显示版本、OS 与脱敏日志。窗口懒创建，680×560，最小 620×500，frame autosave。
- 菜单栏：`MenuBarController` 安装单个 `NSStatusItem`，菜单含 Translate Selection、Input Translation、Screenshot Translation、Screenshot OCR、Settings…、About、Quit；只有已接线命令可用，翻译/OCR 入口当前禁用；不引用 `HotkeyManager` 或 `FloatingPanel`。`MainMenuBuilder` 提供 About/Settings…（⌘,）/Services/Hide/Quit 与 Edit/Window 菜单。
- 权限：`PermissionCenter` + 可注入 `PermissionProbing`；`SystemPermissionProbe` 只读 `AXIsProcessTrusted()`、`CGPreflightScreenCaptureAccess()`，automation 标 `.unknown`；不调用 `CGRequestScreenCaptureAccess`、`AXIsProcessTrustedWithOptions(prompt:true)` 或任何权限请求；用户点“打开系统设置”才打开对应面板。
- 日志：`LogBuffer` 有界 500 条、`NSLock` 串行；`LogEntry` 创建时即脱敏；`Log.app` 写入 OSLog 与内存 buffer；`LogView` 支持等级/搜索筛选、空态、清空、导出；`LogExporter` 导出时再次脱敏并扫描残留，仍有敏感内容则拒绝输出；文件原子写、0600。`LogRedactor` 覆盖 URL query、`sk-`、Bearer、Cookie/Authorization/access_token/password/secret。
- 信息边界：Provider 配置仍为内存数据，不写数据库；API Key 不在 `ProviderConfig`，仍只通过 Keychain account 约定；日志不接收原文/译文/请求体。
- 测试：新增 25 个（设置存储 3、权限 3、日志 6、SettingsModel 4、菜单栏 4、主菜单 3、离屏布局 2），总计 **268**（CoreKit 161 + OCRKit 33 + TranslationKit 74）。覆盖设置往返/坏数据回退、权限三态/未知/引导/系统设置链接、菜单栏安装/卸载/重装/命令/禁用项、日志脱敏/容量/筛选/导出无密钥/0600/空导出、设置窗口与日志视图离屏布局。
- 构建：`swift build` 通过；`bash scripts/build-app.sh` 产出 **2.3M** `build/LingoBar.app`，Info.plist lint、arm64、ad-hoc codesign 通过；未启动 App、未显示设置窗口/菜单栏/权限弹窗、未触碰真实剪贴板。
- **未验证**：真实 NSStatusItem 在菜单栏显示/隐藏、菜单项点击、设置窗口打开与交互、权限面板真实授权状态变化、系统设置跳转、日志面板真实导出面板；均为 `USER GUI VERIFIED — NOT RUN`。自动化/Automation 权限为 `.unknown`；未实现通知、插件、历史/收藏 UI。

### 1.18 P0-015 App Composition Root 与四条链路接线（2026-11-25）

- 新增 `AppComposition`（唯一生产依赖图/生命周期）、`AppDependencies`（系统边界协议与注入容器）、`AppWorkflowCoordinator`（selection/input/screenshot translation/screenshot OCR）、`AppActionDispatcher`（菜单与快捷键统一分发）、`InputTranslationPanelController`（真实文本输入窗）、`AppKitSelectionOverlay`（NSScreen 选区覆盖层）。
- 生产图使用真实 `SelectionReader`、`SystemScreenCaptureService`、`VisionOCRProvider`、`SystemOCRTextWriter`；注册 Mock/Ollama/LM Studio 配置，但生产默认禁用 Mock 与本地预设，不静默展示假翻译。
- `main.swift` 改为持有 composition root；启动仅装主菜单/菜单栏，不注册真实快捷键、不申请权限、不启动截图、不创建面板。
- `Tests/CoreKitTests/AppWorkflowTests.swift` 15 个 App 级测试：四条链路从 action dispatcher 开始；空输入、无 Provider、AX 拒绝、取消、关闭、latest-request-wins、8 命令接线、生产图懒启动、Fake registrar 分发。
- 全量 338 tests；`scripts/verify.sh` 通过；Release 2.9MB、arm64、ad-hoc 签名、SHA-256 `d2e086d9...`。
- 结论：四条链路 APP-LEVEL ENGINEERING VERIFIED；但生产 Provider 配置只读，实际用户会看到 “No translation provider is enabled”，且所有真实 GUI 未运行，产品级仍 BLOCKED。

## 2. 未验证 / 待决策

| 项 | 状态 | 说明 |
|---|---|---|
| 最低 macOS 版本 | 建议 14.0 | Apple Translation 需 macOS 15+；14.0 可覆盖 ScreenCaptureKit 截图与 SMAppService。最终以用户目标用户群决定 |
| 分发方式 | 建议 Developer ID 直接分发 | 无沙箱限制，适合 AX/全局快捷键/插件；Mac App Store 需另验 |
| 原图翻译质量 | 方案已定，效果未验 | P2 实现；需真实截图与字体/背景样本评测 |
| Bob 插件二进制兼容 | 目标子集 | 只承诺 `translate/ocr/tts` + `info.json` 的 JS 子集，不承诺全部私有行为 |
| 免费内置模型 | 不内置第三方 Key | Bob 的免费额度绑定 Bob 自身；LingoBar 不转售、不共享 Key |
| Pro 限制数字 | `SECONDARY` | “每天 15 次翻译/10 次 OCR”来自第三方文章与商店页截图，未在官方文档逐字确认 |
| 公证/签名 | 阻塞于证书 | 本机 0 valid identities；P3 前需 Apple Developer ID |
| GUI 验收 | 未执行 | 按测试要求，需用户逐项批准；`USER GUI VERIFIED` 全部 `NOT RUN` |
| P0 Provider 真实 API | 未验证 | P0 只承诺 C/D/M；真实 Key 的 `V` 需用户单独授权 |
| 历史/收藏默认行为 | 已决策 | P0 只建 schema，默认不写原文/译文；用户主动开启后才保存 |
| 剪贴板回退 | P0-004 已实现，真实环境未验 | 默认关闭；开启后按 7.3 安全算法；Mock 覆盖快照/恢复/并发；真实惰性/私有类型与 GUI 未验，不承诺字节级恢复 |
| OCR 自动复制 | P0-011 已实现 | 默认开启；只写纯文本，显式替换剪贴板，不承诺保留其他类型；可关闭；写失败保留结果 |
| OCR 结果入口 | 部分接 | P0-012 菜单栏有 Screenshot OCR 入口但禁用；真实截图/快捷键链路仍未接 |
| 悬浮面板真实显示 | P0-005 已实现，GUI 未验 | 离屏布局与位置/状态/Mock 关闭源通过；真实 NSPanel 显示、跨桌面钉住、点外部关闭、键盘焦点与层级需人工验收 |
| 面板偏好持久化 | P0-005 仅内存 | 未新增 schema；宽度/字号/位置/钉住在进程内保持，跨重启持久化需 P1 评估 `AppSettings` 或迁移，不在本阶段擅自扩大 |
| 设置持久化 | P0-012 已实现 | `UserDefaults` + JSON `AppSettings`；损坏/缺失回默认；未新增 SQLite 表 |
| 权限检测 | P0-012 只读 | 辅助功能/屏幕录制只读检查；不自动申请；自动化 `.unknown`；真实 GUI 未验 |
| 日志导出 | P0-012 已实现 | 内存日志有界脱敏；导出二次脱敏并拒绝残留敏感内容；真实 NSSavePanel 未验 |
| 插件隔离 | 设计边界已明确 | XPC 不是 OS 沙盒；R-12 保持 Open，P2 才实现 |

## 3. 环境事实

- macOS 27.0（26A428），arm64。
- Swift 6.4；仅 Command Line Tools；SDK 27.0；无 Xcode.app。
- `xcodebuild` 报 “requires Xcode”。
- 可用磁盘约 67 GiB。
- Bob.app 1.22.0（build 265），bundle id `com.hezongyidev.Bob`，minOS 12.0。
- 本机 DSH 已启用 provider：deepseek、antigravity、codex、kimi、qwen、opencode_go；另有若干 disabled。该信息只说明本机配置/订阅跟踪，不代表可复用其会员授权；未读取或输出任何凭证。

## 4. 阻塞与风险

- 无 Xcode：SwiftData、XCTest、UI 测试、归档/公证链不可用；P0 采用 SQLite3 + Swift Testing + 手工 `.app` 打包脚本。
- 无签名身份：只能 ad-hoc 本地运行，不能稳定分发。
- 屏幕录制/辅助功能/自动化权限：必须由用户在 GUI 中授予；Phase 0 不自动申请。
- 原图翻译是 P2 的高风险项，不能按普通 OCR 估算。
- Bob 的功能与插件规范会继续变化；以 1.22.0 为基线并保留版本差异表。

## 5. 下一步

P0-018 已完成简体中文界面与权限刷新修复；下一步应进行人工 GUI 验收（权限刷新、六页中文布局、菜单/窗口交互），不自动进入 P1。真实 TCC 授权/撤销、六页中文布局、权限页交互仍为 USER GUI VERIFIED NOT RUN；仅输入翻译曾通过。P0-013 CoreKit 79.31% < 80% 保持 BLOCKED。

历史（P0-015 时）：P0-001 至 P0-015 已执行。P0-013 的验证与性能基线完成，但 CoreKit 覆盖率 79.31% < 80% 为 BLOCKED；P0-014 的数据链路测试完成但 App 未接线；P0-015 已把四条链路接入 composition root 与 action dispatcher，338 tests、四条链路 APP-LEVEL ENGINEERING VERIFIED。剩余产品级阻塞：生产 Provider 配置只读且无启用 Provider；菜单栏/设置/输入窗/选区覆盖层/NSPanel/权限/截图/快捷键/剪贴板均未真实 GUI 验证。下一步应实现 Provider 配置与启用流程，然后在单独授权下做人工 GUI 验收；不自动进入 P1。当前不启动 GUI、不显示设置/菜单栏/权限面板、不创建或显示真实 NSPanel、不调用真实 API、不注册真实全局快捷键、不安装 NSEvent monitor、不执行真实 AX 取词或剪贴板回退、不执行真实截图或 OCR 入口。

## 6. 完成度自评

| Phase 0 完成标准 | 状态 |
|---|---|
| Bob 主要功能完整盘点 | 完成（96 项矩阵） |
| 功能矩阵覆盖率检查 | 完成（模块/阶段/证据三列检查） |
| AI 会员接入有证据分类 | 完成（官方/二次/未验证分级） |
| 架构与关键 API 可行性验证 | 完成（编译探针；运行期待 P0） |
| 优先级与依赖清晰 | 完成（P0–P3 + 依赖图） |
| 风险与未解决问题明确 | 完成（风险登记册） |
| 可直接进入 P0 的任务拆分 | 完成（P0-001–P0-015） |

### Phase 0.1 修订验收

| 检查项 | 状态 |
|---|---|
| 十份文档保留、无新增/删除 | 完成 |
| 96 个 Feature ID 唯一、无重复 | 完成 |
| 模块/阶段统计一致（33+43+19+1=96） | 完成 |
| PRD/矩阵/路线/Next Task 优先级一致 | 完成 |
| Provider 首批范围与四态区分 | 完成 |
| 剪贴板安全规则一致 | 完成 |
| 性能五指标定义一致 | 完成 |
| ENGINEERING/USER GUI 边界 | 完成 |
| 无源码/凭证/GUI/键鼠/权限改动 | 完成 |

## 7. 交付校验（2026-11-24，Phase 0.1）

- 十份文件齐全：README、PROJECT_ROADMAP、PRD、FEATURE_MATRIX、TECHNICAL_DESIGN、PROVIDER_COMPATIBILITY、RISK_REGISTER、TEST_PLAN、CURRENT_STATUS、NEXT_TASK。
- 功能矩阵：96 个唯一 ID；模块计数 24+18+5+7+4+14+10+8+6=96；阶段计数 33+43+19+1=96。
- 风险登记册：28 条（R-01–R-28），含触发即停条件。
- P0 任务：P0-001–P0-015，共 15 项，含依赖与验收标准。
- 内部 Markdown 链接检查：0 个断链。
- 本阶段未启动 GUI、未模拟键鼠、未修改系统快捷键、未自动申请权限、未调用付费 API。

## 8. P0-001 交付校验（2026-11-24）

| 检查项 | 结果 |
|---|---|
| `Package.swift` 目标图 | `LingoBarApp → CoreKit`；`CoreKitTests → CoreKit` |
| `swift build` | 通过（Swift 6 语言模式） |
| `swift test` | 1 test passed；Swift Testing 2084 |
| `.app` 组装 | `build/LingoBar.app` 存在 |
| `Info.plist` | `plutil -lint` 通过；LSUIElement=true；minOS 14.0 |
| 可执行文件 | `Mach-O 64-bit executable arm64`；`lipo -archs` = arm64 |
| 签名 | ad-hoc；`codesign --verify --deep --strict` 通过 |
| 脚本 cwd 独立性 | 从 `/tmp` 调用成功 |
| 启动 App | 未执行 |
| 真实 API / GUI / 权限 / Keychain | 未执行 |

## 9. P0-002 交付校验（2026-11-24）

| 检查项 | 结果 |
|---|---|
| 分支 | `feature/p0-002-core-infrastructure` |
| 模型 | 5 个领域模型 + `Usage`/`PromptConfig`；Codable/Sendable；description 已脱敏 |
| SQLite | 默认 v1 仅 history/favorites + 索引；WAL、FK、busy timeout；迁移幂等/回滚测试通过 |
| 历史默认值 | `historyEnabled=false`；无自动写入路径；App 启动不建库 |
| Keychain | 独立测试 service；CRUD/隔离通过；未触碰生产 service；未弹权限框 |
| 日志脱敏 | sk-/Bearer/Cookie/Authorization/URL query 测试通过 |
| 测试 | 22 tests passed，0 failures |
| 构建 | `swift build` 通过；`.app` 412K；Info.plist lint、arm64、ad-hoc 签名通过 |
| 启动 App / GUI / 真实 API / 全局快捷键 / 权限 | 未执行 |
| 提交 | `feat: add core models and secure storage foundation`（本次提交；hash 见 `git log`） |

## 10. P0-003 交付校验（2026-11-24）

| 检查项 | 结果 |
|---|---|
| 分支 | `feature/p0-003-hotkeys` |
| KeyCombo | 物理 key code + 四 modifier；Codable；五默认解析/显示往返；非法组合拒绝 |
| HotkeyManager | Mock registrar 注入；内部重复检测；替换失败保留旧映射；注销幂等 |
| Carbon adapter | `LGBR`；`RegisterEventHotKey`/`UnregisterEventHotKey`/`InstallEventHandler`；已编译未调用 |
| ShortcutRecorder | 纯状态机；Escape 取消；modifier-only 拒绝；事件源注入与清理 |
| AppKit adapter | 本地 key-down monitor 适配器已编译；本轮未安装 monitor |
| 测试 | 53 tests passed，0 failures |
| 构建 | `swift build` 通过；`.app` 596K；Info.plist lint、arm64、ad-hoc 签名通过 |
| 启动 App / GUI / 真实键盘 / 真实快捷键 / 权限 | 未执行 |
| 提交 | `feat: add global hotkey and shortcut recording infrastructure` |


## 11. P0-004 交付校验（2026-11-24）

| 检查项 | 结果 |
|---|---|
| 分支 | `feature/p0-004-selection-capture` |
| SelectionReader | AX 优先；selectedText→range+value；PID 前后校验；Unicode/换行保留；空白拒绝 |
| AX adapter | 信任检查 prompt=false；0.1s messaging timeout；typed error 映射 |
| PasteboardSnapshot | 全部 item/type；Data 字节一致；顺序保留；changeCount 前后复核；失败 abort |
| Restoration | 构建全部 item 后才 clear/write；expected changeCount 保护；不覆盖用户新复制 |
| ClipboardFallback | 默认关闭；secure input；150ms/10ms；成功/超时/读失败/焦点/并发/复制失败 typed error |
| 测试 | 85 tests passed，0 failures |
| 构建 | `swift build` 通过；`.app` 696K；Info.plist lint、arm64、ad-hoc 签名通过 |
| 启动 App / GUI / 真实 AX / 真实剪贴板 / 真实 CGEvent / 权限 | 未执行 |
| 提交 | `feat: add safe cross-app selection capture` |


## 12. P0-005 交付校验（2026-11-24）

| 检查项 | 结果 |
|---|---|
| 分支 | `feature/p0-005-floating-panel` |
| PanelPositioner | 纯函数；多屏/负坐标/边缘夹取/鼠标屏幕外回退/320–900/70%·100%/previous |
| Panel state | 可见性/钉住/宽度/高度模式/字号 0.8–1.6/模式/内容；Esc、⌘W、⌘P、⌘R、⌘+/−；无 ⌘S |
| FloatingPanel | NSPanel 配置符合 TECH §11；懒创建单实例；show/hide/close/update；未在启动时创建 |
| 关闭协调 | 未钉住 outsideClick/resignActive 可关闭；钉住忽略；生产 monitor 已编译未安装 |
| TranslationView | 空/加载/结果/错误；多 provider 卡片；长文本滚动；回调缺失时禁用；无网络/收藏/语音/词典 |
| 测试 | 113 tests passed，0 failures；含 P0-001–004 全回归 |
| 构建 | `swift build` 通过；`.app` 832K；Info.plist lint、arm64、ad-hoc 签名通过 |
| 启动 App / GUI / 真实 NSPanel / 真实事件 monitor / 真实快捷键 / 真实 API / 权限 | 未执行 |
| 提交 | `feat: add floating translation panel`（hash 见 `git log`） |

## 13. P0-011 交付校验（2026-11-24）

| 检查项 | 结果 |
|---|---|
| 分支 | `feature/p0-011-ocr-window` |
| App 接入 | `LingoBarApp` 依赖 `OCRKit`；OCR 内容复用 `FloatingPanelController`/`TranslationPanelState` |
| 原始/段落 | `rawText` 保持识别顺序与字符；`paragraphs` 仅分组；UI 可切换；低置信度徽标 |
| 自动复制 | 默认 true；仅成功非空时写；按当前模式写纯文本；关闭后不写；写失败保留结果 |
| 手动复制 | 同一注入 writer；空文本拒绝；`OCRPanelCoordinator.copyCurrent()` |
| 状态 | loading/results/empty/error/cancelled；空结果与取消不复制 |
| 测试 | 243 tests passed，0 failures；Mock 剪贴板，无真实 NSPasteboard |
| 构建 | `swift build` 通过；`.app` 1.2M；Info.plist lint、arm64、ad-hoc 签名通过 |
| 启动 App / GUI / 真实截图 / 真实剪贴板 / 权限 | 未执行 |
| 提交 | `feat: add OCR result window and auto-copy` |

## 14. P0-012 交付校验（2026-11-25）

| 检查项 | 结果 |
|---|---|
| 分支 | `feature/p0-012-menu-settings-permissions` |
| 设置持久化 | UserDefaults + JSON；缺失/损坏回默认；独立 suite 测试；无 SQLite 新表 |
| 菜单栏 | 单 status item；install/uninstall 幂等；菜单项只启用已接线命令；不触碰快捷键/悬浮面板 |
| 设置窗口 | 六页；懒创建单实例；无 `@State`；Providers 只读；布局离屏测试通过 |
| 权限 | `AXIsProcessTrusted()`/`CGPreflightScreenCaptureAccess()` 只读；不调用 request；automation `.unknown` |
| 日志 | 500 条上限；append 脱敏；筛选；导出二次脱敏/残留拒绝；0600 原子写 |
| 测试 | **268 tests passed，0 failures**（CoreKit 161 + OCRKit 33 + TranslationKit 74） |
| 构建 | `swift build` 通过；`.app` 2.3M；Info.plist lint、arm64、ad-hoc 签名通过 |
| 启动 App / 真实菜单栏 / 设置窗口 / 权限弹窗 / 日志导出 / 真实剪贴板 | 未执行 |
| 提交 | `feat: add menu bar, settings and diagnostics`（见 `git log`） |

## 15. P0-013 验证、覆盖率与性能（2026-11-25）

- 干净验证：`bash scripts/verify.sh` 退出 0；Debug/Release 构建、306 个 Swift Testing 测试、`.app` 组装、plist/arm64/ad-hoc 签名/SHA-256 均通过；未启动 App。
- Release 产物：`build/LingoBar.app` 2.3 MB，arm64；可执行文件 SHA-256 `0cfa15c731abbaff3176c1a20e00b4d89c310667e4d6b25cdf28c3213eb1b97f`。
- 覆盖率：CoreKit 1806/2277 = 79.31%（目标 ≥80，**BLOCKED**，差 16 行）；TranslationKit 1169/1307 = 89.44%（≥85）；OCRKit 510/541 = 94.27%（≥75）；Provider 679/748 = 90.78%（≥90）；LingoBarApp 908/1587 = 57.21%（无行目标）。
- CoreKit 未达标原因：ScreenCaptureKit、AX、Carbon/NSEvent、OSLog 等系统适配器在无 GUI/无权限/无真实事件约束下不可执行；未通过排除文件或伪造测试调整数字。
- 性能基线：OCR 首次进程 23.3 s（一次性模型加载异常，单独记录）；后续冷启动中位数 262.3 ms；热 OCR 30 次中位数 65.1 ms、p95 81.5 ms；Mock 首 token 3.1 ms、完成 4.64 ms；3 Provider 编排中位数 35.02 ms；取消返回 0.069–0.079 ms；峰值 RSS 116.9–126.5 MB；大文本 JSON encode/decode 1.14/0.63 ms。真实网络/热键/AX/截图/GUI 均 NOT RUN。
- 交付：`scripts/verify.sh`、`docs/BUILD.md`、`docs/TEST_REPORT.md`、`docs/COVERAGE_REPORT.md`、`docs/PERFORMANCE_BASELINE.md`、`Sources/PerformanceProbe/`、新增覆盖率测试。

## 16. P0-014 验收（2026-11-25）

- 分支 `feature/p0-014-acceptance`，基线 `ece48d7`；新增 `Tests/AcceptanceTests/`（3 文件，17 个测试），无产品代码改动。
- 四条数据链路：Selection（Mock AX→SelectionReader→Provider→PanelState）、Input（文本→Provider→PanelState）、Screenshot Translation（合成屏幕→Mock capture→真实 Vision→Provider→PanelState）、Screenshot OCR（合成屏幕→真实 Vision→ParagraphBuilder→OCRSession→OCRPanelCoordinator→OCRPanelContent→Mock writer）。
- 异常覆盖：部分成功、全失败、超时、取消、未知配置、空输入/空截图/空 OCR、低置信度、自动复制关闭/写失败、8 路并发、错误脱敏。
- 结果：验收 17 tests；全量 **323 tests passed**（CoreKit 180 + TranslationKit 93 + OCRKit 33 + Acceptance 17）；`bash scripts/verify.sh` 退出 0；Release `.app` 2.3 MB、arm64、ad-hoc 签名、SHA-256 `0cfa15c731abbaff3176c1a20e00b4d89c310667e4d6b25cdf28c3213eb1b97f`；未启动 App。
- 真实模型：Ollama 11434、LM Studio 1234 均 connection refused → NOT RUN。
- **产品级 BLOCKED**：App 未实例化 `SelectionReader`、`TranslationOrchestrator`、`ScreenCapturing`、`FloatingPanelController`；`OCRPanelCoordinator` 未被 App 使用；无输入视图、无截图/划词入口、无快捷键接线、无真实面板显示。测试证明数据契约，不证明用户可用。
- 交付：`docs/P0_ACCEPTANCE_REPORT.md`、`docs/GUI_ACCEPTANCE_CHECKLIST.md`；GUI 12 项全部 NOT RUN。
- P0-013 覆盖率 BLOCKED 保留：79.31% < 80%，未降阈值、未排除系统适配器、未伪造。

## 17. P0-015 App 接线（2026-11-25）

- 交付：`AppComposition`、`AppDependencies`、`AppWorkflowCoordinator`、`AppActionDispatcher`、`InputTranslationPanelController`、`AppKitSelectionOverlay`；`main.swift` 持有 composition root；8 个菜单命令全部接线。
- 安全：生产图不注册真实 Carbon 热键（`NoopHotkeyRegistrar`），不申请权限、不启动截图、不显示面板；Mock 在生产配置中禁用，本地 preset 默认禁用。
- 测试：`AppWorkflowTests` 15 个；全量 **338 tests passed**（CoreKit 195 + TranslationKit 93 + OCRKit 33 + Acceptance 17）；`bash scripts/verify.sh` 退出 0；Release `.app` **2.9 MB**、arm64、Info.plist、ad-hoc 签名、SHA-256 `d2e086d9b50703282e43e99fa661a08308797281f5b8b2927452e19d2098fd13`。
- 四条链路：Selection Translation、Input Translation、Screenshot Translation、Screenshot OCR 均有 App 入口→依赖→Provider/OCR→面板的集成证据，判定 **APP-LEVEL ENGINEERING VERIFIED 4/4**。
- 未验证/阻塞：生产 Provider 配置页只读，无启用 Provider，真实用户翻译会提示 `No translation provider is enabled`；菜单栏、设置窗、输入窗、选区覆盖层、NSPanel、权限、真实截图/AX/快捷键/剪贴板均 **USER GUI VERIFIED NOT RUN**，产品级仍 **BLOCKED**。P0-013 CoreKit 79.31% BLOCKED 保留。

## 18. P0-016 两个正式 Provider（2026-11-26）

- 分支：`feature/p0-016-two-providers`，基于 P0-015 HEAD `5ae58f6`。
- 新增：阿里云百炼（五个地域、Workspace/legacy Endpoint、OpenAI-compatible、官方 `/api/v1/models` 分页目录、Bearer）；Command Code（`/provider/v1`、OpenAI `/chat/completions` 与 Anthropic `/messages` 双路由、`/models?view=client` 宽容目录、未知模型拒绝静默降级）；`AnthropicCompatibleProvider`；`ProviderModels`/`DefaultProviderCatalogService`；`ProviderCredentialEditing` + Keychain upsert/delete。
- 配置：`AppSettings.providerConfigurations/defaultProviderID`；Provider 卡片支持独立启停、默认、Endpoint、地域/Workspace、API 格式、Key 保存/显示/删除、模型 Picker/手动 ID、刷新目录、连接测试。Key 仅 Keychain；草稿不持久化。
- 路由：`AppWorkflowCoordinator.translate` 读取持久化配置；若默认 Provider 已启用则只路由它，否则保留 P0-007 并行策略；四条 App 链路不变。
- 测试：**381 passed，0 failed**（CoreKit 206 + TranslationKit 125 + OCRKit 33 + Acceptance 17）；覆盖阿里云五地域/Endpoint/目录/跨区 401、Command Code 双协议/未知模型/Anthropic SSE、Key 隔离、独立启停、默认路由、错误/超时/取消。
- 覆盖率：CoreKit 1935/2454 = **78.85%**（目标 80，BLOCKED）；TranslationKit 2395/2652 = 90.31%；Provider 1737/1919 = 90.52%；OCRKit 577/610 = 94.59%；LingoBarApp 2466/4374 = 56.38%（无行目标）。未排除文件、未降门槛、未伪造。
- 构建：`bash scripts/verify.sh` 通过；Release `.app` 约 3.4 MB、arm64、plist、ad-hoc 签名通过；可执行文件 SHA-256 `49f1c3e98ecb445fa1d578be7da527b72e307abb6edf2a385f37e8ae1e846842`。
- 未验证/阻塞：真实阿里云/Command Code 请求、真实 Key、计费/额度、真实流式渲染、菜单栏/设置窗/GUI 均 **NOT RUN**；Command Code Anthropic SSE 精确 schema 与模型目录字段为 **UNVERIFIED**；CoreKit 80% 仍 **BLOCKED**。
- 交付：`docs/PROVIDER_API_REFERENCE.md`、`docs/PROVIDER_IMPLEMENTATION_REPORT.md`、`docs/P0-016_TEST_REPORT.md`；README/CURRENT/NEXT 已同步。

## 19. P0-017A First Launch — Phase A（2026-11-26）

- 授权范围：仅 Phase A，真实启动 `build/LingoBar.app`，允许 GUI 启动；禁止键鼠模拟、自动化点击、自动申请权限、真实截图、真实快捷键、真实剪贴板、网络与真实 Key。
- 基线：分支 `feature/p0-016-two-providers`，HEAD `7aee2c4`，clean；报告分支 `feature/p0-017a-first-launch`。
- App：`com.lingobar.LingoBar`、`LSUIElement=true`、arm64、ad-hoc 签名、SHA-256 `49f1c3e98ecb445fa1d578be7da527b72e307abb6edf2a385f37e8ae1e846842`。
- 启动：`open build/LingoBar.app`；进程类型 `UIElement`，RSS 约 92 MB，无崩溃报告，`lsof` 无网络套接字。
- 状态栏：1 个 `AXMenuBarItem`，菜单含 6 个动作、Settings…、About、Quit，均 AX enabled；未点击。
- **FAIL**：启动后自动出现 900×450 空白 `LingoBar Settings` 窗口，无六页 Tab；强制重启后复现。自定义 Settings 窗口为 680×560，二者不一致；根因未证明。
- **WATCH**：系统日志出现两次 `TCCAccessRequest() IPC`；未观察到权限弹窗；`SettingsModel` 启动时只读调用权限 preflight。
- **NOT RUN**：菜单点击、About、Settings…、六页页面、窗口缩放、Quit、正常重启。
- 结果：Phase A **FAIL / BLOCKED**；详见 [docs/P0-017A_FIRST_LAUNCH_REPORT.md](docs/P0-017A_FIRST_LAUNCH_REPORT.md)。未进入 Phase B，未改生产源码。

## 20. P0-017A-R1 空白窗口根因修复（2026-11-26）

- 根因：`Sources/LingoBarApp/main.swift` 原使用 SwiftUI `@main App`，唯一 scene 为 `Settings { EmptyView() }`；系统启动时自动实例化该 Settings scene，产生 900×450 空白窗口。自定义 `SettingsWindowController`（680×560）未被启动逻辑打开。
- 证据：临时诊断参数可同时打开自定义窗口与内置窗口；自定义窗口 AX 树含六 Tab（General/Providers/Shortcuts/OCR/Permissions/Diagnostics）与 General 控件；内置窗口只有标题静态文本。离屏 `cacheDisplay` 的空白是 SwiftUI layer-backed 捕获伪影，相关测试已删除。
- 修复：`main.swift` 改为 AppKit `@main enum LingoBarMain` + `NSApplication.shared` + `AppDelegate`；移除 SwiftUI `App`/`Settings` scene 与诊断参数。
- 回归：`AppComposition.hasSettingsWindow` + 启动不建窗测试；main.swift 源码守卫（不得出现 `: App {`/`Settings {`）。
- 验证：383 tests（CoreKit 208 + TranslationKit 125 + OCRKit 33 + Acceptance 17）；`scripts/verify.sh` 退出 0；Release 3.4 MB、arm64、plist、ad-hoc 签名通过；可执行 SHA-256 `1a49db2d176b385c9a8aca490fa7e71e398be6e0972598b1e652daebefbfea2f`。
- 修复后真实启动：`windows=0`，仅 1 个状态栏项；无网络请求。
- 仍未验证：菜单点击 Settings/About/Quit、六页交互、正常重启、TCC 行为确认。
- 详见 [docs/P0-017A_R1_ROOT_CAUSE_REPORT.md](docs/P0-017A_R1_ROOT_CAUSE_REPORT.md)。P0-013 CoreKit 78.85% < 80% 仍 BLOCKED。

## 21. P0-017B Command Code 修复（2026-11-27）

- 症状：Command Code 已启用并设为默认，Key 在 Keychain，模型目录可返回 122 个模型；真实翻译 HTTP 400，面板 header 显示 `No provider`，诊断日志只有启动记录。
- 已确认缺陷：模型 id 与展示名没有作为独立字段持久化，旧代码允许展示名进入 `ProviderConfig.model`；`supported_endpoints` 未解析；HTTP 400 的 error envelope 被丢弃；`showError` 主动清空 Provider label。
- 修复：`ProviderModelDescriptor.supportedEndpoints`；`CommandCodeProvider` 按 `supported_endpoints` + 显式格式路由，未知协议不静默降级；catalog 解析 `supported_endpoints`；请求体使用 API id；`SettingsModel` 分别保存 `model`、`modelDisplayName`、`apiFormat`、`supportedEndpoints`；设置 Picker 保存完整元数据；失败保留 Provider label；`ProviderHTTPErrorParser`/`ProviderDiagnostics` 记录 status/request id/error type/code/param/脱敏 message，不记录 Key/原文/body。
- 测试：**390 passed，0 failed**（CoreKit 210 + TranslationKit 130 + OCRKit 33 + Acceptance 17）。新增 `ProviderDiagnosticsTests` 5 个、`failureKeepsProviderLabel`、`modelIdentityPersistence`；修复测试套件因默认 Keychain `SecItemCopyMatching` 挂起的问题，全部改用注入的 InMemory store。
- 构建：`bash scripts/verify.sh --coverage` 退出 0；Release 3.5 MB、arm64、plist、ad-hoc 签名通过；可执行 SHA-256 `c69eb4c434093dd50f0eae68c5e6f7fcfcd8462490b4740fc498781f649d2c5f`。
- **ROOT CAUSE：PARTIAL**。代码级缺陷已 VERIFIED；旧构建没有记录 400 响应体，服务器具体错误码无法从现有证据证明。需一次用户授权的受控真实重试；在此之前真实 Command Code 翻译为 **NOT RUN**。
- 覆盖率：P0-013 CoreKit 79.31% < 80% 保持 BLOCKED；本次新增测试未降低门槛、未排除系统适配器。
- 详见 [docs/P0-017B_COMMAND_CODE_FIX_REPORT.md](docs/P0-017B_COMMAND_CODE_FIX_REPORT.md)。
## 22. P0-017B-R2 模型身份根因修复（2026-11-29）

- 真实失败（用户 GUI）：HTTP 400，错误 `Model "DeepSeek V4.1 Flash (latest)" ... is not supported on this endpoint.`，Request ID `a6204a7f082b9e4d-SJC`。
- App/commit 对应：失败前 HEAD `63ef8a1`；`build/LingoBar.app` 可执行 SHA-256 `c69eb4c...` 与 P0-017B 报告一致，确认不是旧 bundle。
- **根因 VERIFIED**：非敏感 Preferences 中 Command Code `model` 为 `"DeepSeek V4.1 Flash (latest)\n\nDeepSeek V4.1 Flash (latest)\n\nDeepSeek V4.1 Flash (latest)"`，无 `modelDisplayName`/`supportedEndpoints`；旧 `refreshModels` 只做 exact id/displayName 匹配，三连串不匹配也不报错；工作流直接把该值交给 `ChatRequest.model`。
- 修复：新增 `ProviderModelIdentityResolver`（换行拆分、空白折叠、精确 id 优先、displayName 唯一映射、歧义/未知拒绝）；请求前修复 `model`、`modelDisplayName`、`apiFormat`、`supportedEndpoints` 并回写；设置 `refreshModels` 复用同一 normalizer；失败不发送 Provider 请求，显示 `Model selection needs attention`。
- 两条路由：均使用 catalog 的 `apiFormat`/`supported_endpoints`，不使用名称前缀；仅 `/responses` 或未知拒绝，不静默降级。
- 测试：新增 `ProviderModelIdentityTests` 6 个、`AppWorkflowTests` 2 个、`ProviderSettingsModelTests` 1 个；全量 **399 passed**（CoreKit 213 + TranslationKit 136 + OCRKit 33 + Acceptance 17）。
- 构建：`bash scripts/verify.sh` 退出 0；Release 3.6 MB、arm64、Info.plist、ad-hoc 签名通过；可执行 SHA-256 `32ba0f787e0ac7c7b790f7b97a3cc4952622ef0f277aab54cb9685f9dd8c8110`。
- 旧 400 的服务器 error envelope 仍 **UNVERIFIED**（本轮已能解析并记录后续 envelope）。
- 交付：`docs/P0-017B_R2_MODEL_IDENTITY_REPORT.md`。P1 未启动。

## 23. 首次真实 Command Code 输入翻译成功（2026-11-29）

- 用户以真实 Command Code Provider 完成一次输入翻译；未读取/输出 Key，未重复调用真实 API。
- 原文：`The alloy exhibits excellent strength and ductility.`
- 译文：`该合金表现出优异的强度和延展性。`
- 面板：`1 result · Command Code · DeepSeek V4.1 Flash (latest)`。
- 证据：[screenshot](docs/evidence/2026-11-29-command-code-input-translation.webp)。
- 范围：仅 **Input Translation = USER GUI VERIFIED**。Selection Translation、Screenshot Translation、Screenshot OCR、菜单点击、设置页交互、权限、快捷键、剪贴板仍未验证。
- P0-013 CoreKit 79.31% < 80% 仍 **BLOCKED**；不声称完整产品验收通过；P1 未启动。

## 24. P0-018 简体中文界面与权限刷新（2026-11-29）

- **权限刷新根因**：旧 `SystemPermissionProbe` 把 `AXIsProcessTrusted()` 的 false 一律映射为 `denied`，丢失 `notDetermined`；应用未记录“打开过系统设置/曾授权”，且 `applicationDidBecomeActive` 不重新检测。SwiftUI `@Published permissionStates` 发布链路正常。
- **修复**：新增 `PermissionHistory`（UserDefaults + 内存）；Accessibility 用 `AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": false])`，Screen Recording 用 `CGPreflightScreenCaptureAccess()`，均只读；结合历史区分 `authorized / denied / notDetermined / unknown`；`PermissionState.statusDetail` 解释原因；打开系统设置时记录 attempted；设置窗口打开/应用重新激活时刷新。
- **中文化**：新增 `L10n.swift` 统一 typed 目录；`Info.plist` `CFBundleDevelopmentRegion=zh-Hans`、`CFBundleLocalizations=[zh-Hans]`；菜单栏、六页设置、输入窗、翻译面板、OCR 结果、权限说明、日志与错误全部中文；品牌、URL、模型 ID、HTTP 状态码、用户输入、OCR 原文、译文不翻译。
- **验证**：403 tests（CoreKit 217 + TranslationKit 136 + OCRKit 33 + Acceptance 17），0 failures；`scripts/verify.sh` 退出 0；Release 3.7 MB、arm64、Info.plist、ad-hoc 签名通过；可执行 SHA-256 `64861f40078119b33f2d9a009c99c5923c152c7f319942891a3136a88a781f6f`。
- **未验证**：真实 TCC 授权/撤销/重启、六页中文布局与长文本、权限页点击、菜单/窗口交互均 USER GUI VERIFIED NOT RUN；未启动 GUI、未申请权限、未调用真实 API、未读取/修改 Keychain 凭证。
- 交付：[docs/P0-018_ZH_HANS_AND_PERMISSION_REPORT.md](docs/P0-018_ZH_HANS_AND_PERMISSION_REPORT.md)。P0-013 CoreKit 79.31% < 80% 仍 BLOCKED；P1 未启动。

## 25. P0-018-R2 稳定本地签名实验与可选集成（2026-11-29）

- **问题**：ad-hoc 默认 DR 绑定 CDHash，重建后 TCC Accessibility 授权可能失效。
- **实验**：默认 ad-hoc 的 v1/v2 DR 不同；`--requirements '=designated => identifier "com.lingobar.LingoBar"'` 的 v1/v2 DR 相同、CDHash 不同，`codesign --verify --deep --strict` 均通过。自签名身份默认 `CSSMERR_TP_NOT_TRUSTED`，需改 trust settings，未获批准，未继续。Apple Development 0 identities，不可用。
- **集成**：`scripts/build-app.sh` 新增 `LINGOBAR_SIGNING_MODE=stable-local`（默认 `adhoc`）。stable-local 使用 identifier-only DR，并校验实际 DR。默认构建不改变；仅本地开发可选，不能分发。
- **当前产物**：`build/LingoBar.app` 已用 stable-local 重建，DR `identifier "com.lingobar.LingoBar"`，CDHash `a28ee0750e40d9b99ed060eefbe4affe8162ca93`，可执行 SHA-256 `012d56e9e4bd0005c84edd5276f3ea01eadf055a872b5b8a284842f08c7d60f9`。
- **未验证**：切换 DR 后首次 TCC 重新授权、跨重建 TCC 复用；真实 GUI 未执行。
- 交付：[docs/P0-018-R2_SIGNING_IDENTITY_EXPERIMENT.md](docs/P0-018-R2_SIGNING_IDENTITY_EXPERIMENT.md)。

## 26. P0-019 核心工作流修复（2026-11-30）

- **分支/基线**：从 `1d7fc6d`（含 P0-018 稳定本地签名）新建 `feature/p0-019-workflow-fixes`；`git merge-base --is-ancestor 7d16aef 1d7fc6d` = 0（后者是前者后代）；未执行 reset/clean/强制 checkout，未提交内容全部保留。
- **P0-019A 划词翻译**（`d6d2792`）：系统范围 `kAXFocusedUIElementAttribute` 在 macOS 27 返回 `-25204`，app-scoped 元素可读但 `kAXSelectedTextAttribute` 返回 `-25205`。改为 app-scoped 优先 + system-wide 回退，新增 `FrontmostApplicationTracker` 记录最近非自身 frontmost PID，`selectedText` 与 `range`/`value` 双路径，补 `.unsupportedApplication` 等 typed errors，日志只记 stage/scope/role/长度/AX 错误标签；剪贴板回退保持关闭、未注册真实快捷键。
- **P0-019B 截图覆盖层**（`f06edac`）：`.ips` 三份均为主线程 `EXC_BAD_ACCESS`（`objc_release` ← `NSAutoreleasePool drain` ← `main.swift:20`）。旧 `finish()` 在 mouseUp 栈内 `close()` 窗口（`isReleasedWhenClosed` 默认 true）→ use-after-free。新增 `SelectionOverlayLifecycle`：completion 只投递一次、finish/cancel 同一 teardown、先 `orderOut` 再下一主队列批次 `close`、窗口与 View 保持强引用、`isReleasedWhenClosed = false`。
- **测试**：CoreKit 217 → 239（+22），全量 **425 passed**（CoreKit 239 + TranslationKit 136 + OCRKit 33 + Acceptance 17），0 failed。`scripts/verify.sh` 与 `--coverage` 均退出 0。
- **产物**：Release 3.8 MB、arm64、Info.plist OK、`codesign --verify --deep --strict` 通过；ad-hoc DR 为 cdhash 绑定，stable-local DR 为 `identifier "com.lingobar.LingoBar"`；最终 `build/LingoBar.app` 可执行 SHA-256 `f0fa907d04bed8ddf0dd5b29d46e12fa5c5bbee46ff67b4e1170fb25c399abf0`。
- **未验证**：真实划词（Word/Safari/Preview/终端）、真实拖拽截图与 Esc 取消、多显示器、崩溃是否消除、TCC 与快捷键均 USER GUI VERIFIED NOT RUN；未启动 GUI、未申请权限、未调用真实 Provider API、未读取 Key。
- **覆盖率**：CoreKit 78.19%（llvm-cov 单二进制，2921 行中 637 未覆盖）< 80%，P0-013 仍 BLOCKED；未降低门槛、未排除系统适配器。
- 交付：[docs/P0-019_FIX_REPORT.md](docs/P0-019_FIX_REPORT.md)、[docs/P0-019_DIAGNOSIS_AND_FIX_PLAN.md](docs/P0-019_DIAGNOSIS_AND_FIX_PLAN.md)。P1 未启动。
