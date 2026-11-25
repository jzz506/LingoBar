# LingoBar

> 版本：Phase 0.1 / P0-014 / 2026-11-25

LingoBar 是一个独立设计的、**个人使用优先的 macOS 菜单栏翻译与 OCR 工具**。第一用户是软件所有者本人；首要场景是阅读英文科研论文、技术文档、课程材料，跨应用取词翻译，截图/图片 OCR，以及对照不同 Provider 的结果。Bob 1.22.0 是长期功能参考基线，不是必须逐项复制的合同；96 项功能矩阵用于追踪兼容性，不代表 P0 全部交付。项目不设置订阅、账号系统或付费解锁。

> 当前状态：**Phase 0.1 文档修订完成；P0-001 可构建骨架、P0-002 核心基础设施、P0-003 全局快捷键基础设施、P0-004 跨应用取词与剪贴板快照、P0-005 悬浮翻译面板基础设施、P0-006 Provider 抽象与首批适配器、P0-007 并行翻译编排、P0-008 Apple Translation 适配器、P0-009 截图/选区坐标与窗口检测基础设施、P0-010 离线 Vision OCR 与基础段落、P0-011 OCR 结果窗口与自动复制、P0-012 菜单栏/设置/权限引导/脱敏日志面板、P0-013 全面测试/Release 构建/性能基线均已实现；P0-013 的 CoreKit 覆盖率目标未达标（79.31% < 80%），已如实记录为 BLOCKED，不冒充 PASS；P0-014 新增 17 个验收测试、全量 323 tests 通过，但 App 尚未把划词/输入/截图/OCR 四个入口组装成产品级用户链路，产品验收为 BLOCKED**。真实 GUI 尚未验证、真实截图入口与真实 API 尚未实现；真实全局快捷键、真实 AX 取词、真实剪贴板回退、CGEvent 复制、NSEvent monitor、NSPanel 显示、真实截图与真实网络请求从未执行。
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

Phase 0.1 完成了跨文档一致性修订。P0-001 随后建立了一个最小、可构建、可无头测试的 SwiftPM 骨架；P0-002 加入核心模型、SQLite 迁移、Keychain 封装与脱敏日志；P0-003 加入快捷键模型、注册管理与录制状态机；P0-004 加入 AX 取词读取器、默认关闭的剪贴板回退与完整剪贴板快照；P0-005 加入位置计算、面板状态、关闭协调器、SwiftUI 结果视图与 NSPanel 控制器；P0-006 引入 TranslationKit，加入 Provider 协议、注册表、OpenAI-compatible/Ollama/LM Studio/Mock 适配器、HTTP 与 SSE 解析；P0-007 加入并行编排、独立超时与取消；P0-008 加入 Apple Translation 适配器；P0-009 加入屏幕坐标映射、选区状态机、窗口检测与 ScreenCaptureKit 服务；P0-010 引入 OCRKit，加入 Vision 识别、坐标归一化、基础段落与 OCR 质量指标；P0-011 将 OCRKit 接入 App，加入 OCR 结果视图、自动复制与可注入剪贴板写入；P0-012 加入菜单栏入口、原生设置窗口、只读权限状态检测与脱敏日志面板；P0-013 完成 306 项无头测试、干净 Release 构建、`scripts/verify.sh`、构建/测试/覆盖率/性能报告；P0-014 加入 `Tests/AcceptanceTests/` 的 17 个端到端数据链路与错误恢复测试，全量 323 tests 通过，并生成 `docs/P0_ACCEPTANCE_REPORT.md` 与 `docs/GUI_ACCEPTANCE_CHECKLIST.md`。四条数据链路在组件级通过，但 App 尚未接线成可点击/可触发的产品入口，产品级验收为 BLOCKED。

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
Sources/TranslationKit/Providers/          # TranslationProvider、Mock、OpenAI-compatible、Ollama/LM Studio、Apple Translation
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
Sources/CoreKit/Permissions/PermissionCenter.swift # 只读状态检测，不申请权限
Sources/CoreKit/Diagnostics/LogBuffer.swift     # 有界、脱敏、可筛选
Sources/LingoBarApp/Diagnostics/LogView.swift   # 日志面板与安全导出入口
Sources/LingoBarApp/main.swift             # AppKit 生命周期、菜单栏与设置入口
Sources/PerformanceProbe/                 # 合成图 OCR/Mock Provider/编排/JSON 性能探针
docs/                                     # BUILD/TEST_REPORT/COVERAGE/PERFORMANCE + 验收报告
scripts/verify.sh                         # 干净构建 + 全量测试 + Release app + 校验
Tests/AcceptanceTests/                     # 17 个四链路与错误恢复集成测试
Tests/CoreKitTests/                        # Swift Testing：模型、迁移、Keychain、脱敏、快捷键、取词、面板
Resources/Info.plist                       # LSUIElement / macOS 14.0
scripts/build-app.sh                       # SwiftPM 构建 + .app 组装 + ad-hoc 签名
build/                                     # 生成物，Git 忽略
```

P0-013 已完成可复现的无头验证：306 个测试通过；P0-014 新增 17 个验收测试，当前全量 323 个测试通过，Release `.app` 2.3 MB、arm64、ad-hoc 签名通过；方法见 `docs/` 下的 BUILD/TEST_REPORT/COVERAGE_REPORT/PERFORMANCE_BASELINE 与 `docs/P0_ACCEPTANCE_REPORT.md`。CoreKit 行覆盖率 **79.31%**，低于 80% 目标 16 行；原因是 ScreenCaptureKit/AX/Carbon/NSEvent/OSLog 系统适配器在无 GUI、无权限约束下无法执行，该目标标记为 **BLOCKED**，未通过排除文件或伪造测试达标。Provider 90.78%、TranslationKit 89.44%、OCRKit 94.27% 均达标。P0-012 的菜单栏/设置/权限/日志仍只做无头工程验收；真实 GUI、快捷键、截图、AX/剪贴板、网络请求均未执行。设置窗口只在用户点击菜单项时懒创建；启动时只安装菜单栏图标和主菜单，不显示窗口。权限面板只读取 `AXIsProcessTrusted()`/`CGPreflightScreenCaptureAccess()`，不调用任何 request 方法，不弹系统权限框。日志面板只显示内存中有界、已脱敏的条目；导出时再次脱敏并在残留敏感内容时拒绝输出。OCR 结果窗口尚未接入真实截图/快捷键入口，悬浮面板与菜单栏命令也尚未形成真实用户链路。`TranslationView` 只渲染注入的 `TranslationPanelContent`；没有 Provider 时复制/重试回调为空，按钮禁用，不伪造结果。`FloatingPanelController` 是懒创建的单实例；App 启动不创建、不显示面板。`AppKitPanelDismissEventSource` 已编译但从未安装；`FloatingPanel` 的键盘等价键只在面板成为 key window 时生效，不是 Carbon 全局热键。Provider 层只通过注入的 `HTTPTransport` 访问网络；所有契约测试使用 stub/URLProtocol，未发出真实请求。当前测试总计 **323 个**（P0-001 至 P0-014），覆盖迁移幂等与回滚、Schema、Codable 往返、Keychain CRUD 隔离、日志脱敏、组合键解析/冲突/替换回滚与录制状态机、AX 错误映射/焦点变化、剪贴板多 item/多类型快照与并发保护、回退默认关闭/超时/恢复边界、面板位置/钉住/关闭/键盘映射/字号边界/离屏布局、Provider 端点校验/SSE/HTTP 错误/重定向/凭证脱敏、本地连接失败与并行编排的部分成功/超时隔离/取消、屏幕坐标/负坐标/Retina/裁剪、选区取消与单击拒绝、窗口层/可见性/面积选择、OCR 段落/中英混排/旋转/低对比度/空图/质量指标、OCR 原始/段落映射/自动复制/手动复制/取消/剪贴板失败/长文本与空态布局、设置持久化、权限三态与引导、菜单栏生命周期、日志脱敏与导出安全，以及 P0-014 的划词/输入/截图翻译/截图 OCR 数据链路、部分成功、取消、空输入/空截图/空 OCR、低置信度、复制失败与 8 路并发。测试通过不等于产品可用：App 尚未把取词、截图、输入、快捷键与面板组装成真实入口。十份阶段文档：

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
```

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

## 6. 下一步

P0-001 至 P0-014 已执行。P0-013 的验证与性能基线完成，但 CoreKit 覆盖率 79.31% < 80% 仍为 BLOCKED；P0-014 的四条数据链路集成测试通过（17 个验收测试、全量 323 tests），但产品级 App 组装为 BLOCKED：没有输入视图、截图/划词入口、快捷键接线和真实面板显示。下一步应先完成 composition root 与四个入口的产品接线，再进行人工 GUI 验收；在此之前不宣称 P0 完成，也不自动进入 P1。当前不启动 GUI、不显示设置/关于面板、不创建或显示真实 NSPanel、不安装 NSEvent monitor、不注册真实全局快捷键、不执行真实 AX 取词或剪贴板回退、不申请权限、不调用真实 API。Provider 配置当前为内存数据；若需要跨重启持久化，应先在后续里程碑评估，不要擅自新增 schema。付费 API、真实凭证、GUI 交互和权限仍需单独批准。
