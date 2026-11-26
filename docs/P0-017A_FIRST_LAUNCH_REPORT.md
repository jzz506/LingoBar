# P0-017A — First Launch & GUI Inspection

日期：2026-11-26  
时间：19:25–19:30（Asia/Hong_Kong）  
执行范围：Phase A only。未执行 Phase B–F。

## 1. 结论

**Phase A 不能判定 PASS。**

- 应用可以启动，进程类型为 `UIElement`，状态栏图标存在，菜单结构存在，未发现崩溃或网络请求。
- 但应用启动后立即自动出现一个 **900×450 的空白 “LingoBar Settings” 窗口**，没有六个设置页面，且强制重启后稳定复现。这是非预期启动窗口，构成 **FAIL**。
- 由于禁止自动点击/键鼠操作，About、菜单点击、Settings 菜单打开、六页布局、Quit、正常重启均未执行，状态为 **NOT RUN**，不能根据源码推断为通过。
- 因此 Phase A 处于 **FAIL / BLOCKED**：已有 FAIL 项，其余关键交互未验证。没有进入 Phase B。

## 2. 基线

| 项目 | 结果 |
|---|---|
| 项目根 | `/Users/zhizhengju/Documents/LingoBar` |
| 分支 | `feature/p0-016-two-providers` → Phase A 报告分支 `feature/p0-017a-first-launch` |
| HEAD | `7aee2c4b279b6ddde14313669791abcfaa8a378e` |
| P0-016 提交 | 存在，`feat: add alibaba and command code providers` |
| 工作树（启动前） | clean |
| App Bundle | `build/LingoBar.app` |
| CFBundleIdentifier | `com.lingobar.LingoBar` |
| CFBundleExecutable | `LingoBar` |
| LSMinimumSystemVersion | 14.0 |
| LSUIElement | true |
| 架构 | Mach-O arm64；`lipo -archs` = arm64 |
| 签名 | ad-hoc；`codesign --verify --deep --strict` 通过 |
| SHA-256 | `49f1c3e98ecb445fa1d578be7da527b72e307abb6edf2a385f37e8ae1e846842` |
| 启动前旧进程 | 无 |

## 3. 启动方式与观察方式

- 使用 `open build/LingoBar.app` 启动。这是 Phase A 明确允许的真实 GUI 启动。
- 只使用 `lsappinfo`、`ps`、`lsof`、`log show`、`AXUIElementCopyAttributeValue` 做只读观察。
- 没有模拟鼠标/键盘，没有发送 AppleEvent 点击，没有自动申请权限，没有截图，没有注册快捷键，没有读写剪贴板，没有网络请求。
- 没有采集屏幕截图；因此本报告不含截图证据。

## 4. 验收结果

### 4.1 启动与菜单栏

| 检查项 | 结果 | 观察 |
|---|---|---|
| App 正常启动 | **PASS** | `open` 后进程 `LingoBar` 存活；`lsappinfo` 显示 `type="UIElement"` |
| 菜单栏图标出现 | **PASS** | `AXExtrasMenuBar` 中恰好 1 个 `AXMenuBarItem`，description 为 `LingoBar` |
| 无重复菜单栏图标 | **PASS** | 仅 1 个 extras item |
| 点击图标显示菜单 | **NOT RUN** | 未点击；仅读取了已存在的 AX 菜单结构 |
| 菜单结构 | **PASS（仅静态结构）** | 见 4.2；不能替代点击验收 |
| About | **NOT RUN** | 未点击 |
| Settings 菜单打开 | **NOT RUN** | 未点击；启动时另有空白窗口问题，见 4.3 |
| Quit | **NOT RUN** | 未点击；未声称正常退出通过 |
| 启动时意外窗口 | **FAIL** | 启动后自动出现空白 `LingoBar Settings` 窗口，见 4.3 |
| 异常日志/崩溃 | **PASS（有限）** | 无 LingoBar 崩溃报告；RSS 约 92 MB；有系统 IMK/BaseBoard 噪声日志 |

### 4.2 菜单结构（只读 AX）

`AXExtrasMenuBar` 的菜单项顺序：

1. `LingoBar`（标题，disabled）
2. 分隔符
3. `Translate Selection`（enabled）
4. `Translate Input…`（enabled）
5. `Translate Screenshot`（enabled）
6. `Screenshot OCR`（enabled）
7. `Silent Screenshot OCR`（enabled）
8. 分隔符
9. `Settings…`（enabled）
10. `About LingoBar`（enabled）
11. `Quit LingoBar`（enabled）

该结果只证明菜单项存在且 AX 报告 enabled；没有证明点击后的行为。

### 4.3 非预期启动窗口 — FAIL

- 启动完成后，应用只有 1 个窗口：
  - role：`AXWindow`
  - subrole：`AXStandardWindow`
  - title：`LingoBar Settings`
  - 尺寸：900×450
  - 位置：约 (647, 436)
- AX 子节点只有：
  - `AXGroup/AXHostingView`
  - 关闭/最小化/缩放按钮
  - 一个 `AXStaticText`，文本为 `LingoBar Settings`
- **没有** `AXTabGroup`，没有 General、Providers、Shortcuts、OCR、Permissions、Diagnostics 任一页面内容。
- 该窗口尺寸与项目自定义 `SettingsWindowController` 的 680×560 不一致；更像 SwiftUI 内置 `Settings` scene 被系统在启动时打开。此处只记录现象与代码差异，**未证明根因**。
- 强制结束 PID 98982 后重新 `open`，新 PID 99611 仍出现同一 900×450 空白窗口；说明可重复，不是首次启动偶发。

### 4.4 Settings 六页

| 页面/检查 | 结果 | 说明 |
|---|---|---|
| General | **NOT RUN** | 自定义 Settings 窗口未通过菜单打开 |
| Providers | **NOT RUN** | 同上 |
| Shortcuts | **NOT RUN** | 同上 |
| OCR | **NOT RUN** | 同上 |
| Permissions | **NOT RUN** | 同上 |
| Diagnostics | **NOT RUN** | 同上 |
| Tab 切换 | **NOT RUN** | 空白启动窗口无 TabGroup |
| 窗口缩放 | **NOT RUN** | 未交互 |
| 文字截断/按钮错位/布局溢出 | **NOT RUN** | 未进入页面，不能判定 |
| Provider 页面仅显示阿里云与 Command Code | **NOT RUN / 待核** | 未打开页面。静态检查显示首次 seed 含 5 个 Provider（Mock、Ollama、LM Studio、阿里云、Command Code）；若页面全部展示，则不满足“只显示两个正式 Provider”的验收描述，需在 Phase B 前确认 |
| 未配置 Provider 的误导性成功状态 | **NOT RUN** | 未查看 |
| 权限页状态 | **NOT RUN** | 未查看 |
| 意外权限申请弹窗 | **PASS（无窗口） / WATCH** | 未观察到 TCC 权限对话框；但系统日志出现 `TCCAccessRequest() IPC` 两次（19:26:25、19:27:00）。启动时 `SettingsModel` 调用 `permissions.states()`（`AXIsProcessTrusted()`、`CGPreflightScreenCaptureAccess()` 只读 preflight），可能是来源；未授权、未申请 |

### 4.5 基础生命周期

| 检查项 | 结果 | 说明 |
|---|---|---|
| 正常启动 | **PASS** | 进程启动并稳定 |
| 打开/关闭 Settings | **NOT RUN** | 未交互 |
| 多次切换页面 | **NOT RUN** | 未交互 |
| 正常 Quit | **NOT RUN** | 未点击 |
| 再次正常启动 | **NOT RUN** | 仅做了强制终止后的复现启动，不等同正常重启 |
| 无重复菜单栏图标 | **PASS** | 重启后仍仅 1 个 |
| 无残留进程 | **PASS（本次强制终止）** | 旧 PID 已退出；当前仅 PID 99611 |
| 崩溃/明显内存异常 | **PASS（有限）** | 无崩溃报告；RSS 约 92 MB；未做长时间运行/泄漏测试 |

## 5. 网络、权限与副作用

- `lsof -nP -a -p <pid> -i` 为空：未发现 LingoBar 网络套接字。
- 未读取或修改 API Key。
- 未执行真实截图、真实 AX 取词、真实快捷键注册、真实剪贴板读写。
- 未观察到权限对话框；TCC IPC 日志存在，记录为待观察项。
- 当前 App 仍在运行（PID 99611），留给用户自行点击观察；DSH 未强制退出。

## 6. 已知问题

1. **P0-017A-01（FAIL）**：启动时自动出现 900×450 空白 `LingoBar Settings` 窗口；不是自定义 680×560 Settings 窗口；可重复。
2. **P0-017A-02（WATCH）**：启动阶段系统日志出现 `TCCAccessRequest() IPC`；未观察到弹窗，但与 `SettingsModel` 初始化时的只读权限 preflight 时间相关，需确认是否符合“不自动申请权限”的预期。
3. **P0-017A-03（待核）**：Provider 页面预期“只显示阿里云百炼和 Command Code”，但首次 seed 包含 5 个 Provider；需在 GUI 中确认实际展示，再决定是否属于 FAIL。
4. **未验证**：About、菜单点击、Settings 六页、Quit、正常重启、窗口缩放、布局、权限状态、真实翻译链路。

## 7. 阶段裁决

- **Phase A：FAIL / BLOCKED**。
- 原因：存在可复现的非预期启动窗口；同时关键 GUI 交互因禁止自动化而 NOT RUN。
- 未修改生产源码；本报告与状态文档是 Phase A 的交付物。
- 未进入 Phase B，未调用真实 API，未使用真实 Key。

## 8. 建议的下一步（等待用户确认）

1. 用户本人在当前运行实例上点击菜单栏图标，确认 About 与 Settings… 的实际行为，并观察是否出现第二个设置窗口或空白窗口是否消失。
2. 若 Settings… 打开的是自定义六页窗口，记录其尺寸、Tab、Provider 卡片数量与权限页状态。
3. 确认 Quit 是否正常退出、是否残留进程。
4. 再由用户决定是否批准修复“启动自动空白 Settings 窗口”，修复后才能重新执行 Phase A 的相关 FAIL 项。

## 9. R1 后续（2026-11-26）

用户随后授权 P0-017A-R1。根因已定位并修复：SwiftUI `Settings { EmptyView() }` 唯一 scene 被系统在启动时自动实例化，产生了 900×450 空白窗口；自定义 Settings 窗口和六页 SettingsView 本身没有空白问题。

修复为 AppKit 生命周期后，release bundle 正常启动 `windows=0`，仅保留菜单栏项；全量 383 tests、Release 构建与签名通过。详情、证据、变更清单与仍需人工执行的 GUI 清单见 [P0-017A_R1_ROOT_CAUSE_REPORT.md](P0-017A_R1_ROOT_CAUSE_REPORT.md)。

本报告 4.1 的“启动时意外窗口”FAIL 已由 R1 修复；但“点击 Settings 打开自定义窗口”、About、Quit、六页布局仍为 **USER GUI VERIFIED NOT RUN**，不得据源码或 headless 测试判定通过。