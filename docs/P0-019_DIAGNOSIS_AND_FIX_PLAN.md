# P0-019 核心工作流故障诊断与最小修复计划

日期：2026-11-30
基线：`feature/p0-018-r2-stable-signing` / `1d7fc6d`
范围：只读诊断；未修改生产代码、未启动 GUI、未申请权限、未读取 Key。

## 0. 结论摘要

| 故障 | 判定 | 结论 |
|---|---|---|
| P0-019A 划词翻译 | **PRIMARY ROOT CAUSE VERIFIED** | 当前代码使用 `AXUIElementCreateSystemWide()` 的 `kAXFocusedUIElementAttribute`；在本机 macOS 27 上该调用返回 `AXError -25204 (cannotComplete)`，而改用目标应用 PID 的 `AXUIElementCreateApplication` 可成功返回 focused element。另有两个次要缺口：默认全局快捷键未注册；剪贴板回退未接入工作流。 |
| P0-019B 截图翻译崩溃 | **HIGH-CONFIDENCE ROOT CAUSE / PARTIAL** | 三份崩溃报告均为同一签名：主线程 `EXC_BAD_ACCESS`，在 `objc_release` / `NSAutoreleasePool` 处崩溃。截图覆盖层在 `mouseUp` 回调内同步 `close()` 所有窗口并移除引用，窗口默认 `isReleasedWhenClosed=true`；高度符合“事件回调中释放当前 view/window”的 use-after-free。崩溃栈没有 App 帧，无法 100% 证明具体对象。 |

P0-019A 的平台 API 失败已用本机只读探针复现；P0-019B 的代码路径与崩溃签名高度吻合，但仍需修复后真实复测确认。未实施任何修复，等待确认。

## 1. P0-019A：划词翻译

### 1.1 实际调用链

```text
NSStatusItem menu item
  -> MenuBarActionTarget.invoke
  -> AppComposition.menuActions()[.selectionTranslation]
  -> AppActionDispatcher.dispatch
  -> AppWorkflowCoordinator.startSelectionTranslation
  -> SelectionReader.readSelection
  -> SystemAccessibilityClient
```

- `Sources/LingoBarApp/UI/MenuBarController.swift:92-110` 把六个动作全部接到 `actions`；菜单项只在 handler 存在时启用。
- `Sources/LingoBarApp/App/AppComposition.swift:47` 的 quit 是唯一 `NSApp.terminate`；划词路径没有主动退出。
- `Sources/LingoBarApp/App/AppWorkflowCoordinator.swift:83-100` 调用 `selectionProvider.readSelection()`，空文本或异常进入 `showSelectionError`。
- `Sources/CoreKit/Capture/SelectionReader.swift:193-240` 先读 frontmost PID、检查 AX trust，再取系统级 focused element，最后尝试 `kAXSelectedText` 或 `selectedTextRange + value`。

### 1.2 已验证的平台根因

只读 Swift 探针（未读取/输出选中文字）：

```text
trusted=true
frontmost=Microsoft Outlook pid=6116
systemFocusedError=-25204
appFocusedError=0
role=AXTable
selectedTextErr=-25205
```

解释：

1. `AXIsProcessTrustedWithOptions(prompt=false)` 返回 `true`，进程本身有 Accessibility 信任。
2. `AXUIElementCreateSystemWide()` + `kAXFocusedUIElementAttribute` 返回 `-25204` (`kAXErrorCannotComplete`)；该错误不是“没有选中文字”。
3. 同一时刻，对 frontmost PID 使用 `AXUIElementCreateApplication(pid)` + `kAXFocusedUIElementAttribute` 返回 `success`，并能读到 `AXRole=AXTable`。
4. 对该元素读取 `kAXSelectedTextAttribute` 返回 `-25205` (`attributeUnsupported`)；这属于“应用/元素不支持直接选中文本属性”，应走 range/value fallback 或剪贴板回退，而不是统一报“没有选中文字”。

因此，当前 `SystemAccessibilityClient.focusedElement()` 的系统级调用是主因。它不是权限问题，也不是“用户没有选中文本”。

### 1.3 代码层放大因素

- `SelectionReader.swift:101-114` 只走 system-wide，没有 app-scoped 回退。
- `SelectionReader.swift:163-178` 把 `.cannotComplete` 映射为 `.timeout`，把 `.attributeUnsupported` / `.noValue` 映射为 nil；最终在无任何选中文本证据时抛 `.noSelection`。
- `AppWorkflowCoordinator.swift:336-350` 的 `showSelectionError` 只特殊处理 `.permissionDenied`；其余错误统一摘要“取词失败”，用户无法区分：
  - 权限未授权
  - 没有选中文本
  - 应用不支持 AX 读取
  - AX 调用失败/超时
  - 剪贴板回退未启用
- 没有记录 AX 阶段/错误码；日志只有启动日志。用户描述与代码实际应显示的“取词请求超时”不完全一致，说明当前错误分类/日志不足以定位真实分支。

### 1.4 两个独立缺口（不是本次 FAIL 的主因，但会继续造成“划词不可用”）

1. **默认快捷键未注册**：`AppComposition.swift:151` 注入 `NoopHotkeyRegistrar`；`AppComposition` 只创建 `HotkeyManager`，没有调用 `register` 注册五个默认组合。用户若按 `⌥D` 不会触发任何流程；从菜单触发才会走到上述 AX 读取。
2. **剪贴板回退未接线**：`ClipboardFallback` 只在 `Sources/CoreKit/Capture/ClipboardFallback.swift` 和测试中存在；`startSelectionTranslation` 只调用 `SelectionReader`，没有读取 `settings.clipboardFallbackEnabled`，也没有调用 `ClipboardFallback`。即使 General 中打开回退，当前也不会生效；关闭时也没有专门的“回退未启用”提示。

### 1.5 最小修复方案（待确认）

**A. AX 读取改为 app-scoped 优先**

- 新增 `FrontmostApplicationTracker`：记录最近一个非 LingoBar 的 frontmost PID，避免菜单栏菜单短暂激活自身时丢失目标应用。
- `focusedElement()` 改为：
  1. 用 tracker 的目标 PID；
  2. `AXUIElementCreateApplication(pid)`；
  3. 取该 app 的 `kAXFocusedUIElementAttribute`；
  4. 失败再回退 system-wide（兼容其他系统版本）；
  5. 校验 focused element 的 PID 不等于自身。
- 保留 `AXUIElementSetMessagingTimeout`，但不要依赖 0.1s 作为唯一判断；超时应是显式错误。

**B. 明确错误分类与日志**

新增/区分：

```text
permissionDenied
noSelection
unsupportedApplication   // attributeUnsupported / 无 AX 文本能力
accessibilityFailure(code)
timeout
focusChanged
clipboardFallbackDisabled
clipboardFallbackFailed
```

- `cannotComplete` → timeout（可重试）；
- `attributeUnsupported` → unsupportedApplication（引导开启回退或换应用）；
- `noValue` + 无 range/value → noSelection；
- 日志只记录 stage、AXError code、focused role、是否走 app-scoped、是否 fallback；不记录原文、选中文字、剪贴板内容。

**C. 接入已有剪贴板回退**

- 若 `clipboardFallbackEnabled == true`，AX 失败后调用现有 `ClipboardFallback`；
- 若关闭，显示“剪贴板回退未启用”并给出设置入口，不伪装成“未选中文本”；
- 复用 P0-004 的完整剪贴板快照/恢复逻辑，不新增第二套实现。

**D. 快捷键**

- 用生产 `CarbonHotkeyRegistrar` 注册五个默认组合，失败时只记录错误并保持菜单可用；
- 或者在本轮明确暂不注册，并在设置页显示“快捷键未启用”，不能让用户误以为 `⌥D` 已生效。
- 该项涉及真实 Carbon 注册，建议单独列入修复批次确认。

### 1.6 回归测试计划

自动化（Fake AX，不触碰真实应用）：

- app-scoped focused element 成功、system-wide 失败；
- system-wide 成功但 app-scoped 不支持时的回退；
- `attributeUnsupported` → unsupportedApplication；
- `cannotComplete` → timeout；
- 空选中文本 → noSelection；
- 权限 false → permissionDenied；
- fallback 开启/关闭/失败；
- 菜单与 Fake hotkey 都进入同一个 `startSelectionTranslation`；
- 日志不含选中文本/剪贴板内容；
- 失败时面板仍显示 Provider/实际阶段（不误显示 `No provider`）。

人工 GUI（需单独批准）：

- TextEdit 选中文字 → 菜单/快捷键；
- Safari 网页文字；
- 普通输入框（单行/多行）；
- 不支持 AX 选中文本的应用；
- 关闭剪贴板回退时的提示；
- 开启回退后的恢复与不覆盖用户新剪贴板。

## 2. P0-019B：截图翻译崩溃

### 2.1 崩溃报告证据

`~/Library/Logs/DiagnosticReports/` 下三份 LingoBar 报告，签名一致：

| 文件 | 时间 | 启动 → 崩溃 | Exception | 线程 |
|---|---|---|---|---|
| `LingoBar-2026-11-26-230735.ips` | 2026-11-26 23:07:33 | 22:24 → 23:07 | `EXC_BAD_ACCESS` / `SIGSEGV` | main |
| `LingoBar-2026-11-29-194636.ips` | 2026-11-29 19:46:34 | 19:46:05 → 19:46:34 | 同上 | main |
| `LingoBar-2026-11-30-020007.ips` | 2026-11-30 02:00:06 | 01:55:29 → 02:00:06 | 同上 | main |

每份的 faulting thread 都是：

```text
objc_release
AutoreleasePoolPage::releaseUntil
objc_autoreleasePoolPop
_CFAutoreleasePoolPop
-[NSAutoreleasePool drain]
-[NSApplication run]
LingoBarMain.main  (main.swift:20)
```

`termination.byProc = exc handler`，不是 `NSApp.terminate`。`procRole = Foreground`；这与截图覆盖层调用 `NSApp.activate(ignoringOtherApps: true)` 后进入前台一致。

### 2.2 代码路径

`Sources/LingoBarApp/Capture/SelectionOverlayController.swift`：

- `:68-73` 的 `onEnded` 在 `SelectionOverlayView.mouseUp` 内同步调用 `finish(with:)`。
- `:85-94` 的 `finish`：
  1. `model = nil`
  2. 遍历 `windows` 调 `window.orderOut(nil)` / `window.close()`
  3. `windows.removeAll()`
  4. `continuation.resume(...)`
- `:55-78` 每个窗口的 `contentView` 是当前正在处理鼠标事件的 `SelectionOverlayView`。
- 窗口创建时未设置 `isReleasedWhenClosed = false`。

本机只读检查：

```text
NSWindow(...).isReleasedWhenClosed == true
```

因此 `close()` 会释放窗口及其 content view；而 `windows.removeAll()` 又在同一调用栈内移除最后的强引用。若 AppKit 事件分发没有额外持有 view，`mouseUp` 返回前后就会访问已释放对象。崩溃栈停在 `objc_release`/autorelease pool、没有 App 帧，符合这种“对象在事件回调中被释放、随后 pool drain 访问”的形态。

### 2.3 已排除/未支持的其他解释

- **不是权限不足主动退出**：`SystemScreenCaptureService.capture` 在 `CGPreflightScreenCaptureAccess() == false` 时抛 typed `permissionDenied`；工作流 `showError`，没有 `terminate`。崩溃报告是 SIGSEGV，不是正常退出。
- **不是 `NSApp.terminate`**：截图路径没有 terminate；quit 菜单是唯一调用点（`AppComposition.swift:47`）。
- **不是 `fatalError`/`try!`**：截图路径没有强制解包；两个 `fatalError` 仅在 `init(coder:)` 不可用路径，程序化窗口不会调用。
- **坐标错误**不会导致 SIGSEGV；无效 rect 会抛 `invalidSelection` 并显示错误。
- **ScreenCaptureKit 错误**应走 `captureFailed`；崩溃发生在覆盖层收尾附近，且三次报告没有 ScreenCaptureKit 异常帧。
- 仍不能排除 AppKit/macOS 27 在该窗口配置下的框架缺陷；但应用侧同步释放是当前最强解释。

### 2.4 最小修复方案（待确认）

1. `finish` 增加 `didFinish` 幂等保护；先复制 `windows`，清空实例数组和 model，再在**下一个 main runloop**关闭窗口。
2. 所有覆盖层窗口设置 `isReleasedWhenClosed = false`，由 Swift 引用管理生命周期。
3. 不在 `mouseUp`/`keyDown` 栈内 `close()`；使用 `orderOut` + `DispatchQueue.main.async` 释放。
4. `continuation.resume` 放在窗口已 orderOut、引用已转移之后；确保取消路径也走同一 teardown。
5. 可选：抽出 `OverlayWindowHandling` 协议与 `OverlayTeardown` 纯状态机，使 teardown 可单测；不要为测试引入真实 GUI。

### 2.5 验证计划

自动化：

- `SelectionOverlayModel` 的 finish/cancel 幂等与无效选区已有测试；
- 新增 teardown 状态机测试：重复 finish、取消后 finish、窗口列表清空顺序；
- 全量 `swift test`、`scripts/verify.sh`、Release/arm64/Info.plist/ad-hoc、SHA。

人工 GUI（需单独批准，按风险顺序）：

1. 单显示器：打开截图翻译 → 选区 → 结果面板；重复 20 次。
2. Retina：选区像素尺寸与文字清晰度。
3. 多显示器：主屏/副屏/负坐标屏各一次。
4. 空选区、Esc 取消、点外部取消。
5. 截图 OCR 与截图翻译分别执行。
6. 权限未授权：明确中文错误，不崩溃、不退出。
7. 权限已授权：正常捕获。
8. 每次后检查 `~/Library/Logs/DiagnosticReports/` 无新增 LingoBar `.ips`。

## 3. 状态与请求

- 未修改生产代码、未重新构建、未启动 App、未注册真实快捷键、未截图、未改 TCC/Keychain。
- P0-019A：平台根因 VERIFIED；应用层错误分类/回退/快捷键仍是缺口。
- P0-019B：HIGH-CONFIDENCE，需修复后复测确认。
- 建议批准顺序：先 A 的 AX app-scoped + 错误分类（可无 GUI 测试），再 B 的 overlay teardown（需人工 GUI 复测）。
- 快捷键注册与剪贴板回退是否纳入同一批，请明确；两者会改变真实系统行为，建议单独确认。