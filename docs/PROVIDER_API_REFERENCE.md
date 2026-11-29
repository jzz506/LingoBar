# PROVIDER_API_REFERENCE

版本：P0-016 / 2026-11-26

本文件只记录公开官方文档可核验的接口事实，以及明确标注的证据等级。未执行任何真实请求；所有“未核验”项不得在产品文案中写成已支持。

## 证据等级

- **OFFICIAL**：官方文档明确写出。
- **OFFICIAL-SNIPPET-UNVERIFIED**：官方页面片段明确，但完整行为/错误 schema 未完整展示。
- **SECONDARY**：第三方文章、社区实测或非官方来源。
- **UNVERIFIED**：未找到足够证据，不得作为承诺。

## 1. 阿里云百炼（Model Studio / DashScope）

来源：

- OpenAI 兼容接口：<https://www.alibabacloud.com/help/en/model-studio/compatibility-of-openai-with-dashscope>（Last Updated 2026-11-24）
- 模型列表：<https://www.alibabacloud.com/help/en/model-studio/list-models>
- 模型页：<https://www.alibabacloud.com/help/en/model-studio/models>（2026-11-25）

### Endpoint

Workspace 专属 OpenAI-compatible base：

| 地域 | Base URL |
|---|---|
| Singapore | `https://{WorkspaceId}.ap-southeast-1.maas.aliyuncs.com/compatible-mode/v1` |
| Virginia | `https://{WorkspaceId}.us-east-1.maas.aliyuncs.com/compatible-mode/v1` |
| Beijing | `https://{WorkspaceId}.cn-beijing.maas.aliyuncs.com/compatible-mode/v1` |
| Hong Kong | `https://{WorkspaceId}.cn-hongkong.maas.aliyuncs.com/compatible-mode/v1` |
| Japan | `https://{WorkspaceId}.ap-northeast-1.maas.aliyuncs.com/compatible-mode/v1` |

旧域名仍可用（OFFICIAL）：

- Beijing：`https://dashscope.aliyuncs.com`
- Singapore：`https://dashscope-intl.aliyuncs.com`
- Hong Kong：`https://cn-hongkong.dashscope.aliyuncs.com`

注意：官方兼容页的 Beijing 行存在笔误（写成 `ap-southeast-1`），同页迁移说明明确 Beijing 使用 `cn-beijing`。实现以迁移说明为准，并在代码中把该差异记录为证据。

### 认证与地域

- `Authorization: Bearer <API Key>`。
- API Key 与地域绑定；用错地域的 Endpoint 会返回 HTTP 401 `invalid_api_key` / `Incorrect API key provided`（OFFICIAL）。
- Workspace ID 只在 Workspace 专属域名中使用；没有 Workspace 时使用旧域名。

### 聊天请求

`POST {base}/chat/completions`

```json
{
  "model": "qwen3.8-flash",
  "messages": [
    {"role": "system", "content": "..."},
    {"role": "user", "content": "..."}
  ],
  "stream": true,
  "stream_options": {"include_usage": true}
}
```

- `system` 只能是第一条 message（OFFICIAL）。
- 非流式：`choices[0].message.content`；`usage.prompt_tokens/completion_tokens/total_tokens`。
- 流式：`data: {...}` 行，`choices[0].delta.content`，结束 `data: [DONE]`；`stream_options.include_usage=true` 时最后 chunk 带 `usage`。
- 错误 body：`{"error":{"message","type","param","code"}}`。
- 状态码：400 请求非法；401 Key/地域错误；429 限流/额度；500 服务错误；503 过载。

### 模型列表

官方分页接口（OFFICIAL）：

`GET https://{WorkspaceId}.{region}.maas.aliyuncs.com/api/v1/models?page_no=1&page_size=100`

- `Authorization: Bearer <API Key>`。
- 响应含 `output.total` 与 `output.models[]`；按页读取，直到收集完或达到上限。
- 官方模型页示例（2026-11-25）：`qwen4-max`、`qwen3.7-plus`、`qwen3.8-flash`、`deepseek-v4-pro-0813`、`deepseek-v4.1-flash`、`glm-5.3`、`kimi-k3`、`MiniMax-M2.5`。这些只是名称示例，不代表免费额度或本机可用。
- OpenAI-compatible `GET {base}/models` 的存在性有第三方/OpenAPI 证据，但未在官方兼容页明确写出：**SECONDARY / UNVERIFIED**。实现优先官方 `/api/v1/models`，同时允许手动模型 ID。

## 2. Command Code Provider API

来源：

- Provider 文档：<https://commandcode.ai/docs/provider>
- 发布说明：<https://commandcode.ai/blog/command-code-provider-api>（2026-05-21）

### Endpoint 与认证

- Base：`https://api.commandcode.ai/provider/v1`
- 认证：`Authorization: Bearer $CMD_API_KEY`
- API Key 在 Command Code Studio 创建；Provider API 仅 Pro 计划及以上，使用计划/credits/usage（OFFICIAL）。
- 端点：
  - `POST /chat/completions`：OpenAI Chat Completions，供 OpenAI/开源模型使用。
  - `POST /messages`：Anthropic Messages，供 Anthropic 模型使用。
  - `GET /models`：live model catalog。

每个模型必须走与其 API 格式匹配的端点。官方称 API 会校验端点；发错端点返回 request error。第三方报告为 HTTP 400（SECONDARY）。

### 请求

OpenAI 路由：

```json
{
  "model": "deepseek/deepseek-v4-flash",
  "messages": [{"role": "user", "content": "Hello."}]
}
```

Anthropic 路由：

```json
{
  "model": "claude-sonnet-4-6",
  "max_tokens": 1024,
  "messages": [{"role": "user", "content": "Hi"}]
}
```

- 直接用 HTTP 时 Anthropic 路径是 `/provider/v1/messages`；Anthropic SDK 的 base 用 `https://api.commandcode.ai/provider`，SDK 会补 `/v1/messages`。
- 两个路由都支持流式（OFFICIAL-SNIPPET-UNVERIFIED：抓取到的官方片段只写到“supports streaming”，没有完整 SSE 事件序列）。
- Anthropic SSE 事件/错误 body 的精确 schema 未核验；实现按 Anthropic Messages 标准事件解析，但报告中必须标 **UNVERIFIED**，不能声称已对 Command Code 实测。

### 模型列表

- 官方：`GET /provider/v1/models` 返回 live catalog；未在抓取文本中给出完整 schema。
- 第三方实测（2026-10，SECONDARY）：
  - `GET /provider/v1/models?view=client` 返回 `catalogVersion`、`refreshAfterSeconds: 900` 和约 101 个模型；每项含 `minimumPlan`。
  - 不带 `view` 约 93 个模型，无计划字段。
- 因 schema 不完整，实现采用宽容解析：接受 `data` 或 `models` 数组，读取 `id`，可选 `name/display_name/endpoint/api/format/protocol/api_format/type/provider`，并据此推断 API 格式；无法判定时返回 nil，让调用方要求手动选择，不静默降级协议。
- 模型与端点兼容关系来自模型元数据/前缀；官方未给出完整映射表，属 **UNVERIFIED**。

## 3. 实现映射

| 能力 | 阿里云百炼 | Command Code |
|---|---|---|
| 翻译协议 | OpenAI Chat Completions | OpenAI Chat Completions 或 Anthropic Messages |
| 认证 | Bearer API Key | Bearer API Key |
| 流式 | 官方支持 | 官方称支持，细节 UNVERIFIED |
| 模型发现 | 官方 `/api/v1/models` | 官方 `/models`，schema UNVERIFIED |
| 手动模型 ID | 支持 | 支持 |
| 连接测试 | 模型目录请求（鉴权 + 可达性） | 模型目录请求（鉴权 + 可达性） |
| Key 存储 | Keychain | Keychain |
| 真实调用 | 未执行 | 未执行 |

## 4. 未核验/不做承诺

- 未对两家服务发起真实网络请求；未验证真实 Key 的额度、计费、速率限制或地区限制。
- 未验证 Command Code Anthropic SSE 的精确事件名、usage 字段、错误 body。
- 未验证阿里云 OpenAI-compatible `GET /models` 的官方支持状态。
- 未实现 OAuth、会员订阅复用、Cookie/Token 抓取或非公开接口。
## 8. P0-017B Command Code 模型身份修订（2026-11-27）

Command Code `/models` 条目必须同时保留：

- `id`：真实 API model ID，例如 `deepseek/deepseek-v4.1-flash`；请求体只能使用该值。
- `name`：展示名，例如 `DeepSeek V4.1 Flash (latest)`；仅用于 UI。
- `supported_endpoints`：例如 `["/chat/completions","/responses","/messages"]`；用于协议路由，不能只靠模型名前缀。

路由规则：

1. 用户显式 `apiFormat` 优先；
2. `automatic` 且仅 `/messages` → Anthropic Messages；
3. 同时含 `/chat/completions` 与 `/messages`：Claude 系 → Anthropic，其余 → OpenAI Chat Completions；
4. 仅 `/responses` 或空 → 拒绝，提示用户显式选择，不静默降级。

请求必须使用 `id`。旧实现把展示名与 id 混在同一个 `model` 字段中，没有阻止展示名进入请求；P0-017B 已把 `model`、`modelDisplayName`、`apiFormat`、`supportedEndpoints` 分开保存。官方错误 envelope 的 `type/code/param/message` 与 request id 会被解析并脱敏写入 Diagnostics；不得记录 Key、Authorization、原文或完整 body。

### 8.1 旧配置迁移（P0-017B-R2，2026-11-29）

真实 400 证明：旧配置可能把展示名（甚至重复三次）写入 `model`。因此“保存时分开字段”还不够，请求前必须做 catalog-backed 归一化：

1. 对 `alibaba` / `commandcode`，请求前读取 `/models`（短缓存）。
2. 将 `model` 按换行拆分、去空行、折叠空白、去重；先精确匹配 id。
3. 再按 id/displayName 归一化匹配；只接受唯一命中。
4. 唯一命中 → 更新 `model`、`modelDisplayName`、`apiFormat`、`supportedEndpoints` 并持久化。
5. 0 命中或多命中 → 阻止请求，要求重新选择；不得猜测、不得发送展示名。
6. 已带独立 `modelDisplayName` 且 `model != displayName` 的新配置直接通过，不重复查目录。

两条路由（OpenAI `/chat/completions`、Anthropic `/messages`）都使用归一化后的同一个 API id；协议由 catalog 元数据决定，不由展示名决定。
