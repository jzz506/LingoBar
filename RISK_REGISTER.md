# RISK_REGISTER

版本：Phase 0.1 / 2026-11-24
评分：概率/影响均为 H/M/L；状态：Open / Monitoring / Mitigating / Accepted / Closed。

> Phase 0.1 说明：风险关闭必须有测试/证据，不得仅凭修改文字把 Open 改为 Closed。剪贴板、插件隔离、科研 OCR、Provider 真实 API 验证在本轮均未完成，相关风险保持 Open/Mitigating。

## 1. Top 风险

| 排名 | 风险 | 为什么重要 |
|---|---|---|
| 1 | 原图翻译质量不达预期 | 不是普通 OCR；涉及背景清理、字体匹配、排版，容易“能跑但不可用” |
| 2 | 辅助功能/屏幕录制权限与 AX 覆盖率 | 主链路依赖系统权限；不同 App 的 AX 行为差异大 |
| 3 | 剪贴板恢复破坏用户数据 | 取词回退会临时改写剪贴板；恢复失败可能丢失用户复制内容 |
| 4 | 插件安全与死循环 | JavaScriptCore 无法安全中断；第三方插件可能读密钥/外传数据 |
| 5 | 无 Xcode/签名/公证 | 影响构建、测试、分发；P3 前必须解决 |
| 6 | Provider 条款/价格变化 | 会员不能当 API；API 可能涨价/下线；不能做无法兑现的承诺 |

## 2. 风险表

| ID | 类别 | 风险描述 | 概率 | 影响 | 证据/触发 | 缓解 | 阶段 | 状态 |
|---|---|---|---|---|---|---|---|---|
| R-01 | 法律/品牌 | 界面/图标/文案与 Bob 过近，构成侵权或不正当竞争 | M | H | 设计评审发现相似素材 | 独立设计；不使用 Bob 图标/插画/截图/文案；保留设计来源记录；发布前法律审阅 | 全阶段 | Open |
| R-02 | 权限/AX | 辅助功能未授权或目标 App 不暴露 `kAXSelectedTextAttribute`，划词失败 | H | M | Safari/Electron/Java/PDF 取词失败 | AX 优先 + 选区范围；剪贴板回退默认关闭、用户主动开启；权限引导；失败提示改用输入/截图；逐 App 兼容表 | P0 | Mitigating |
| R-03 | 权限/屏幕 | 屏幕录制未授权/系统升级重置权限，截图失败 | H | M | `CGPreflightScreenCaptureAccess=false` | 检测 + 引导；不自动申请；失败提示；P0 手工权限矩阵；未获批准前 `USER GUI VERIFIED` 为 `NOT RUN` | P0 | Mitigating |
| R-04 | 数据/剪贴板 | 取词回退覆盖用户剪贴板，恢复不完整 | M | H | 富文本/图片/文件/多 item 恢复失败；惰性提供者；用户同时复制 | 回退默认关闭；发 `⌘C` 前完成可快照检查，无法快照则放弃且不清空；覆盖 text/RTF/HTML/PNG/fileURL/多 item；记录 changeCount 并在恢复前复查，用户新内容优先；secure input 不发送；超时/取消/异常清理；明确不承诺字节级恢复；专项测试 | P0 | Mitigating |
| R-05 | 系统/热键 | 全局快捷键冲突、被系统占用、输入法切换 | M | M | `RegisterEventHotKey` 返回冲突；用户按键无响应 | 冲突检测；可自定义；恢复默认；文档说明 macOS 15 Option+字母限制 | P0 | Mitigating |
| R-06 | 窗口 | 悬浮窗被 Spotlight/全屏/多 Space 遮挡；点外部不关闭 | M | M | 全屏 App、Stage Manager、跨屏 | `NSPanel` + collectionBehavior；层级增强可选；全局/本地鼠标监听 + resignKey 双保险；手工矩阵 | P0 | Mitigating |
| R-07 | 功能/原图翻译 | 译文溢出、遮挡、背景脏、字体不匹配，结果不可用 | H | H | P2 样本评测不达标 | 先做“可读优先”的底板方案；字体/字号启发式；失败回退普通 OCR；明确限制；不承诺像素级还原 | P2 | Open |
| R-08 | OCR/排版 | 段落合并错误（多列、表格、竖排），坐标偏移；科研上下标/单位/化学式识别失败 | H | M | 真实截图 golden 测试失败；科研 fixture CER/WER 不达标 | P0 只做基础行分组/阅读顺序；多列/表格/竖排/完整 V2 放 P2；固定 fixtures；CER/WER/token/顺序/bbox 指标；失败显式记录，不自动修正冒充正确；人工抽检 | P0/P2 | Mitigating |
| R-09 | Provider/条款 | 把会员/CLI 额度误当 API，违反条款或很快失效 | M | H | 接入 ChatGPT/Claude/Gemini/Qwen/GLM 账号登录 | 明确只接 API Key/本地；兼容性表；四态 C/D/M/V 区分；代码评审禁止 Cookie/Token 抓取；Provider 适配器隔离 | 全阶段 | Mitigating |
| R-10 | 费用 | 用户不知情调用付费 API，产生账单 | M | H | 首次配置后自动翻译；后台重试 | 付费 Provider 默认关闭；首次调用确认；限额；不后台重试；显示官方价格链接；P0 只用 Mock/本地；真实 API `V` 需用户明确授权与自备 Key | P0 | Mitigating |
| R-11 | 安全/密钥 | API Key 进入日志/配置/崩溃报告 | M | H | 导出配置含 Key；错误消息带 Authorization | Keychain；导出剔除；日志/错误/崩溃报告正则脱敏；测试扫描；代码评审；报告与命令行不回显凭证 | P0 | Mitigating |
| R-12 | 插件/安全 | 恶意/劣质插件读密钥、外传文本、死循环卡死 App | M | H | 插件调用无超时；可访问 Keychain | **XPC 进程隔离 ≠ 操作系统级安全沙盒**：进程边界、Entitlements/沙盒策略、宿主 API 白名单、Keychain 隔离、文件路径限制、网络宿主代理+域名白名单、超时/资源限制、路径穿越/符号链接防护、负向测试；P2 前只设计不实现；未验证前保持 Open | P2 | Open |
| R-13 | 工具链 | 无 Xcode：SwiftData/XCTest/UI 测试/归档不可用 | H | M | `xcodebuild` 失败；宏插件缺失 | P0 用 SQLite3 + Swift Testing + 手工 `.app`；P3 安装 Xcode/证书 | P0/P3 | Accepted（P0） |
| R-14 | 分发 | 无 Developer ID，无法公证/稳定分发 | H | M | 0 valid identities | 本地 ad-hoc；P3 申请证书；文档说明 Gatekeeper 绕过风险 | P3 | Open |
| R-15 | 兼容性 | macOS 14/15/26/27 API 差异，运行时行为与编译探针不一致 | H | M | Apple Translation/ScreenCaptureKit 在低版本失败 | `@available` 分支；最低 14；Apple Translation 15+ 可选且不阻塞；`TranslationSession` 直接 init 仅 26+，15–25 用 `.translationTask`；CI/真机矩阵；降级路径；错误提示 | 全阶段 | Mitigating |
| R-16 | 系统翻译 | Apple Translation 语言包未下载/不可用，用户以为“坏了” | M | M | `LanguageAvailability` unsupported | 状态检查；禁用/提示；不自动下载；其他 Provider 兜底 | P0 | Mitigating |
| R-17 | 需求漂移 | Bob 新版本增加功能，矩阵过期 | H | L | 1.23+ 发布 | 锁定 1.22.0 基线；每季度对照 changelog；矩阵版本化 | 全阶段 | Monitoring |
| R-18 | 词典 | ECDICT 许可证/体积/质量不合适 | M | M | 许可证不兼容；索引过大 | 先审许可证；可选下载；FTS5；不随包分发受限制数据 | P1 | Open |
| R-19 | TTS | 云 TTS 声音/配额变化；系统声音缺失 | M | L | 云 401/429；声音列表为空 | 系统 TTS 兜底；错误提示；声音可用性检测 | P1 | Monitoring |
| R-20 | 性能 | 大图 OCR/12 Provider 并发导致卡顿/内存高；指标口径混淆 | M | M | 1440p+ 图片；慢 Provider；把端到端耗时都叫 150ms | 图片下采样/取消；架构上限 12 但 P0 只验 3 个 Mock（快/慢/失败），不做压力测试；内存预算；signpost；`hotkey_to_panel_visible`/`selection_acquisition`/`provider_first_token`/`provider_completion`/`ocr_total` 分别记录 | P0/P2 | Mitigating |
| R-21 | 测试 | 禁止 GUI/键鼠导致关键路径无法自动验证 | H | M | 权限/窗口/热键只能手工 | 区分 `ENGINEERING VERIFIED`（无头构建/单测/Mock/集成）与 `USER GUI VERIFIED`（批准后真实窗口/快捷键/AX/屏幕/剪贴板）；未批准项标 `NOT RUN`；Mock/契约/坐标/快照测试；不把未测标为通过 | 全阶段 | Accepted |
| R-22 | 集成 | AppleScript/Shortcuts 自动化权限被拒，外部调用失败 | M | L | 用户拒绝自动化 | 可选功能；错误引导；不阻塞主程序；URL Scheme 兜底 | P2 | Mitigating |
| R-23 | 隐私 | 历史/收藏含敏感文本，被误导出/上传 | M | H | 用户导出；崩溃报告；建表即默认记录 | 本地存储；P0 只建 schema，历史/收藏默认关闭，用户主动开启后才写原文/译文；导出明示；默认无遥测；可清空；不记录原文日志 | P0/P1 | Mitigating |
| R-24 | 供应链 | 引入 Sparkle/第三方库带来漏洞/签名风险 | L | H | P3 自动更新 | 最小依赖；锁版本；签名校验；P3 安全评审 | P3 | Open |
| R-25 | 分发/沙盒 | 未来想上 MAS，AX/插件/截图与沙盒冲突 | M | M | MAS 审核/功能失败 | 明确直接分发；MAS 另立项目评估；不在 P0 承诺 | P3 | Accepted |
| R-26 | 预期 | 用户期待“和 Bob 一模一样”，但插件/原图翻译有差异 | H | M | 试用反馈 | PRD 明确差异；功能矩阵标注；插件子集说明；原图翻译限制 | 全阶段 | Mitigating |
| R-27 | 多屏/窗口 | 负坐标屏、刘海、Retina、Stage Manager 下位置/截图错误 | M | M | 多屏测试失败 | 坐标单测；`NSScreen.visibleFrame` 夹取；逐屏覆盖层；手工矩阵 | P0 | Mitigating |
| R-28 | 网络 | 企业代理/证书/TLS 拦截导致 Provider 全部失败 | M | L | 公司网络 | 使用系统代理；自定义 base URL；错误详情区分 TLS/代理；不绕过证书 | P0 | Mitigating |

## 3. 触发即停

出现以下情况，暂停开发并报告用户：

- 需要抓取 Cookie/Token、逆向非公开接口才能继续。
- 需要自动申请权限、模拟键鼠、修改系统快捷键。
- 需要调用付费 API 才能验证，但用户未确认。
- 发现密钥进入日志/配置/崩溃报告。
- 关键 API 在目标 macOS 版本不可用，且无合规降级。
- 原图翻译质量基线连续两次不达标，需重新定义范围。

## 4. 复审节奏

- P0 每周更新本表；关闭项需附测试/证据。
- P1 每两周；P2 每个里程碑；P3 发布前全表复审。
- 任何新 Provider/插件/权限变更，先加风险条目再写代码。
