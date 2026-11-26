# P0-016 TEST REPORT

版本：P0-016 / 2026-11-26

## 1. 执行摘要

| 项目 | 结果 |
|---|---|
| 全量 Swift Testing | **381 passed, 0 failed** |
| CoreKit | 206 |
| TranslationKit | 125 |
| OCRKit | 33 |
| AcceptanceTests | 17 |
| Debug build | 通过 |
| Release `.app` | 约 3.4 MB，arm64，Info.plist lint，ad-hoc codesign 通过 |
| 真实网络 | 未执行 |
| 真实 GUI | 未执行 |
| 真实 Key / 生产 Keychain | 未读取、未写入 |
| CoreKit 覆盖率 | 78.85%，**BLOCKED**（目标 80%） |
| Provider 覆盖率 | 90.52%（目标 90%） |
| TranslationKit 覆盖率 | 90.31%（目标 85%） |

## 2. 新增/重点测试

### 2.1 阿里云百炼

| 测试 | 断言 |
|---|---|
| 地域 Endpoint | Singapore/Beijing/Virginia/Hong Kong/Japan 主机正确；Tokyo 无 Workspace 返回 nil |
| Legacy Endpoint | `dashscope.aliyuncs.com` 可用，路径归一化 |
| Bearer | `Authorization: Bearer <synthetic>`，不写入日志 |
| 请求 | `POST /compatible-mode/v1/chat/completions`，model/messages/stream |
| 缺 Key | `missingCredential`，不发送请求 |
| 目录分页 | `output.total`、`models[]`、多页、空页 |
| 目录过滤 | 只保留 text generation 能力（有 capabilities 时） |
| 跨区 | HTTP 401 `invalid_api_key` 映射为 unauthorized，不泄漏 body |

### 2.2 Command Code

| 测试 | 断言 |
|---|---|
| OpenAI 路由 | `/chat/completions`，Bearer，模型正确 |
| Anthropic 路由 | `/messages`，`max_tokens`，Anthropic body |
| 未知模型 | 明确报错，不静默降级 |
| 手动覆盖 | `options.apiFormat` 优先于前缀 |
| 目录 | `data`/`models` 两种 schema；元数据推断；空目录 |
| 目录错误 | 401/malformed/空响应 映射 typed error |
| SSE | Anthropic `content_block_delta` → delta；usage/completed |
| 缺 Key | 不发送请求 |

### 2.3 设置与 Key

| 测试 | 断言 |
|---|---|
| 配置持久化 | providerConfigurations/defaultProviderID 往返 |
| 禁用默认 | 清空 `defaultProviderID` |
| Key 隔离 | 只写注入的 credential store；AppSettings/JSON/description 无 Key |
| 草稿 | 输入草稿不进入持久化 |
| 独立启停 | 一个 Provider 禁用不影响另一个 |
| 刷新/测试 | 目录请求；失败文案；状态更新 |
| Endpoint | 拒绝 userinfo/query 凭证/明文 HTTP（loopback 例外） |
| 地域/Workspace | 更新后重建 Endpoint，不丢 Key |

### 2.4 工作流

| 测试 | 断言 |
|---|---|
| 默认 Provider | 两个 Mock，默认 second 时只返回 SECOND |
| 并行回退 | 无默认时保留 P0-007 并行策略 |
| 四条链路 | Selection/Input/Screenshot Translation/Screenshot OCR 仍为 APP-LEVEL ENGINEERING VERIFIED |
| 失败/取消 | 部分成功、全失败、超时、取消、空输入、空 OCR 不回归 |

## 3. 覆盖率

| Target | Lines | 目标 | 结果 |
|---|---|---|---|
| CoreKit | 1935/2454 = **78.85%** | ≥80% | **BLOCKED** |
| TranslationKit | 2395/2652 = **90.31%** | ≥85% | PASS |
| Provider | 1737/1919 = **90.52%** | ≥90% | PASS |
| OCRKit | 577/610 = **94.59%** | ≥75% | PASS |
| LingoBarApp | 2466/4374 = 56.38% | 无行目标 | 记录 |

CoreKit 未达标仍来自 ScreenCaptureKit/AX/Carbon/NSEvent/OSLog 系统适配器；未排除文件、未降低门槛、未用 Mock 冒充生产覆盖。

## 4. 未运行

- 真实阿里云/Command Code 请求（无真实 Key、无费用授权）。
- 真实菜单栏/设置窗口/Keychain 生产 service/Provider 状态刷新/连接测试。
- 真实流式渲染、悬浮面板、AX、截图、快捷键、剪贴板。
- 本地 Ollama/LM Studio。

以上均为 `USER GUI VERIFIED NOT RUN` 或 `NOT RUN`，不得写成通过。

## 5. 复现

```bash
cd /Users/zhizhengju/Documents/LingoBar
bash scripts/verify.sh
```

覆盖率使用 `llvm-cov` 对 `.build-p0-016-cov4` 的 `default.profdata` 做 lcov 合并；详细命令见 `docs/COVERAGE_REPORT.md`。