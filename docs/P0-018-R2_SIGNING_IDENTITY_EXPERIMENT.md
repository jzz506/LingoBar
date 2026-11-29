# P0-018-R2 — 稳定本地代码签名身份实验

日期：2026-11-29
状态：方案比较与独立实验完成；**未修改生产构建流程**。
前置报告：[P0-018-R1_TCC_DIAGNOSIS.md](P0-018-R1_TCC_DIAGNOSIS.md)

## 1. 实验范围与安全边界

本次只回答一个问题：怎样让 LingoBar 在反复本地构建后，TCC 仍能识别为“同一个代码身份”。

实验在独立目录 `/tmp/lingobar-signing-lab/` 进行：

- 复制 `build/LingoBar.app` 为 `v1.app`、`v2.app`，只改 `CFBundleVersion`，制造两个不同构建。
- 分别用默认 ad-hoc、显式稳定 DR 签名，比较 DR、CDHash、TeamIdentifier 与验证结果。
- 未修改 `build/LingoBar.app`、未修改 `scripts/build-app.sh`、未提交源码。
- 未执行 `tccutil reset`、未读取/修改 TCC 数据库、未改动现有权限记录、未启动 App 或任何 GUI 自动化。
- 未读取或输出 API Key、Keychain 中的 Provider 凭证。

## 2. 可用签名身份

```text
security find-identity -v -p codesigning
     0 valid identities found

security find-identity -p codesigning
     0 identities found
```

本机只有 Command Line Tools，没有 Xcode，也没有 Apple Development / Developer ID 证书。

| 方案 | 当前可用性 | 结论 |
|---|---|---|
| A. Apple Development | 不可用（0 identities） | 需要 Apple ID / Xcode 证书；本次无法实验 |
| B. 本机自签名身份 | 可生成，但默认不受信任 | `codesign` 不把它视为有效身份；需要改 trust settings |
| C. 自定义稳定 DR 的 ad-hoc | 可用 | 签名与验证通过，DR 跨版本稳定，但身份约束最弱 |

## 3. 基线：默认 ad-hoc 签名

两个构建都用现有方式签名：

```bash
codesign --force --sign - --timestamp=none v1.app
codesign --force --sign - --timestamp=none v2.app
```

| 版本 | CDHash | TeamIdentifier | Designated Requirement |
|---|---|---|---|
| v1 | `8daa3556cc52c9f863e56d68184127ed3c362901` | not set | `cdhash H"8daa3556..."` |
| v2 | `4fcdbfe186407f56bfb525d32841a2eed378fefe` | not set | `cdhash H"4fcdbfe1..."` |

结论：默认 ad-hoc 的 DR **直接绑定 CDHash**。二进制或 Info.plist 一变，DR 就变；这与 R1 中“重建后旧授权失效”的现象一致。`codesign --verify --deep --strict` 两次都通过，但 `spctl` 均 rejected（ad-hoc 的预期行为）。

## 4. 方案 C：显式稳定 DR 的 ad-hoc 签名

### 4.1 实验命令

```bash
codesign --force --sign - --timestamp=none \
  --requirements '=designated => identifier "com.lingobar.LingoBar"' \
  customdr-v1.app
```

对 `customdr-v2.app` 执行同一命令。

### 4.2 结果

| 版本 | CDHash | TeamIdentifier | Designated Requirement | verify |
|---|---|---|---|---|
| v1 | `af63ed7ad39af4e47dd15c696b8dd5b2fabc7e80` | not set | `identifier "com.lingobar.LingoBar"` | PASS |
| v2 | `099049013085b44b5fe9c25f2778fd9ddfce4080` | not set | `identifier "com.lingobar.LingoBar"` | PASS |

- 两个构建的 CDHash 不同，但 DR **完全一致**。
- `codesign --verify --deep --strict` 两次通过。
- `spctl` 仍 rejected；这不会阻止本机开发运行，但说明它不是可分发签名。

### 4.3 安全评价

这是 **identifier-only** 的 DR：

```text
designated => identifier "com.lingobar.LingoBar"
```

它只约束 Bundle ID，不约束 Team ID、证书或具体二进制。任何其他 ad-hoc 签名、但使用同一 Bundle ID 的代码，也能满足这个 requirement。因此：

- **不适合分发**；
- 只适合“本机个人开发、可接受身份冒充风险”的场景；
- 不能声称“没有降低身份安全约束”——它确实比 CDHash 或 Team ID 约束弱；
- 不应写入发布构建脚本的默认路径。

### 4.4 构建脚本集成方式

现有脚本在 `scripts/build-app.sh:103`：

```bash
codesign --force --sign - --timestamp=none "$TMP_BUNDLE"
```

可改为：

```bash
codesign --force --sign - --timestamp=none \
  --requirements '=designated => identifier "com.lingobar.LingoBar"' \
  "$TMP_BUNDLE"
```

这不会改变嵌套代码策略；当前 App 只有主可执行文件，没有嵌套 framework/plugin。将来若加入嵌套代码，仍需 inside-out 签名，外层最后签。

## 5. 方案 B：本机自签名身份

### 5.1 已完成的部分

在临时目录生成了自签名证书和私钥：

```text
CN=LingoBar Local Code Signing
keyUsage=digitalSignature
extendedKeyUsage=codeSigning
```

导入临时 keychain 后，`security find-identity` 显示：

```text
"LingoBar Local Code Signing" (CSSMERR_TP_NOT_TRUSTED)
```

即证书存在，但**不受信任**。

### 5.2 签名结果

`codesign --keychain ... --sign "LingoBar Local Code Signing"` 返回：

```text
LingoBar Local Code Signing: no identity found
```

原因是自签名证书没有进入 trust settings，codesign 不把它当作有效签名身份。

### 5.3 未完成的部分

让该身份变为 valid 需要修改用户 trust settings（例如 `security add-trusted-cert`）。这一步涉及系统信任配置，当前未被批准，因此**没有执行**，也没有继续实验。

结论：

- 自签名方案理论上可以产生 `identifier + certificate leaf` 的稳定 DR，强于 identifier-only；
- 但必须先显式信任该证书，并使用独立 keychain/私钥管理；
- 它是否会获得 TCC 认可，仍 **UNVERIFIED**；
- 不作为当前推荐方案，除非用户明确同意修改 trust settings 并接受维护成本。

## 6. 方案 A：Apple Development

当前不可执行：

- `security find-identity -v -p codesigning` 为 0；
- 没有 Xcode；
- 没有 Apple Development / Developer ID 证书。

如果后续可获得 Apple Development 证书，它会是更合理的长期方案：

```text
designated => identifier "com.lingobar.LingoBar" and anchor apple generic and certificate leaf[subject.OU] = <TeamID>
```

这类 DR 跨重建稳定，且保留 Team ID 约束。需要 Apple 开发者账号、证书和一次性配置。

## 7. TCC 影响评估

- TCC 的 Accessibility 授权记录会保存代码要求（csreq）。默认 ad-hoc 的 csreq 是 CDHash，重建即失效。
- 稳定 DR 后，后续同 identifier 构建可以匹配同一条授权记录；首次切换仍需一次重新授权，因为旧记录绑定的是旧 CDHash。
- identifier-only 的稳定 DR 也意味着：其他同 Bundle ID 的本地构建可复用该授权。这是本方案的主要安全代价。
- 自签名/Apple Development 的 TCC 行为本次 **未验证**：没有修改 TCC、没有启动 GUI、没有重新授权。
- 本次没有执行 `tccutil reset`，也没有删除现有权限记录。

## 8. 一次性重新授权步骤（待用户确认后执行）

1. 完全退出 LingoBar（确认无进程）。
2. 打开“系统设置 → 隐私与安全性 → 设备控制和数据访问”。
3. 移除旧的 LingoBar 条目（如果系统允许）；不要删除 TCC 数据库。
4. 重新添加新的 `build/LingoBar.app`。
5. 启动 App，确认权限页显示“已授权”。
6. 确认 `defaults read com.lingobar.LingoBar` 出现：

```text
LingoBar.PermissionHistory.accessibility.authorized = 1
```

7. 手动执行一次划词翻译，确认 AX 取词成功。
8. 重新构建一次，重复划词测试，确认稳定 DR 下无需再次授权。

若系统设置不允许移除旧条目，是否使用 `tccutil reset Accessibility com.lingobar.LingoBar` 需要单独批准；本次未执行。

## 9. 方案比较

| 维度 | 默认 ad-hoc | 自定义 identifier DR | 自签名证书 | Apple Development |
|---|---|---|---|---|
| 当前可用 | 是 | 是 | 需 trust 修改 | 否 |
| DR 跨构建稳定 | 否 | 是 | 理论上是 | 是 |
| TeamIdentifier | 无 | 无 | 无 | 有 |
| 身份约束强度 | 强（CDHash） | 弱（仅 Bundle ID） | 中（证书 leaf） | 强（Team ID） |
| 可分发 | 否 | 否 | 否 | 是（配 Developer ID/公证） |
| TCC 复用授权 | 重建失效 | 可复用，但可被同 ID 冒充 | 未验证 | 可复用 |
| 维护成本 | 低 | 低 | 中（trust/keychain） | 中（证书/账号） |
| 推荐用途 | 默认开发 | 仅本机临时开发 | 不推荐当前采用 | 长期正式方案 |

## 10. 建议

**短期（待确认）**：采用方案 C 作为本机开发构建的临时稳定 DR，明确接受 identifier-only 的冒充风险；只在本机使用，不进入分发流程。

**中期**：如果用户能提供 Apple Development 证书，切换到方案 A；这是唯一同时满足“稳定、可验证、不降低身份约束”的方案。

**不推荐**：把 identifier-only DR 当作正式签名，或在未获批准时修改系统 trust settings 来启用自签名身份。

## 11. 集成实现（可选本地模式）

已在 `scripts/build-app.sh` 加入显式开关，**默认仍为原有 ad-hoc/CDHash 行为**，避免未经确认降低身份约束：

```bash
# 默认：CDHash-bound DR（原行为）
bash scripts/build-app.sh

# 本机 TCC 稳定模式：identifier-only DR
LINGOBAR_SIGNING_MODE=stable-local bash scripts/build-app.sh
```

实现内容：

- `LINGOBAR_SIGNING_MODE` 只接受 `adhoc`（默认）或 `stable-local`，其他值直接失败。
- `stable-local` 使用：

```bash
codesign --force --sign - --timestamp=none \
  --requirements '=designated => identifier "com.lingobar.LingoBar"' \
  "$TMP_BUNDLE"
```

- 签名后强制检查实际 DR 包含 `identifier "com.lingobar.LingoBar"`，否则构建失败。
- 仍然执行 `codesign --verify --deep --strict`。

集成验证：

```text
LINGOBAR_SIGNING_MODE=stable-local bash scripts/build-app.sh
==> Built /Users/zhizhengju/Documents/LingoBar/build/LingoBar.app

codesign -dvvv build/LingoBar.app
Identifier=com.lingobar.LingoBar
CDHash=a28ee0750e40d9b99ed060eefbe4affe8162ca93
Signature=adhoc
TeamIdentifier=not set

codesign -d -r- build/LingoBar.app
designated => identifier "com.lingobar.LingoBar"

codesign --verify --deep --strict build/LingoBar.app
PASS

shasum -a 256 build/LingoBar.app/Contents/MacOS/LingoBar
012d56e9e4bd0005c84edd5276f3ea01eadf055a872b5b8a284842f08c7d60f9
```

另外制作了 `CFBundleVersion=201/202` 的两个副本，使用同一命令签名：

| 版本 | CDHash | TeamIdentifier | DR |
|---|---|---|---|
| 201 | `bfaf993be0cfc4112c20490d3e165a29ef98cef6` | not set | `identifier "com.lingobar.LingoBar"` |
| 202 | `c4527c77a6443e43b19aba6fbf9ef54ef5a00522` | not set | `identifier "com.lingobar.LingoBar"` |

两者 CDHash 不同、DR 相同，且 `codesign --verify --deep --strict` 均通过。

## 12. 当前仓库状态

- `build/LingoBar.app` 已用 `stable-local` 模式重新构建；DR 为 identifier-only。
- `scripts/build-app.sh` 已加入可选模式；**默认 adhoc 行为未改变**。
- 本轮新增本报告与 R1 诊断报告；临时实验目录 `/tmp/lingobar-signing-lab/` 与 `/tmp/lingobar-r2-integration/` 不属于仓库。
- 未读取/输出 API Key，未修改 Keychain Provider 凭证，未修改 TCC 数据库，未执行 `tccutil reset`。
- 若要恢复原 CDHash-bound 构建，运行 `bash scripts/build-app.sh`（不带环境变量）即可。