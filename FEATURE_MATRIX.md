# FEATURE_MATRIX

版本：Phase 0.1 / 2026-11-24
基线：Bob 1.22.0（build 265），2026-11-17 发布。
本矩阵共 **96 项**，每项都有阶段、证据等级与 Bob Pro 限制说明；**不因分阶段开发而从最终目标删除**。

> 矩阵定位：这是长期功能参考与兼容性追踪清单，**不代表 96 项都必须在 P0 完成**。P0 只承诺四条核心旅程（跨应用划词、输入框翻译、截图翻译、截图 OCR）及其基础设施；其余按阶段推进。Bob 1.22.0 是参考基线，不是逐项复制的合同。

## 0. 证据等级

| 代码 | 含义 |
|---|---|
| `O-DOC` | Bob 官方文档/官方 changelog 明确描述 |
| `O-STR` | Bob 1.22.0 安装包内字符串/Info.plist/脚本接口可观察，未启动 GUI |
| `P` | 本机 SDK 头文件、`swiftinterface` 或无头编译/运行探针验证 |
| `S` | 二手来源（第三方文章、商店页截图），仅作参考 |
| `U` | 未能确认；不得当作事实 |

> Pro 限制说明：Bob 基础版“每天翻译 15 次、OCR 10 次；Pro 终身买断、14 天试用”来自第三方文章/商店页（`S`），官方 FAQ 只确认 Pro 不含第三方服务密钥费用。除特别标注外，本表不把该限额当作逐功能事实。LingoBar **不复制任何 Pro 限制**。

## 1. 翻译（24 项）

| ID | 功能 | Bob 行为/触发 | 权限/依赖 | 难度 | 本地可行 | 阶段 | Bob Pro | 证据 |
|---|---|---|---|---|---|---|---|---|
| TR-01 | 划词翻译 | 选中文本按 `⌥D`；AX 取词；失败时可选回退剪贴板（默认关闭） | 辅助功能；可选剪贴板 | M | 是 | P0 | 基础限额 | O-DOC/O-STR/P |
| TR-02 | 菜单栏划词 | 菜单栏菜单触发同一动作 | 同上 | S | 是 | P0 | 基础限额 | O-STR |
| TR-03 | 输入翻译 | `⌥A` 打开输入框；Enter 翻译 | 无 | S | 是 | P0 | 基础限额 | O-DOC |
| TR-04 | 截图翻译 | `⌥S` 选区→OCR→翻译；可自动框选窗口；Esc/右键取消 | 屏幕录制 | L | 是 | P0 | 基础限额 | O-DOC |
| TR-05 | 原图翻译 | 无默认键；截图后译文原位显示，不开常规窗口；1.19 Beta | 屏幕录制+OCR 坐标 | XL | 部分 | P2 | U | O-DOC |
| TR-06 | 静默划词翻译 | 取词后直接替换/不弹常规窗；无默认键 | 辅助功能+剪贴板 | M | 是 | P1 | 基础限额 | O-DOC |
| TR-07 | 静默输入框翻译 | 可编辑区域直接替换原文；无默认键 | 辅助功能 | M | 部分 | P1 | 基础限额 | O-DOC |
| TR-08 | 剪贴板翻译 | 读取剪贴板文本并翻译 | 剪贴板 | S | 是 | P0 | 基础限额 | O-DOC |
| TR-09 | 自动语言识别 | 自动检测源语言 | NaturalLanguage/Provider | S | 是 | P0 | 基础限额 | O-DOC |
| TR-10 | 第一/第二语言与自动目标 | 目标“自动”时，原文为第一语言→译成第二语言 | 设置 | S | 是 | P0 | 基础限额 | O-STR |
| TR-11 | 语言列表 | 常用语言优先+更多语言子菜单 | 无 | S | 是 | P0 | 基础限额 | O-DOC |
| TR-12 | 多服务并行 | 最多 12 个文本翻译服务同时开启 | 网络/Key | M | 是 | P0 | 基础限额 | O-DOC |
| TR-13 | 每服务触发策略 | 每次翻译/折叠后点击/不自动 | 无 | S | 是 | P1 | 基础限额 | O-STR |
| TR-14 | 服务排序/钉语言栏 | 拖拽排序；钉到语言切换栏 | 无 | S | 是 | P1 | 无 | O-STR |
| TR-15 | 自定义 Prompt | system/user message；变量：原文/原文语言/目标语言 | Provider | M | 是 | P1 | 行业 Prompt 为 Pro（S） | O-DOC |
| TR-16 | 角色/温度/最大 token | 角色设定；采样参数；reasoning 档位；默认不发送多余参数 | Provider | S | 是 | P1 | 无 | O-STR |
| TR-17 | Markdown 结果 | macOS 13+ Markdown；代码块/列表/链接；译文换行可跟随原文 | 渲染器 | M | 是 | P1 | 无 | O-DOC |
| TR-18 | 流式/思考块 | SSE 流式追加；思考折叠；截断/安全拦截提示 | SSE | M | 是 | P0 | 无 | O-DOC |
| TR-19 | 复制/自动复制 | 复制译文；自动复制可设；支持大驼峰/短横线/宏定义格式 | 剪贴板 | S | 是 | P0 | 无 | O-DOC/O-STR |
| TR-20 | 窗口快捷键 | `⌘R/⌘P/⌘W/Esc/⌘+/-`；`⌘S` 收藏为 P1 | 无 | S | 是 | P0 | 无 | O-STR |
| TR-21 | 窗口尺寸/位置 | 宽度可拖、最大高度、位置集合、折叠状态跨重启 | 无 | M | 是 | P0 | 无 | O-STR |
| TR-22 | 点外部关闭 | 点其他应用关闭；钉住时不关 | 全局事件监控 | M | 是 | P0 | 无 | O-STR |
| TR-23 | 窗口层级增强 | 可盖住 Spotlight/Alfred；有取舍 | 窗口层级 | S | 是 | P1 | 无 | O-STR |
| TR-24 | 链接安全确认 | 可疑链接/总是/从不 | 无 | S | 是 | P1 | 无 | O-STR |

## 2. OCR（18 项）

| ID | 功能 | Bob 行为/触发 | 权限/依赖 | 难度 | 本地可行 | 阶段 | Bob Pro | 证据 |
|---|---|---|---|---|---|---|---|---|
| OCR-25 | 截图 OCR | `⇧⌥S` 选区识别 | 屏幕录制 | L | 是 | P0 | 基础限额 | O-DOC |
| OCR-26 | 静默截图 OCR | `⌥C` 识别后直接复制，不显示窗口 | 屏幕录制+剪贴板 | M | 是 | P1 | 基础限额 | O-DOC |
| OCR-27 | 剪贴板 OCR | 剪贴板图片/文件 URL 识别 | 剪贴板 | S | 是 | P1 | 基础限额 | O-DOC |
| OCR-28 | Finder 选图 OCR | Finder 多选图片，无默认键 | 文件读取 | M | 是 | P1 | 基础限额 | O-DOC |
| OCR-29 | 拖图到菜单栏 OCR | 拖 PNG/JPEG 到菜单栏图标 | 拖放 | M | 是 | P1 | 基础限额 | O-DOC |
| OCR-30 | 离线 OCR | Vision 本地；macOS 11+；中英日韩 | Vision | M | 是 | P0 | 无 | O-DOC/P |
| OCR-31 | 连续识别 | 多次识别结果依次拼接 | 状态管理 | M | 是 | P2 | 无 | O-DOC |
| OCR-32 | 二维码 | 自动检测/复制内容；可关 | Vision barcode | S | 是 | P1 | 无 | O-STR |
| OCR-33 | 自动复制 | 默认开；可关 | 剪贴板 | S | 是 | P0 | 无 | O-DOC |
| OCR-34 | 智能段落 | 服务商/Bob 算法；合并/拆分/边框；V1/V2 | 几何算法 | L | 是 | P2 | 无 | O-DOC |
| OCR-35 | OCR Provider | 百度/腾讯/腾讯图片翻译/有道/Google/火山 | 网络/Key | L | 是 | P2 | 无 | O-DOC |
| OCR-36 | 图片语言 | 自动/指定语言 | Vision/Provider | S | 是 | P0 | 无 | O-DOC |
| OCR-37 | OCR 窗口行为 | 复用悬浮窗；钉住/点外关/⌘R/⌘W | 同 TR | M | 是 | P0 | 无 | O-DOC |
| OCR-38 | OCR 与原图翻译协同 | 坐标/像素尺寸/区域信息 | OCR 插件 | L | 部分 | P2 | U | O-DOC |
| OCR-39 | 结果编辑/选择 | 文本可选/编辑/复制 | 无 | S | 是 | P0 | 无 | O-DOC |
| OCR-40 | 隐藏加载提示 | 后台识别不显示 loading | 无 | S | 是 | P1 | 无 | O-STR |
| OCR-41 | 错误详情 | 失败原因/重试/操作 | 无 | S | 是 | P0 | 无 | O-DOC |
| OCR-42 | 多图批量 | Finder 多选按顺序处理 | 文件 | M | 是 | P1 | 无 | O-DOC |

## 3. 词典（5 项）

| ID | 功能 | Bob 行为/触发 | 权限/依赖 | 难度 | 本地可行 | 阶段 | Bob Pro | 证据 |
|---|---|---|---|---|---|---|---|---|
| DICT-43 | ECDICT 导入 | 内置简明英汉词典，340 万词条，需下载资源 | 本地文件/磁盘 | L | 是 | P1 | 无 | O-DOC |
| DICT-44 | 离线查词 | 英文单词/短语查询 | SQLite FTS | M | 是 | P1 | 无 | O-DOC |
| DICT-45 | 句子不支持 | 仅英文查词，不翻译句子 | 无 | S | 是 | P1 | 无 | O-DOC |
| DICT-46 | 相关词高亮 | 部分服务高亮词，点击再翻译 | 渲染 | M | 是 | P1 | 无 | O-STR |
| DICT-47 | 复制词义 | 可选复制到剪贴板 | 剪贴板 | S | 是 | P1 | 无 | O-STR |

## 4. 历史/收藏/配置（7 项）

| ID | 功能 | Bob 行为/触发 | 权限/依赖 | 难度 | 本地可行 | 阶段 | Bob Pro | 证据 |
|---|---|---|---|---|---|---|---|---|
| HIS-48 | 历史保存开关 | 可关闭历史；OCR 默认是否保存待定 | SQLite | S | 是 | P1 | 无 | O-DOC |
| HIS-49 | 容量/清空 | 设置容量、清空历史 | SQLite | S | 是 | P1 | 无 | O-STR |
| HIS-50 | 历史导出 | 导出历史文件 | 文件 | S | 是 | P1 | 无 | O-STR |
| HIS-51 | 收藏/取消 | `⌘S` 或按钮 | SQLite | S | 是 | P1 | 无 | O-STR |
| HIS-52 | 收藏导出/清空 | 导出/清空收藏夹 | 文件 | S | 是 | P1 | 无 | O-STR |
| HIS-53 | 搜索/筛选 | 按文本/语言/服务筛选 | FTS | M | 是 | P1 | 无 | U |
| HIS-54 | 配置导入导出 | 含偏好+插件，不含历史/收藏；明文 | 文件 | M | 是 | P1 | 无 | O-DOC |

## 5. 语音（4 项）

| ID | 功能 | Bob 行为/触发 | 权限/依赖 | 难度 | 本地可行 | 阶段 | Bob Pro | 证据 |
|---|---|---|---|---|---|---|---|---|
| TTS-55 | 离线系统 TTS | AVSpeechSynthesizer；可离线 | AVFoundation | S | 是 | P1 | 无 | O-DOC/P |
| TTS-56 | 云 TTS | 火山/腾讯/Google/Microsoft | 网络/Key | M | 是 | P1 | 无 | O-DOC |
| TTS-57 | 自动朗读原文 | 可开关；选择声音 | TTS | S | 是 | P1 | 无 | O-STR |
| TTS-58 | 声音选择 | 系统/云声音列表 | TTS | S | 是 | P1 | 无 | O-STR |

## 6. Provider（14 项）

P0 的 Provider **适配器为 5 个**：Mock（测试替身，不占矩阵行）、通用 OpenAI-compatible（含自定义 BaseURL/简单 HTTP 代理）、Ollama、LM Studio、Apple Translation（可选，不阻塞）。矩阵 P0 Provider 功能行为 PRV-59/60/68/69/72 共 5 条；其中 PRV-72 是通用连接/错误/流式能力，不是独立适配器。OpenAI/DeepSeek/Kimi/GLM/Qwen 可在 P0 通过通用适配器**手动配置**，命名预设/原生适配/真实 API 验证放 P1；PRV-71 企业代理/网关也放 P1。

| ID | 功能 | Bob 行为/触发 | 权限/依赖 | 难度 | 本地可行 | 阶段 | Bob Pro | 证据 |
|---|---|---|---|---|---|---|---|---|
| PRV-59 | 系统翻译 | Apple Translation；Bob 标 macOS 12.3.1+；LingoBar 15+ 可选，不阻塞 | Translation | M | 是（15+） | P0 | 无 | O-DOC/P |
| PRV-60 | OpenAI-compatible | 自定义 base URL/模型/Key；SSE | 网络/Key | M | 是 | P0 | 无 | O-DOC |
| PRV-61 | OpenAI | GPT 系列；API Key；命名预设/原生适配 | 网络/Key | S | 是 | P1 | 无 | O-DOC |
| PRV-62 | DeepSeek | OpenAI/Anthropic 兼容；API Key；命名预设 | 网络/Key | S | 是 | P1 | 无 | O-DOC |
| PRV-63 | Claude | Anthropic API Key；需原生协议适配 | 网络/Key | S | 是 | P1 | 无 | O-DOC |
| PRV-64 | Gemini | Gemini API Key；需原生协议适配 | 网络/Key | S | 是 | P1 | 无 | O-DOC |
| PRV-65 | Kimi | Moonshot API Key；命名预设 | 网络/Key | S | 是 | P1 | 无 | O-DOC |
| PRV-66 | GLM | BigModel API Key；命名预设 | 网络/Key | S | 是 | P1 | 无 | O-DOC |
| PRV-67 | Qwen | DashScope/Model Studio API Key；命名预设 | 网络/Key | S | 是 | P1 | 无 | O-DOC |
| PRV-68 | Ollama | 本地 `localhost:11434/v1`，零 Key | 本地 | S | 是 | P0 | 无 | O-DOC |
| PRV-69 | LM Studio | 本地 `localhost:1234/v1`，零 Key | 本地 | S | 是 | P0 | 无 | O-DOC |
| PRV-70 | 传统翻译 API | 火山/腾讯/阿里/百度/有道/彩云/小牛/Google/Azure/Amazon/DeepL | 网络/Key | L | 是 | P1 | 无 | O-DOC |
| PRV-71 | 企业代理/网关 | 认证代理、mTLS、企业网关；P0 通用适配器仅支持简单 BaseURL/HTTP 代理 | 网络 | M | 是 | P1 | 无 | O-DOC |
| PRV-72 | 连接测试/错误/流式 | 401/429/5xx/超时分类；SSE | 网络 | M | 是 | P0 | 无 | O-DOC |

## 7. 系统集成（10 项）

| ID | 功能 | Bob 行为/触发 | 权限/依赖 | 难度 | 本地可行 | 阶段 | Bob Pro | 证据 |
|---|---|---|---|---|---|---|---|---|
| INT-73 | 全局快捷键 | 系统级热键；冲突检测 | Carbon | M | 是 | P0 | 无 | O-DOC/P |
| INT-74 | 菜单栏 | 图标/菜单/可隐藏；支持拖图到图标 | NSStatusBar | S | 是 | P0 | 无 | O-STR |
| INT-75 | 开机自启 | 登录项 | SMAppService/用户批准 | S | 是 | P1 | 无 | O-STR/P |
| INT-76 | PopClip | PopClip 扩展调用 | PopClip | M | 部分 | P2 | 无 | O-DOC |
| INT-77 | AppleScript | `request` JSON；Bob 子集 | 自动化权限 | L | 是 | P2 | 无 | O-DOC |
| INT-78 | Raycast | 第三方扩展 BobControl 调用 | Raycast | M | 部分 | P2 | 无 | O-DOC |
| INT-79 | Shortcuts | Shortcuts Events | 自动化权限 | M | 是 | P2 | 无 | O-DOC |
| INT-80 | URL Scheme | `lingobar://` 动作 | 无 | S | 是 | P2 | 无 | O-DOC |
| INT-81 | Finder/Open With | 图片打开方式/拖放 | 文件 | S | 是 | P1 | 无 | U |
| INT-82 | Option+字母兼容 | macOS 15.0–15.2 Beta1 限制；BobHelper | 系统版本 | S | 是 | P2 | 无 | O-DOC |

## 8. 插件（8 项）

| ID | 功能 | Bob 行为/触发 | 权限/依赖 | 难度 | 本地可行 | 阶段 | Bob Pro | 证据 |
|---|---|---|---|---|---|---|---|---|
| PLG-83 | JSCore 运行时 | JavaScriptCore；插件脚本 | JSCore | L | 是 | P2 | 无 | O-DOC/P |
| PLG-84 | info.json/包 | identifier/version/category/name/options | 文件 | M | 是 | P2 | 无 | O-DOC |
| PLG-85 | 翻译插件 | supportLanguages/translate/validate；Markdown | JSCore | L | 是 | P2 | 无 | O-DOC |
| PLG-86 | OCR 插件+坐标 | ocr/supportBoundingBox/boundingBox/像素尺寸 | JSCore | XL | 是 | P2 | 无 | O-DOC |
| PLG-87 | TTS 插件 | tts(query) | JSCore | M | 是 | P2 | 无 | O-DOC |
| PLG-88 | 安装/更新/卸载 | `.bobplugin`/appcast/使用中保护 | 文件/网络 | L | 是 | P2 | 无 | O-DOC |
| PLG-89 | 插件选项/安全存储 | text secure/visible/menu；Key 隔离 | Keychain/JSCore | M | 是 | P2 | 无 | O-DOC |
| PLG-90 | 隔离/超时/网络 | 30–300s 默认 60；取消；WebSocket/定时器；网络策略 | JSCore | L | 是 | P2 | 无 | O-DOC |

## 9. 设置/关于（6 项）

| ID | 功能 | Bob 行为/触发 | 权限/依赖 | 难度 | 本地可行 | 阶段 | Bob Pro | 证据 |
|---|---|---|---|---|---|---|---|---|
| SET-91 | 设置界面 | 分区设置；服务管理 | SwiftUI | M | 是 | P0 | 无 | O-STR |
| SET-92 | 语言设置 | 第一/第二/目标/常用语言 | 无 | S | 是 | P0 | 无 | O-DOC |
| SET-93 | 快捷键自定义 | 录制/冲突/恢复默认 | Carbon | M | 是 | P0 | 无 | O-DOC |
| SET-94 | 日志/错误导出 | 脱敏导出；错误详情 | 文件 | M | 是 | P0 | 无 | O-STR |
| SET-95 | 权限引导 | 屏幕录制/辅助功能/自动化状态 | TCC | M | 是 | P0 | 无 | O-DOC |
| SET-96 | 关于/更新 | 版本/许可/更新检查 | 网络 | S | 是 | P3 | 无 | U |

## 10. 覆盖检查

| 模块 | 项数 | P0 | P1 | P2 | P3 |
|---|---:|---:|---:|---:|---:|
| 翻译 | 24 | 14 | 9 | 1 | 0 |
| OCR | 18 | 7 | 7 | 4 | 0 |
| 词典 | 5 | 0 | 5 | 0 | 0 |
| 历史/收藏/配置 | 7 | 0 | 7 | 0 | 0 |
| 语音 | 4 | 0 | 4 | 0 | 0 |
| Provider | 14 | 5 | 9 | 0 | 0 |
| 系统集成 | 10 | 2 | 2 | 6 | 0 |
| 插件 | 8 | 0 | 0 | 8 | 0 |
| 设置/关于 | 6 | 5 | 0 | 0 | 1 |
| **合计** | **96** | **33** | **43** | **19** | **1** |

检查结论：

- 96/96 有 ID、阶段、证据等级；无未归类功能。
- P0 的 33 项中，多数由同一批基础任务覆盖（取词、窗口、Provider、截图、OCR），不是 33 个独立开发项。
- 所有 Bob 主要功能最终都有阶段；没有因 P0 范围而删除。
- 有意不复制：Pro 每日限额、Pro 行业 Prompt、BobHelper、Bob 私有素材/文案。
- `U` 项：TR-05 的 Pro 归属、OCR-38 的坐标协同细节、HIS-53 的搜索 UI、INT-81 的 Open With 行为、SET-96 的更新机制；P0/P1 前补证或按自定规格实现。

## 11. 例外与不复制项

| 项 | 处理 |
|---|---|
| Bob Pro 每日 15 次翻译/10 次 OCR | 不复制；LingoBar 无付费墙 |
| Bob Pro 行业 Prompt | 不复制文案；允许用户自定义 Prompt |
| BobHelper | 不实现；LingoBar 自行处理 macOS 15 组合键兼容 |
| Bob 品牌/图标/插画/界面截图 | 不使用；独立设计 |
| Bob 内置免费模型额度 | 不转售/不共享 Key；用户自备 API Key 或本地模型 |
| Bob 插件全部私有行为 | 只承诺公开规范子集；差异写入插件文档 |
