# TECHNICAL_DESIGN

版本：Phase 0.1 / 2026-11-24
目标平台：macOS 14.0+（建议；Apple Translation 需 15.0+）
实现语言：Swift 6.4，SwiftUI + AppKit 混合
分发：Developer ID 直接分发（非 Mac App Store，P0 不做）

## 1. 设计约束

1. **无自建后端**：客户端直连 Provider；不代理、不转存用户内容。
2. **本地优先**：Vision OCR、NaturalLanguage、AVSpeechSynthesizer、Apple Translation 可用时优先。
3. **单进程 + 受控插件进程**：主 App 单进程；插件宿主独立 XPC（P2），避免恶意/死循环 JS 拖垮主程序。XPC 不是操作系统级沙盒，隔离边界见 15.2。
4. **仅 CLT 可构建**：P0 不依赖 Xcode 专属宏/测试框架；SwiftData 禁用，XCTest 禁用。
5. **权限最小化**：屏幕录制、辅助功能、自动化按需请求；不在启动时自动弹权限。
6. **密钥隔离**：Keychain 唯一来源；数据库、配置、日志、崩溃报告均不得出现明文密钥。

## 2. 为什么是 macOS 14+ / 直接分发

| 决策 | 理由 | 代价 |
|---|---|---|
| 最低 14.0 | `SCScreenshotManager` 的 SDK 可用性为 macOS 14.0；`SMAppService` 13.0；SwiftUI 能力足够 | 放弃 macOS 12/13；Bob 标 12.0 |
| Apple Translation 仅 15+ | `Translation` 框架 15.0；`TranslationSession(installedSource:target:)` 26.0 | 14.0 用户只能用第三方/本地 Provider |
| 直接分发 | 跨应用 AX、全局热键、插件加载、屏幕捕获在沙盒/MAS 下限制多 | 需 Developer ID、公证、手动更新 |
| 不做 MAS | 避免沙盒与 AX/插件冲突；P0 无此需求 | 失去 MAS 分发渠道 |

> 以上是**工程决策**，不是已完成的兼容性验证。macOS 14.0 真机、MAS 沙盒行为均标 `UNVERIFIED`。

## 3. 总体架构

```text
┌──────────────────────────────────────────────────────────────┐
│ LingoBar.app                                                  │
│                                                              │
│  AppShell (AppKit lifecycle)                                 │
│   ├─ MenuBarController        ├─ SettingsWindow               │
│   ├─ FloatingPanelController  ├─ PermissionCenter             │
│   └─ AppDelegate / URL handler                                │
│                                                              │
│  CaptureKit          TranslationKit          OCRKit           │
│   ├─ HotkeyManager    ├─ ProviderRegistry     ├─ VisionOCR    │
│   ├─ SelectionReader  ├─ Orchestrator         ├─ Paragraph    │
│   ├─ Pasteboard       ├─ PromptBuilder        ├─ QRCode       │
│   ├─ ScreenCapture    ├─ MarkdownRenderer     └─ OCRProviders │
│   └─ SelectionOverlay └─ Streaming            SpeechKit       │
│                                                              │
│  StorageKit          PluginKit (P2)          IntegrationKit   │
│   ├─ SQLite           ├─ Manifest            ├─ AppleScript   │
│   ├─ Migrations       ├─ JSCore/XPC host     ├─ URL Scheme    │
│   ├─ Keychain         ├─ Installer           ├─ Shortcuts     │
│   └─ Export           └─ Timeout/Policy      └─ PopClip/Raycast│
│                                                              │
│  CoreKit: Models / Errors / Logging / Config / Localization   │
└──────────────────────────────────────────────────────────────┘
```

### 3.1 模块职责

| 模块 | 职责 | 不负责 |
|---|---|---|
| AppShell | 生命周期、菜单栏、窗口、设置、URL 路由 | 业务翻译逻辑 |
| CoreKit | 纯模型、错误、配置 Codable、日志、语言工具 | UI/网络 |
| CaptureKit | 热键、取词、剪贴板、截图、选区覆盖层 | 翻译/OCR 实现 |
| TranslationKit | Provider 协议、注册、编排、Prompt、流式、Markdown | 窗口绘制 |
| OCRKit | Vision/Provider OCR、段落、二维码、坐标 | 翻译 |
| SpeechKit | 系统/云 TTS | 文本处理 |
| StorageKit | SQLite、迁移、Keychain、导入导出 | UI |
| PluginKit | 清单、JSCore/XPC、安装、超时、权限 | 主 UI |
| IntegrationKit | AppleScript、URL Scheme、Shortcuts、PopClip/Raycast 适配 | 核心逻辑 |

## 4. 目录结构（计划）

```text
LingoBar/
├─ Package.swift
├─ Sources/
│  ├─ LingoBarApp/          # @main, AppDelegate, menu, windows
│  ├─ CoreKit/              # models, errors, config, log, languages
│  ├─ CaptureKit/           # hotkeys, AX, pasteboard, screen, overlay
│  ├─ TranslationKit/       # providers, orchestrator, prompt, markdown
│  ├─ OCRKit/               # vision, paragraph, qr, providers
│  ├─ SpeechKit/
│  ├─ StorageKit/           # sqlite, migrations, keychain, export
│  ├─ PluginKit/            # P2
│  └─ IntegrationKit/       # P2
├─ Tests/
│  ├─ CoreKitTests/
│  ├─ CaptureKitTests/
│  ├─ TranslationKitTests/
│  └─ OCRKitTests/
├─ Resources/
│  ├─ Info.plist
│  ├─ Assets.xcassets/      # P0 可无图标；独立设计
│  └─ Localizable.xcstrings
├─ scripts/
│  ├─ build-app.sh
│  └─ verify.sh
└─ docs/
```

> SwiftPM 的 executable target 产出裸二进制；`build-app.sh` 负责组装 `.app`、复制资源、ad-hoc 签名。P0 不引入 Xcode 工程。

## 5. 核心模型

```swift
public enum ProviderKind: String, Codable, Sendable { case translation, ocr, tts }

public struct TranslationRequest: Sendable {
    public var text: String
    public var source: Locale.Language?
    public var target: Locale.Language
    public var format: TextFormat          // plain / markdown
    public var prompt: PromptConfig?
}

public struct TranslationResult: Sendable {
    public var providerID: String
    public var text: String
    public var detectedSource: Locale.Language?
    public var isStreaming: Bool
    public var usage: Usage?
}

public struct OCRRequest: Sendable {
    public var image: CGImage
    public var pixelSize: CGSize
    public var languages: [Locale.Language]
    public var mode: OCRMode               // fast / accurate
}

public struct OCRRegion: Sendable {
    public var text: String
    public var confidence: Float
    public var boundingBox: CGRect          // normalized, top-left origin
    public var quad: [CGPoint]?             // 4 corners, normalized
}

public struct OCRResult: Sendable {
    public var text: String
    public var regions: [OCRRegion]
    public var pixelSize: CGSize
}
```

### 5.1 SQLite 表

```sql
settings(key TEXT PRIMARY KEY, value BLOB NOT NULL);
providers(id TEXT PRIMARY KEY, kind TEXT NOT NULL, name TEXT NOT NULL,
          base_url TEXT, model TEXT, options_json TEXT, enabled INTEGER NOT NULL,
          sort_order INTEGER NOT NULL, created_at REAL NOT NULL);
history(id TEXT PRIMARY KEY, kind TEXT NOT NULL, source_text TEXT,
        result_text TEXT, source_lang TEXT, target_lang TEXT,
        provider_id TEXT, created_at REAL NOT NULL, meta_json TEXT);
favorites(id TEXT PRIMARY KEY, history_id TEXT, source_text TEXT,
          result_text TEXT, created_at REAL NOT NULL);
dictionary_entries(headword TEXT PRIMARY KEY, phonetic TEXT,
                   definitions_json TEXT, tags TEXT);
plugins(identifier TEXT PRIMARY KEY, version TEXT, category TEXT,
        path TEXT, enabled INTEGER, options_json TEXT);
schema_migrations(version INTEGER PRIMARY KEY, applied_at REAL NOT NULL);
```

- `providers` 不含 Key；Key 存 Keychain，账号名 `provider:<id>:apiKey`。
- `options_json` 只存非敏感选项；`secure` 选项存 Keychain。
- WAL 模式；`history` 按 `created_at` 索引；FTS5 用于历史/词典（P1）。
- 迁移单向、幂等；启动时在串行队列执行。
- P0 只建 `history`/`favorites` schema；**默认不写入原文/译文**。历史开关默认关闭，用户主动开启后才持久化；不得因建表而默认记录。

## 6. 并发、超时与错误

### 6.1 并发模型

- UI 状态：`@MainActor` observable store。
- Provider 调用：`async`，每个 Provider 一个子 Task；最多 12 个并发。
- 流式：`AsyncStream<ProviderEvent>`；UI 消费并增量更新。
- 取消：面板关闭/新请求/用户取消时，取消父 Task，子 Task 通过 `withTaskCancellationHandler` 取消 URLSession。
- 超时：`withTimeout(seconds:)` 用 `Task.sleep` 与工作 Task 竞速；超时后取消工作 Task。
- 结果聚合：不等待全部成功；每个 Provider 完成即回调；失败保留错误卡片；历史写入仅在 P1 且用户开启历史时发生。

### 6.2 错误分类

```swift
public enum LingoBarError: Error, Sendable {
    case noSelection
    case secureInput
    case permissionDenied(PermissionKind)
    case unsupportedLanguage(from: String?, to: String)
    case providerAuth(provider: String)
    case rateLimited(provider: String, retryAfter: TimeInterval?)
    case network(provider: String, underlying: String)
    case timeout(provider: String, seconds: TimeInterval)
    case decoding(provider: String)
    case cancelled
    case plugin(message: String)
    case storage(message: String)
}
```

- 用户看到摘要 + “查看详情”；详情只含状态码/请求 ID/脱敏 URL，不含 Key、Cookie、Authorization。
- 401/403 → “检查 API Key/权限”；429 → 显示 retry-after；5xx → 可重试；超时 → 建议切换 Provider。

## 7. 关键流程 A：跨应用取词

### 7.1 优先级

1. AX：`AXUIElementCreateSystemWide()` → `kAXFocusedUIElementAttribute` → `kAXSelectedTextAttribute`。
2. AX 选区范围：`kAXSelectedTextRangeAttribute` + `kAXValueAttribute` 截取（部分应用不暴露 selectedText）。
3. 剪贴板回退（**默认关闭**，用户主动开启）：仅在 AX 无法取词且用户已接受风险时，按 7.3 的安全回退算法执行。
4. 失败：提示改用输入翻译/截图翻译。

### 7.2 AX 伪代码

```swift
let system = AXUIElementCreateSystemWide()
var focused: CFTypeRef?
guard AXUIElementCopyAttributeValue(system, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
      let element = focused as! AXUIElement? else { throw LingoBarError.noSelection }

var selected: CFTypeRef?
if AXUIElementCopyAttributeValue(element, kAXSelectedTextAttribute as CFString, &selected) == .success,
   let text = selected as? String, !text.isEmpty {
    return text
}
```

- `AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt: false])` 只检测，不自动弹窗。
- 安全输入框：`IsSecureEventInputEnabled()` 为 true 时直接返回 `secureInput`，不模拟复制。
- 焦点变化：取词前记录 `NSWorkspace.shared.frontmostApplication`，失败时提示切回目标应用。

### 7.3 剪贴板安全回退（默认关闭）

**定位**：剪贴板模拟复制是 AX 失败后的回退，不是默认首选；首版默认关闭，用户在设置中明确开启后才可用。默认路径应提示改用输入翻译/截图翻译。

**前置条件**：

1. `AXIsProcessTrustedWithOptions(prompt:false)` 为 true 且 AX 取词确实失败；否则不走回退。
2. `IsSecureEventInputEnabled()` 为 false；目标为密码管理器、Terminal secure input、系统安全输入框时不发送任何 CGEvent。
3. 已记录 `general.changeCount = oldChange`，并完成原剪贴板快照。

**快照规则**：

- 在发送模拟复制事件之前，遍历 `general.pasteboardItems`，对每个 item 的每种可用类型调用 `data(forType:)`。
- 覆盖 text、RTF、HTML、PNG/TIFF、file URL 和多个 Pasteboard Item；保留 item 的顺序与类型集合。
- 只要有一个 item/type 无法可靠读取（例如惰性数据提供者返回 nil、数据过大、读取超时），**放弃本次回退**：不 `clearContents()`、不发送 `⌘C`、保持原剪贴板并提示“剪贴板内容无法安全备份，请改用输入/截图翻译”。
- 不宣称对所有剪贴板类型都能做到字节级恢复；NSPasteboard 的惰性/私有类型存在客观不可快照性。

**执行与恢复**：

```text
snapshot = 可完整快照的全部 items/types；失败则 abort（不碰剪贴板）
oldChange = general.changeCount
发送 ⌘C（CGEvent）
轮询 10ms，最多 150ms：
  if changeCount == oldChange: 超时 → abort/restore
  else: 读取 string；记录 copiedChange
恢复前再次读取 general.changeCount：
  if changeCount != copiedChange: 用户期间已产生新复制 → 不恢复旧快照，保留用户新内容，记录事件
  else: 写入快照，恢复 items/types/顺序；恢复后不依赖 changeCount 判断“未动过”
```

- 超时、异常、取消路径都必须执行清理；不得用 `defer` 无条件覆盖。
- 恢复失败时保留快照到本次会话内存供用户手动重试；不写入磁盘、不写日志内容。
- 与用户手动复制并发时，以“用户新内容优先”为硬规则；不得用旧快照覆盖。
- 记录 `changeCount` 仅用于并发检测，不作为“内容未变”的证明。
- 该功能默认关闭；设置项需说明“可能短暂改写剪贴板，极端情况下无法完整恢复”，并提供关闭入口。

**明确不承诺**：

- 不承诺所有类型/所有 App 的字节级恢复。
- 不承诺在惰性提供者、私有类型、超大图片、剪贴板管理器竞争下仍能恢复。
- 不把“恢复成功”作为默认路径的免责前提；默认路径仍是 AX/输入/截图。

### 7.4 不破坏剪贴板的验收

- 多类型：text + RTF + HTML + PNG + fileURL + 多个 item；断言类型、顺序、数据一致。
- 大型图片（如 50MB）与惰性数据提供者：若无法快照，断言 abort 且原剪贴板未清空。
- 模拟复制超时/目标应用不响应：断言恢复且不悬挂。
- 用户同时执行新复制：断言旧快照不覆盖新内容。
- secure input/密码管理器/Terminal：断言不发送 CGEvent。
- 取消/异常退出：断言清理路径执行，快照不落盘。
- 默认关闭：未开启时 AX 失败直接提示，不触碰剪贴板。

## 8. 关键流程 B：截图与选区

### 8.1 权限

- `CGPreflightScreenCaptureAccess()` 检测；`CGRequestScreenCaptureAccess()` 只在用户点“授权”时调用。
- 未授权：显示引导，不自动打开系统设置；用户可点“打开系统设置”。

### 8.2 捕获

```swift
let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
let filter = SCContentFilter(display: display, excludingWindows: [])
let config = SCStreamConfiguration()
config.width = Int(display.width)   // 像素
config.height = Int(display.height)
config.showsCursor = false
let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
```

- 每个 `SCDisplay` 单独捕获；按 `CGDisplayBounds`/`NSScreen.frame` 建立坐标映射。
- Retina：选区 points → 像素 `(point - screenOrigin) * backingScaleFactor`；用 `CGImage.cropping(to:)`。
- 窗口自动框选：`SCShareableContent.windows` 过滤 `windowLayer == 0`、`frame` 非空、与鼠标相交；`SCContentFilter(desktopIndependentWindow:)` 捕获单窗。
- 跨屏：P0 允许在任意单屏选区；跨屏矩形 P1 拼接（先按屏裁剪再合成）。

### 8.3 覆盖层

- 每个 `NSScreen` 一个无边框 `NSWindow`，`level = .screenSaver`，透明背景，`ignoresMouseEvents = false`。
- 绘制：暗色遮罩 + 选区透明镂空 + 尺寸标签 + 十字辅助线。
- 事件：`mouseDown` 起点、`mouseDragged` 更新、`mouseUp` 完成；`Esc`/右键取消。
- 多屏：记录起始屏；拖出该屏时限制或切换到目标屏（P1 跨屏）。
- 完成后关闭所有覆盖层，避免残留窗口。

## 9. 关键流程 C：OCR 与段落

### 9.1 Vision 经典 OCR

```swift
let request = VNRecognizeTextRequest()
request.recognitionLevel = .accurate
request.recognitionLanguages = ["zh-Hans", "en-US"]
request.usesLanguageCorrection = true
request.automaticallyDetectsLanguage = true
let handler = VNImageRequestHandler(cgImage: image, orientation: orientation)
try handler.perform([request])
```

- 结果 `VNRecognizedTextObservation.boundingBox` 是**左下原点、归一化**；UI 转成左上原点：`y' = 1 - y - height`。
- 置信度取 `topCandidates(1).first.confidence`；低于阈值（如 0.3）仍保留但标记。
- 语言：用户指定优先；自动检测用 `NLLanguageRecognizer` 对 OCR 文本二次判断。
- 方向：读取 `CGImageSource` 的 orientation；旋转 90°/180° 样本必须测试。

### 9.2 段落算法 V1

输入：`[OCRRegion]`（含 text、box、confidence）。

```text
1. 过滤空文本；按 y 中心排序，再按 x 排序。
2. 行分组：若两框垂直重叠 > 较小高度的 50%，归为同一行。
3. 行内按 x 排序；计算相邻 gap。
4. 段落分组：相邻行满足
   - 水平重叠 > 30%，且
   - 行距 < 1.8 × 中位行高，且
   - 字体高度差 < 40%
   则合并。
5. 拼接：拉丁语系加空格；CJK 不加空格；行尾连字符处理。
6. 输出 block 文本框 = 所有行 box 的并集；保留每行 box 供原图翻译。

> P0 只实现基础行分组与阅读顺序；多列、复杂表格、竖排为 P2，不承诺 P0 准确率。
```

### 9.3 段落算法 V2（macOS 26+）

- `RecognizeDocumentsRequest` 返回 `DocumentObservation`：
  - `document.paragraphs`、`document.tables`、`document.lists`
  - `document.text.transcript`
  - `boundingRegion`（归一化）
- 作为 P2 评估方向；优先使用系统段落，表格/列表保留结构，V1 作为 fallback。P0 不承诺完整表格/多列识别。
- 本机探针已得到 3 个段落及 box；**未验证**复杂表格、竖排、手写体。

### 9.4 二维码（P1）

```swift
let request = VNDetectBarcodesRequest()
request.symbologies = [.qr, .ean13, .code128] // 按需
```

- P1 实现；默认开启检测；结果可自动复制；可关闭。
- 二维码框与文本块分开渲染，不参与段落合并。

## 10. 关键流程 D：原图翻译（P2）

### 10.1 问题定义

不是“OCR 后显示文本”，而是：

1. 识别每个文本块的文字、位置、尺寸、颜色、背景。
2. 翻译。
3. 在不破坏原图可读性的前提下，把译文放回原位置。
4. 尽量保持字号、对齐、行距、颜色和层级。

### 10.2 管线

```text
截图/图片
  → OCR（必须含 boundingBox；可选 regionInfos）
  → 区域过滤/合并（段落/行/表格单元）
  → 采样：文字颜色、背景颜色、字体大小、对齐
  → 翻译（按段落批量；保留上下文/术语）
  → 背景清理（纯色填充 / 中值 / 纹理修补）
  → 排版（CoreText：字体、字号、换行、对齐、溢出）
  → 合成（CGContext）
  → 预览/保存/复制
```

### 10.3 背景清理

- 纯色背景：采样 box 外围 2–4px 的中位颜色，填充圆角矩形。
- 渐变/纹理：先尝试 `CIMedianFilter` 或局部模糊；仍明显则使用半透明底板（保证可读性优先）。
- 复杂照片文字：P2 不做生成式 inpainting；采用“底板 + 译文”降级，并在 UI 标明“布局近似”。

### 10.4 排版

- 字体：优先匹配原字体族（通过 OCR 无法可靠获得，使用启发式：衬线/无衬线/等宽）；CJK 用系统中文字体。
- 字号：由 box 高度与行数估算；从 `estimatedSize` 开始，按 0.9 递减直到文本适配。
- 换行：CoreText `CTFramesetter`；CJK 允许任意断行，拉丁按词。
- 对齐：box 中心/左边缘；多行保持行距。
- 溢出：优先缩小字号；仍溢出则向下扩展，但不覆盖相邻 block；最后才截断并标记。
- 颜色：采样文字主色；对比度不足时自动加深/加底板。

### 10.5 质量基线（P2 验收）

| 指标 | 目标 |
|---|---|
| 文本块覆盖率 | ≥ 95% 的 OCR block 有译文或明确跳过原因 |
| 溢出率 | 目视无溢出；自动检测 < 5% |
| 位置误差 | block 中心误差 < 2% 图像宽度 |
| 可读性 | 人工评分 ≥ 4/5（5 分制，20 张样本） |
| 失败回退 | 任何异常可切回普通 OCR 文本窗口 |

### 10.6 明确限制

- 竖排、弧形文字、艺术字、手写、低分辨率、复杂照片背景：P2 不保证。
- 表格合并单元格、跨页排版：P3 再评估。
- 不声称“像素级还原”或“与 Bob 完全一致”。

## 11. 悬浮窗口

```swift
let panel = NSPanel(
    contentRect: rect,
    styleMask: [.nonactivatingPanel, .borderless, .resizable],
    backing: .buffered,
    defer: false
)
panel.isFloatingPanel = true
panel.level = .floating
panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
panel.hidesOnDeactivate = false
panel.becomesKeyOnlyIfNeeded = true
panel.contentView = NSHostingView(rootView: TranslationView(store: store))
```

- **点外部关闭**：优先 `NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown])`；若权限/API 不可用，监听 `NSApplication.didResignActiveNotification` + `panel.resignKey`。
- **钉住**：`isPinned` 时不响应外部点击关闭；`collectionBehavior` 加 `.canJoinAllSpaces`；可选 `.stationary`。
- **层级增强**：`panel.level = .statusBar` 或 `CGWindowLevelForKey(.maximumWindow)`；默认关闭，设置中警告“可能覆盖系统 UI”。
- **位置**：`PanelPositioner` 输入鼠标点、屏幕可见框、面板尺寸，输出夹取后的 origin；单测覆盖负坐标屏、刘海、菜单栏。
- **键盘**：`⌘R/⌘P/⌘W/Esc/⌘+/-`；`⌘S` 收藏为 P1；输入框内 `Enter` 翻译、`Shift+Enter` 换行。
- **可访问性**：`panel.accessibilityLabel`、结果卡片 `accessibilityRole`、焦点顺序。

## 12. 全局快捷键

```swift
var hotKeyRef: EventHotKeyRef?
let hotKeyID = EventHotKeyID(signature: fourCharCode("LGBR"), id: 1)
RegisterEventHotKey(keyCode, modifiers, hotKeyID, GetApplicationEventTarget(), 0, &hotKeyRef)
```

- 使用 Carbon `RegisterEventHotKey`，不需要辅助功能权限；返回 `eventHotKeyExistsErr` 表示冲突。
- 事件处理：`InstallEventHandler(GetApplicationEventTarget(), handler, 1, &eventType, ...)`；读取 `kEventParamDirectObject` 的 `EventHotKeyID`。
- 录制：`NSEvent.addLocalMonitorForEvents(matching: .keyDown)`；拒绝仅修饰键；支持 ⌘⌥⌃⇧ 组合；`Esc` 取消。
- 默认快捷键与 Bob 一致；用户可改；冲突时提示且不覆盖旧注册。
- macOS 15 Option+字母限制：不实现 BobHelper；在设置中提示改用 Control+字母，或让用户自行调整系统输入源。

## 13. 构建与测试环境（本机实测）

### 13.1 工具链

| 项 | 结果 |
|---|---|
| macOS | 27.0（26A428），arm64 |
| Swift | 6.4 |
| `xcodebuild` | 不可用（requires Xcode） |
| CLT | `/Library/Developer/CommandLineTools` |
| SDK | `MacOSX.sdk` 27.0 |
| 签名 | 0 valid identities |

### 13.2 编译探针

```bash
xcrun swiftc -typecheck \
  -module-cache-path /tmp/lingobar-probe/modulecache \
  ArchProbe.swift
# exit 0
```

覆盖：SwiftUI、AppKit、Vision、VisionKit、ScreenCaptureKit、Accessibility、NaturalLanguage、AVFoundation、Security、JavaScriptCore、Translation、FoundationModels、ApplicationServices、Carbon、SQLite3。

### 13.3 SwiftUI 可执行文件

```bash
xcrun swiftc -parse-as-library \
  -module-cache-path /tmp/lingobar-probe/modulecache \
  -o AppProbe AppProbe.swift
# AppProbe: Mach-O 64-bit executable arm64
```

结论：仅 CLT 可编译 SwiftUI app 二进制；`.app` 组装需脚本。

### 13.4 SwiftPM + Swift Testing

```bash
cd <project>
CLANG_MODULE_CACHE_PATH="$PWD/.build/clang-cache" \
xcrun swift test \
  --cache-path "$PWD/.build/swiftpm-cache" \
  --scratch-path "$PWD/.build" \
  -Xswiftc -F -Xswiftc /Library/Developer/CommandLineTools/Library/Developer/Frameworks
```

- CLT 不含 XCTest；`import XCTest` 报 `unable to resolve module dependency: 'XCTest'`。
- CLT 含 `Testing.framework`；用 `import Testing` + `@Test` + `#expect` 可通过。
- DSH 沙箱内 `swift test` 可能报 `sandbox-exec: sandbox_apply: Operation not permitted`；在普通终端或获准的完整访问下运行。
- 本机探针：Testing Library Version 2084，1 test passed。

### 13.5 已知不可用

| 能力 | 状态 | 替代 |
|---|---|---|
| SwiftData `@Model` | 宏插件缺失 | SQLite3 |
| XCTest | CLT 无 | Swift Testing |
| UI 测试 | 需 Xcode | 人工 GUI 清单 |
| 公证 | 无 Developer ID | P3 申请证书 |
| 真实屏幕录制 | 未授权 | P0 人工验收 |
| 真实 AX 取词 | 当前 CLI 有权限，但未操作 | P0 人工验收 |

### 13.6 Info.plist 关键键

```xml
<key>LSUIElement</key><true/>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>CFBundleURLTypes</key> ... lingobar
<key>NSAppleEventsUsageDescription</key><string>用于执行你授权的自动化操作</string>
<key>NSMicrophoneUsageDescription</key><string>仅在你使用语音功能时录音</string>
```

> 屏幕录制没有单独的 Info.plist 用途说明键；TCC 提示由系统生成。辅助功能同理。

## 14. 安全与隐私

| 面 | 措施 |
|---|---|
| API Key | Keychain `kSecClassGenericPassword`；`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`；不 iCloud 同步 |
| 配置导出 | 显式剔除 Key、Cookie、Authorization、插件 secure 选项 |
| 日志 | OSLog；默认不记录原文/译文；错误详情脱敏 |
| 崩溃 | P0 不接入第三方崩溃 SDK；本地日志；用户主动导出 |
| 网络 | TLS；`URLSessionConfiguration.ephemeral`；不缓存响应到磁盘 |
| 链接 | 仅 http/https；模型输出链接需确认；不打开 `file://` |
| 插件 | 独立 XPC（非 OS 沙盒）；无 Keychain 访问；网络域名白名单/确认；超时杀进程 |
| 剪贴板 | 取词默认不碰剪贴板；回退须用户开启，按 7.3 先快照后恢复；不后台轮询；不记录剪贴板历史 |

### 14.1 日志脱敏规则

- 正则：`sk-[A-Za-z0-9_-]{8,}`、`Bearer\s+[A-Za-z0-9._-]+`、`(?i)(api[_-]?key|token|cookie|authorization)\s*[:=]\s*\S+`。
- URL：移除 query 中的 `key`、`token`、`api_key`、`access_token`。
- 请求体：默认不记录；调试模式只记录长度/模型名。
- 测试：构造含假 Key 的日志，断言导出中零命中。

## 15. 插件系统（P2）

### 15.1 兼容目标

- 支持 Bob 公开规范的子集：`info.json`、`translate`、`ocr`、`tts`、`supportLanguages`、`pluginValidate`、`supportBoundingBox`、`pixelWidth/pixelHeight`、`boundingBox`、`regionInfos`、`content.format`。
- 不承诺：未公开的全局对象、私有 `require` 模块、Bob 内部 UI 行为、所有 appcast 语义。

### 15.2 隔离边界（设计目标，未验证）

**先明确：XPC 进程隔离 ≠ 操作系统级安全沙盒。** 没有实际 Entitlements、沙盒配置和负向测试之前，不得宣称插件具备完整隔离能力；R-12 保持 Open。

设计目标：

1. **进程边界**：插件运行在独立 `PluginHost.xpc`；主 App 通过 `NSXPCConnection` 调用；JS 死循环/崩溃不得拖垮主进程。
2. **Entitlements/沙盒**：PluginHost 使用独立 entitlement 集；是否启用 App Sandbox、允许哪些 mach service/文件路径，必须在 P2 用真实签名构建验证并记录。
3. **宿主 API 白名单**：只暴露 `translate`/`ocr`/`tts`/`supportLanguages`/`pluginValidate` 等公开契约；不暴露任意 Objective-C/Swift 运行时、文件句柄、Keychain、网络 socket。
4. **Keychain**：插件进程不具备 Keychain entitlement；插件 secure option 由宿主读取后按次注入，插件不能枚举其他 Key。
5. **文件系统**：只允许插件自己的安装目录与宿主显式提供的临时目录；拒绝 `..`、符号链接、硬链接、路径穿越。
6. **网络**：插件不得直接联网；所有请求经宿主受控接口，按域名白名单 + 用户确认；记录目标域名，不记录正文。
7. **资源限制**：每次调用 deadline 30–300s（默认 60）；超时 `invalidate` + 终止进程；限制响应大小、并发数与内存；异常大响应直接拒绝。
8. **安装**：校验 `identifier`/版本/签名（若未来支持）；拒绝符号链接/路径穿越；安装目录权限最小化。
9. **负向测试**：死循环、无限内存、路径穿越、符号链接、未授权网络、Keychain 读取、超大响应、伪造 manifest；全部必须有拒绝/终止证据。
10. **状态**：P2 前只写设计，不实现；R-12 不因本文档描述而关闭。

### 15.3 清单

```json
{
  "identifier": "com.example.translate",
  "version": "1.0.0",
  "category": "translate",
  "name": "Example",
  "summary": "...",
  "minBobVersion": "1.20.0",
  "options": [
    {"type": "text", "identifier": "apiKey", "title": "API Key", "secure": true}
  ]
}
```

### 15.4 风险

- JavaScriptCore 无法安全中断死循环；必须 XPC + 进程杀死，不能只在主进程 `evaluateScript`。
- 插件可发起网络请求，存在数据外泄风险；首次安装/首次联网需明确提示。
- Bob 插件可能依赖未公开 API；兼容性按样本逐步验证。

## 16. 外部集成

| 集成 | 方案 | 权限 |
|---|---|---|
| AppleScript | `NSAppleEventManager` 注册 `request` 命令；JSON in/out；实现 translate/ocr 子集 | 自动化（Apple Events） |
| URL Scheme | `lingobar://translate?text=...`、`lingobar://ocr?...` | 无 |
| Shortcuts | App Intents（macOS 13+）或 URL Scheme | 自动化 |
| Raycast | 第三方扩展调用 URL Scheme/AppleScript | 由 Raycast 处理 |
| PopClip | PopClip 扩展调用 URL Scheme | 由 PopClip 处理 |
| Finder | `CFBundleDocumentTypes` 图片类型 + Open With | 文件访问 |

> Bob 的 `request`/`translate` 命令与 JSON 结构见官方文档；LingoBar 只实现公开字段子集，不复制 Bob 的脚本文件。

## 17. 性能预算与测量

| 指标 | 定义 | 目标/记录 |
|---|---|---|
| `hotkey_to_panel_visible` | 快捷键事件到悬浮窗基础界面可见 | <150ms（本机，不含取词/网络） |
| `selection_acquisition` | AX/剪贴板获取选中文本耗时 | 记录 p50/p95，不设统一 150ms |
| `provider_first_token` | 请求发出到首个流式内容 | 按 Provider 记录 |
| `provider_completion` | 请求发出到完整译文 | 按 Provider 记录 |
| `ocr_total` | 截图完成到 OCR 结果可用 | 本地 1080p <1s；其他记录 |
| 冷启动 | 进程启动到菜单栏可用 | <1.5s |
| 空闲内存 | 稳定 60s 后 footprint | <120MB |
| 12 Provider 并发 | 主线程 hang/掉帧 | 无 UI 卡顿（架构上限，不提前压测） |
| 原图翻译 1 张 1440p | 不含网络 | <5s（P2） |

> 150ms 只适用于 `hotkey_to_panel_visible`，不包含文本读取、Provider 请求和 OCR。测试报告必须分别列出上述指标的实际采样值（至少 5 次）与测量环境，不得只报目标值。

## 18. 未决技术问题

1. macOS 14.0 上 `SCScreenshotManager` 的真实行为（本机 27.0 只验证编译）。
2. `TranslationSession(installedSource:target:)` 在 26.0 的运行时行为；15–25 的 `.translationTask` 桥接需实测。
3. 全局鼠标监听在无辅助功能权限时是否可用；需 fallback 验证。
4. AX `kAXSelectedTextAttribute` 在 Electron/Java/Safari PDF 中的覆盖率。
5. 剪贴板恢复对惰性类型/大文件的完整性。
6. Vision 段落 V1 在表格/多列/竖排的准确率。
7. 原图翻译的字体匹配与背景清理质量。
8. XPC 插件宿主在无 Xcode 下的打包/签名方式。
9. AppleScript `request` 与 Bob 的字段兼容边界。
10. 科研 OCR 的上下标/希腊字母/化学式/单位/双栏阅读顺序基线；Vision 不承诺公式语义。
11. 插件 Entitlements 与负向测试未执行前，XPC 隔离不能视为 OS 沙盒。
10. 是否引入 Sparkle；若引入，供应链与签名策略。
11. 剪贴板惰性提供者/私有类型的可快照边界；P0 默认关闭回退。
12. 科研 OCR 的上下标、希腊字母、化学式、单位、双栏阅读顺序基线；Vision 不承诺公式语义。
