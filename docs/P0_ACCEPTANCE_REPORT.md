# P0 Acceptance Report

- 版本：Phase 0.1 / P0-014 / 2026-11-25
- 基线：`ece48d7dfac386fe2a47a3dead6c27b266b4df9b`（P0-013 收尾）
- 分支：`feature/p0-014-acceptance`
- 环境：macOS 27.0，arm64，Swift 6.4，Command Line Tools only
- 执行方式：全部无头；未启动 App，未显示 GUI，未模拟键鼠，未申请权限，未访问真实剪贴板，未调用收费 API，未读取凭证
- **后续 GUI 更新（2026-11-29）**：P0-015 已补齐输入入口；用户以真实 Command Code Provider 完成一次输入翻译，面板返回 `该合金表现出优异的强度和延展性。`。因此仅“输入翻译”从 NOT RUN 更新为 **USER GUI VERIFIED**；其余链路仍 NOT RUN，不改变本报告对完整产品的 BLOCKED 结论。

## 1. 结论

**P0-014 产品级验收：BLOCKED。** 四条数据链路的集成测试通过，但 App 层没有把取词、翻译编排、截图、输入入口、快捷键和悬浮面板组装成真实用户旅程；GUI 验收全部 `NOT RUN`。

| 层级 | 状态 |
|---|---|
| 四条数据链路（Mock/合成输入） | **ENGINEERING VERIFIED，4/4** |
| App 级产品组装 | **BLOCKED，0/4**：无 composition root、无输入视图、无截图/划词入口、未注册快捷键、未显示面板 |
| 真实用户 GUI 验收 | **1/12（仅输入翻译 PASS，2026-11-29；其余 NOT RUN）** |
| P0-013 CoreKit 覆盖率 | **BLOCKED 保留**：79.31% < 80%，未降阈值、未排除系统适配器、未改写为 PASS |
| 真实本地模型 | **NOT RUN**：Ollama 11434 与 LM Studio 1234 均拒绝连接 |
| 真实网络 Provider / 真实截图 / 真实 AX / 真实剪贴板 | **NOT RUN** |

除已人工验证的输入翻译外，仍不能声称 P0 是“可用的完整产品”。测试证明的是组件之间的数据契约和错误路径；划词、截图翻译、截图 OCR、权限与快捷键仍未由用户完成真实旅程。

## 2. 四条链路的测试证据

新增 `Tests/AcceptanceTests/`，17 个 Swift Testing 测试。测试使用真实的 `SelectionReader`、`TranslationOrchestrator`、`VisionOCRProvider`、`ParagraphBuilder`、`OCRSession`、`TranslationPanelState`、`OCRPanelContent`，仅在系统边界注入 Mock：AX、屏幕捕获、Provider、剪贴板 writer。

| 链路 | 覆盖内容 | 结果 | 产品级阻塞 |
|---|---|---|---|
| Selection Translation | Mock AX 选区 → `SelectionReader` → `TranslationRequest` → Mock Provider → `TranslationResult` → `TranslationPanelState`；空选区不调用 Provider | PASS（2 tests） | `SelectionReader` 未在 App 中实例化；无可触发的划词入口/快捷键 |
| Input Translation | 文本 → Request → Mock Provider → Result → 结果状态；空输入在 Provider 前拒绝 | PASS（2 tests）；**2026-11-29 真实 GUI 输入翻译 PASS** | P0-015 已补输入视图；真实 Provider 链路已人工验证 |
| Screenshot Translation | 合成屏幕 → Mock capture（记录 rect）→ 真实 Vision OCR → 文本整理 → Mock Provider → 翻译结果；label 带 ` · OCR` | PASS（1 test） | 无截图入口、无选区覆盖层接线、未注册截图快捷键 |
| Screenshot OCR | 合成屏幕 → Mock capture → 真实 Vision → `ParagraphBuilder` → `OCRSession` → `OCRPanelCoordinator` → `OCRPanelContent` → Mock writer；raw/段落/自动复制 | PASS（1 test） | `OCRPanelCoordinator` 已定义但未被 App 实例化；无截图入口；面板未显示 |

测试位置：

- `Tests/AcceptanceTests/TestSupport.swift`
- `Tests/AcceptanceTests/EndToEndTests.swift`
- `Tests/AcceptanceTests/FailureRecoveryTests.swift`

运行方式（不启动 App）：

```bash
CLANG_MODULE_CACHE_PATH=/tmp/lingobar-p0-014-cache/clang \
xcrun swift test --scratch-path .build-acceptance --filter AcceptanceTests \
  -Xswiftc -F -Xswiftc /Library/Developer/CommandLineTools/Library/Developer/Frameworks \
  -Xswiftc -load-plugin-library \
  -Xswiftc /Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing/libTestingMacros.dylib
```

结果：**17 tests passed，0 failures**。

## 3. 异常与恢复测试

`FailureRecoveryTests.swift` 的 11 个测试覆盖：

| 场景 | 断言 | 结果 |
|---|---|---|
| 三个 Provider，一快一失败一慢（40 ms 超时） | 1 成功、2 失败；结果顺序稳定；面板只显示成功项 | PASS |
| 全部 Provider 失败 | 面板为可重试错误；detail 不含输入文本、不含 `sk-` | PASS |
| 两个 2 s Provider，50 ms 后取消 | 无悬挂；全部 cancelled/timedOut 或 CancellationError | PASS |
| 未知 Provider 配置 | 单 run `.provider(.unknownProvider("ghost"))`，不拖垮其他 run | PASS |
| 空截图 | `emptyOCR`；Provider 调用次数为 0 | PASS |
| 自动复制关闭 | writer 不写入；内容保留 | PASS |
| writer 写入失败 | OCR 内容保留；`autoCopied=false`；提示复制失败 | PASS |
| 低置信度 0.12 | 披露 `lowConfidenceCount=1`；不改写文字 | PASS |
| 空 Vision OCR | 显示 notice；不写剪贴板 | PASS |
| 8 路并发 OCR | 8 个成功；writer 恰好 8 条且互不重复 | PASS |
| 日志/Provider 错误脱敏 | 不出现 `sk-`/`Bearer`/Authorization 值 | PASS |

## 4. 回归与构建

`bash scripts/verify.sh` 退出 0：

| 检查 | 结果 |
|---|---|
| Debug 构建 | 通过 |
| 全量测试 | **323 passed，0 failed**（CoreKit 180 + TranslationKit 93 + OCRKit 33 + Acceptance 17） |
| Release 构建 | 通过 |
| `.app` | `build/LingoBar.app` 2.3 MB，arm64 |
| Info.plist | `plutil -lint` 通过 |
| ad-hoc 签名 | `valid on disk` / satisfies Designated Requirement |
| 可执行文件 SHA-256 | `0cfa15c731abbaff3176c1a20e00b4d89c310667e4d6b25cdf28c3213eb1b97f` |
| 启动 App / GUI / 权限 / 真实剪贴板 | 未执行 |

## 5. 真实模型边界

只检查本机回环服务，不读取任何 Key，不调用外部网络：

```text
http://127.0.0.1:11434/v1/models  -> curl (7) connection refused
http://127.0.0.1:1234/v1/models   -> curl (7) connection refused
```

因此 Ollama / LM Studio 真实模型翻译为 **NOT RUN**。没有把 Mock 结果写成真实模型结果。

## 6. 产品级缺口（阻塞原因）

代码审计确认：

1. `Sources/LingoBarApp` 只定义了 `OCRPanelCoordinator`，但它没有被 `main.swift` 或其他 App 类型实例化。
2. `SelectionReader`、`TranslationOrchestrator`、`ScreenCapturing`、`FloatingPanelController` 均未在 App 层接线。
3. 没有输入文本框/输入翻译入口。
4. 没有截图入口、选区覆盖层接线或截图快捷键注册。
5. 没有把快捷键 action 连接到取词/截图/翻译/面板显示。
6. 没有显示过真实 `NSPanel`，没有启动 `NSEvent` monitor，没有注册 Carbon hotkey。
7. 菜单栏和设置窗口存在，但没有“翻译一次”的端到端入口。

这些不是测试失败，而是 **产品尚未组装**。要解除 P0-014 的产品级 BLOCKED，需要单独的 P0-015（或后续里程碑）完成 App composition root、输入视图、四个入口、快捷键接线、面板显示与真实 GUI 验收；不能在验收报告里用单元/集成测试替代。

## 7. 安全与合规

- 未读取、打印或导出任何真实凭证。
- 测试使用假 Key（如 `sk-super-secret-1234567890`）验证脱敏；导出/错误 detail 不包含该值。
- 测试剪贴板 writer 是 Mock，未触碰真实 `NSPasteboard`；生产 writer 未被构造。
- 未启动 App，未请求辅助功能/屏幕录制/自动化权限。
- 未调用任何收费 API，未访问真实 Provider 网络。

## 8. P0-013 遗留

CoreKit 覆盖率仍为 **1806/2277 = 79.31%**，低于 80% 目标，状态为 **BLOCKED**。本轮没有：

- 降低阈值；
- 从覆盖率统计中排除系统适配器；
- 用 Mock 分支冒充系统适配器覆盖；
- 把 BLOCKED 改写为 PASS。

## 9. 验收状态定义

- **ENGINEERING VERIFIED**：无头测试或构建证据支持该组件/数据链路的工程行为。
- **USER GUI VERIFIED**：真人在真实 App 中完成操作并记录结果；本轮为 0。
- **NOT RUN**：因权限、GUI、外部服务或安全约束未执行。
- **BLOCKED**：已执行但未达到验收条件，原因明确，且未通过调整口径规避。

## 10. 最终判定

**P0-014 = BLOCKED（产品级）；四条数据链路 = ENGINEERING VERIFIED；真实 GUI = NOT RUN；P0-013 覆盖率 = BLOCKED 保留。** 不建议在未完成 App 接线和人工 GUI 验收前宣称 P0 完成或进入 P1 产品开发。