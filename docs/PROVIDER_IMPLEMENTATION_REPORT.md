# PROVIDER_IMPLEMENTATION_REPORT

版本：P0-016 / 2026-11-26

## 1. 范围

P0-016 在 P0-015 的 Composition Root 与四条 App 工作流之上，接入两个正式 Provider：

- 阿里云百炼（Model Studio / DashScope），OpenAI-compatible。
- Command Code Provider API，支持 OpenAI Chat Completions 与 Anthropic Messages 两种协议。

本轮不调用真实 API、不读取真实 Key、不启动 GUI、不申请权限。所有 Provider 请求测试使用注入的 `HTTPTransport` 与合成 Key。

## 2. 架构

```text
SettingsView
  └─ SettingsModel
       ├─ AppSettings.providerConfigurations / defaultProviderID
       ├─ KeychainProviderCredentialStore（Key 只存 Keychain）
       └─ DefaultProviderCatalogService
            ├─ AlibabaModelStudioCatalog
            └─ CommandCodeModelCatalog

AppComposition.makeProduction()
  ├─ ProviderRegistry
  │    ├─ MockProvider（生产禁用）
  │    ├─ Ollama / LM Studio（默认禁用）
  │    ├─ AlibabaModelStudioProvider
  │    └─ CommandCodeProvider
  └─ AppWorkflowCoordinator
       └─ TranslationOrchestrator（默认并行；默认 Provider 启用时仅路由它）

TranslationKit
  ├─ OpenAICompatibleProvider（阿里云、Command Code OpenAI 路由复用）
  ├─ AnthropicCompatibleProvider（Command Code Anthropic 路由）
  ├─ EndpointBuilder（chatCompletionsURL / messagesURL）
  └─ URLSessionTransport / SSE parser
```

## 3. 关键实现

### 3.1 阿里云百炼

- `AlibabaModelStudioRegion` 明确列出五个地域；Workspace 专属主机与 legacy 主机分开。
- Beijing 使用 `cn-beijing`，不采用官方兼容页中误写的 `ap-southeast-1`；代码中保留该证据差异。
- `AlibabaModelStudioProvider` 包装 `OpenAICompatibleProvider(requiresCredential: true)`，调用 `/chat/completions`。
- `AlibabaModelStudioCatalog` 使用官方 `/api/v1/models?page_no&page_size`，最多 5 页，解析 `output.total` 与 `output.models[]`。
- Endpoint 校验只允许文档列出的 maas/legacy 主机，防止把 Key 发送到任意 URL。

### 3.2 Command Code

- Base 固定为 `https://api.commandcode.ai/provider/v1`。
- 按 `options["apiFormat"]` 或模型前缀路由：
  - `claude` / `anthropic` → `/messages`（Anthropic Messages）。
  - `openai` / `deepseek` / `qwen` / `glm` / `kimi` / `moonshot` / `minimax` / `meta` / `mistral` / `google` / `xai` → `/chat/completions`。
- 无法判定格式时抛出明确错误，要求用户手动选择；不静默切换协议，也不把未知模型发给错误端点。
- 模型目录 `GET /models?view=client` 采用宽容解析；元数据不足时 `apiFormat = nil`，由 UI 要求手动选择。

### 3.3 Key 与设置

- `ProviderConfig` 仍然不包含 Key；Key 的 account 固定为 `provider:<id>:apiKey`。
- `ProviderCredentialEditing` 扩展了 Keychain 的 upsert/delete；设置页草稿只存在内存，保存后清空。
- Key 不进入 `AppSettings`、UserDefaults、SQLite、日志或普通导出。
- API Key 输入框默认 SecureField，可显式显示；不会把真实 Key 回填到界面。
- Endpoint 仅允许 HTTPS；loopback HTTP 例外；拒绝 userinfo、query 中的凭证参数。
- 禁用默认 Provider 时清理 `defaultProviderID`；禁用 Provider 不删除配置、不删除 Key。

### 3.4 Provider 路由

`AppWorkflowCoordinator.translate` 从持久化设置读取配置：

1. 过滤 `isEnabled`。
2. 如果 `defaultProviderID` 指向一个已启用 Provider，只调用它。
3. 否则保留 P0-007 的并行策略，最多 12 个。
4. 结果继续进入同一个 `TranslationPanelState`；部分成功、全失败、超时、取消的行为不变。

`Screenshot OCR` 不经过翻译 Provider；OCR 结果只由 `OCRSession`/`OCRPanelCoordinator` 处理。

## 4. 设置 UI

Providers 页现在包含两张可编辑卡片：

- 启用/停用；设默认；显示当前默认。
- Endpoint（阿里云按地域生成；Command Code 固定）。
- 阿里云地域、Workspace ID（可选）。
- Command Code API 格式（Automatic / OpenAI Chat Completions / Anthropic Messages）。
- API Key 的 Secure/Text 切换、显示/隐藏、保存、删除。
- 模型 Picker、手动模型 ID、刷新目录、连接测试。
- 每个 Provider 独立状态与错误文本。
- 启用状态、默认 Provider、模型和 Endpoint 持久化；Key 只写 Keychain。

“连接测试”当前是目录请求（鉴权 + 可达性），不是计费聊天请求；这一点在代码与报告中明确，避免误以为会消耗翻译额度。

## 5. 测试与验证

- 全量：381 tests，0 failures。
  - CoreKit 206
  - TranslationKit 125
  - OCRKit 33
  - Acceptance 17
- 新增测试覆盖：
  - 阿里云五地域/东京 Workspace、Endpoint 校验、Bearer、请求路径/模型、缺 Key、目录分页、跨区 401。
  - Command Code OpenAI/Anthropic 路由、未知模型拒绝、手动覆盖、目录 schema 宽容解析、Anthropic SSE、缺 Key、目录分发。
  - 设置：配置/默认持久化、禁用默认清空、Key 仅写注入 store、draft 不进入 AppSettings/JSON/描述、独立启停、刷新/测试、错误文案、Endpoint 拒绝、地域/Workspace。
  - 默认 Provider 路由：两个 Mock，默认 second，只返回 SECOND。
  - 错误：401/403/429/5xx、空/畸形响应、超时/取消/连接、错误脱敏。
- 覆盖率（llvm-cov，lcov 合并）：
  - TranslationKit 2395/2652 = 90.31%
  - Provider 1737/1919 = 90.52%
  - CoreKit 1935/2454 = 78.85%，仍低于 P0-013 的 80% 门槛，保持 **BLOCKED**；未排除文件、未伪造。
  - OCRKit 94.59%；LingoBarApp 56.38%（UI 无行覆盖率目标）。
- Release `build/LingoBar.app` 约 3.4 MB，arm64、Info.plist、ad-hoc codesign 通过；未启动 App。

## 6. 未验证 / 限制

- 真实阿里云/Command Code 网络请求：**NOT RUN**。
- 真实 API Key、额度、计费、速率限制：**NOT RUN**。
- Command Code Anthropic SSE 的精确事件/错误 schema：**UNVERIFIED**。
- 阿里云 OpenAI-compatible `GET /models`：**SECONDARY / UNVERIFIED**；实现走官方 `/api/v1/models`。
- 真实菜单栏、设置窗口、Keychain 生产 service、Provider 状态刷新与连接测试的 GUI：**USER GUI VERIFIED NOT RUN**。
- 流式增量在真实面板上的渲染：**NOT RUN**；数据层已有 SSE 解析测试。
- 本地 Ollama/LM Studio：仍默认禁用；P0-016 未要求启动它们。

## 7. 安全边界

- 未读取生产 Keychain。
- 未把 Key 写入 Git、日志、报告、UserDefaults 或 SQLite。
- 未调用真实收费 API。
- 未安装系统组件、未注册真实快捷键、未申请权限。
- 未启动 LingoBar.app。
- 测试只使用合成 Key 与注入 transport；secret scan 另行执行。

## 8. 结论

| 项目 | 状态 |
|---|---|
| 阿里云百炼适配器 | ENGINEERING VERIFIED（Mock transport） |
| Command Code 适配器 | ENGINEERING VERIFIED（Mock transport） |
| 设置配置/Keychain | ENGINEERING VERIFIED |
| 默认 Provider 路由 | ENGINEERING VERIFIED |
| 四条 App 工作流接入 | 保持 P0-015 APP-LEVEL ENGINEERING VERIFIED |
| 真实 API / GUI | NOT RUN |
| CoreKit 覆盖率 80% | BLOCKED（78.85%） |