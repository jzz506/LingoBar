# P0-017A-R1 — Blank Settings Window: Root Cause, Fix and Evidence

日期：2026-11-26  
范围：P0-017A-R1 only。未进入 Phase B，未进入 P1。  
基线：`7aee2c4b279b6ddde14313669791abcfaa8a378e`（`feature/p0-016-two-providers`）

## 1. 裁决

| 项目 | 结果 |
|---|---|
| 根因 | **ROOT CAUSE VERIFIED** |
| 工程测试 | **PASS** — 383 tests，0 failures |
| Release 构建 | **PASS** — 3.4 MB、arm64、Info.plist、ad-hoc 签名、SHA-256 校验 |
| 启动副作用 | **PASS** — 修复后正常启动 `windows=0`，仅状态栏项 |
| 用户 GUI | **PARTIAL** — 启动/菜单栏静态结构已验证；“点击 Settings 打开自定义六页窗口”、About、Quit、六页交互仍 **NOT RUN** |

结论：启动时自动出现的 900×450 空白 `LingoBar Settings` 窗口，根因是 SwiftUI `@main App` 中唯一的 `Settings { EmptyView() }` scene 被系统在启动时实例化。自定义 `SettingsWindowController` / `SettingsView` 本身没有空白缺陷。修复为 AppKit 生命周期后，启动不再创建任何窗口。

## 2. 证据链

1. 修复前 `Sources/LingoBarApp/main.swift` 是 SwiftUI `@main struct LingoBarApp: App`，唯一 scene 为 `Settings { EmptyView() }`；`applicationDidFinishLaunching` 未调用 `showSettings()`。
2. 真实启动后稳定出现一个 900×450 的 `LingoBar Settings` 窗口，AX 子节点只有 `AXHostingView` 与静态标题，无 `AXTabGroup`。该尺寸/内容与自定义 `SettingsWindowController`（680×560，六页 `SettingsView`）不符。
3. 临时诊断参数 `--open-settings-for-diagnostics` 启动时同时出现两个窗口：自定义 680×588 窗口与内置 900×450 窗口。自定义窗口 AX 树完整：
   - `AXTabGroup` 六个 `AXTabButton`：General、Providers、Shortcuts、OCR、Permissions、Diagnostics。
   - General 页含 Languages、Source/Target `AXPopUpButton`、三个 `AXCheckBox`（Automatically copy OCR results=1、Allow clipboard fallback=0、Save translation history=0）、Restore Defaults/Save。
   这证明 `SettingsView` 与自定义窗口本身可渲染、可访问；空白来自内置 SwiftUI Settings scene。
4. 曾用 `NSHostingView` + `cacheDisplay` 做离屏像素检查，`Text` 与 `SettingsView` 都只出现一个蓝色 checkbox/大量空白。该结果是 layer-backed SwiftUI 的离屏捕获伪影，不能作为 UI 证据；相关测试已删除，避免把伪影当成产品缺陷或通过证据。

## 3. 修复

`Sources/LingoBarApp/main.swift` 从 SwiftUI App 生命周期改为 AppKit：

```swift
@main
enum LingoBarMain {
    @MainActor private static var delegate: AppDelegate?

    @MainActor
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        Self.delegate = delegate
        app.delegate = delegate
        app.run()
    }
}
```

同时移除 SwiftUI `App`/`Settings` scene 与临时诊断参数。`AppDelegate` 的现有逻辑保持不变：accessory activation policy、`makeProduction()`、主菜单、菜单栏、terminate shutdown、Settings target/action。

## 4. 变更清单

| 文件 | 变更 |
|---|---|
| `Sources/LingoBarApp/main.swift` | AppKit `@main enum LingoBarMain`；删除 `App`/`Settings` scene；保留 `AppDelegate` 逻辑 |
| `Sources/LingoBarApp/App/AppComposition.swift` | 新增 internal `hasSettingsWindow`，用于验证启动不创建设置窗口 |
| `Tests/CoreKitTests/AppWorkflowTests.swift` | 新增 `Composition creates no settings window before an explicit request` |
| `Tests/CoreKitTests/SettingsLayoutTests.swift` | 新增 `app entry point is AppKit-owned and has no SwiftUI Settings scene`（源码守卫）；删除无效的离屏像素测试 |
| `scripts/verify.sh` | 修复 `--coverage`：`readonly COVERAGE=0` → `COVERAGE=0` |
| `docs/P0-017A_FIRST_LAUNCH_REPORT.md` | 追加 R1 结论与证据索引 |
| `docs/P0-017A_R1_ROOT_CAUSE_REPORT.md` | 本文件 |

## 5. 验证

- `bash scripts/verify.sh`：退出 0。
- 全量测试：**383 tests passed**（CoreKit 208 + TranslationKit 125 + OCRKit 33 + Acceptance 17）。
- Release：`build/LingoBar.app` 3.4 MB；arm64；Info.plist lint；ad-hoc `valid on disk` / satisfies Designated Requirement。
- 可执行文件 SHA-256：`1a49db2d176b385c9a8aca490fa7e71e398be6e0972598b1e652daebefbfea2f`。
- 修复后真实启动（release bundle）：`windows=0`，`extrasMenuBar=yes`，仅 1 个 `AXMenuBarItem`。启动空白窗口消失。
- 修复后未观察到崩溃/网络请求；启动阶段 `TCCAccessRequest() IPC` 仍来自只读权限 preflight（`AXIsProcessTrusted()` / `CGPreflightScreenCaptureAccess()`），未出现授权弹窗，继续按 WATCH 记录。
- 覆盖率：`scripts/verify.sh --coverage` 已可运行；P0-013 CoreKit < 80% 的 **BLOCKED** 状态保持不变，未降低阈值、未排除系统适配器、未伪造数据。

## 6. 未验证 / 人工 GUI 清单

以下全部 **NOT RUN**，需用户本人操作，不得由 headless 或自动化替代：

1. 点击菜单栏 `Settings…`，确认只出现一个自定义 680×560 设置窗口，且包含六个 Tab。
2. 依次打开 General、Providers、Shortcuts、OCR、Permissions、Diagnostics，检查控件/文案/布局/滚动，确认无空白页、截断、重叠、溢出。
3. 关闭设置窗口，再次打开，确认只有一个窗口、状态保留、无重复窗口。
4. 点击 `About LingoBar`，确认标准 About 面板。
5. 点击 `Quit LingoBar`，确认进程退出、无残留。
6. 正常重启一次，确认不再出现启动空白窗口、状态栏只有一个图标。
7. 观察启动时是否出现任何 TCC 权限弹窗；记录并确认无自动申请。
8. 确认 Provider 页的首次展示内容（当前首次 seed 含 Mock、Ollama、LM Studio、阿里云、Command Code；是否只显示两个正式 Provider 需要 GUI 核实）。

## 7. 残余风险

- 未做真实菜单点击，因此 `Settings…` 的 target/action 在修复后的进程内只经过代码与单元测试检查，未经过 GUI 事件验证。
- 未做正常 Quit；无法确认无残留进程/崩溃报告。
- 未做长时间运行、内存泄漏、重复开关窗口压力测试。
- TCC IPC 日志来源虽与只读 preflight 时间吻合，但未做逐调用追踪；未观察到弹窗，不构成授权行为。