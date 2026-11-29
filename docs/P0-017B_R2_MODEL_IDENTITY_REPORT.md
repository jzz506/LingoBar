# P0-017B-R2：Command Code 模型身份修复报告

日期：2026-11-29
分支：`feature/p0-017b-r2-model-identity`
基线：`63ef8a1`（P0-017B）

## 1. 结论

**ROOT CAUSE：VERIFIED（本地非敏感配置与真实错误响应相互印证）。**

真实请求体中的 `model` 是展示名，不是 API id：

```text
Model "DeepSeek V4.1 Flash (latest)" DeepSeek V4.1 Flash (latest) is not supported on this endpoint.
Request ID: a6204a7f082b9e4d-SJC
```

本地非敏感配置 `~/Library/Preferences/com.lingobar.LingoBar.plist` 中，Command Code 的持久化值正是重复三次的展示名：

```json
"model": "DeepSeek V4.1 Flash (latest)\n\nDeepSeek V4.1 Flash (latest)\n\nDeepSeek V4.1 Flash (latest)"
```

这不是 Key，也不是用户原文。它直接证明：请求前的配置中 `model` 是 displayName；`OpenAICompatibleProvider` 原样把 `configuration.model` 写入请求体，于是服务器返回 400。

**已修复，并已在 2026-11-29 完成一次真实输入翻译。**

- 原文：`The alloy exhibits excellent strength and ductility.`
- 译文：`该合金表现出优异的强度和延展性。`
- Provider：Command Code
- 模型展示名：`DeepSeek V4.1 Flash (latest)`
- 结果：真实 API 请求成功，悬浮面板显示 1 条结果。

证据截图：[2026-11-29 Command Code 输入翻译成功](evidence/2026-11-29-command-code-input-translation.webp)。

这次成功只证明 **输入翻译链路** 在真实 Provider 下可用；不证明划词翻译、截图翻译、截图 OCR、权限、快捷键或完整产品验收。

## 2. 当前运行 App 与 commit 的关系

修复前检查：

- 仓库 HEAD：`63ef8a1`，message `fix: use Command Code model IDs and add provider diagnostics`。
- `build/LingoBar.app/Contents/MacOS/LingoBar` 的 SHA-256：`c69eb4c434093dd50f0eae68c5e6f7fcfcd8462490b4740fc498781f649d2c5f`。
- 该 SHA 与 P0-017B 报告记录的 Release 可执行文件一致。

因此，失败发生在 **P0-017B 代码**上；不是旧 bundle 混用。P0-017B 修了“写出请求时使用 model 字段”，但没有修“历史配置里 model 字段本身已经是展示名”。

## 3. 逐层追踪

| 层 | P0-017B 行为 | 缺陷 | R2 修复 |
|---|---|---|---|
| `/models` catalog | 解析 `id/name/display_name/supported_endpoints` | R2 前已能解析，但未用于历史配置迁移 | 作为唯一映射依据 |
| 模型选择 | Picker 用 id 作 tag，保存 displayName 到 option | 旧配置可绕过 Picker，直接把展示名保存到 `model` | 保存后仍以 catalog 校验 |
| `ProviderConfig` 持久化 | `model` + `modelDisplayName` 分开 | 旧配置只有 `model`，且值为展示名重复串 | 请求前读取 catalog，唯一映射后回写 |
| 解码/迁移 | 缺失字段用默认值 | 没有“旧 model 值是否为 displayName”的迁移 | 新增 catalog-backed resolver |
| `AppWorkflowCoordinator` | 过滤 enabled，直接交给 orchestrator | 未在发请求前校验 `model` 是否为 API id | resolver 失败则不发请求，显示配置错误 |
| Orchestrator | 按 config 路由 | 本身不解析模型身份 | 不变；拿到的是已修复 config |
| HTTP body | `ChatRequest(model: configuration.model, ...)` | 展示名被原样发送 | resolver 把 `model` 替换为 catalog id |

### 为什么 P0-017B 的 `refreshModels` 没有修复这份配置

旧 `refreshModels` 只做两个精确匹配：

```swift
models.first(where: { $0.id == current || $0.displayName == current })
```

当前值是“展示名 + 两个空行 + 展示名 + 两个空行 + 展示名”，与 `displayName` 不相等，所以既不匹配，也不报错；配置保持原样。P0-017B 的设置 Picker 能保存正确 id，但用户已有的旧配置没有经过 Picker，也没有在启动时自动迁移。真实翻译直接读取了旧值。

## 4. 修复内容

### 4.1 统一的模型选择归一化

新增 `Sources/TranslationKit/Providers/ProviderModelIdentity.swift`：

- `ProviderModelSelectionNormalizer`：
  - 精确 id 优先；
  - 按换行拆分候选，去重并折叠空白；
  - displayName / id 归一化匹配；
  - 唯一匹配才返回；0 个 → `notFound`；多个 → `ambiguous`；
  - 重复三次的展示名会收敛成一个候选。
- `ProviderModelIdentityResolver`：
  - 仅对阿里云百炼与 Command Code 这类有 catalog 的 Provider 生效；
  - 请求前获取 `/models`（5 分钟缓存）；
  - 唯一映射成功 → 更新 `model`、`modelDisplayName`、`apiFormat`、`supportedEndpoints`；
  - 映射失败/歧义 → 抛配置错误，**不发送付费翻译请求**；
  - 对已经带有独立 `modelDisplayName` 且 `model != displayName` 的新配置直接通过，避免每次翻译都查目录。

### 4.2 工作流在发请求前修复

`Sources/LingoBarApp/App/AppWorkflowCoordinator.swift`：

- 在 `translate` 的 loading 之后、orchestrator 之前调用 resolver；
- 修复后的配置回写 `AppSettings`；
- 失败显示 `Model selection needs attention`，保留 Provider label；
- 成功后面板 label 使用修复后的 displayName。

### 4.3 设置页刷新也修复

`SettingsModel.refreshModels` 改用同一个 normalizer：

- 唯一匹配 → 恢复 API id 与元数据；
- 无匹配/歧义 → 清空 `model`，要求重新选择，不保留可能被误发的值。

### 4.4 OpenAI 与 Anthropic 两条路由

resolver 使用 catalog 的 `apiFormat` 和 `supportedEndpoints`，不是模型名前缀：

- 仅 `/messages` → Anthropic Messages；
- 仅 `/chat/completions` → OpenAI Chat Completions；
- 两者都有：Claude 系 → Anthropic，其余 → OpenAI；
- 仅 `/responses` 或未知 → 拒绝，不静默降级。

两条路由的请求体都只使用修复后的 API id。

## 5. 请求协议（修复后）

OpenAI 路由：

```http
POST https://api.commandcode.ai/provider/v1/chat/completions
Authorization: Bearer <Keychain; 本报告不读取、不输出>
Content-Type: application/json
```

```json
{
  "model": "deepseek/deepseek-v4.1-flash",
  "messages": [{"role": "user", "content": "..."}],
  "stream": false
}
```

Anthropic 路由：

```http
POST https://api.commandcode.ai/provider/v1/messages
Authorization: Bearer <Keychain; 本报告不读取、不输出>
Content-Type: application/json
```

```json
{
  "model": "claude-sonnet-4-6",
  "max_tokens": 4096,
  "messages": [{"role": "user", "content": "..."}]
}
```

API id 依据真实模型目录；本报告不硬编码展示名映射表，也不用猜测值替换。

## 6. 回归测试

新增 8 个测试：

- `ProviderModelIdentityTests` 6 个：
  - 重复展示名 → 唯一 API id；
  - 精确 id 优先；
  - 歧义展示名 → 拒绝；
  - 未知选择 → 拒绝；
  - 旧配置 resolver 修复并保留 OpenAI 元数据；
  - Anthropic 路由元数据保持。
- `AppWorkflowTests` 2 个：
  - 旧配置经保存、加载、工作流后，Provider 收到的 `model` 是 API id，持久化也回写 id；
  - 歧义旧配置不调用 Provider，面板显示重新选择错误。
- `ProviderSettingsModelTests` 1 个：
  - catalog refresh 修复旧展示名并显示状态。

全量：**399 tests passed，0 failures**。

- CoreKit 213
- TranslationKit 136
- OCRKit 33
- Acceptance 17

## 7. 构建

`bash scripts/verify.sh` 退出 0。

- Release：`build/LingoBar.app`
- 大小：**3.6 MB**
- 架构：arm64
- Info.plist：lint OK
- 签名：ad-hoc，`valid on disk` / satisfies Designated Requirement
- 可执行文件 SHA-256：`32ba0f787e0ac7c7b790f7b97a3cc4952622ef0f277aab54cb9685f9dd8c8110`

## 8. 真实请求状态

- 修复前真实请求：**FAILED / HTTP 400**，证据见第 1 节。
- 修复后真实请求：**PASS（2026-11-29，输入翻译）**。
- 原文：`The alloy exhibits excellent strength and ductility.`
- 译文：`该合金表现出优异的强度和延展性。`
- 结果：悬浮面板显示 `1 result · Command Code · DeepSeek V4.1 Flash (latest)`。
- 证据：[截图](evidence/2026-11-29-command-code-input-translation.webp)。
- 本轮没有读取或输出 Key，没有重复调用真实 API，没有修改 Keychain。

已归档证据只覆盖输入翻译；其他链路仍按下表保持 NOT RUN。

## 9. 状态矩阵

| 项目 | 状态 |
|---|---|
| 旧配置含展示名的根因 | **VERIFIED** |
| 重复展示名归一化 | ENGINEERING VERIFIED |
| 请求体只使用 API id | ENGINEERING VERIFIED（Mock + 保存/重载回归） |
| 歧义/未知模型不发请求 | ENGINEERING VERIFIED |
| OpenAI 与 Anthropic 路由元数据 | ENGINEERING VERIFIED |
| Command Code 真实翻译（输入翻译） | **PASS（USER GUI VERIFIED，2026-11-29）** |
| 划词翻译 / 截图翻译 / 截图 OCR | **NOT RUN** |
| GUI 配置界面（Refresh/选择/保存） | USER GUI VERIFIED NOT RUN |
| 其他设置页、菜单栏、权限、快捷键、剪贴板 | USER GUI VERIFIED NOT RUN |
| P0-013 CoreKit 80% | **BLOCKED**（未降低门槛） |

P1 未启动。