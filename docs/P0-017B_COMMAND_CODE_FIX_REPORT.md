# P0-017B — Command Code 真实翻译失败修复报告

日期：2026-11-27
分支：`feature/p0-017b-command-code`
基线：`6946772`（P0-017A-R1 修复后）
范围：仅修复 Command Code 真实翻译失败、Provider identity 与诊断缺失；不进入 P1。

> **R2 更新（2026-11-29）**：本报告的 ROOT CAUSE 当时为 PARTIAL；P0-017B-R2 用真实 400 与本地非敏感配置确认旧配置把展示名（重复三次）写入 `model`，请求体原样发送。修复见 [P0-017B_R2_MODEL_IDENTITY_REPORT.md](P0-017B_R2_MODEL_IDENTITY_REPORT.md)。

## 1. 结论

**ROOT CAUSE：PARTIAL（代码路径已修复，服务器 400 的具体 envelope 未取得）。**

已确认并修复三个独立缺陷：

1. **模型身份没有作为一等数据保存。** 旧实现只保存 `ProviderConfig.model`，展示名只存在于内存中的模型目录；一旦持久化值被写成展示名（例如 `DeepSeek V4.1 Flash (latest)`），请求就会把展示名当作 API model ID 发出。旧代码没有“展示名不得进入请求”的硬校验。
2. **HTTP 错误 envelope 被丢弃。** 旧 `checkStatus` 只保留 status，Command Code 返回的 `error.message/type/code/param` 与 request id 没有被解析，因此无法判断 400 是模型名、端点协议还是请求体问题。
3. **失败时面板主动清空 Provider label。** `showError` 调用 `panelStore.setProviderLabel(nil)`，因此即使请求已经到达某个 Provider，header 仍显示 `No provider`。

修复后请求使用模型目录的 `id`，绝不使用展示名；`supported_endpoints` 参与协议路由；不再静默降级；失败保留 Provider 名称并写入脱敏诊断。

**未证明的部分：** 旧构建没有记录 400 响应体，因此不能声称已经看到服务器具体错误码。需要一次用户授权的受控真实重试来确认线上成功；在那之前只能记为 **ENGINEERING VERIFIED / LIVE API NOT RUN**。

## 2. 证据链

### 2.1 模型元数据

Command Code 官方 Provider API 的模型目录同时提供：

- `id`：API 请求必须使用的模型 ID，例如 `deepseek/deepseek-v4.1-flash`；
- `name`：展示名，例如 `DeepSeek V4.1 Flash (latest)`；
- `supported_endpoints`：例如 `/chat/completions`、`/responses`、`/messages`。

旧 `CommandCodeModelCatalog.Entry` 没有 `supported_endpoints` 字段；旧 `ProviderModelDescriptor` 也没有该字段。旧 `SettingsView` 的 Picker 用 `Text(displayName).tag(id)`，但只把 `id` 写入 `model`；没有保存展示名或端点元数据。这样无法在后续请求前验证“当前 model 到底是 id 还是展示名”。

### 2.2 路由与请求

修复后的路由规则：

- 用户显式选择 `OpenAI` 或 `Anthropic`：按显式选择；
- `automatic` 且 `supported_endpoints` 只有 `/chat/completions`：OpenAI；
- 只有 `/messages`：Anthropic；
- 同时包含两者：Claude 系模型走 Anthropic，其余走 OpenAI；
- 只有 `/responses`：不猜测，抛出“model API format is unknown”，要求用户显式选择。

DeepSeek V4.1 Flash 的元数据同时包含 chat/messages，走 OpenAI Chat Completions：

```http
POST https://api.commandcode.ai/provider/v1/chat/completions
Authorization: Bearer <Keychain 中的 Key>
Content-Type: application/json

{"model":"deepseek/deepseek-v4.1-flash","messages":[{"role":"user","content":"..."}],"stream":false}
```

请求体不包含展示名、Key、温度、最大 token（默认由服务端决定）。

### 2.3 Provider identity

旧失败路径：

```swift
private func showError(...) {
    panelStore.setProviderLabel(nil)   // ← 清空
    panelStore.setContent(.error(...))
}
```

修复：`translate` 在发起请求前计算 `initialLabel`（单 Provider 时追加 `modelDisplayName`），失败路径不再清空；成功路径复用同一 label。回归测试 `failureKeepsProviderLabel` 验证失败面板仍显示 `Broken Provider`。

### 2.4 诊断

新增 `ProviderDiagnostics`，只在请求完成/失败时记录：

- provider id、model id、host+path、API format；
- HTTP status、request id、error type/code/param、脱敏 message、duration。

不记录 Key、Authorization、原文、译文或完整 body。OpenAI 与 Anthropic 错误 envelope 都解析；日志落 `LogBuffer.shared`，可在 Diagnostics 页查看/导出，导出仍经过二次脱敏与 fail-closed 扫描。

## 3. 代码变更

| 文件 | 变更 |
|---|---|
| `Sources/TranslationKit/Providers/ProviderModels.swift` | `ProviderModelDescriptor.supportedEndpoints` |
| `Sources/TranslationKit/Providers/ProviderContract.swift` | `requestRejected(status:requestID:message:)`、`ProviderHTTPErrorDetail`、`ProviderHTTPErrorParser`、`ProviderDiagnostics` |
| `Sources/TranslationKit/Providers/OpenAICompatibleProvider.swift` | 诊断注入、错误 body 解析、model trim、请求 duration |
| `Sources/TranslationKit/Providers/AnthropicCompatibleProvider.swift` | 同上，使用 Messages endpoint |
| `Sources/TranslationKit/Providers/CommandCodeProvider.swift` | `supported_endpoints` 路由、目录解析、诊断传递、未知协议拒绝 |
| `Sources/LingoBarApp/App/AppWorkflowCoordinator.swift` | 初始 Provider label、失败保留 label |
| `Sources/LingoBarApp/UI/SettingsModel.swift` | 保存 id/displayName/apiFormat/supportedEndpoints；手动输入清展示名；刷新规范化 |
| `Sources/LingoBarApp/UI/SettingsView.swift` | 模型 Picker 按 id 查找 descriptor，保存完整元数据 |

## 4. 测试

新增：

- `Tests/TranslationKitTests/ProviderDiagnosticsTests.swift`（5）：supported_endpoints 路由、目录 id/name/endpoints、请求体使用 id、400 envelope 脱敏、诊断不含 Key。
- `Tests/TranslationKitTests/ProviderIntegrationTests.swift` 更新：missing-key 使用 `InMemoryProviderCredentialStore`，避免测试触碰生产 Keychain（此前 `SecItemCopyMatching` 在测试进程等待 securityd，导致套件挂起）。
- `Tests/CoreKitTests/AppWorkflowTests.swift`：`failureKeepsProviderLabel`。
- `Tests/CoreKitTests/ProviderSettingsModelTests.swift`：`modelIdentityPersistence` 与手动输入清除展示名。

全量：**390 tests passed，0 failures**（CoreKit 210 + TranslationKit 130 + OCRKit 33 + Acceptance 17）。

## 5. 构建与验证

`bash scripts/verify.sh --coverage` 退出 0：

- Release `build/LingoBar.app` 约 3.5 MB；
- arm64；Info.plist lint；ad-hoc codesign `valid on disk` / satisfies DR；
- 可执行文件 SHA-256：`c69eb4c434093dd50f0eae68c5e6f7fcfcd8462490b4740fc498781f649d2c5f`；
- 未启动 App/GUI，未调用真实 API，未读取/打印 Key。

P0-013 CoreKit 覆盖率门槛仍为 **BLOCKED**；本次新增测试只增不减，未调整门槛或排除系统适配器。

## 6. 受控真实重试（等待用户执行）

1. 打开 LingoBar Settings → Providers → Command Code；
2. 确认已启用、设为默认；
3. 模型必须显示 `DeepSeek V4.1 Flash (latest)`，实际 model ID 应为 `deepseek/deepseek-v4.1-flash`；
4. 执行一次划词或输入翻译；
5. 若仍失败，打开 Diagnostics，导出脱敏日志；日志应包含 `provider=commandcode`、`model=deepseek/deepseek-v4.1-flash`、`status=...`、`request_id=...`、`error_code=...`，不含 Key/原文；
6. 将日志中的这些字段（不要提供 Key）反馈，以便确认服务器 400 的最终原因。

在受控重试成功前，本报告不会把“真实 Command Code 翻译”标记为通过。

## 7. 状态矩阵

| 项目 | 状态 |
|---|---|
| 模型 id/展示名分离 | ENGINEERING VERIFIED |
| supported_endpoints 路由 | ENGINEERING VERIFIED |
| 请求体使用 id | ENGINEERING VERIFIED |
| HTTP 400 envelope 解析 | ENGINEERING VERIFIED（Mock） |
| 失败保留 Provider identity | ENGINEERING VERIFIED |
| 诊断脱敏/可导出 | ENGINEERING VERIFIED（Mock） |
| Command Code 真实成功 | **NOT RUN** |
| GUI 错误展示 | USER GUI VERIFIED NOT RUN |
| P0-013 CoreKit ≥80% | **BLOCKED** |