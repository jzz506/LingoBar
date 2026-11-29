# NEXT_TASK

版本：Phase 0.1 / P0-018 / 2026-11-29
状态：`P0-001` 至 `P0-017B-R2` 已执行；P0-018 完成全应用简体中文化与 Accessibility 权限刷新修复，403 tests 与 Release 通过（3.7 MB，SHA `64861f40...`）。权限状态区分 authorized/denied/notDetermined/unknown，从系统设置返回时自动刷新；真实 TCC 授权/撤销、六页中文布局、菜单/设置页交互仍为 USER GUI VERIFIED NOT RUN。仅输入翻译曾 USER GUI VERIFIED；划词、截图翻译、截图 OCR 仍 NOT RUN。P0-013 CoreKit 覆盖率 79.31% < 80%，保持 BLOCKED。下一项不是 Phase B/P1；等待用户人工 GUI 检查中文界面与权限刷新。

> 本文件是 Phase 0 结束后的执行入口。**在用户明确批准前，不开始编码。**
>
> 所有任务默认无头执行；任何需要屏幕录制、辅助功能、自动化、键鼠模拟或前台窗口的步骤，必须单独列出并等待用户批准。

## 0.1 P0-018 简体中文界面与权限刷新（已完成，2026-11-29）

- 交付：[docs/P0-018_ZH_HANS_AND_PERMISSION_REPORT.md](docs/P0-018_ZH_HANS_AND_PERMISSION_REPORT.md)。
- 权限：`PermissionHistory` + 只读 TCC 检测；不调用 request/prompt API；`authorized/denied/notDetermined/unknown`；`applicationDidBecomeActive` 与打开设置时刷新；`openPermissionSettings` 记录 attempted。
- 中文化：`L10n.swift` 统一目录；`Info.plist` `CFBundleDevelopmentRegion=zh-Hans`、`CFBundleLocalizations=[zh-Hans]`；菜单栏、六页设置、输入窗、翻译面板、OCR 结果、权限说明、日志与错误均为中文；品牌/技术字段/用户内容不翻译。
- 验证：403 tests；Release 3.7 MB、arm64、ad-hoc；SHA-256 `64861f40078119b33f2d9a009c99c5923c152c7f319942891a3136a88a781f6f`。
- 未验证：真实 TCC 授权/撤销/重启、六页中文布局与长文本、权限页点击、菜单/窗口交互；USER GUI VERIFIED NOT RUN。
- P0-013 CoreKit 79.31% < 80% 仍 BLOCKED；P1 未启动。
- 停止条件：用户实际检查中文界面与权限刷新后，再决定下一阶段；不自动进入 P1。

## 0.2 P0-018-R2 稳定本地签名（已完成实验，可选集成，2026-11-29）

- 报告：[docs/P0-018-R2_SIGNING_IDENTITY_EXPERIMENT.md](docs/P0-018-R2_SIGNING_IDENTITY_EXPERIMENT.md)。
- 构建脚本新增 `LINGOBAR_SIGNING_MODE=stable-local`；默认仍为 adhoc/CDHash，避免未经确认降低身份约束。
- 稳定模式 DR：`designated => identifier "com.lingobar.LingoBar"`；跨构建稳定，但 identifier-only 可被同 Bundle ID 冒充，仅限本机开发。
- 当前 `build/LingoBar.app` 已用稳定模式重建；切换后需在系统设置中一次性移除/重新添加 LingoBar 并授权。
- 未执行 TCC reset、未修改 TCC 数据库、未验证真实授权；Apple Development 证书不可用，自签名身份需修改 trust settings，未继续。

**P0 边界**：只做四条核心旅程（跨应用划词、输入框翻译、截图翻译、截图 OCR）+ 基础设施。P0 **不做**：历史/收藏 UI、ECDICT、TTS、二维码、智能段落完整算法、多列/复杂表格、原图翻译、JS 插件、AppleScript/Shortcuts/Raycast、Anthropic/Gemini 原生适配、真实付费 API 验证。

## 0. 执行顺序

```text
P0-001 骨架与构建
  └─ P0-002 核心模型/配置/日志/存储
       ├─ P0-003 快捷键与设置
       ├─ P0-004 取词
       ├─ P0-005 悬浮窗口
       ├─ P0-006 Provider 抽象 + OpenAI-compatible + 本地模型
       │    └─ P0-007 并行编排/超时/取消/部分失败
       ├─ P0-008 Apple Translation（macOS 15+）
       ├─ P0-009 截图与选区
       │    └─ P0-010 Vision OCR + 基础段落
       │         └─ P0-011 OCR 结果窗口/自动复制
       └─ P0-012 菜单栏/权限引导/日志面板
P0-013 测试与构建验证
P0-014 P0 验收与人工 GUI 清单
P0-015 App Composition Root 与四条链路接线
```

## 1. P0 任务

### P0-001 建立可构建骨架

**状态：完成（2026-11-24）**。实现于分支 `feature/p0-001-app-skeleton`。

- 目标：SwiftPM 包 + 最小 AppKit/SwiftUI 应用 + 手工 `.app` 打包脚本。
- 产物：`Package.swift`、`Sources/LingoBarApp/main.swift`、`Sources/CoreKit/`、`scripts/build-app.sh`、`Resources/Info.plist`。
- 验收：
  - [x] `swift build` 成功。
  - [x] `swift test` 成功（Swift Testing，1 test passed）。
  - [x] `scripts/build-app.sh` 产出 `build/LingoBar.app`，`file` 显示 arm64 Mach-O。
  - [x] `.app` 的 `Info.plist` 通过 `plutil -lint`。
  - [x] `codesign --verify --deep --strict` 通过（ad-hoc）。
  - [x] 不启动 GUI。
- 完成备注：临时 Bundle ID 为 `com.lingobar.LingoBar`，分发前必须确认；CLT 下 `swift test` 需额外 `-load-plugin-library .../TestingMacros.dylib`，完整命令见 README。
- 依赖：无。
- 备注：CLT-only；不要引入 SwiftData/XCTest。

### P0-002 核心模型、配置、日志、SQLite、Keychain

**状态：完成（2026-11-24）**。实现于分支 `feature/p0-002-core-infrastructure`。

- 目标：定义 `TranslationRequest/Result`、`ProviderConfig`、`AppSettings`、`HistoryItem`；实现 SQLite 迁移与 Keychain 封装。P0 只建 history/favorites schema，**默认不写入原文/译文**；历史开关默认关闭，用户主动开启后才持久化。
- 产物：`Sources/CoreKit/Models/*`、`Sources/CoreKit/Storage/Database.swift`、`Sources/CoreKit/Security/KeychainStore.swift`、`Sources/CoreKit/Diagnostics/Log.swift`。
- 完成情况：
  - [x] 5 个领域模型 + `Usage`/`PromptConfig`，Codable/Sendable，`description` 达到隐私要求。
  - [x] SQLite3、WAL、外键、busy timeout；`schema_migrations`；每个 migration 事务化；默认只建 history/favorites + 索引。
  - [x] 数据库操作 `NSLock` 串行化；close 后返回 `.closed`；无自动历史写入；App 启动不建库。
  - [x] Keychain 封装可注入 service、upsert/get/update/delete、设备本地且不同步；错误只含 OSStatus。
  - [x] OSLog 脱敏：URL query、`sk-`、Bearer、Cookie/Authorization；消息 private。
  - [x] 22 个 Swift Testing 全部通过（含迁移幂等/回滚、并发读、Keychain CRUD/隔离、模型与日志隐私）。
  - [x] `swift build`、`scripts/build-app.sh` 回归通过；未启动 App/GUI，未调用真实 API。
- 依赖：P0-001。
- 备注：测试 Keychain 使用独立 service，未触碰生产 service；CLT 下 Swift Testing 仍需显式 `-load-plugin-library`。

### P0-003 全局快捷键与快捷键录制

**状态：完成（2026-11-24）**。实现于分支 `feature/p0-003-hotkeys`。

- 目标：Carbon `RegisterEventHotKey` 封装；设置页录制组合键；冲突检测。
- 产物：`Sources/CoreKit/Hotkey/HotkeyManager.swift`、`Sources/CoreKit/Hotkey/ShortcutRecorder.swift`。
- 完成情况：
  - [x] `KeyCombo`：物理 key code、四 modifier、Codable、canonical parse/display、非法组合拒绝。
  - [x] 五个默认快捷键仅定义，不自动注册；局部快捷键未放入全局注册表。
  - [x] `HotkeyManager` + `HotkeyRegistrar`：Mock 测试注册/注销/冲突/替换失败保留旧映射/回滚。
  - [x] `CarbonHotkeyRegistrar` 使用 `LGBR` signature，支持 `eventHotKeyExistsErr` 映射；已编译但未调用。
  - [x] `ShortcutRecorder` 纯状态机、Escape 取消、Return/Enter 显式规则、事件源注入与清理。
  - [x] `AppKitShortcutEventSource` 已编译，使用 `NSEvent.addLocalMonitorForEvents`，本轮未安装 monitor。
  - [x] 53 个 Swift Testing 全部通过（22 回归 + 31 新增）；`swift build` 与 `.app` 构建回归通过。
  - [x] 未注册真实快捷键、未捕获真实键盘、未启动 App/GUI、未申请权限。
- 依赖：P0-001、P0-002。
- 手工验收：真实注册、SettingsView 录制交互需用户批准；本轮全部 `NOT RUN`。

### P0-004 跨应用取词

- 状态：完成（2026-11-24）；分支 `feature/p0-004-selection-capture`；提交 `feat: add safe cross-app selection capture`。
- 目标：AX 优先；剪贴板模拟复制是**默认关闭**的回退，只有用户主动开启后才使用；发送事件前完成可快照性检查，存在无法可靠保存的类型则放弃本次回退；恢复前校验 changeCount，用户期间有新复制则不覆盖；超时/取消/异常清理；secure input 不发送事件。
- 产物：`Sources/CoreKit/Capture/SelectionReader.swift`、`Capture/PasteboardSnapshot.swift`、`Capture/ClipboardFallback.swift`。
- 验收：
  - [x] Mock AX 元素返回 `kAXSelectedTextAttribute`；range+value 回退与 Unicode/换行保留。
  - [x] 多 item/多类型（text/RTF/HTML/PNG/fileURL）字节级快照与恢复；顺序保留。
  - [x] changeCount 变化检测；无法快照时在 clear/复制前 abort；用户新复制不被覆盖。
  - [x] 模拟复制超时、read 失败、空白文本、焦点变化、secure input、复制失败、部分复制清理均有 typed error；非文本新写入不被恢复覆盖。
  - [x] 无选中文本、AX 无权限、超时、焦点变化可区分；权限拒绝不触发回退。
  - [x] 85 个 Swift Testing 全部通过（53 回归 + 32 新增）；`swift build` 与 `.app` 构建回归通过。
  - [x] 未执行真实 AX 取词、真实 NSPasteboard、真实 CGEvent、未启动 App/GUI、未申请权限。
- 依赖：P0-001、P0-002。
- 手工验收：真实跨应用取词、真实剪贴板恢复与 secure input 需用户批准；本轮全部 `NOT RUN`。

### P0-005 悬浮翻译窗口

**状态：完成（2026-11-24）**。实现于分支 `feature/p0-005-floating-panel`；提交 `feat: add floating translation panel`。

- 目标：`NSPanel` + `NSHostingView`；位置、宽度、最大高度、钉住、点外部关闭、Esc/⌘W、⌘P、⌘R、字体缩放。
- 产物：`Sources/CoreKit/UI/PanelPositioner.swift`、`PanelState.swift`、`PanelInteraction.swift`；`Sources/LingoBarApp/UI/FloatingPanel.swift`、`TranslationView.swift`、`TranslationPanelStore.swift`。
- 验收：
  - [x] 位置计算覆盖单屏/多屏/负坐标/鼠标四边/鼠标屏幕外回退/超尺寸面板/previous；结果夹取到 visibleFrame。
  - [x] 宽度 320–900（默认 420）；高度默认 70% 可见高度，可切 100%；空屏返回 zero。
  - [x] 面板状态覆盖可见性、钉住、关闭、宽度、高度模式、字号 0.8–1.6、位置模式、内容。
  - [x] 本地键盘映射 Esc、⌘W、⌘P、⌘R、⌘+/−；不含 ⌘S；不注册 Carbon 全局键。
  - [x] `FloatingPanel` 配置符合 TECH §11；懒创建单实例；show/hide/close/update；App 启动不创建。
  - [x] 关闭协调器用 Mock 测试未钉住/钉住/失焦；生产 NSEvent monitor 已编译但未安装。
  - [x] `TranslationView` 空/加载/结果/错误、多 provider 卡片、长文本滚动、回调缺失时禁用。
  - [x] 113 个 Swift Testing 全部通过（85 回归 + 28 新增）；`swift build` 与 `.app` 构建回归通过。
  - [x] 未启动 App/GUI、未创建真实 NSPanel、未安装 NSEvent monitor、未注册真实全局快捷键、未调用真实 API、未申请权限。
- 未验证：真实 NSPanel 显示、跨桌面钉住、点外部关闭、键盘焦点、层级增强（P1）、真实 GUI 布局；面板偏好仅内存。
- 依赖：P0-001、P0-002。
- 手工验收：点击外部关闭、钉住跨桌面、焦点行为、真实屏幕上的宽度/高度与滚动需 GUI；全部 `NOT RUN`，等待批准。

### P0-006 Provider 抽象与首批适配器

**状态：完成（2026-11-24）**。实现于分支 `feature/p0-006-provider-abstraction`；提交 `feat: add provider abstraction and initial adapters`。

- 目标：`TranslationProvider` 协议、注册表、配置校验；实现 OpenAI-compatible、Ollama、LM Studio、Mock。区分四种状态：接口协议兼容、官方文档支持、Mock 契约通过、真实 API 已验证；P0 不调用真实 API。
- 产物：`Sources/TranslationKit/Providers/ProviderContract.swift`、`OpenAICompatibleProvider.swift`、`LocalOpenAIProvider.swift`、`MockProvider.swift`、`ProviderRegistry.swift`、`ProviderPresets.swift`；`Transport/` 下端点、HTTP、SSE。
- 验收：
  - [x] 契约测试覆盖 SSE/非流式、超时、401/403/429/5xx、Retry-After、畸形 JSON、取消、重定向与凭证脱敏。
  - [x] 本地模型在未启动时返回可读错误，不崩溃。
  - [x] 173 个 Swift Testing 全部通过；`swift build` 与 `.app` 构建回归通过。
  - [x] 未启动 App/GUI、未读取生产 Keychain、未发送真实网络请求、未调用真实 API。
- 未验证：真实 Provider 请求、真实 Key、Provider 配置持久化、管理 UI。
- 依赖：P0-002。

### P0-007 并行编排

**状态：完成（2026-11-24）**。分支 `feature/p0-007-orchestration`；提交 `feat: add parallel translation orchestration`。

- 目标：最多 12 个服务并行（架构上限）；每个服务独立超时/取消；部分成功；结果排序。触发策略/服务管理 UI 属 P1。
- 产物：`Sources/TranslationKit/Translation/TranslationOrchestrator.swift`、`ProviderRun.swift`；`Tests/TranslationKitTests/TranslationOrchestratorTests.swift`。
- 验收：
  - [x] 3 个 Mock（快/慢/失败）验证 2 个成功、1 个失败仍返回，结果按 sortOrder 排序。
  - [x] 取消后无悬挂 Task；超时只标记单个 run，不拖垮整体。
  - [x] 179 个 Swift Testing 全部通过；`swift build` 通过。
  - [x] 未启动 App/GUI、未发送真实网络请求、未读取生产 Keychain。
- 未实现：流式聚合到面板、重试策略、Provider 管理 UI。
- 依赖：P0-006。

### P0-008 Apple Translation 适配器

**状态：完成（2026-11-24）**。分支 `feature/p0-008-apple-translation`；提交 `feat: add Apple Translation adapter`。

- 目标：macOS 15+ 使用 `Translation` 框架；语言可用性检查；不支持时隐藏/禁用并解释。**可选，不阻塞 P0-014。**
- 产物：`Sources/TranslationKit/Providers/AppleTranslationProvider.swift`。
- 验收：
  - [x] `@available` 分支编译；不可用/未安装语言返回 typed `.unsupported`，不下载。
  - [x] 注入 factory 的单元测试覆盖 installed/supported/unsupported/缺 source/空输出/取消/流式/错误 kind。
  - [x] 187 个 Swift Testing 全部通过；未调用真实系统翻译。
- 未实现：macOS 15–25 的 `.translationTask` 宿主桥接（当前只提供可注入工厂）；真实语言包下载与 GUI 状态。
- 依赖：P0-006。

### P0-009 截图与选区

**状态：完成（2026-11-24）**。分支 `feature/p0-009-screen-capture`；提交 `feat: add screen capture and selection infrastructure`。

- 目标：ScreenCaptureKit 抓屏；多显示器选择覆盖层；窗口自动框选；Esc 取消。
- 产物：`Sources/CoreKit/Capture/ScreenCoordinateMapper.swift`、`SelectionOverlay.swift`、`WindowDetector.swift`、`ScreenCaptureService.swift`。
- 验收：
  - [x] 坐标变换单测（全局/本地/Retina/负坐标/裁剪/往返）。
  - [x] `ShareableWindow` 过滤测试（layer/on-screen/命中/owner/面积）。
  - [x] 选区状态机（完成/夹取/单击拒绝/Esc 取消）。
  - [x] 201 tests passed；`.app` 928K；未请求权限/未捕获真实屏幕。
  - [ ] 真实权限、ScreenCaptureKit、多显示器 NSPanel、鼠标/Esc、跨屏拼接：人工 GUI 验收 NOT RUN。
- 依赖：P0-001、P0-003、P0-005。

### P0-010 Vision OCR + 基础段落

**状态：完成（2026-11-24）**。分支 `feature/p0-010-vision-ocr`；提交 `feat: add Vision OCR and basic paragraph building`。

- 目标：`VNRecognizeTextRequest` 离线 OCR；语言指定；按行/块合并的基础段落（行分组/阅读顺序）；返回 bounding box。二维码 P1；智能段落完整算法、多列/复杂表格 P2。
- 产物：`Sources/OCRKit/OCRModels.swift`、`VisionOCRProvider.swift`、`ParagraphBuilder.swift`、`OCRQualityMetrics.swift`。
- 验收：
  - [x] 合成 fixture：中英混排、空图、低对比度、旋转 90°。
  - [x] 中英混排 3 段顺序正确；`LingoBar`/`离线`/`quick` 命中；bbox 归一化在 [0,1]。
  - [x] 科研合成样本：CER 0.1034、WER 0.3571、token 0.75、几何顺序 1.0、IoU 0.8329、中心误差 0.00384。
  - [x] 原始 OCR 与后处理分离：保留 region 原文；段落只做行拼接，不删除/修正字符；低置信度保留并标记。
  - [x] 224 tests passed；`.app` 928K；未启动 GUI/未捕获屏幕/未调用真实 API。
  - [ ] 真实论文/扫描/手写/竖排/多列/表格/公式：人工样本验收 NOT RUN。
- 依赖：P0-009。

### P0-011 OCR 结果窗口与自动复制（已完成）

- **状态：完成（2026-11-24）**。分支 `feature/p0-011-ocr-window`；提交 `feat: add OCR result window and auto-copy`。
- 目标：OCR 文本展示、编辑选择、自动复制、窗口复用。二维码 P1；连续识别 P2。
- 产物：`Sources/LingoBarApp/UI/OCRResultView.swift`、`Sources/OCRKit/OCRSession.swift`、`Sources/LingoBarApp/OCR/OCRPanelCoordinator.swift`、`Sources/LingoBarApp/OCR/SystemOCRTextWriter.swift`、`Sources/CoreKit/UI/OCRPanelContent.swift`。
- 验收：
  - [x] 自动复制开关逻辑单测；自动复制只写文本，并显式记录覆盖行为（不承诺保留原剪贴板其他类型）。
  - [x] 原始 OCR 与后处理段落分离，UI 可切换；raw 不修正字符。
  - [x] 中英混排、长文本、空结果、失败、取消、低置信度、剪贴板写失败。
  - [x] Mock `OCRTextWriting`，无头测试不触碰真实 `NSPasteboard`。
  - [x] 复用 P0-005 面板；`swift test` 243 passed；`.app` 1.2M；arm64、plist、ad-hoc codesign 通过。
  - [ ] 真实截图/快捷键入口、真实 NSPanel、GUI 布局与真实剪贴板：`USER GUI VERIFIED — NOT RUN`。
  - 二维码、连续识别不纳入 P0 验收。
- 依赖：P0-005、P0-010。

### P0-012 菜单栏、设置、权限引导、日志面板（已完成）

- **状态：完成（2026-11-25）**。分支 `feature/p0-012-menu-settings-permissions`；基于 P0-011 HEAD `c2bf3cb`；提交 `feat: add menu bar, settings and diagnostics`。
- 目标：菜单栏入口、设置窗口、权限状态检测（不自动申请）、脱敏日志导出。
- 产物：`Sources/LingoBarApp/UI/MenuBarController.swift`、`MainMenuBuilder.swift`、`SettingsView.swift`、`SettingsModel.swift`、`SettingsWindowController.swift`；`Sources/CoreKit/Settings/SettingsStore.swift`；`Sources/CoreKit/Permissions/PermissionCenter.swift`；`Sources/CoreKit/Diagnostics/LogBuffer.swift`；`Sources/LingoBarApp/Diagnostics/LogView.swift`、`LogExportPanel.swift`。
- 完成情况：
  - [x] `MenuBarController` 单 status item；install/uninstall 幂等；菜单命令经注入闭包；未接线命令禁用；不引用 `HotkeyManager`/`FloatingPanel`。
  - [x] `SettingsStore` 用 UserDefaults + JSON 保存 `AppSettings`，缺失/损坏回默认；未新增 SQLite schema。
  - [x] 六页设置窗口：General/Providers/Shortcuts/OCR/Permissions/Diagnostics；窗口懒创建；Provider/快捷键只读；历史开关禁用（P1）。
  - [x] `PermissionCenter` 只读 `AXIsProcessTrusted()`/`CGPreflightScreenCaptureAccess()`；不调用 request；automation `.unknown`；用途/引导/系统设置链接。
  - [x] `LogBuffer` 有界 500；append 脱敏；`LogView` 筛选/清空/导出；`LogExporter` 二次脱敏并在残留敏感内容时拒绝输出；0600 原子写。
  - [x] 新增 25 个测试，总计 **268**（CoreKit 161 + OCRKit 33 + TranslationKit 74）；覆盖设置持久化/坏数据、权限三态、菜单栏生命周期、日志脱敏/导出、离屏布局。
  - [x] `swift build`、`scripts/build-app.sh` 回归；`.app` 2.3M；arm64/plist/ad-hoc codesign 通过；未启动 App、未显示窗口/菜单栏、未申请权限。
- 未验证：真实 NSStatusItem、菜单点击、设置窗口交互、权限真实状态变化、系统设置跳转、日志导出面板；均 `USER GUI VERIFIED — NOT RUN`。
- 依赖：P0-002、P0-003。

### P0-013 测试与构建验证（已完成，覆盖目标 BLOCKED）

**状态：完成（2026-11-25）。** 306 tests；Release `.app` 2.3M；CoreKit 79.31% < 80% 标记 BLOCKED，未调整口径。

- 目标：`swift test`（Swift Testing）+ `swift build -c release` + app bundle 脚本；CI 脚本；五项性能指标分别采样。
- 产物：`Tests/`、`scripts/verify.sh`、`docs/BUILD.md`。
- 验收：
  - 全部测试通过；构建产物可启动到“无窗口”模式（需用户批准 GUI 启动）。
  - 覆盖率：CoreKit ≥ 80%，Provider 契约 ≥ 90%。
  - 性能报告分别列出 `hotkey_to_panel_visible`、`selection_acquisition`、`provider_first_token`、`provider_completion`、`ocr_total`，至少 5 次采样；不得只报目标值。
- 依赖：P0-001–P0-012。

### P0-014 P0 验收（已执行；产品级 BLOCKED）

- 目标：按 [TEST_PLAN.md](TEST_PLAN.md) 执行自动验收；整理人工 GUI 清单。
- 验收：
  - 四条主链路（划词、输入、截图翻译、截图 OCR）在 Mock/本地模型下达到 `ENGINEERING VERIFIED`；不得据此声称 `USER GUI VERIFIED`。
  - 历史默认关闭时，数据库不出现原文/译文记录。
  - 无崩溃、无密钥泄漏、单服务失败可恢复。
  - 人工清单待用户逐项批准，未批准项全部标 `NOT RUN`，不得标记通过。
- 执行结果（2026-11-25）：
  - 新增 `Tests/AcceptanceTests/` 17 个测试；四条数据链路通过；全量 **323 tests passed**；`scripts/verify.sh` 退出 0。
  - 产品级 **BLOCKED**：App 未实例化 `SelectionReader`/`TranslationOrchestrator`/`ScreenCapturing`/`FloatingPanelController`，`OCRPanelCoordinator` 未被 App 使用；无输入视图、截图/划词入口、快捷键接线、真实面板显示。
  - 真实本地模型 NOT RUN（Ollama 11434 / LM Studio 1234 拒绝连接）；真实 GUI 全部 NOT RUN。
  - 详见 `docs/P0_ACCEPTANCE_REPORT.md` 与 `docs/GUI_ACCEPTANCE_CHECKLIST.md`。
  - P0-013 覆盖率 BLOCKED 保留（79.31% < 80%），未降阈值、未排除系统适配器、未伪造。
- 后续建议：先实现 App composition root、输入视图、四个入口、快捷键与面板显示，再单独进行人工 GUI 验收；不在 P0-014 内继续编码。

### P0-015 App Composition Root 与四条链路接线（已完成）

**状态：完成（2026-11-25）**。分支 `feature/p0-015-app-wiring`；基于 `abe5f38`。

- 产物：`Sources/LingoBarApp/App/AppComposition.swift`、`AppDependencies.swift`、`AppWorkflowCoordinator.swift`、`UI/InputTranslationPanel.swift`、`Capture/SelectionOverlayController.swift`、`Tests/CoreKitTests/AppWorkflowTests.swift`。
- 四条 App 链路：Selection Translation、Input Translation、Screenshot Translation、Screenshot OCR；统一由 `AppActionDispatcher` 从菜单/Fake 热键触发。
- 生命周期：`AppComposition` 持有唯一 Provider 注册表、面板、OCR 协调器、输入窗与选区控制器；`shutdown()` 取消任务并关闭窗口；启动不注册真实快捷键、不申请权限、不截图、不创建面板。
- 安全：生产图使用真实系统适配器，但 `NoopHotkeyRegistrar` 阻止 Carbon 注册；Mock 在生产配置禁用；测试全部 Fake/Mock。
- 验证：338 tests（CoreKit 195 + TranslationKit 93 + OCRKit 33 + Acceptance 17）；`scripts/verify.sh` 退出 0；Release `.app` 2.9MB、arm64、ad-hoc 签名、SHA-256 `d2e086d9...`。
- 结论：四条链路 APP-LEVEL ENGINEERING VERIFIED；生产 Provider 配置只读、无启用 Provider，真实 GUI 全部 NOT RUN，产品级 BLOCKED。不得宣称最终验收完成。

## 1.6 P0-016 两个正式 Provider

- 分支：`feature/p0-016-two-providers`，基于 P0-015 HEAD `5ae58f6`。
- 产物：`Sources/TranslationKit/Providers/{ProviderModels,AnthropicCompatibleProvider,AlibabaModelStudioProvider,CommandCodeProvider}.swift`；`ProviderCredentialEditing`；`AppSettings.providerConfigurations/defaultProviderID`；`SettingsModel`/`SettingsView` 可编辑 Provider 卡片；`AppComposition` 注册；默认 Provider 路由。
- 接口：阿里云百炼 OpenAI-compatible + 官方 `/api/v1/models`；Command Code `/provider/v1` 的 OpenAI/Anthropic 双路由 + `/models?view=client`。详见 `docs/PROVIDER_API_REFERENCE.md`。
- 安全：Key 仅 Keychain；草稿不持久化；Endpoint 仅 HTTPS（loopback 例外）；未知模型不静默切换协议；测试只用合成 Key 与注入 transport。
- 验证：381 tests；Release `.app` 3.4MB、arm64、ad-hoc 签名、SHA-256 `49f1c3e9...`；CoreKit 78.85% 仍 BLOCKED；Provider 90.52%、TranslationKit 90.31%、OCRKit 94.59%。
- 未验证：真实 API/Key、真实流式渲染、真实 GUI；Command Code Anthropic SSE 与模型目录 schema 标 UNVERIFIED。
- 结论：两 Provider ENGINEERING VERIFIED；真实用户旅程仍 NOT RUN，产品级 BLOCKED。

## 1.7 P0-017A First Launch / P0-017A-R1 根因修复

- 状态：**Phase A FAIL（历史）；R1 修复完成，等待人工 GUI 验收**。
- Phase A 已通过：应用启动、`UIElement` 进程、1 个状态栏项、菜单结构存在、无崩溃、无网络套接字。
- Phase A 失败：启动后自动出现 900×450 空白 `LingoBar Settings` 窗口；R1 确认根因为 SwiftUI `Settings { EmptyView() }` 唯一 scene 被系统自动实例化。
- R1 修复：`main.swift` 改为 AppKit `NSApplication` 生命周期，移除 SwiftUI `App`/`Settings` scene；新增启动不建窗与源码守卫测试。
- R1 验证：383 tests、`scripts/verify.sh` 退出 0、Release 3.4 MB、arm64、ad-hoc 签名；修复后正常启动 `windows=0`、仅 1 个状态栏项。
- 仍未运行：菜单点击 Settings/About/Quit、六页交互、正常重启、TCC 行为确认；均为 USER GUI VERIFIED NOT RUN。
- 交付：`docs/P0-017A_FIRST_LAUNCH_REPORT.md`、`docs/P0-017A_R1_ROOT_CAUSE_REPORT.md`。
- 下一步：等待用户人工 GUI 验收；不进入 Phase B/P1。

## 1.8 P0-017B Command Code 修复

- 分支：`feature/p0-017b-command-code`，基于 R1 提交 `6946772`。
- 症状：Command Code enabled+default，目录 122 models，真实翻译 HTTP 400，面板 `No provider`，日志只有启动记录。
- 修复：模型 `id`/展示名/`supported_endpoints` 分离；Command Code 按端点元数据路由，未知协议拒绝；请求体只用 id；HTTP 400 envelope 解析；Provider label 失败保留；脱敏诊断（status/request id/type/code/param/message/duration，不含 Key/原文/body）。
- 测试：390 passed（CoreKit 210 + TranslationKit 130 + OCRKit 33 + Acceptance 17）；新增 5 个 diagnostics 测试、失败 label、模型身份持久化。
- 构建：`scripts/verify.sh --coverage` 退出 0；Release 3.5 MB、arm64、ad-hoc、SHA-256 `c69eb4c434093dd50f0eae68c5e6f7fcfcd8462490b4740fc498781f649d2c5f`。
- **根因状态：PARTIAL**。代码级缺陷已修复；旧构建未记录 400 响应体，服务器具体错误码未证明。
- 下一步：按 `docs/P0-017B_R2_MODEL_IDENTITY_REPORT.md` 第 8 节执行一次受控真实重试；成功前 LIVE API = NOT RUN。P1 未启动。
> R2 更新（2026-11-29）：P0-017B 的“根因 PARTIAL”已由 P0-017B-R2 升级为 **VERIFIED**。真实 400 的 `model` 是展示名，本地非敏感配置中该值重复三次；新增 `ProviderModelIdentityResolver` 在请求前映射为唯一 API id，歧义/未知拒绝发送。详细见 `docs/P0-017B_R2_MODEL_IDENTITY_REPORT.md`。



## 1.9 P0-017B-R2 模型身份根因修复

- 分支：`feature/p0-017b-r2-model-identity`，基于 P0-017B `63ef8a1`。
- 根因：旧配置把展示名（重复三次）写进 `ProviderConfig.model`；P0-017B 的 refresh 只做 exact 匹配，未迁移；请求体原样发送展示名，服务器 400。
- 修复：`ProviderModelIdentityResolver` 请求前读取 catalog，拆分换行候选、归一化空白/大小写、精确 id 优先、displayName 唯一映射；唯一才替换并回写 `model/modelDisplayName/apiFormat/supportedEndpoints`；歧义/未知则阻止请求并显示 `Model selection needs attention`。设置页 Refresh 复用同一 normalizer。
- 测试：399 passed（CoreKit 213 + TranslationKit 136 + OCRKit 33 + Acceptance 17）；Release 3.6 MB、arm64、ad-hoc、SHA-256 `32ba0f787e0ac7c7b790f7b97a3cc4952622ef0f277aab54cb9685f9dd8c8110`。
- 真实 Command Code 输入翻译：**PASS（2026-11-29）**；原文 `The alloy exhibits excellent strength and ductility.`，译文 `该合金表现出优异的强度和延展性。`；证据 [screenshot](docs/evidence/2026-11-29-command-code-input-translation.webp)。
- 其他链路：划词翻译、截图翻译、截图 OCR 仍 **NOT RUN**；菜单/设置页/权限/快捷键/剪贴板仍 NOT RUN。
- P0-013 CoreKit 79.31% 仍 **BLOCKED**；完整产品验收未通过，P1 未启动。

## 2. P0 之后

- P1：历史、收藏、二维码、ECDICT 词典、系统/云 TTS、传统翻译 API、Anthropic/Gemini 原生适配、服务管理 UI、配置导入导出。
- P2：原图翻译、连续 OCR 完整版、JavaScriptCore 插件、AppleScript/Shortcuts/Raycast/PopClip。
- P3：性能、稳定性、安装包、签名/公证、自动更新、完整可访问性。

## 3. 停止条件

出现以下任一情况，暂停并向用户报告：

- 需要自动申请权限、模拟键鼠或修改系统快捷键。
- 需要读取/输出用户凭证。
- 需要调用可能产生费用的真实 API 而未获确认。
- 需要安装 Xcode、开发者证书或第三方依赖。
- 关键 API 与探针结论不一致，且无法用无头方式解释。
