# TEST_PLAN

版本：Phase 0.1 / 2026-11-24
原则：**默认全部后台、无头执行**。不启动抢占前台的 GUI、不模拟用户键鼠、不修改系统快捷键、不自动申请/授予权限、不启动影响用户工作的应用。
需要人工 GUI 验收的部分单列，等待用户逐项批准。

## 0. 验证状态定义

| 状态 | 含义 | 允许的证据 |
|---|---|---|
| `ENGINEERING VERIFIED` | 无头构建、单元测试、Mock 契约测试、集成测试通过 | 测试日志、构建产物、固定 fixture 报告 |
| `USER GUI VERIFIED` | 用户批准后，真实窗口、快捷键、AX、屏幕录制、剪贴板人工测试通过 | 用户确认的验收记录 |
| `NOT RUN` | 尚未执行，或缺少批准/权限 | 不得用其他状态替代 |

**禁止用 `ENGINEERING VERIFIED` 冒充 `USER GUI VERIFIED`。** 未获批准的 GUI 测试全部标 `NOT RUN`；P0 文档与工程验收报告不得声称四条真实用户旅程已经通过。

## 1. 测试目标

1. 证明核心逻辑（模型、配置、迁移、编排、错误、脱敏）在无 UI 下正确。
2. 证明 Provider 协议/SSE/错误映射在 Mock 下稳定。
3. 证明 OCR/坐标/段落算法在固定 fixtures 上可重复。
4. 证明构建链在 CLT-only 环境可复现。
5. 明确哪些必须人工验收，不用自动化结果冒充。

## 2. 测试金字塔

```text
                 ┌──────────────────────────┐
                 │ 人工 GUI 验收（需批准）   │  权限/窗口/热键/真实截图
                 ├──────────────────────────┤
                 │ 集成测试（无头）          │  SQLite/Keychain/Vision/图像
                 ├──────────────────────────┤
                 │ 契约测试（Mock HTTP）     │  Provider/SSE/错误/超时
                 ├──────────────────────────┤
                 │ 单元测试（Swift Testing） │  模型/算法/配置/脱敏
                 └──────────────────────────┘
```

## 3. 单元测试

| 模块 | 用例 | 断言 |
|---|---|---|
| CoreKit/Models | `TranslationRequest/Result/OCRRegion` Codable 往返 | 字段/语言/坐标不丢 |
| CoreKit/Config | 默认配置、未知字段、版本迁移 | 向后兼容；不崩溃 |
| Storage/Migrations | 空库→v1→v2；重复执行 | 幂等；版本表正确 |
| Storage/Keychain | 写入/读取/删除；测试 service 隔离 | 不残留；错误可读 |
| Capture/Pasteboard | 多 item/多类型（text/RTF/HTML/PNG/fileURL）快照与恢复 | 类型、顺序、数据一致；changeCount 仅用于并发检测 |
| Capture/Pasteboard | 惰性提供者/超大图片无法快照 | 放弃回退；原剪贴板未清空；不发送 ⌘C |
| Capture/Pasteboard | 模拟复制超时/目标不响应 | 超时清理；快照恢复；无悬挂 Task |
| Capture/Pasteboard | 用户同时执行新复制 | 不覆盖用户新内容；记录事件 |
| Capture/Pasteboard | secure input/密码管理器/Terminal | 不发送 CGEvent；返回 `secureInput` |
| Capture/Pasteboard | 回退默认关闭 | AX 失败直接提示；不触碰剪贴板 |
| Capture/Shortcut | KeyCombo 解析/序列化/冲突 | 非法组合拒绝；冲突可检测 |
| Capture/Positioner | 多屏/负坐标/刘海/边缘 | 面板完全可见；夹取正确 |
| Capture/Coordinates | points↔pixels/翻转 y | Retina 1x/2x 误差 0 |
| OCR/Paragraph | 行/段/空文本/乱序；多列/表格为 P2 基线 | P0 只断言行分组与阅读顺序；P2 记录多列/表格结果 |
| OCR/QR（P1） | 固定二维码/无码图 | payload/box 正确；P0 不验收 |
| Translation/Markdown | 代码块/列表/链接/恶意 HTML | 安全渲染；不执行脚本 |
| Translation/Redaction | 假 Key/Bearer/Cookie/URL query | 导出零命中 |
| Orchestrator | 快/慢/失败/取消；架构上限 12 的单元测试 | 部分成功；无悬挂 Task；P0 不做 12 并发压力测试 |
| Plugin/Manifest | 非法 identifier/路径穿越/缺字段 | 拒绝；错误可读 |

## 4. 契约测试（Mock HTTP）

使用 `URLProtocol` 或本地 `URLSession` stub，不访问真实网络。

| 场景 | 输入 | 期望 |
|---|---|---|
| OpenAI 非流式 | 200 JSON | 解析 text/usage；无崩溃 |
| OpenAI SSE | `data:` 分块 + `[DONE]` | 增量回调；结束后完整文本 |
| 401 | 错误 JSON | `providerAuth`；提示检查 Key |
| 429 | `Retry-After: 30` | `rateLimited(retryAfter:30)`；不自动重试 |
| 500 | HTML/空体 | `network`/`decoding`；可重试 |
| 超时 | 延迟 5s，超时 200ms | `timeout`；Task 取消 |
| 取消 | 用户取消 | `cancelled`；无回调泄漏 |
| 恶意大响应 | 10MB 文本 | 限流/截断；不 OOM |
| 非法 URL | `file://`/`javascript:` | 拒绝；不请求 |
| 代理错误 | TLS 失败 | 区分 TLS/网络；不绕过证书 |

每个 Provider 适配器至少：成功、401、429、5xx、超时、畸形 JSON 六类。

## 5. 集成测试（无头）

### 5.1 SQLite

- 临时目录 DB；WAL；并发读写；迁移；历史分页；导出。
- 断言：无明文 Key；删除后无残留（VACUUM 可选）。

### 5.2 Keychain

- 使用独立 `service=com.lingobar.tests.<uuid>`；写入假值；读取；删除；清理。
- 不在测试输出中打印值。

### 5.3 Vision OCR

固定 fixtures：

| Fixture | 内容 | 断言 |
|---|---|---|
| `mixed-en-zh.png` | 英文标题+中文句子+英文句子 | 文本包含关键词；坐标容差 ±2% |
| `rotated-90.png` | 旋转 90° | 方向纠正后文本正确 |
| `low-contrast.png` | 浅灰字 | 尽力识别；不崩溃 |
| `multi-column.png` | 两列 | P2 基线；V1 可能合并，记录而不强行通过 |
| `table.png` | 简单表格 | P2 基线；V2 保留结构；P0 只文本 |
| `qr.png` | URL 二维码 | P1；payload 正确；P0 不验收 |
| `blank.png` | 空白 | 空结果；不崩溃 |

> 注意：本机探针在 DSH `workspace-write` 沙箱下，Vision `.accurate` 曾报 `nilError`/`unknownError`，`.fast` 可用；在 `danger-full-access` 下 `.accurate` 正常。判定为测试沙箱对系统 OCR 模型/XPC 的限制，不是 App 运行时限制。OCR 测试应在普通终端/获准的完整访问下运行；若在沙箱内失败，先复测再判定代码问题。

### 5.3.1 Scientific OCR 专项

只使用合成图片与公开许可样本，不使用用户私人科研文件。每张图必须有独立 ground-truth 文本。

| Fixture 类别 | 至少包含 | 断言/记录 |
|---|---|---|
| 论文图表 | 图注、坐标轴标签、图内标注 | CER/WER；阅读顺序；bbox 误差 |
| 材料成分 | NiTi、B2、B19′、Ti89.5Cr3Sn7.5 | 化学式/相名关键 token 正确率 |
| 数值与单位 | 20 K、300 °C、MPa、J·kg⁻¹·K⁻¹ | 数字、单位、上下标 token 正确率 |
| 数学符号 | 希腊字母、上下标、特殊字符 | 逐字符 CER；失败样本显式记录 |
| 科研表格 | 成分、温度、力学性能 | 行列顺序；单元格合并是否失败 |
| 双栏论文 | 两栏正文与栏间图注 | 阅读顺序；栏间分离 |

指标定义：

- **CER**：字符级编辑距离 / ground-truth 字符数。
- **WER**：词级编辑距离 / ground-truth 词数；CJK 可按字/词切分并注明。
- **关键 token 正确率**：化学式、单位、数值、希腊字母等预定义 token 的完全匹配率。
- **阅读顺序**：按 ground-truth 段落/行顺序计算最长公共子序列或 Kendall tau，并记录失败位置。
- **bbox 误差**：预测框与 ground-truth 框的 IoU/中心偏移；按图像宽高归一化。

边界：不把复杂公式的语义理解作为 Vision OCR 的承诺。上下标、特殊符号或公式结构识别失败时，明确记录原始输出与失败类型，**不得自动修正后假装 OCR 正确**。

### 5.4 截图坐标

- 不实际抓屏；用 `CGImage` + 合成矩形测试：
  - 1x/2x scale；
  - 负坐标屏；
  - 旋转/镜像（如支持）；
  - 选区超出屏幕边界。
- 断言裁剪区域与预期像素一致。

### 5.5 窗口布局

- `NSHostingView` 离屏渲染为 `NSImage`（不显示窗口）。
- 断言：最小/最大宽度、最大高度、字体缩放、长文本滚动。
- 不做像素级 UI 快照对比（字体/系统版本易漂移）；只做尺寸/约束断言。

### 5.6 性能测量（无头）

| 指标 | 起点 | 终点 | 记录 |
|---|---|---|---|
| `hotkey_to_panel_visible` | 热键事件进入 | 面板基础界面可见 | p50/p95，至少 5 次 |
| `selection_acquisition` | 开始取词 | 得到文本/明确失败 | p50/p95 |
| `provider_first_token` | 请求发出 | 首个流式 chunk | 按 Provider |
| `provider_completion` | 请求发出 | 完整文本/错误 | 按 Provider |
| `ocr_total` | 截图完成 | OCR 结果可用 | 按分辨率 |

- 150ms 只适用于 `hotkey_to_panel_visible`，不含取词、网络、OCR。
- 报告必须写测量环境（macOS 版本、机型、Mock/本地 Provider）与实际值；不得只写目标值。
- 无法无头测量的项（真实面板可见、真实截图）标 `NOT RUN`，转人工清单。

## 6. 构建测试

```bash
# 1. 编译
swift build --scratch-path .build

# 2. 测试（CLT + Swift Testing）
CLANG_MODULE_CACHE_PATH="$PWD/.build/clang-cache" \
swift test \
  --cache-path "$PWD/.build/swiftpm-cache" \
  --scratch-path "$PWD/.build" \
  -Xswiftc -F -Xswiftc /Library/Developer/CommandLineTools/Library/Developer/Frameworks

# 3. Release
swift build -c release --scratch-path .build-release

# 4. 组装 .app
./scripts/build-app.sh

# 5. 校验
file build/LingoBar.app/Contents/MacOS/LingoBar
codesign --verify --deep --strict build/LingoBar.app
```

- `swift test` 在 DSH 沙箱内可能因 `sandbox-exec` 失败；这是环境限制，不是测试失败。记录实际命令与环境。
- CLT 无 XCTest；测试文件必须 `import Testing`，不要 `import XCTest`。
- 构建脚本必须可在干净目录重建；不依赖用户 `~/Library` 缓存。

## 7. 覆盖率

| 范围 | 目标 | 说明 |
|---|---|---|
| CoreKit | ≥ 80% | 模型/配置/错误/脱敏 |
| TranslationKit | ≥ 85% | 编排/解析/错误映射 |
| OCRKit | ≥ 75% | 段落/坐标/QR |
| CaptureKit | ≥ 70% | 坐标/剪贴板/快捷键组合 |
| UI | 不做行覆盖率 | 以布局断言 + 人工验收 |

> CLT 的 `llvm-cov` 可用性需 P0 验证；若不可用，先用测试清单与人工审查，不伪造覆盖率。

## 8. 权限测试矩阵（人工，需批准）

| 权限 | 初始状态 | 操作 | 期望 |
|---|---|---|---|
| 辅助功能 | 未授权 | 触发划词 | 提示去系统设置；不崩溃；不自动弹窗 |
| 辅助功能 | 已授权 | Safari/Preview/VS Code 取词 | 文本正确；默认不碰剪贴板 |
| 剪贴板回退 | 默认关闭 | AX 失败后触发划词 | 提示改用输入/截图；不发送 ⌘C |
| 剪贴板回退 | 用户开启 | 富文本/图片/文件/多 item 取词 | 恢复类型与顺序；用户新复制不被覆盖 |
| 剪贴板回退 | 用户开启 | 惰性/超大内容 | 放弃回退；原剪贴板未清空 |
| 屏幕录制 | 未授权 | 触发截图 | 提示；不黑屏崩溃 |
| 屏幕录制 | 已授权 | 多屏/Retina/窗口框选 | 选区/截图正确 |
| 自动化 | 未授权 | AppleScript | 错误可读；不阻塞主程序 |
| 自动化 | 已授权 | `request` JSON | 返回 JSON；字段正确 |
| 麦克风 | 未授权 | 语音输入（若 P3） | 提示；不崩溃 |

## 9. 人工 GUI 验收清单（未经批准不执行）

1. 菜单栏图标显示/隐藏；点击菜单项。
2. 全局快捷键注册、冲突提示、修改后立即生效。
3. Safari/Preview/Notes/VS Code 划词；Terminal secure input 不取词；剪贴板回退默认关闭。
4. 用户开启回退后，剪贴板含富文本/图片/文件/多 item 时取词，恢复后逐项粘贴验证；同时手动复制新内容，确认不被旧快照覆盖。
5. 截图：单屏、多屏、负坐标、Retina、窗口自动框选、Esc 取消。
6. 悬浮窗：位置、宽度、最大高度、字体缩放、点外部关闭、钉住跨 Space、全屏 App 上方。
7. OCR：中英混排、旋转、低对比度、自动复制；二维码（P1）、连续识别（P2）另列。
8. 多 Provider：1 成功/1 401/1 超时；错误卡片可展开；重试。
9. 断网/代理/证书错误；本地模型可用。
10. 权限引导：从设置跳转系统设置；授权后无需重启（若系统要求重启则提示）。
11. AppleScript/Shortcuts/Raycast/PopClip（P2）。
12. 插件安装/运行/超时/卸载（P2）。
13. 原图翻译样本 20 张（P2），按质量基线评分。
14. 科研 OCR 合成样本：图表/成分/单位/符号/表格/双栏，人工核对 CER/WER/token/顺序/bbox。
15. 安装包/签名/公证/Gatekeeper（P3）。

## 10. 测试数据与隐私

- 只用合成图片、公开样例、假 Key；不使用用户文档/剪贴板/账号。
- 测试日志写入临时目录；测试后删除。
- 不在 CI 输出中打印请求体/响应体/Key。
- 真实 Provider 抽测必须用户提供测试 Key 并明确授权；优先 Mock。

## 11. 退出标准

### P0

- 单元/契约/集成测试全绿；构建脚本成功。
- 四条主链路在 Mock/本地模型下达 `ENGINEERING VERIFIED`；`USER GUI VERIFIED` 在批准前为 `NOT RUN`。
- 历史默认关闭时，数据库不出现原文/译文记录。
- 五项性能指标分别有至少 5 次采样记录。
- 密钥扫描零命中；错误分类覆盖 401/429/5xx/超时/取消。
- 人工清单中“必须 P0”的项经用户批准并记录结果；未测项标 `NOT RUN`，不得标通过。

### P1/P2/P3

- 每个里程碑新增测试与回归；Provider/插件变更必须补契约测试。
- P3 发布前：完整矩阵回归、性能基线、签名/公证、安装/卸载、隐私审查。
