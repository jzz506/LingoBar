# PROVIDER_COMPATIBILITY

版本：Phase 0.1 / 2026-11-24
范围：翻译/OCR/TTS Provider 的授权方式、能否供第三方应用使用、官方限制与 LingoBar 推荐接入方式。
原则：**会员订阅 ≠ 通用 API 权限**；不能合规复用的，明确不支持，不强行实现。

## 0. 结论摘要

1. **没有发现任何“消费级 AI 会员可合法当第三方 App 通用 API”的通用方案。**
   - ChatGPT Plus、Claude Pro/Max、Gemini AI Pro/Ultra、Qwen Plus/Pro、GLM Coding Plan、Kimi 会员、GitHub Copilot 的订阅权益，均绑定各自官方产品/工具，不是通用推理 API。
   - OpenAI 的 “Sign in with ChatGPT” 额度共享是官方机制，但只对 **participating tools** 开放；LingoBar 是否可加入为 `UNVERIFIED`，P0 不依赖它。
2. **合规路径只有三类：**
   - 用户自备 **API Key**（按量计费/官方免费层）；
   - **本地模型**（Ollama / LM Studio，零 Key）；
   - 官方明确允许第三方接入的 **OAuth/设备码/额度共享**（目前未确认适用于 LingoBar）。
3. **不建立中转后端**：LingoBar 不代管 Key、不转售额度、不共享账号；客户端直连 Provider。
4. **默认不产生费用**：首次启动不自动启用付费 Provider；只有用户配置 Key 并主动翻译才发起请求。

## 1. 证据等级

| 代码 | 含义 |
|---|---|
| `O` | 官方页面/官方仓库，已抓取正文 |
| `O-S` | 官方页面存在，但正文被 403/JS 遮挡；仅用搜索摘要，标“未逐字确认” |
| `S` | 二手来源（第三方文章/社区/镜像 README） |
| `P` | 本机 SDK/编译探针，仅证明技术接口存在 |
| `U` | 未验证；不得当作事实 |

## 2. 硬性合规规则（实现必须遵守）

1. 不抓取、不存储、不转发用户的 Cookie、Session、私有 Token、OAuth refresh token。
2. 不逆向非公开接口；不伪造客户端身份；不绕过用量/地域/账号限制。
3. 不把 Coding Plan、IDE 订阅、CLI 额度当作通用 API。
4. 不把会员凭证写入日志、崩溃报告、配置导出或错误消息。
5. 未经用户明确确认，不调用可能产生费用的 API；不在后台自动重试付费请求。
6. 不共享/转售/池化 API Key；每个用户使用自己的 Key。
7. Provider 的条款/价格会变；实现中显示官方文档链接与“以官方为准”。

## 3. 消费级会员兼容性

| Provider | 用户可能持有的会员 | 官方授权方式 | 能否供第三方应用使用 | 官方限制/关键事实 | LingoBar 推荐 | 证据 |
|---|---|---|---|---|---|---|
| OpenAI | ChatGPT Plus（$20/月） | ChatGPT 账号登录；**不是 API** | **否**（Plus 本身）；额度共享仅限 participating tools | 官方帮助明确 API usage is separate and billed independently；Plus 不含 API | 用 OpenAI API Key；不接 ChatGPT 账号 | `O` <https://help.openai.com/en/articles/6950777-what-is-chatgpt-plus> |
| OpenAI | ChatGPT Pro/Business | API credits 权益 | **可能**（需领取官方 API credits） | `developers.openai.com/api/docs/guides/chatgpt-api-credits` 返回 403；搜索摘要称 Pro $100/$200/$500 档对应每月 $100/$200/$500 API 额度，Business 按席位 | 引导用户领取官方 credits，仍以 API Key 接入；不把订阅当 API | `O-S` |
| OpenAI | “Sign in with ChatGPT” 额度共享 | 官方 OAuth/授权，用户明确同意共享 included allowance | **条件性**：仅 participating tools | 不得共享账号凭证/转售；LingoBar 是否可加入未确认 | P0 不实现；仅保留未来评估 | `O-S`/`U` |
| Anthropic | Claude Pro/Max/Ultra | Claude 账号登录 Claude Code/apps | **否**（通用 API） | 订阅额度在 Claude 与 Claude Code 共享；Claude Code 与 API 是两个计费系统；设置 `ANTHROPIC_API_KEY` 会改用 API 计费；Max/Ultra 的 monthly API credits 不能用于 Claude Code/apps | 用 Anthropic Console API Key | `O` <https://support.claude.com/en/articles/11145838-use-claude-code-with-your-pro-max-or-ultra-plan> |
| Google | Gemini AI Pro/Ultra；Gemini CLI/Code Assist | Google 账号登录 Gemini CLI/Code Assist | **否**（通用 API） | Gemini CLI 额度：Code Assist Individual 1000 请求/人/日；AI Pro 1500/日；AI Ultra 2000/日；属于 CLI/Code Assist 产品 | 用 Gemini API Key（免费层/付费）或 Vertex AI | `O` <https://raw.githubusercontent.com/google-gemini/gemini-cli/main/docs/resources/quota-and-pricing.md> |
| 阿里云 | Qwen Plus/Pro（Qwen Code） | Qwen Account with Subscription 登录 Qwen Code | **否**（通用 API） | 官方 Qwen Code README 支持订阅登录，也支持 API/Ollama/vLLM；订阅授权绑定 Qwen Code | 用 DashScope/Model Studio API Key | `O` <https://raw.githubusercontent.com/QwenLM/qwen-code/main/README.md> |
| 智谱 | GLM Coding Plan | 官方指定工具内使用 | **否** | 官方明确：在除规定工具外调用 API 不能享用 Coding 套餐额度；支持 Claude Code/Codex/OpenCode/WorkBuddy/ZCode/AutoClaw 等 | 用 BigModel 标准 API Key；免费 GLM-4-Flash 需用户自行申请 | `O` <https://docs.bigmodel.cn/cn/coding-plan/overview> |
| 月之暗面 | Kimi 会员 / Kimi Code | Kimi 产品登录 | **否**（通用 API） | Kimi API 官方明确“按量计费、不提供订阅制方案”，与 Kimi 会员/Kimi Code 区分 | 用 Kimi API Key | `O` <https://platform.kimi.com/docs/pricing/chat> |
| GitHub | Copilot Individual/Business | GitHub 账号/license，IDE 内使用 | **否** | 官方社区讨论称 Copilot 目前不提供 public API/API key，不能程序化访问代码建议；第三方称 Copilot SDK 可驱动 CLI，但不是 raw completions endpoint | 不接 Copilot 订阅；不把 Copilot 当翻译 API | `O`/`S` <https://github.com/orgs/community/discussions/156263> |
| Apple | 无会员 | 系统 `Translation` 框架 | **是**（本地系统能力） | 需 macOS 15+；语言包可用性由系统决定；`TranslationSession(installedSource:target:)` 需 macOS 26 | 作为 P0 可选 Provider；15–25 用 `.translationTask` 桥接 | `P`/`U`（运行时待验） |
| Ollama | 无 | 本地 HTTP | **是** | 本地 `http://localhost:11434/v1`；API key 被忽略；云端需 `OLLAMA_API_KEY` | P0 直接接本地 | `O` <https://docs.ollama.com/api/openai-compatibility> |
| LM Studio | 无 | 本地 HTTP | **是** | 本地 `http://localhost:1234/v1`；无需云 Key | P0 直接接本地 | `O` <https://lmstudio.ai/docs/developer/openai-compat> |

### 3.1 关于 “Sign in with ChatGPT”

- 官方描述的是：符合条件的用户可授权 participating tools 使用其 included OpenAI allowance，需明确同意，不得共享账号凭证或转售。
- 这**不是**“所有第三方 App 都能用 Plus 额度”。
- LingoBar 没有加入该计划；P0 不实现账号登录/OAuth。若未来官方开放申请，再评估：
  - 是否需要客户端注册/审核；
  - 是否需要后端换取 token（与“无后端”冲突）；
  - 额度、隐私、审计要求是否可接受。

### 3.2 关于 “Coding Plan”

- GLM Coding Plan 的官方条款是最明确的负面证据：**只能在指定工具/环境使用，不能当通用 API**。
- Qwen Code、Gemini CLI、Claude Code、Copilot 的订阅同理：它们是“产品内权益”，不是“通用推理 API”。
- LingoBar 不会通过伪装 User-Agent、逆向 CLI 协议、复用 CLI token 来绕过。

## 4. 标准 API / 本地模型接入表

| Provider | 接入方式 | 认证 | 计费 | 第三方 App 可用 | LingoBar 阶段 | 备注/证据 |
|---|---|---|---|---|---|---|
| OpenAI-compatible（通用） | 自定义 base URL + `/v1/chat/completions` | `Authorization: Bearer <key>` | 按端点 | 是 | P0 | 一个适配器覆盖兼容端点；不承诺各家全部字段 |
| OpenAI（命名预设） | `https://api.openai.com/v1` | `Authorization: Bearer <key>` | 按 token | 是 | P1（预设） | 官方 API；模型/价格以官方为准；P0 可手动填兼容端点 |
| Anthropic | `https://api.anthropic.com`（Messages API） | `x-api-key` | 按 token | 是 | P1（原生适配器） | 与 Claude 订阅分开计费；P0 不实现 |
| Google Gemini | Gemini API / Vertex AI | API Key / OAuth | 免费层+按量 | 是 | P1（原生适配器） | 免费层限额以 ai.google.dev 为准；P0 不实现 |
| DeepSeek | `https://api.deepseek.com`（OpenAI 格式）；`/anthropic`（Anthropic 格式） | Bearer | 按 token | 是 | P1（预设） | 官方支持 JSON/Tools/Responses/Anthropic API；Vision 仅 flash；P0 可手动填兼容端点 |
| Kimi | Kimi API（官方文档） | API Key | 按量 | 是 | P1（预设） | 无订阅制；具体 base URL/兼容性以官方 API 参考为准（`U` 未逐字抓取） |
| 智谱 GLM | BigModel API | API Key | 按 token | 是 | P1（预设） | Coding Plan 不可用；标准 API 可用；P0 可手动填兼容端点 |
| 阿里 Qwen | DashScope/Model Studio OpenAI-compatible | API Key（地域绑定） | 按量/免费额度 | 是 | P1（预设） | base 形如 `https://{WorkspaceId}.cn-beijing.maas.aliyuncs.com/compatible-mode/v1`；跨地域 Key 会 401 |
| Ollama | `http://localhost:11434/v1` | 无（本地） | 免费 | 是 | P0 | 云端 `https://ollama.com/v1` 需 `OLLAMA_API_KEY` |
| LM Studio | `http://localhost:1234/v1` | 无（本地） | 免费 | 是 | P0 | 支持 `/v1/models`、`/v1/responses`、`/v1/chat/completions` 等 |
| OpenRouter 等聚合器 | OpenAI-compatible | API Key | 按其规则 | 是（若条款允许） | P1 可选 | 不默认启用；用户自担条款/费用 |
| 火山翻译 | 官方机器翻译 API | AK/SK 或 API Key | 按量/免费额度 | 是 | P1 | 具体签名以官方文档为准 |
| 腾讯翻译君 | 官方 API | SecretId/SecretKey | 按量/免费额度 | 是 | P1 | 需 TC3 签名 |
| 阿里翻译 | 官方 API | AccessKey | 按量/免费额度 | 是 | P1 | 与 DashScope 是不同产品 |
| 百度翻译 | 官方 API | APPID/密钥 | 按量/免费额度 | 是 | P1 | 需 MD5 签名 |
| 有道翻译 | 官方 API | APP Key/Secret | 按量 | 是 | P1 | 需签名 |
| 彩云小译 | 官方 API | Token | 按量 | 是 | P1 | 以官方文档为准 |
| 小牛翻译 | 官方 API | API Key | 按量/免费额度 | 是 | P1 | 以官方文档为准 |
| Google Cloud Translation | 官方 API | Service Account/API Key | 按量/免费额度 | 是 | P1 | 与 Gemini 不同产品 |
| Azure Translator | 官方 API | Subscription Key | 按量/免费额度 | 是 | P1 | 区域端点 |
| Amazon Translate | 官方 API | IAM | 按量/免费额度 | 是 | P1 | 需 AWS 签名 |
| DeepL | 官方 API | Auth Key | 按量/免费额度 | 是 | P1 | Free/Pro 端点不同 |

> 传统 API 的签名/地域/价格差异大；P1 为每家建立契约测试与 Mock，真实 Key 抽测需用户授权。表中只确认“官方 API 可供第三方应用调用”，不承诺当前免费额度。

**四态区分（不得混为一谈）**：

| 代码 | 含义 | P0 是否承诺 |
|---|---|---|
| `C` | 接口协议兼容（OpenAI-compatible 等） | 是（通用适配器） |
| `D` | 官方文档明确支持该接入方式 | 是（有链接/证据） |
| `M` | Mock 契约测试通过 | 是（P0 验收） |
| `V` | 真实 API 已用真实 Key 验证 | **否**；需用户单独授权与自备 Key |

本表的 P0/P1 是计划阶段，不等于已 `V`。P0 只承诺 `C/D/M`；`V` 必须在用户提供 Key 并明确同意后单独测试，且测试请求应最小化、记录费用风险。

**P0-006 实现状态（2026-11-24）**：

| 能力 | 状态 | 证据/边界 |
|---|---|---|
| 通用 OpenAI-compatible 适配器 | `C/D/M` | 端点、请求、非流式、SSE、错误映射；契约测试用 stub，无真实请求 |
| Ollama 本地适配器 | `C/D/M` | `http://localhost:11434/v1`；仅 loopback；无 Key；未启动时返回可读错误 |
| LM Studio 本地适配器 | `C/D/M` | `http://localhost:1234/v1`；仅 loopback；无 Key；未启动时返回可读错误 |
| Mock 适配器 | `M` | 确定性输出、延迟/错误/取消；零网络/零凭证 |
| 首次启动默认 | 已实现 | 仅 Mock 启用；本地 preset 关闭且无 model；远程付费不创建/不调用 |
| Keychain 凭证注入 | 已实现（测试隔离） | `provider:<id>:apiKey`；生产 service 未被测试触碰 |
| 真实 API `V` | **NOT RUN** | 未读取真实 Key、未发送真实网络请求；需单独批准 |
| Apple Translation | `C/D/M`（P0-008） | macOS 15+ 可用性检查；26+ 系统 session；不自动下载；真实翻译 `V=NOT RUN` |

## 5. 推荐接入顺序

### P0（最小可用）

1. **Mock Provider**：测试/离线演示；永不联网。
2. **OpenAI-compatible**：一个适配器覆盖 OpenAI、DeepSeek、Kimi、GLM、Qwen、OpenRouter 等；用户填 base URL/model/key。
3. **Ollama / LM Studio**：本地零 Key，作为默认“无费用”路径。
4. **Apple Translation**：macOS 15+ 系统能力；无 Key；**可选，不阻塞 P0**；失败/不可用不影响其他 Provider。

> P0 适配器共 **5 个**：Mock、OpenAI-compatible、Ollama、LM Studio、Apple Translation（可选）。矩阵中的 PRV-72 是连接测试/错误/流式能力，PRV-71 企业代理/网关为 P1，均不计入 5 个适配器。

架构上限保留 12 个并发 Provider；P0 首轮验收只用 3 个代表性 Mock（快、慢、失败），不做压力测试，也不为证明架构能力提前引入复杂并发。

### P1（完整度）

5. 命名预设（OpenAI/DeepSeek/Kimi/GLM/Qwen）与传统翻译 API（火山/腾讯/阿里/百度/有道/彩云/小牛/Google/Azure/Amazon/DeepL）。
6. 云 TTS（火山/腾讯/Google/Microsoft）。
7. Anthropic / Gemini 原生适配器（P1 单独开发与验证）。
8. 企业代理/网关（认证、mTLS 等；P0 通用适配器仅支持简单 BaseURL/HTTP 代理）。

### P2（高级）

9. 插件 Provider（Bob 插件子集），由用户自行安装并承担风险。
10. 官方 OAuth/额度共享（仅当 Provider 开放第三方 App 计划，且不需要自建后端）。

## 6. 费用与调用安全

- **首次启动**：只启用 Mock/本地模型；付费 Provider 默认关闭。
- **首次调用**：显示“将向 X 发送文本，可能产生费用”，用户确认后可勾选“不再提示”。
- **重试**：仅对网络/5xx/429 做有限退避；不对 401/402/403 自动重试；不后台批量重试。
- **限额**：每 Provider 可设每分钟请求上限；默认 12 个服务并发，但单 Provider 串行/限流。
- **取消**：面板关闭/新请求取消所有在途请求；已发出的计费请求无法撤回，UI 不承诺退款。
- **日志**：只记录 Provider ID、状态码、耗时、请求 ID；不记录原文/译文/Key。
- **导出**：配置导出剔除 Key；导出前再次扫描。

## 7. 本机 DSH 元数据说明

只读检查（未读取/输出任何凭证）：

- `~/.dsh/quota-config.json` 的 `enabledProviders`：deepseek、antigravity、codex、kimi、qwen、opencode_go。
- `providerOrder` 还包含 cursor、github_copilot、openai_billing、claude、glm、minimax、volcengine、custom_api，但多数 `enabled=false`。
- DSH profile 的默认 provider 为 `qwen-token-plan-cn`，subagent 另有 qoder/qfmodel、workbuddy/hy4free、commandcode 等。

**解释**：这些只说明本机 DSH 的配置与订阅跟踪，**不等于** LingoBar 可以复用其会员授权，也不代表这些服务允许第三方 App 直连。报告中不出现密钥、Token、Cookie、账号姓名。

## 8. 未解决问题

| 问题 | 状态 | 下一步 |
|---|---|---|
| OpenAI “Sign in with ChatGPT” 是否向 LingoBar 开放 | `U` | 关注官方 participating tools 申请；P0 不做 |
| ChatGPT Pro/Business API credits 具体规则 | `O-S`（页面 403） | 用户侧引导；不以未确认额度做产品承诺 |
| Gemini API 免费层精确限额 | `O-S` | 以 ai.google.dev 当前页面为准；代码不硬编码限额 |
| Kimi API base URL/OpenAI 兼容细节 | `U` | P0 适配器先按官方 API 参考实现，契约测试补齐 |
| Qwen OAuth 2000 请求/日 | `S` | 不作为产品事实；只用 DashScope API Key |
| GLM 免费模型可用性 | `S` | 用户自行申请；不内置共享 Key |
| 传统 API 当前价格/免费额度 | `O`（会变） | P1 实现时逐家核对，UI 显示“以官方为准” |
| Apple Translation 在 14/15 的运行时行为 | `P`/`U` | P0 实测；不可用则禁用并提示 |

## 9. 决策记录

- **D-01**：不实现 ChatGPT/Claude/Gemini/Qwen/GLM/Kimi 的会员账号登录。原因：官方条款不支持通用 API，且抓取/逆向违反项目约束。
- **D-02**：P0 以 OpenAI-compatible + 本地模型为主。原因：一个适配器覆盖多家，零后端，易测试。
- **D-03**：不内置任何第三方共享 Key。原因：违反 Provider 条款、无法控制费用与滥用。
- **D-04**：Apple Translation 作为可选本地 Provider，不作为唯一系统翻译。原因：最低系统 15+，且语言包/运行时未完全验证。
- **D-05**：传统 API 放 P1。原因：签名/地域/错误模型差异大，P0 先保证主链路。
- **D-06**：插件 Provider 放 P2。原因：需要 XPC 隔离与用户信任模型，不能直接在主进程跑第三方 JS。
