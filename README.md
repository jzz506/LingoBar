# LingoBar

> **ARCHIVED — NO FURTHER DEVELOPMENT PLANNED**
>
> 本项目于 2026-11-30 归档，并以标签 `archive-v1.0` 发布为公共只读档案。作者已改用 EasyDict，不再计划继续开发 LingoBar。代码、测试与文档按原样保留，仅供阅读与参考；不再接受 issue / PR，也不再提供支持、更新或修复。
>
> 最后一次工程状态：**425 tests passed**、`scripts/verify.sh` 通过、Release 3.8 MB / arm64 / ad-hoc 签名。完整的人工 GUI 产品验收**从未全部完成**，详见 [FINAL_ARCHIVE_REPORT.md](FINAL_ARCHIVE_REPORT.md)。工程测试通过不等于产品验收通过。

> 版本：Phase 0.1 / P0-019（归档）/ 2026-11-30

LingoBar 是一个独立设计的、**个人使用优先的 macOS 菜单栏翻译与 OCR 工具**。第一用户是软件所有者本人；首要场景是阅读英文科研论文、技术文档、课程材料，跨应用取词翻译，截图/图片 OCR，以及对照不同 Provider 的结果。Bob 1.22.0 是长期功能参考基线，不是必须逐项复制的合同；96 项功能矩阵用于追踪兼容性，不代表 P0 全部交付。项目不设置订阅、账号系统或付费解锁。

> 归档前最终状态（P0-019）：**P0-019A 修复划词读取（app-scoped AX 优先、system-wide 兼容回退、typed errors、诊断脱敏），P0-019B 修复截图覆盖层 use-after-free（幂等延迟 teardown、窗口与 View 强引用、`isReleasedWhenClosed = false`）。两项均为工程修复；划词翻译、截图翻译、截图 OCR 与菜单/设置交互的最终 GUI 验收仍未执行（USER GUI VERIFIED NOT RUN）。全量 **425 tests passed**（CoreKit 239 + TranslationKit 136 + OCRKit 33 + Acceptance 17），`scripts/verify.sh` 与 `--coverage` 均退出 0；Release 3.8 MB、arm64、Info.plist 校验通过、`codesign --verify --deep --strict` 通过；最终 stable-local 产物可执行 SHA-256 `f0fa907d04bed8ddf0dd5b29d46e12fa5c5bbee46ff67b4e1170fb25c399abf0`。Command Code 输入翻译曾于 2026-11-29 通过真实 GUI 验证（仅输入链路）。CoreKit 覆盖率 78.19%（`llvm-cov` 单二进制口径）< 80%，**P0-013 仍 BLOCKED**；P1 未启动。证据见 [docs/P0-019_FIX_REPORT.md](docs/P0-019_FIX_REPORT.md)。**
>
> 历史状态（P0-018）：**Phase 0.1 文档修订完成；P0-001 至 P0-018 已完成。P0-018 完成全应用简体中文化（菜单栏、六页设置、输入窗、翻译面板、OCR 结果、权限说明、日志与错误）与 Accessibility 权限刷新修复。全量 403 tests 通过（CoreKit 217 + TranslationKit 136 + OCRKit 33 + Acceptance 17），Release 3.7 MB、arm64、ad-hoc 签名通过（SHA-256 `64861f40078119b33f2d9a009c99c5923c152c7f319942891a3136a88a781f6f`）。权限检测结合只读 TCC 检测与本地历史区分 authorized/denied/notDetermined/unknown；从系统设置切回时自动刷新，不自动申请、不伪造授权。真实 TCC 授权/撤销、六页中文布局、权限页交互仍 **USER GUI VERIFIED NOT RUN**。四条 App 链路仍为 APP-LEVEL ENGINEERING VERIFIED；真实 GUI 仅输入翻译曾通过（P0-017B-R2），划词、截图翻译、截图 OCR、菜单/设置页完整交互、快捷键、剪贴板仍 NOT RUN。P0-013 CoreKit 覆盖率 79.31% < 80% 保持 BLOCKED。**
>
> 历史状态（P0-017B-R2）：**Phase 0.1 文档修订完成；P0-001 至 P0-016 已完成。P0-017A 真实启动发现 SwiftUI `Settings` scene 自动打开空白窗；P0-017A-R1 已定位并改为 AppKit 生命周期，修复后启动 `windows=0`、仅状态栏。P0-017B 修复 Command Code 模型身份、`supported_endpoints` 路由、Provider label 与脱敏诊断。P0-017B-R2 用真实 400 与本地非敏感配置证明：旧配置把展示名写入 `model`，请求体原样发送；现已增加 catalog-backed 模型身份归一化，请求前解析为 API id，歧义/未知则拒绝发送，并同时覆盖 OpenAI 与 Anthropic 路由。全量 399 tests 通过，Release 3.6 MB、arm64、ad-hoc 签名通过（SHA-256 `32ba0f787e0ac7c7b790f7b97a3cc4952622ef0f277aab54cb9685f9dd8c8110`）。2026-11-29 真实 Command Code 输入翻译成功（`The alloy exhibits excellent strength and ductility.` → `该合金表现出优异的强度和延展性。`），**仅输入链路 USER GUI VERIFIED**；划词、截图翻译、截图 OCR、权限与完整产品验收仍 NOT RUN/BLOCKED；P0-013 CoreKit 覆盖率 79.31% < 80% 保持 BLOCKED**。真实全局快捷键注册、真实 AX 取词、真实剪贴板回退、CGEvent 复制、NSEvent monitor、NSPanel 显示、真实截图与真实网络请求从未执行。
>
> LingoBar 与 Bob 的开发商无关联，不使用 Bob 的源代码、品牌标识、图标、专有素材或受保护的界面资产。Bob 是非开源软件；本项目只参考其公开文档、公开接口和可观察行为。

## 1. 产品目标

- **个人使用优先**：先解决本人高频的论文/技术文档阅读、跨应用取词、截图 OCR、图表与公式标注识别；不假设存在商业用户群体，不为商业化增加功能。
- 原生 macOS 体验：菜单栏常驻、全局快捷键、悬浮翻译窗口、系统级取词与截图。
- 长期功能参考：用 96 项矩阵追踪 Bob 的划词、输入、截图、原图翻译、离线 OCR、连续 OCR、二维码、词典、历史、收藏、朗读、插件与外部集成；按个人使用频率分阶段交付，不把矩阵当成 P0 合同。
- 本地优先：不依赖必须长期付费维护的自建后端；能用 macOS 本地能力时优先本地。
- Provider 可扩展：统一抽象接口，翻译、OCR、TTS 相互独立；支持 API Key、本地模型和未来的官方授权方式。
- 合规接入：不抓 Cookie、不复制私有 Token、不逆向非公开接口、不把 Coding Plan 当通用 API、不把会员凭证写入日志。
- 无付费墙：不复制 Bob 的 Pro 限制；第三方服务本身的费用由用户自行承担。

## 2. 当前阶段

Phase 0.1 完成了跨文档一致性修订。P0-001 建立最小可构建 SwiftPM 骨架；P0-002 加入模型、SQLite、Keychain 与脱敏日志；P0-003 加入快捷键模型/注册管理/录制状态机；P0-004 加入 AX 取词与默认关闭的剪贴板回退；P0-005 加入位置计算、面板状态与 NSPanel 控制器；P0-006 引入 TranslationKit 与 Provider 适配器/HTTP/SSE；P0-007 加入并行编排、独立超时与取消；P0-008 加入 Apple Translation 适配器；P0-009 加入屏幕坐标、选区状态机与 ScreenCaptureKit 服务；P0-010 引入 OCRKit 与 Vision OCR/基础段落；P0-011 加入 OCR 结果窗口与自动复制；P0-012 加入菜单栏、设置、只读权限与脱敏日志；P0-013 完成验证脚本、Release 构建与性能基线；P0-014 用 17 个验收测试证明四条数据链路可运行，但 App 尚未接线；P0-015 新增 `AppComposition`、`AppWorkflowCoordinator`、`AppActionDispatcher`、真实输入窗、选区覆盖层与 App 级测试，把四条链路从菜单/快捷键目标统一组装起来；P0-016 接入阿里云百炼与 Command Code，新增 Provider 目录、Anthropic Messages 适配器、Keychain 编辑、设置卡片与默认 Provider 路由；P0-017A/R1 修复真实启动的空白 Settings 窗口；P0-017B/R2 修复 Command Code 模型身份与诊断；P0-018 完成全应用简体中文与权限刷新修复。

```text
Package.swift
Sources/CoreKit/LingoBarCore.swift          # 仅稳定元数据
Sources/CoreKit/Models/                    # TranslationRequest/Result、ProviderConfig、AppSettings、HistoryItem
Sources/CoreKit/Storage/Database.swift     # SQLite3、WAL、外键、串行迁移
Sources/CoreKit/Security/KeychainStore.swift
Sources/CoreKit/Diagnostics/Log.swift
Sources/CoreKit/Hotkey/HotkeyManager.swift # KeyCombo、HotkeyManager、Carbon registrar
Sources/CoreKit/Hotkey/ShortcutRecorder.swift
Sources/CoreKit/Capture/SelectionReader.swift    # AX 优先取词、焦点校验、范围+值回退
Sources/CoreKit/Capture/PasteboardSnapshot.swift # 全 item/type 快照、changeCount 并发检测
Sources/CoreKit/Capture/ClipboardFallback.swift  # 默认关闭的显式回退生命周期
Sources/CoreKit/Capture/ScreenCoordinateMapper.swift # 全局点 ↔ 显示器像素/Retina
Sources/CoreKit/Capture/SelectionOverlay.swift       # 无头选区状态机（鼠标/取消）
Sources/CoreKit/Capture/WindowDetector.swift        # layer/可见/命中/面积策略
Sources/CoreKit/Capture/ScreenCaptureService.swift  # ScreenCaptureKit 捕获 + 像素裁剪
Sources/CoreKit/UI/PanelPositioner.swift   # 多屏/鼠标/边缘夹取的位置引擎
Sources/CoreKit/UI/PanelState.swift        # 可见性、钉住、宽度、字号、键盘命令
Sources/CoreKit/UI/PanelInteraction.swift  # 可注入的关闭事件与协调器
Sources/OCRKit/                           # Vision OCR、bbox 归一化、基础段落、OCRSession、CER/WER/IoU
Sources/TranslationKit/Providers/          # TranslationProvider、Mock、OpenAI-compatible、Ollama/LM Studio、Apple Translation、Alibaba、Command Code
Sources/TranslationKit/Providers/ProviderModels.swift # 模型目录、API 格式、目录错误
Sources/TranslationKit/Providers/AnthropicCompatibleProvider.swift # Anthropic Messages（非流式/SSE）
Sources/TranslationKit/Providers/AlibabaModelStudioProvider.swift # 百炼地域/Endpoint/模型目录
Sources/TranslationKit/Providers/CommandCodeProvider.swift # OpenAI/Anthropic 双路由
Sources/TranslationKit/Providers/ProviderModelIdentity.swift # 旧展示名 → 唯一 API id，歧义/未知拒绝发送
Sources/TranslationKit/Transport/          # 端点规范化、ephemeral HTTP、SSE 解析、redirect guard
Sources/CoreKit/UI/OCRPanelContent.swift   # 原始 OCR / 后处理段落的可追溯展示模型
Sources/TranslationKit/Translation/        # 并行编排、超时、取消、部分成功
Sources/LingoBarApp/OCR/OCRPanelCoordinator.swift # OCRSession → 复用面板状态
Sources/LingoBarApp/OCR/SystemOCRTextWriter.swift # 生产剪贴板写入（测试不构造）
Sources/LingoBarApp/UI/TranslationPanelStore.swift
Sources/LingoBarApp/UI/TranslationView.swift
Sources/LingoBarApp/UI/OCRResultView.swift  # 原始/段落切换、长文本、复制、自动复制开关
Sources/LingoBarApp/UI/FloatingPanel.swift # 懒创建 NSPanel + NSHostingView 控制器
Sources/LingoBarApp/UI/MainMenuBuilder.swift    # 主菜单（设置 ⌘,）
Sources/LingoBarApp/UI/MenuBarController.swift  # NSStatusItem 生命周期与命令
Sources/LingoBarApp/UI/SettingsView.swift       # 六页原生 SwiftUI 设置窗
Sources/LingoBarApp/UI/SettingsWindowController.swift
Sources/CoreKit/Settings/SettingsStore.swift    # UserDefaults + JSON
Sources/CoreKit/Localization/L10n.swift         # 唯一 typed 简体中文目录
Sources/CoreKit/Permissions/PermissionCenter.swift # 只读状态检测，不申请权限
Sources/CoreKit/Permissions/PermissionHistory.swift # 授权尝试/曾授权历史，不存凭证
Sources/CoreKit/Diagnostics/LogBuffer.swift     # 有界、脱敏、可筛选
Sources/LingoBarApp/Diagnostics/LogView.swift   # 日志面板与安全导出入口
Sources/LingoBarApp/App/AppComposition.swift    # 单一 composition root、生产图与生命周期
Sources/LingoBarApp/App/AppDependencies.swift   # 系统边界协议与注入容器
Sources/LingoBarApp/App/AppWorkflowCoordinator.swift # 四条 App 工作流 + 分发器
Sources/LingoBarApp/UI/InputTranslationPanel.swift   # 真实文本输入窗口
Sources/LingoBarApp/Capture/SelectionOverlayController.swift # NSScreen 选区覆盖层
Sources/LingoBarApp/main.swift             # AppKit 生命周期、菜单栏与设置入口
Sources/PerformanceProbe/                 # 合成图 OCR/Mock Provider/编排/JSON 性能探针
docs/                                     # BUILD/TEST_REPORT/COVERAGE/PERFORMANCE + 验收报告
scripts/verify.sh                         # 干净构建 + 全量测试 + Release app + 校验
Tests/AcceptanceTests/                     # 17 个四链路与错误恢复集成测试
Tests/CoreKitTests/                        # Swift Testing：模型、迁移、Keychain、脱敏、快捷键、取词、面板、App 工作流
Resources/Info.plist                       # LSUIElement / macOS 14.0
scripts/build-app.sh                       # SwiftPM 构建 + .app 组装 + ad-hoc / 可选 stable-local 签名
build/                                     # 生成物，Git 忽略
```

P0-017B 先修了模型 **id/展示名/`supported_endpoints`** 分离、协议路由、错误 envelope 与 Provider label。真实 GUI 再次验收时仍返回 400，错误指出 `model` 是展示名；P0-017B-R2 用该 400 响应与本地非敏感配置相互印证，确认旧配置把展示名（且重复三次）持久化进 `model`，请求体原样发送。R2 新增 catalog-backed 模型身份解析：换行候选、空白折叠、精确 id 优先、displayName 唯一映射、歧义/未知拒绝发送；修复后的 id 与路由元数据回写设置，并在请求前完成。OpenAI 与 Anthropic 两条路由都通过 catalog 的 `apiFormat`/`supported_endpoints` 决定，不靠模型名前缀。全量 **399 tests** 通过（TranslationKit 136 + OCRKit 33 + CoreKit 213 + Acceptance 17）；`scripts/verify.sh` 退出 0；Release `.app` **3.6 MB**、arm64、ad-hoc 签名通过，可执行文件 SHA-256 `32ba0f787e0ac7c7b790f7b97a3cc4952622ef0f277aab54cb9685f9dd8c8110`。四条 App 链路仍为 APP-LEVEL ENGINEERING VERIFIED。2026-11-29 真实 Command Code 输入翻译成功，仅输入链路 USER GUI VERIFIED；划词/截图翻译/截图 OCR 仍 NOT RUN。P0-013 的 CoreKit 覆盖率 **79.31%**（目标 80%）仍为 **BLOCKED**，原因是 ScreenCaptureKit/AX/Carbon/NSEvent/OSLog 系统适配器在无 GUI、无权限约束下无法执行；未排除文件、未伪造测试。Provider 90.52%、TranslationKit 90.31%、OCRKit 94.59% 达标。真实 Key 未被读取/输出；输入翻译以外的网络请求、菜单栏/设置页交互、选区覆盖层、权限提示、ScreenCaptureKit、AX 与剪贴板行为仍为 USER GUI VERIFIED NOT RUN 或 NOT RUN。详细根因与受控重试步骤见 [docs/P0-017B_R2_MODEL_IDENTITY_REPORT.md](docs/P0-017B_R2_MODEL_IDENTITY_REPORT.md)。

P0-018 将用户可见界面统一为简体中文，并把权限检测从单一 `AXIsProcessTrusted()` 布尔改为“只读 TCC 检测 + 本地历史”：新增 `L10n.swift` 集中字符串、`PermissionHistory` 记录用户打开过系统设置与曾观察到授权；`PermissionCenter` 区分 authorized/denied/notDetermined/unknown，`statusDetail` 解释原因；`applicationDidBecomeActive` 从系统设置返回时自动刷新。全量 **403 tests** 通过（CoreKit 217 + TranslationKit 136 + OCRKit 33 + Acceptance 17）；Release `.app` **3.7 MB**、arm64、ad-hoc 签名通过，可执行文件 SHA-256 `64861f40078119b33f2d9a009c99c5923c152c7f319942891a3136a88a781f6f`。真实 TCC 授权/撤销、六页中文布局与权限页交互仍为 USER GUI VERIFIED NOT RUN；P0-013 CoreKit 79.31% BLOCKED 保留。详见 [docs/P0-018_ZH_HANS_AND_PERMISSION_REPORT.md](docs/P0-018_ZH_HANS_AND_PERMISSION_REPORT.md)。

十份阶段文档：

| 文档 | 内容 |
|---|---|
| [PRD.md](PRD.md) | 产品需求、用户流程、验收标准 |
| [FEATURE_MATRIX.md](FEATURE_MATRIX.md) | Bob 全功能矩阵、覆盖检查、阶段映射 |
| [TECHNICAL_DESIGN.md](TECHNICAL_DESIGN.md) | 原生技术方案、关键 API、原图翻译、插件与安全 |
| [PROVIDER_COMPATIBILITY.md](PROVIDER_COMPATIBILITY.md) | AI 会员/API/本地模型的合规兼容性 |
| [PROJECT_ROADMAP.md](PROJECT_ROADMAP.md) | P0–P3 路线、依赖与退出标准 |
| [RISK_REGISTER.md](RISK_REGISTER.md) | 风险、触发条件与缓解措施 |
| [TEST_PLAN.md](TEST_PLAN.md) | 无头测试策略、Mock、人工 GUI 验收边界 |
| [CURRENT_STATUS.md](CURRENT_STATUS.md) | 已完成、未验证、阻塞与下一步 |
| [NEXT_TASK.md](NEXT_TASK.md) | 可直接进入 P0 的任务拆分 |
| [README.md](README.md) | 本文件 |

## 3. 本机开发环境（已核实）

| 项目 | 值 |
|---|---|
| macOS | 27.0，build 26A428，arm64 |
| Swift | 6.4（swiftlang-6.4.0.34.1） |
| 开发工具 | 仅 Command Line Tools；`xcodebuild` 不可用，无 Xcode.app |
| SDK | `/Library/Developer/CommandLineTools/SDKs/MacOSX.sdk`，27.0 |
| 代码签名 | `security find-identity -v -p codesigning` 返回 0 valid identities |
| 构建 | `swift build` 通过；`swift test` 需 Swift Testing（XCTest 不在 CLT 中）；SwiftUI 可执行文件可用 `swiftc` 直接编译 |
| 已知限制 | SwiftData 宏插件缺失；XCTest/UI 测试/公证需要 Xcode 或 Developer ID；CLT 的 `TestingMacros` 需显式加载 |
| 临时 Bundle ID | `com.lingobar.LingoBar`（分发前必须确认） |

本机可复现命令：

```bash
swift build --scratch-path .build

CLANG_MODULE_CACHE_PATH="$PWD/.build/clang-cache" \
xcrun swift test \
  --cache-path "$PWD/.build/swiftpm-cache" \
  --scratch-path "$PWD/.build" \
  -Xswiftc -F -Xswiftc /Library/Developer/CommandLineTools/Library/Developer/Frameworks \
  -Xswiftc -load-plugin-library \
  -Xswiftc /Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing/libTestingMacros.dylib

bash scripts/build-app.sh

# 本机 TCC 稳定 DR；仅本地开发，identifier-only 会降低身份约束
LINGOBAR_SIGNING_MODE=stable-local bash scripts/build-app.sh
```

默认 `adhoc` 使用 CDHash-bound DR；`stable-local` 使用 `identifier "com.lingobar.LingoBar"` 的稳定 DR，便于重建后复用同一条 TCC 授权。首次切换仍需在系统设置中重新授权一次；风险与实验数据见 [docs/P0-018-R2_SIGNING_IDENTITY_EXPERIMENT.md](docs/P0-018-R2_SIGNING_IDENTITY_EXPERIMENT.md)。

仅使用 `-F` 时测试编译仍会报 `TestingMacros.TestDeclarationMacro ... plugin for module 'TestingMacros' not found`；上面的 `-load-plugin-library` 是本机 CLT 环境所需的补充。详细证据见 [TECHNICAL_DESIGN.md](TECHNICAL_DESIGN.md) 第 13 节与 [TEST_PLAN.md](TEST_PLAN.md)。

## 4. 设计原则

1. 本地优先，不建立不必要的服务器。
2. 不强制使用某个 AI Provider；所有 Provider 通过统一接口接入。
3. 翻译、OCR、语音合成相互独立。
4. 本地数据与密钥安全存储；密钥只进 Keychain，不进配置文件、日志或崩溃报告。
5. 错误可追踪，但默认不上传任何内容；用户主动导出诊断时才包含脱敏日志。
6. 单个服务不可用不影响主程序；并行请求允许部分成功。
7. 不为功能数量牺牲基本交互体验；P0 先保证取词、翻译、截图、OCR 四条主链路稳定。
8. 所有“已实现”结论必须有测试、探针或官方文档依据；推测标记 `UNVERIFIED`。

## 5. 不做什么

- 不做账号系统、订阅、付费解锁或 Pro 仿制。
- 不搭建必须长期付费维护的翻译后端。
- 不复制 Bob 的图标、插画、文案、界面截图或私有资源。
- 不通过抓取 Cookie、复制私有 Token、逆向非公开接口来复用会员权益。
- 不在 Phase 0 启动会抢占前台的 GUI 测试、模拟键鼠、修改系统快捷键或自动申请权限。

## 6. 归档状态（原“下一步”）

> 项目已归档，不再继续开发。以下内容是归档时点的进展与未完成事项，保留作为历史记录；其中“下一步应做……”不再执行。

P0-001 至 P0-018 已执行；P0-017A/R1 修复真实启动空白 Settings 窗口；P0-017B/R2 修复 Command Code 模型身份与诊断；P0-018 完成全应用简体中文与权限刷新修复。P0-013 的验证与性能基线完成，但 CoreKit 覆盖率 79.31% < 80% 仍为 BLOCKED；P0-015 已完成 composition root、输入窗、选区覆盖层、菜单/快捷键分发与 App 级测试，四条链路 APP-LEVEL ENGINEERING VERIFIED；P0-016 接入阿里云百炼与 Command Code。仍阻塞产品验收：划词翻译、截图翻译、截图 OCR、菜单/设置页交互、权限、截图、快捷键与剪贴板仍未验证；P0-013 CoreKit 覆盖率仍 BLOCKED。下一步应进行人工 GUI 验收（权限刷新、六页中文布局、菜单/窗口交互）；在此之前不宣称 P0 完成，也不自动进入 P1。当前不启动 GUI、不显示设置/关于面板、不创建或显示真实 NSPanel、不安装 NSEvent monitor、不注册真实全局快捷键、不执行真实 AX 取词或剪贴板回退、不申请权限、不调用真实 API。付费 API、真实凭证、GUI 交互和权限仍需单独批准。
