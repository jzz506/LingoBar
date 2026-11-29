# P0-018：简体中文界面与权限刷新报告

- 版本：Phase 0.1 / P0-018
- 日期：2026-11-29
- 分支：`feature/p0-018-zh-hans-ui-permissions`
- 基线：`ddfbf3d`（P0-017B-R2 文档提交）
- 范围：Accessibility 权限刷新、全应用简体中文化
- 未进入 P1；未启动 App、未模拟键鼠、未申请权限、未调用真实 API、未读取或修改 Keychain 凭证。

## 1. 结论

| 项目 | 结果 |
|---|---|
| Accessibility 权限刷新 | **ENGINEERING VERIFIED**；真实 TCC 授权/撤销仍 **USER GUI VERIFIED NOT RUN** |
| 权限状态区分 | 支持 `authorized` / `denied` / `notDetermined` / `unknown`，不伪造授权 |
| 全应用简体中文 | **ENGINEERING VERIFIED**；真实窗口布局仍 **USER GUI VERIFIED NOT RUN** |
| 测试 | **403 passed**（CoreKit 217 + TranslationKit 136 + OCRKit 33 + Acceptance 17） |
| Release 构建 | 通过；arm64、Info.plist、ad-hoc 签名通过 |
| 真实 Provider | 本阶段未调用；不改变已通过的输入翻译链路 |
| P0-013 CoreKit 覆盖率 | 仍按上次测量 79.31% < 80%，**BLOCKED 保留**；未降低门槛 |

## 2. Accessibility 权限刷新

### 2.1 原问题

用户已在“系统设置 → 隐私与安全性 → 辅助功能”中开启 LingoBar，但回到应用点击 Refresh 后仍看不到授权状态。

### 2.2 实际原因

1. `SystemPermissionProbe` 只调用 `AXIsProcessTrusted()`，把布尔值 `false` 一律映射为 `.denied`。macOS 没有公开 API 区分“尚未申请/尚未检测”与“已明确拒绝”，旧实现因此丢失了 `notDetermined` 语义。
2. 应用没有记录“用户打开过系统设置”或“曾经检测到授权”。当授权状态在系统设置中被改变后，应用没有可比较的历史，只能继续显示同一个布尔结果。
3. `applicationDidBecomeActive` 没有重新检测。用户从系统设置切回应用时，界面不会自动刷新；只能手动点 Refresh。
4. SwiftUI 的发布链路本身没有坏：`SettingsModel.permissionStates` 是 `@Published`，`refreshPermissions()` 会赋新数组，`ForEach` 观察同一 `@ObservedObject`。因此这是“检测语义 + 刷新时机”问题，不是视图不更新问题。

### 2.3 修复

- 新增 `PermissionHistoryStoring`：
  - `UserDefaultsPermissionHistory`：记录每类权限的 `attempted` 与 `authorized`；不记录任何凭证或用户内容。
  - `InMemoryPermissionHistory`：测试用。
- `SystemPermissionProbe` 改为只读检测：
  - Accessibility：`AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": false] as CFDictionary)`。
  - Screen Recording：`CGPreflightScreenCaptureAccess()`。
  - 两者在返回 false 时报告 `.notDetermined`，不使用 request API。
  - Automation 保持 `.unknown`（当前构建不请求）。
- `PermissionCenter` 结合检测值与历史：
  - 检测为 authorized → `authorized`，并记录“曾授权”。
  - 检测为 notDetermined 且曾授权 → `denied`（revoked），显示“权限可能被撤销，或重新构建后需重新添加”。
  - 检测为 notDetermined 且用户打开过系统设置 → `denied`。
  - 否则 → `notDetermined`。
  - 检测为 unknown → `unknown`。
- `PermissionState` 新增 `statusDetail`，中文解释每种状态与下一步操作。
- `SettingsModel.openPermissionSettings(for:)` 在打开系统设置前记录 `attempted`，随后刷新。
- `SettingsWindowController` / `AppComposition.showSettings()` 打开设置前刷新。
- `AppDelegate.applicationDidBecomeActive` 触发 `composition.refreshPermissions()`；从系统设置切回时自动更新。
- 不调用 `AXIsProcessTrustedWithOptions` 的 request 形式，不调用 `CGRequestScreenCaptureAccess()`，不调用任何 TCC 请求 API。

### 2.4 已知限制

- macOS 的公开 API 不提供“用户已拒绝”与“尚未询问”的可靠区分。`denied` 是根据历史与当前布尔值推导的展示状态，不是系统原生的 denied 枚举。
- ad-hoc 重新构建会改变代码签名；macOS TCC 可能把新构建视为新的授权对象，需要在系统设置中移除旧条目并重新添加。界面会在检测失败时明确提示，而不是伪造 Authorized。
- 真实授权、撤销、重启后的 TCC 行为需要在人工 GUI 验收中确认，本阶段未执行。

## 3. 全应用简体中文化

### 3.1 资源方式

新增 `Sources/CoreKit/Localization/L10n.swift`，作为唯一 typed 中文字符串目录。没有散落 `Localizable.strings`，原因是本项目仅使用 Command Line Tools、手工组装 `.app`，避免 SwiftPM 资源 bundle 的复制与查找风险。

`Resources/Info.plist`：

- `CFBundleDevelopmentRegion = zh-Hans`
- `CFBundleLocalizations = [zh-Hans]`

技术值不翻译：URL、Endpoint、模型 ID、HTTP 状态码、Request ID、Provider 品牌名（OpenAI、DeepSeek、Command Code、Alibaba Cloud Model Studio、Ollama、LM Studio、Anthropic）、用户输入、OCR 原始文本、翻译结果。

### 3.2 覆盖的界面

- 菜单栏：所有菜单命令、Settings… / About / Quit、编辑菜单、窗口菜单。
- 设置窗口六个 Tab：通用、模型服务、快捷键、文字识别、系统权限、诊断日志。
- 模型服务卡片：启用、默认、Endpoint、地域、Workspace、API 格式、Key 保存/删除/显示隐藏、模型、刷新、测试、状态。
- 快捷键页：五个默认组合、macOS 15 Option+字母提示。
- 文字识别页：自动复制、准确性说明、离线说明。
- 系统权限页：标题、用途、状态、状态详情、引导、打开系统设置。
- 诊断日志：筛选、等级、清空、导出、脱敏说明、导出失败提示。
- 输入翻译窗口：标题、占位、空输入校验、取消/翻译。
- 悬浮翻译面板：空态、加载、错误、重试、复制、钉住、关闭、结果计数、Provider 标签。
- OCR 结果窗口：段落/原始识别切换、低置信度、自动复制、复制/重试、空结果/失败/取消、原文不可修改提示。
- 错误与状态：Provider、OCR、取词、截图、剪贴板、快捷键、数据库、Keychain 的用户可见说明。
- 启动日志：`应用已启动`。

### 3.3 术语

| 原名称 | 中文 |
|---|---|
| General | 通用 |
| Providers | 模型服务 |
| Shortcuts | 快捷键 |
| OCR | 文字识别 |
| Permissions | 系统权限 |
| Diagnostics | 诊断日志 |
| Translate Selection | 划词翻译 |
| Translate Input | 输入翻译 |
| Translate Screenshot | 截图翻译 |
| Screenshot OCR | 截图文字识别 |
| Refresh | 刷新 |
| Retry | 重试 |
| Restore Defaults | 恢复默认设置 |

## 4. 测试与构建

新增/调整：

- `PermissionCenterTests`：状态刷新、打开设置后 notDetermined→denied、曾授权后撤销、UserDefaults 历史跨重启、SettingsModel 重新发布。
- `CoreErrorSurfaceTests` / `ProviderModelsTests` / `ProviderFailureTests` / `ContractSurfaceTests`：中文化后的错误描述、隐私断言。
- `HotkeyTests` / `CoreCoverageTests`：快捷键显示改为 `⌃+⌥+⇧+⌘+K` 形式。
- `MenuBarTests` / `MainMenuTests`：检查中文菜单标题。
- `OCRSessionTests` / `OCRPanelCoordinatorTests` / `AppWorkflowTests` / `AcceptanceTests`：中文状态与错误。
- 原有四条 App 链路、权限隔离、Provider 路由、Keychain 脱敏、Release 构建测试全部保留。

结果：

```text
CoreKit       217 passed
TranslationKit 136 passed
OCRKit         33 passed
Acceptance     17 passed
Total         403 passed, 0 failures
```

`bash scripts/verify.sh` 退出 0；Release `.app` 3.7 MB；arm64；Info.plist lint；ad-hoc codesign `valid on disk` / satisfies DR。

可执行文件 SHA-256：`64861f40078119b33f2d9a009c99c5923c152c7f319942891a3136a88a781f6f`

## 5. 人工 GUI 验收清单

本阶段不能由脚本代替人工 GUI 验收。以下项目保持 **NOT RUN**，等待用户实际检查。

### 5.1 权限刷新

1. 在系统设置中关闭 LingoBar 辅助功能权限，启动 App，打开“设置 → 系统权限”，确认显示“尚未确定”或“未授权”及原因，不自动弹窗。
2. 点击“打开系统设置…”，确认跳到“隐私与安全性 → 辅助功能”。
3. 在系统设置中开启 LingoBar，切回 App，确认无需点 Refresh 即变为“已授权”；或点击“刷新”后变为“已授权”。
4. 退出并重新启动 App，确认仍显示“已授权”。
5. 在系统设置中关闭权限，切回 App，确认变为“未授权”，且提示权限可能被撤销/需重新添加。
6. 重新开启权限，确认恢复“已授权”。
7. 屏幕录制权限重复 1–6；自动化应显示“无法检测”，且不请求。

### 5.2 中文界面与布局

1. 菜单栏图标菜单应显示：划词翻译、输入翻译、截图翻译、截图文字识别、静默截图文字识别、设置…、关于 LingoBar、退出 LingoBar。
2. 打开设置，确认六个 Tab 为：通用、模型服务、快捷键、文字识别、系统权限、诊断日志。
3. 在 680×560 默认窗口和 620×500 最小窗口下逐页检查：无截断、无重叠、可滚动；长中文说明可换行；按钮不被挤出。
4. 模型服务卡片在窄窗口下检查 Key、Endpoint、模型 Picker、状态文本是否可读。
5. 输入翻译窗口检查标题、占位文字、空输入提示、取消/翻译按钮。
6. 触发悬浮面板，检查空态、加载、错误、结果计数、复制、钉住、关闭。
7. OCR 结果窗口检查“段落/原始识别”、低置信度、自动复制说明、复制/重试、空结果/失败/取消。
8. 诊断日志检查等级、筛选、清空、导出、脱敏说明；导出面板为中文系统界面。
9. 检查错误场景：未启用 Provider、模型选择歧义、Key 缺失、HTTP 401/429、取词失败、截图权限拒绝、OCR 空结果。
10. 确认所有用户输入、OCR 原文、翻译结果字符未被 UI 本地化改写。

### 5.3 不改变已通过链路

1. 使用已配置的 Command Code，重复一次输入翻译；确认仍返回正确译文，Provider 标签仍显示品牌与模型展示名。
2. 不重复真实计费请求；如必须重试，先获得用户确认。

## 6. 修改文件

新增：

- `Sources/CoreKit/Localization/L10n.swift`
- `Sources/CoreKit/Permissions/PermissionHistory.swift`
- `docs/P0-018_ZH_HANS_AND_PERMISSION_REPORT.md`

修改：

- `Sources/CoreKit/Permissions/PermissionCenter.swift`
- `Sources/LingoBarApp/UI/SettingsModel.swift`
- `Sources/LingoBarApp/UI/SettingsView.swift`
- `Sources/LingoBarApp/UI/MainMenuBuilder.swift`
- `Sources/LingoBarApp/UI/MenuBarController.swift`
- `Sources/LingoBarApp/UI/SettingsWindowController.swift`
- `Sources/LingoBarApp/UI/InputTranslationPanel.swift`
- `Sources/LingoBarApp/UI/TranslationView.swift`
- `Sources/LingoBarApp/UI/TranslationPanelStore.swift`
- `Sources/LingoBarApp/UI/FloatingPanel.swift`
- `Sources/LingoBarApp/UI/OCRResultView.swift`
- `Sources/LingoBarApp/OCR/OCRPanelCoordinator.swift`
- `Sources/LingoBarApp/Diagnostics/LogView.swift`
- `Sources/LingoBarApp/Diagnostics/LogExportPanel.swift`
- `Sources/LingoBarApp/App/AppComposition.swift`
- `Sources/LingoBarApp/App/AppWorkflowCoordinator.swift`
- `Sources/LingoBarApp/main.swift`
- `Sources/CoreKit/Diagnostics/LogBuffer.swift`
- `Sources/CoreKit/UI/OCRPanelContent.swift`
- `Sources/CoreKit/UI/PanelPositioner.swift`
- `Sources/CoreKit/Hotkey/HotkeyManager.swift`
- `Sources/CoreKit/Hotkey/ShortcutRecorder.swift`
- `Sources/CoreKit/Capture/SelectionReader.swift`
- `Sources/CoreKit/Capture/PasteboardSnapshot.swift`
- `Sources/CoreKit/Capture/ScreenCaptureService.swift`
- `Sources/CoreKit/Security/KeychainStore.swift`
- `Sources/CoreKit/Storage/Database.swift`
- `Sources/OCRKit/OCRSession.swift`
- `Sources/OCRKit/VisionOCRProvider.swift`
- `Sources/TranslationKit/Providers/ProviderContract.swift`
- `Sources/TranslationKit/Providers/ProviderModels.swift`
- `Sources/TranslationKit/Providers/ProviderModelIdentity.swift`
- `Sources/TranslationKit/Providers/LocalOpenAIProvider.swift`
- `Sources/TranslationKit/Providers/AppleTranslationProvider.swift`
- `Sources/TranslationKit/Transport/HTTPTransport.swift`
- `Resources/Info.plist`
- 相关测试文件

## 7. 未验证 / 未执行

- 真实 Accessibility 授权、撤销、重启后的 TCC 行为：USER GUI VERIFIED NOT RUN。
- 真实六页设置窗口、中文长文本布局：USER GUI VERIFIED NOT RUN。
- 真实菜单栏点击、输入窗、悬浮面板、OCR 窗口：USER GUI VERIFIED NOT RUN。
- 真实 Provider 请求：本阶段 NOT RUN；不重复计费。
- 全量 GUI 四链路验收：仍按 P0-014/P0-015 状态保留，仅输入翻译曾通过。
- P0-013 CoreKit 覆盖率 79.31% < 80%：BLOCKED 保留。