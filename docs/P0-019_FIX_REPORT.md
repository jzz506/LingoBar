# P0-019 核心工作流修复报告（划词翻译 / 截图覆盖层）

日期：2026-11-30
分支：`feature/p0-019-workflow-fixes`
基线：`1d7fc6d`（`feature/p0-018-r2-stable-signing`，含 P0-018 稳定本地签名）
提交：`cc81478`（诊断计划）→ `d6d2792`（P0-019A）→ `f06edac`（P0-019B）

## 1. Git 安全预检结果

| 检查项 | 结果 |
|---|---|
| 工作树 | 仅 `?? docs/P0-019_DIAGNOSIS_AND_FIX_PLAN.md`，未提交内容全部保留 |
| `1d7fc6d` 与 `7d16aef` | `git merge-base --is-ancestor 7d16aef 1d7fc6d` = 0；反向 = 1 → `1d7fc6d` 是后者后代，包含 `chore: add optional stable local code signing` |
| 基线 | 明确为 `1d7fc6d`；未执行 reset / clean / 强制 checkout |
| 分支 | 新建 `feature/p0-019-workflow-fixes`，诊断文档先以 `cc81478` 入库 |

## 2. P0-019A 划词翻译（`d6d2792`）

### 根因（VERIFIED，来自 `docs/P0-019_DIAGNOSIS_AND_FIX_PLAN.md`）

- `AXUIElementCreateSystemWide()` + `kAXFocusedUIElementAttribute` 在 macOS 27 返回 `-25204`（`kAXErrorCannotComplete`）。
- 对 frontmost PID 用 `AXUIElementCreateApplication(pid)` 可拿到元素（role = `AXTable`），但 `kAXSelectedTextAttribute` 返回 `-25205`（`kAXErrorAttributeUnsupported`）。
- 旧实现把 `noValue/attributeUnsupported/illegalArgument/invalidUIElement` 一律吞成 nil，用户只能看到“未选中文本”。

### 修改

- 新增 `Sources/CoreKit/Capture/FrontmostApplicationTracker.swift`：记录最近一个非 LingoBar 进程的 frontmost PID，打开菜单不再让焦点跳到自身。
- `Sources/CoreKit/Capture/SelectionReader.swift`：app-scoped 元素优先 → system-wide 兼容回退；校验读到的元素 PID 不等于自身；`selectedText` 与 `selectedTextRange` + `value` 双路径读取（range 允许零长度，此时不再读 value）。
- 新增 typed error `.unsupportedApplication` 并保留 `.timeout` / `.focusChanged` / `.noSelection`；AX 错误映射：`cannotComplete` → timeout，`attributeUnsupported/illegalArgument` → unsupportedApplication，`invalidUIElement` → focusChanged，`apiDisabled` → permissionDenied。
- 诊断脱敏：只记录 `stage`、scope（app/system）、focused role、文本长度、AX 错误标签；不记录选中文本、剪贴板或用户内容。
- `Sources/CoreKit/Localization/L10n.swift`：新增超时、应用不支持、焦点改变三条中文文案；`AppWorkflowCoordinator.showSelectionError` 按错误类型分支。
- 剪贴板回退保持关闭（仅设置项存在，无调用路径）；未注册真实快捷键（仍为 `NoopHotkeyRegistrar`）。

### 测试

- 重写 `Tests/CoreKitTests/SelectionReaderTests.swift`（22 个用例：app-scoped 优先、回退、双 scope 超时、属性不支持、焦点变化、零长度 range、Unicode、日志脱敏断言等）。
- 新增 `Tests/CoreKitTests/FrontmostApplicationTrackerTests.swift`；`AppWorkflowTests` 新增 unsupportedApplication / timeout / focusChanged 三个面板错误用例；`CaptureTestDoubles`、`TestSupport`（`FixedFrontmost`）、`EndToEndTests` 适配新协议。
- 结果：CoreKitTests 217 → **231**，全量 **417 passed / 0 failed**。

## 3. P0-019B 截图覆盖层生命周期（`f06edac`）

### 根因（HIGH-CONFIDENCE）

三份 `.ips` 均为主线程 `EXC_BAD_ACCESS (SIGSEGV)`，栈为 `objc_release` → `AutoreleasePoolPage::releaseUntil` → `objc_autoreleasePoolPop` → `-[NSAutoreleasePool drain]` → `-[NSApplication run]` → `main.swift:20`，无 App 帧。旧 `finish()` 在 `mouseUp` 回调里同步 `close()` 全部窗口并清空数组，而窗口 `isReleasedWhenClosed` 仍为 AppKit 默认 true → use-after-free。

### 修改

- 新增 `Sources/LingoBarApp/Capture/SelectionOverlayLifecycle.swift`：拥有 completion，保证只投递一次；`finish`/`cancel` 共用同一 teardown；先 `orderOut`，再在下一个主队列批次 `close`。
- `SelectionOverlayController.swift`：窗口 `isReleasedWhenClosed = false`；窗口与 View 在延迟关闭完成前保持强引用（`retainedWindows` / `retainedViews`）；旧的私有 continuation 字段删除，改由 lifecycle 持有。
- 截图/OCR 失败仍只走 `showError`（`translateScreenshot` / `recognizeScreenshot` 的 do/catch 未改动），覆盖层路径不存在可终止进程的分支。

### 测试

- 新增 `Tests/CoreKitTests/SelectionOverlayLifecycleTests.swift`（8 个用例：单次 begin、completion 只投递一次、重复 finish 被忽略、cancel 同路径、orderOut 先于 completion、release 延迟到下一主队列批次、无会话时 finish 无副作用、finish 后可重新开启、空闲 overlay 重复 cancel 无副作用）。
- 结果：CoreKitTests 231 → **239**，全量 **425 passed / 0 failed**。

## 4. 验证

| 项目 | 结果 |
|---|---|
| `swift test` | 425 passed（CoreKit 239 + TranslationKit 136 + OCRKit 33 + Acceptance 17），0 failed |
| `bash scripts/verify.sh` | 退出 0（构建 + 测试 + Release + bundle 完整性 + 签名） |
| `bash scripts/verify.sh --coverage` | 退出 0 |
| Release 产物 | `build/LingoBar.app`，3.8 MB |
| 架构 | `arm64`（`lipo -archs`） |
| Info.plist | `plutil -lint` OK；`CFBundleIdentifier = com.lingobar.LingoBar`；`LSUIElement = true` |
| 签名校验 | `codesign --verify --deep --strict` 通过；`Signature=adhoc`，`TeamIdentifier=not set` |
| ad-hoc DR（verify.sh 默认模式） | `designated => cdhash H"e823cef2c76e7ae0cfaf9a4e27f6695590372dde"`，可执行 SHA-256 `bd585f04572eb0dec285a7c8ce877981a56548e03ae969c500c80aa0a4a3ed3f` |
| stable-local DR | `designated => identifier "com.lingobar.LingoBar"`，CDHash `3a307b92137e0bddbbcee19bb054b7f59b1da1dc`；最终 `build/LingoBar.app` 采用该模式 |
| 最终产物 | 可执行 SHA-256 `f0fa907d04bed8ddf0dd5b29d46e12fa5c5bbee46ff67b4e1170fb25c399abf0` |
| Command Code 输入翻译链路 | 未修改（`AppWorkflowCoordinator` 只改 `showSelectionError` 分支）；Acceptance 输入翻译用例全绿 |
| 覆盖率 | 工具栏口径（`llvm-cov report`，单二进制）CoreKit 行覆盖 **78.19%**（2921 行中 637 行未覆盖）< 80% → **P0-013 仍 BLOCKED**；未降低门槛、未排除系统适配器。注：该数字与 2026-11-25 的 lcov 合并口径（79.31%）不同工具，不可逐点比较 |

### 运行期注意

- 全量 `swift test` 偶发失败一次在 `OCRKitTests` 编译期：`external macro implementation type 'TestingMacros.SourceLocationMacro' could not be found ... plugin for module 'TestingMacros' not found`；立即重跑即通过，判定为 CLT 测试宏插件的瞬时构建问题，与本次改动无关，代码未做任何规避。

## 5. 未验证（USER GUI VERIFIED NOT RUN）

- 真实划词：在 Word / Safari / Preview / 终端中读取选区并翻译（app-scoped 读取、回退、焦点切换）。
- 真实截图：拖拽选区 → 截图 → OCR → 翻译 → 面板；Esc 取消；多显示器。
- 崩溃复现是否消除：需要真实拖拽 + 重建 bundle 后的 `.ips` 观察。
- TCC 授权/撤销、快捷键注册、剪贴板回退（本轮不许启用）。
- 工程 PASS ≠ 真实 GUI PASS；以上全部保持 **NOT RUN**，等待用户实测。
