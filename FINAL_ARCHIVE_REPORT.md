# LingoBar 最终归档报告

| 项目 | 值 |
|---|---|
| 归档日期 | 2026-11-30 |
| 仓库 | https://github.com/jzz506/LingoBar （**PUBLIC**） |
| 默认分支 | `main` |
| 归档标签 | `archive-v1.0`（annotated，指向归档提交） |
| 提交总数 | 31（30 个历史提交 + 1 个归档提交） |
| 最终工程结论 | 425 tests passed、`scripts/verify.sh` 通过、Release 3.8 MB / arm64 / ad-hoc 签名通过 |
| 最终产品结论 | **未完成完整人工 GUI 验收**（USER GUI VERIFIED NOT RUN） |

## 1. 项目用途

LingoBar 是一个自用的 macOS 菜单栏翻译与 OCR 工具（macOS 14+，Swift 6 / SwiftPM）。目标场景是阅读英文科研论文与
技术文档时的跨应用取词翻译、输入翻译、截图翻译与截图 OCR。四条主链路：**划词翻译**、**输入翻译**、
**截图翻译**、**截图 OCR**。Provider 通过统一接口接入（Apple Translation、阿里云百炼、Command Code、
OpenAI 兼容端点、本地 OpenAI 兼容服务、Mock），密钥只存 Keychain，日志统一脱敏。

## 2. 技术架构

```text
Package.swift                      # swift-tools-version 6.0，swiftLanguageModes [.v6]
Sources/CoreKit/                   # 模型、SQLite、Keychain、脱敏日志、快捷键、AX 取词、坐标/选区状态机、面板定位
Sources/TranslationKit/            # Provider 协议、HTTP/SSE、并行编排、Apple Translation、百炼、Command Code
Sources/OCRKit/                    # Vision OCR、段落合并、质量指标
Sources/LingoBarApp/               # AppKit 生命周期、菜单栏、设置、翻译面板、OCR 结果窗、诊断面板、composition root
Sources/PerformanceProbe/          # 性能基线探针
Tests/                             # CoreKitTests / TranslationKitTests / OCRKitTests / AcceptanceTests
scripts/build-app.sh               # .app 组装 + Info.plist 校验 + adhoc / stable-local 签名
scripts/verify.sh                  # 构建 + 全量测试 + Release + bundle 完整性 + arm64/签名断言（--coverage 可选）
```

- **存储**：SQLite3（WAL、外键、串行迁移）+ Keychain（API Key）。
- **诊断**：`Log` 写入前脱敏，`LogBuffer` 环形 500 条，导出时再次脱敏（`SensitiveDataScanner`）。
- **取词**：P0-019A 后为 app-scoped AX 元素优先、system-wide 兼容回退，双路径读 `kAXSelectedText` 与
  `selectedTextRange`+`value`，错误映射为 typed error。
- **覆盖层**：P0-019B 后由 `SelectionOverlayLifecycle` 统一 teardown，completion 只投递一次，窗口延迟关闭且强引用。

## 3. 构建与验证方式

```bash
swift build
bash scripts/verify.sh              # 构建 + 全量测试 + Release + bundle 校验
bash scripts/verify.sh --coverage   # 追加 llvm-cov 报告
bash scripts/build-app.sh           # 默认 adhoc（CDHash 绑定 DR）
LINGOBAR_SIGNING_MODE=stable-local bash scripts/build-app.sh   # 稳定 DR（identifier-only）
```

本机为 Command Line Tools 环境，`swift test` 需要额外加载 `TestingMacros` 插件库，命令见 README 第 3 节。

## 4. 最终工程状态（归档时点）

| 项目 | 结果 |
|---|---|
| 全量测试 | **425 passed / 0 failed**（CoreKit 239 + TranslationKit 136 + OCRKit 33 + Acceptance 17） |
| `scripts/verify.sh` | 退出 0 |
| `scripts/verify.sh --coverage` | 退出 0 |
| Release 产物 | `build/LingoBar.app`，3.8 MB，`arm64` |
| Info.plist | `plutil -lint` OK；`CFBundleIdentifier = com.lingobar.LingoBar`；`LSUIElement = true` |
| 签名 | `codesign --verify --deep --strict` 通过；`Signature=adhoc`，`TeamIdentifier=not set` |
| DR | adhoc = CDHash 绑定；stable-local = `identifier "com.lingobar.LingoBar"` |
| 最终可执行 SHA-256 | `f0fa907d04bed8ddf0dd5b29d46e12fa5c5bbee46ff67b4e1170fb25c399abf0` |
| CoreKit 覆盖率 | 78.19%（`llvm-cov` 单二进制口径）< 80% → **P0-013 仍 BLOCKED** |

> 注意：构建产物 `build/`、`.build-*/`、日志与缓存均未纳入版本库（见 `.gitignore`）；上述 digest 仅是归档时点本机产物的记录。

## 5. 已完成与未完成

**已完成（工程层面）**

- P0-001 ~ P0-018：骨架、模型/存储/密钥、快捷键、AX 取词、面板、Provider 抽象、并行编排、Apple Translation、
  屏幕捕获、Vision OCR、OCR 结果窗、菜单/设置/权限/诊断、验证与性能基线、验收测试、App 接线、双 Provider、
  真实启动修复、Command Code 模型身份修复、全应用简体中文与权限刷新。
- P0-019A：划词读取改为 app-scoped 优先（system-wide 兼容回退），typed errors 与脱敏诊断。
- P0-019B：截图覆盖层 teardown 幂等、延迟关闭、强引用保持，消除 `mouseUp` 栈内 close 导致的 use-after-free。
- **Command Code 输入翻译已通过真实 GUI 验证**（2026-11-29，`The alloy exhibits excellent strength and ductility.`
  → `该合金表现出优异的强度和延展性。`）；仅输入链路属 USER GUI VERIFIED。

**未完成（产品验收层面）**

- 划词翻译、截图翻译、截图 OCR 的真实 GUI 验收（USER GUI VERIFIED NOT RUN）。
- 菜单栏、六页设置、权限页、诊断面板的完整人工交互验收。
- 真实全局快捷键注册、真实剪贴板回退（按计划保持关闭）。
- 崩溃复现链路是否在真实拖拽下彻底消失（需真实 `.ips` 观察）。
- P0-013 CoreKit 覆盖率补齐至 80%（仍 BLOCKED）。
- P1 及之后所有阶段：**未启动**。

## 6. 提交历史（31）

| 阶段 | 提交 |
|---|---|
| 规格冻结 | `24589f1` docs: freeze Phase 0.1 specification |
| P0-001 ~ P0-004 | `8acfd8f` 骨架、`b457776` 模型与安全存储、`c9f1abb` 快捷键、`ece24f4` 取词 |
| P0-005 ~ P0-008 | `7618142` 面板、`36d95be` Provider 抽象、`26242e1` 并行编排、`47f9585` Apple Translation |
| P0-009 ~ P0-012 | `0bb58bb` 屏幕捕获、`4dc7888` Vision OCR、`0935e36` CJK 行合并、`c2bf3cb` OCR 结果窗、`d9ea348` 菜单/设置/诊断 |
| P0-013 | `84857ce` 验证脚本与性能基线、`ece48d7` 验证状态记录 |
| P0-014 ~ P0-016 | `abe5f38` 验收测试、`5ae58f6` App 接线、`7aee2c4` 百炼与 Command Code |
| P0-017 | `6946772` 启动空白窗修复、`63ef8a1` 模型 ID 与诊断、`803eff2` legacy 显示名归一化、`ddfbf3d` 首次成功翻译记录 |
| P0-018 | `31b97b6` 简体中文与权限刷新、`7d16aef` TCC 诊断记录、`1d7fc6d` 稳定本地签名 |
| P0-019 | `cc81478` 诊断计划、`d6d2792` 划词读取修复（A）、`f06edac` 覆盖层 teardown（B）、`3ac1838` 修复报告 |
| 归档 | 本报告所在提交（tag `archive-v1.0`） |

## 7. 安全审查（发布前）

- 扫描全部历史对象（377 个 blob）中的凭证模式：`sk-`、`gh[pousr]_`、`AKIA`、私有密钥头、`Bearer`、常见口令赋值。
  命中项全部是用于验证脱敏的**合成测试字符串**（如 `sk-should-not-appear`、`sk-super-secret-1234567890`、
  `sk-abcdefghijklmnop`、`sk-synthetic1234567890`），不含真实凭证。
- 仓库中不存在 `.env`、证书/私钥/描述文件、Keychain 导出、TCC 数据库、真实 `.ips` 崩溃日志、构建产物或用户数据。
- 全部 30 个提交的 author/committer 均为 GitHub noreply 地址 `122862355+jzz506@users.noreply.github.com`，未暴露个人邮箱。
- 文档中保留了本机路径 `/Users/zhizhengju/Documents/LingoBar`（仅用户名与路径，不含凭证或主机敏感信息），按原样归档。
- 未改写 Git 历史：历史泄漏未发现，因此无需 `filter-repo` 类清理。

## 8. 归档声明

作者已改用 **EasyDict**，不再计划继续开发 LingoBar，项目不再维护。本仓库保留完整源码、测试与开发记录，供阅读参考；
不提供支持，不接受功能请求。**工程测试通过不等于完整产品验收通过**：本报告第 4 节是构建与自动化测试证据，第 5 节列出
所有未完成的人工验收项，二者不可互相替代。
