# P0-017A-R1 — Manual GUI Acceptance Checklist

日期：2026-11-26  
状态：全部 **USER GUI VERIFIED NOT RUN**。必须由用户本人在真实桌面会话中执行；不得用 headless 测试、离屏渲染或代码阅读替代。

## 0. 启动前

- [ ] 确认没有残留 `LingoBar` 进程。
- [ ] 启动 `build/LingoBar.app`。
- [ ] 确认没有自动弹出任何窗口，尤其是 `LingoBar Settings`。
- [ ] 确认菜单栏只出现一个 LingoBar 图标。
- [ ] 确认没有 TCC 权限授权弹窗；若出现，记录并取消，不授权。

## 1. 菜单栏

- [ ] 点击图标，菜单显示：Translate Selection / Translate Input… / Translate Screenshot / Screenshot OCR / Silent Screenshot OCR / Settings… / About LingoBar / Quit LingoBar。
- [ ] 六个动作项可点击且不崩溃（未配置 Provider 时允许显示可理解的错误，不得伪造成功）。
- [ ] 分隔符与标题不可点击。

## 2. Settings

- [ ] 点击 `Settings…`，只出现 **一个** 自定义设置窗口（约 680×560，允许标题栏高度差异）。
- [ ] 不出现第二个 900×450 空白 `LingoBar Settings` 窗口。
- [ ] 不出现旧内置 Settings 窗口。
- [ ] 六个 Tab 均可见：General、Providers、Shortcuts、OCR、Permissions、Diagnostics。
- [ ] 每个 Tab 有实际控件和文案，不是空白页。
- [ ] 无文字截断、控件重叠、布局溢出；窗口缩到最小尺寸仍可操作。
- [ ] 关闭窗口后再次打开，仍只有一个窗口，状态与之前一致。

## 3. General

- [ ] Source/Target 语言选择器可用。
- [ ] OCR 自动复制开关可切换。
- [ ] Clipboard fallback 开关可切换。
- [ ] 历史开关显示为 P1/禁用，不应假装可用。
- [ ] Restore Defaults / Save 行为符合预期。

## 4. Providers

- [ ] 至少能看到阿里云百炼与 Command Code 两张卡片。
- [ ] 每张卡片可独立启用/停用。
- [ ] 可设置默认 Provider；停用默认项后默认选择被清除。
- [ ] API Key 输入为安全输入；Save 后不回显真实 Key；Remove 可删除。
- [ ] Endpoint/地域/Workspace/API format 可编辑且保存后保留。
- [ ] 模型 ID 可手动填写；Refresh/Test 失败时显示可理解错误，不删除配置。
- [ ] 首次 seed 的 Mock/Ollama/LM Studio 是否展示、是否容易误认为正式 Provider，记录实际结果。

## 5. Shortcuts / OCR / Permissions / Diagnostics

- [ ] Shortcuts 显示五个默认快捷键；只读状态符合当前实现；不注册真实 Carbon。
- [ ] OCR 页有自动复制/段落与原始文本说明。
- [ ] Permissions 页显示 Accessibility、Screen Recording、Automation 状态；打开系统设置按钮只在点击时跳转；不自动申请。
- [ ] Diagnostics 显示日志、等级筛选、搜索、清空/导出；导出文件不含 Key/Token/Cookie/原文。
- [ ] 空日志、错误日志、长日志均不崩溃。

## 6. About / Quit / 重启

- [ ] About 打开标准 About 面板，版本信息正确。
- [ ] Quit 正常退出，无残留进程。
- [ ] 再次正常启动，仍 `windows=0`，只有一个状态栏图标。
- [ ] 连续开关 Settings/About 多次，无重复窗口、无崩溃、无明显内存异常。

## 7. 记录

对每一项记录：PASS / FAIL / NOT RUN、实际窗口尺寸、截图（若允许）、日志时间点、复现步骤。不得把未点击的项目写成 PASS。