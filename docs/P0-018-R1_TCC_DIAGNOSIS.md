# P0-018-R1：macOS 27 Accessibility / TCC 授权不一致诊断

- 日期：2026-11-29
- 系统：macOS 27.0（26A428），arm64
- 应用：LingoBar 0.1.0 (1)，Bundle ID `com.lingobar.LingoBar`
- 运行路径：`/Users/zhizhengju/Documents/LingoBar/build/LingoBar.app`
- 诊断性质：**只读**。未修改生产源码、未重新构建、未重新签名、未执行 `tccutil reset`、未删除/重新添加 TCC 记录、未修改 Keychain、未读取 API Key、未启动 GUI 自动化。
- 结论等级：**ROOT CAUSE PARTIAL（高置信度主因 + 未能直接读取 TCC 行的保留项）**。

## 1. 结论摘要

系统设置显示已开启，但 `AXIsProcessTrustedWithOptions(prompt=false)` 返回 false。当前证据表明：

1. **应用侧代码没有把 true 改写成 false。** `PermissionHistory` 只会在 false 时把状态降级为 `denied`，从不把 false 升级为 `authorized`；刷新链路也真实调用了检测。
2. **当前进程是全新进程，不是进程内缓存。** 进程启动于 19:46:48；TCC 数据库在 19:37:29 被修改，应用进程在授权操作之后才启动，仍返回 false。因此 TryCua 报告中“同进程缓存 false”不适用于本次进程。
3. **当前 App 是 ad-hoc 签名，Designated Requirement 直接绑定 CDHash**：
   - `Signature=adhoc`
   - `TeamIdentifier=not set`
   - `CDHash=c9947452cb3b7fe75d67d855ca9fdd0f6332a597`
   - DR：`designated => cdhash H"c9947452cb3b7fe75d67d855ca9fdd0f6332a597"`
   这意味着 **每次重新构建/重新签名，CDHash 都变，旧 TCC 授权记录不再匹配当前代码**。这是 macOS 上“设置里显示已开启，但 AX 检测为 false”的已知机制。
4. 应用 UserDefaults 只有：
   - `LingoBar.PermissionHistory.accessibility.attempted = 1`
   - `LingoBar.PermissionHistory.screenRecording.attempted = 1`
   - **没有 `authorized = 1`**

   即当前 App 从未观察到一次成功的 Accessibility 授权。
5. 因此，**首要根因是当前 TCC 授权未绑定到当前 ad-hoc 构建的代码身份**（旧记录/旧构建/未真正授权当前 CDHash）。但 macOS 27.0 也存在已知的 `AXIsProcessTrustedWithOptions` 与 TCC UI 不一致报告（Espanso #2813），且本机无法读取 TCC 行，故不能 100% 排除系统 bug。标记为 **PARTIAL**，不是“已证明为纯系统 bug”。

## 2. 签名身份对比

### 2.1 当前运行进程

```text
PID 49453
executable path:
/Users/zhizhengju/Documents/LingoBar/build/LingoBar.app/Contents/MacOS/LingoBar
process start: 2026-11-29 19:46:48
```

`lsof` 确认进程的 `txt` 映射就是该路径；`shasum -a 256` 与当前 bundle 可执行文件一致：

```text
64861f40078119b33f2d9a009c99c5923c152c7f319942891a3136a88a781f6f
```

### 2.2 当前 build/LingoBar.app

```text
Identifier=com.lingobar.LingoBar
Format=app bundle with Mach-O thin (arm64)
CodeDirectory v=20400 flags=0x2(adhoc)
CDHash=c9947452cb3b7fe75d67d855ca9fdd0f6332a597
CandidateCDHashFull sha256=c9947452cb3b7fe75d67d855ca9fdd0f6332a597e2c9651d82037e3c1a0efd1f
Signature=adhoc
TeamIdentifier=not set
Sealed Resources version=2 rules=13 files=0
```

`codesign --verify --deep --strict`：

```text
build/LingoBar.app: valid on disk
build/LingoBar.app: satisfies its Designated Requirement
```

`codesign -d -r-`：

```text
designated => cdhash H"c9947452cb3b7fe75d67d855ca9fdd0f6332a597"
```

### 2.3 运行版本是否与 bundle 一致

一致：运行进程的可执行文件就是当前 `build/LingoBar.app` 内的二进制；SHA-256 与 P0-018 报告一致。不是旧进程、不是另一个副本。

LaunchServices 只注册了一个 `com.lingobar.LingoBar`：

```text
/Users/zhizhengju/Documents/LingoBar/build/LingoBar.app
trustedCodeSignatures: c9947452cb3b7fe75d67d855ca9fdd0f6332a597
```

没有发现 `/Applications/LingoBar.app` 或第二份同 Bundle ID 应用。

### 2.4 Gatekeeper

```text
spctl --assess --type execute --verbose=4 build/LingoBar.app
build/LingoBar.app: rejected
```

这是 ad-hoc 签名的预期结果（没有 Developer ID、没有公证）。它不直接决定 TCC，但说明当前构建不是 Gatekeeper 认可的稳定分发身份；TCC 的代码身份仍由上面的 DR/CDHash 决定。

未发现 `com.apple.quarantine`；只有 `com.apple.provenance`。

## 3. TCC 实际状态

### 3.1 可用的只读查询方式

本机 `tccutil` 是 macOS 27.0 版本，只支持 reset：

```text
tccutil: Usage: tccutil reset SERVICE [BUNDLE_ID]
```

`tccutil list` 不支持（exit 64）。Espanso #2813 中出现的 `tccutil list -s Accessibility -b ...` 在本机 27.0 不可用。

TCC 数据库位置：

```text
/Library/Application Support/com.apple.TCC/TCC.db
-rw-r--r--  1 root  wheel  131072 ...
```

用户级 `~/Library/Application Support/com.apple.TCC/TCC.db` 不存在（macOS 27 将记录放在系统库）。

只读 sqlite 查询被 TCC 拒绝：

```text
Error: unable to open database "file:/Library/Application Support/com.apple.TCC/TCC.db?mode=ro": authorization denied
```

因此**无法在本进程权限下读取 com.lingobar.LingoBar 的实际 TCC 行、auth_value、csreq、last_modified**。没有绕过该保护，没有复制/修改数据库，没有使用 `tccutil reset`。

### 3.2 可观察的替代证据

应用 UserDefaults：

```text
LingoBar.PermissionHistory.accessibility.attempted = 1
LingoBar.PermissionHistory.screenRecording.attempted = 1
```

没有：

```text
LingoBar.PermissionHistory.accessibility.authorized
```

说明当前 App 从未成功观察到 Accessibility 授权。这个值由 `PermissionCenter` 在只读探测返回 authorized 时写入，不是 UI 文案。

`/Library/Application Support/com.apple.TCC/TCC.db` 的 mtime 为 19:37:29；当前进程启动于 19:46:48。若用户在 19:37 左右完成授权，当前进程是新进程，仍得到 false，可排除“同进程缓存”解释。

## 4. API 调用与状态映射审查

文件：[Sources/CoreKit/Permissions/PermissionCenter.swift](Sources/CoreKit/Permissions/PermissionCenter.swift)

```swift
let options = ["AXTrustedCheckOptionPrompt": false] as CFDictionary
return AXIsProcessTrustedWithOptions(options) ? .authorized : .notDetermined
```

- prompt 参数确实为 `false`；没有 request API。
- 返回 false 被标为 `.notDetermined`，不是直接 `.authorized`。
- `PermissionHistory` 只在 `raw == .authorized` 时写 `authorized=1`；false 路径只可能产生 `denied`，不可能产生 `authorized`。
- `PermissionState.statusDetail` 只是中文解释，不改变状态。
- `SettingsModel.refreshPermissions()` 直接赋值 `permissionStates`；`applicationDidBecomeActive`、`showSettings()`、`openPermissionSettings()` 都调用刷新。UI 发布链路正常。
- 这不是“检测结果被历史覆盖为 false”的 bug；历史只会把 false 解释为 denied。

`AXIsProcessTrustedWithOptions` 的返回值与应用显示状态一致：应用显示未授权，是因为 API 返回 false，而不是 UI 没刷新。

## 5. macOS 27 兼容性调查

### 5.1 Apple 的 macOS 27 权限变化

Apple 2026-11-16 公告：macOS 27.3 beta 2 将 **Device Control and Data Access** 拆分为：

1. System & App Protection Override
2. Accessibility

并说明此前已授予的权限继续有效。来源：

- <https://developer.apple.com/news/?id=oqng0zjk>

这说明在 macOS 27.0，Accessibility 仍归在 “Device Control and Data Access” 面板下。用户看到 LingoBar 在该面板开启，原则上应覆盖 Accessibility；但仍需确认开启的是该应用行的 Accessibility 子项，而不是同面板的其他子权限。

### 5.2 Espanso #2813

Espanso issue #2813（macOS 27 Golden Gate，2026-09-23）报告：

- 系统 TCC 显示 Accessibility 与 PostEvent 已 granted；
- `AXIsProcessTrustedWithOptions` 仍返回 false；
- 直接启动 daemon 可以绕过 launcher 的检查；
- 只在部分 macOS 27 机器复现，疑似与 macOS 27 TCC/Accessibility 管理有关。

来源：

- <https://github.com/espanso/espanso/issues/2813>

本机 **没有 MDM 注册**（`profiles status -type enrollment`：DEP No、MDM No），SIP 已启用。Espanso 提到的 MDM 因素在本机不成立；但不能排除其“部分机器”的 OS 侧问题。

### 5.3 进程内缓存

TryCua PR #1567 记录：`AXIsProcessTrusted()` / `CGPreflightScreenCaptureAccess()` 的结果在进程内缓存，缓存可跨 `tccutil reset` 和系统设置切换；需要新进程重新检测。

本机当前 App 进程启动于授权操作之后，且 `applicationDidBecomeActive` 会重新调用；仍然 false。因此本次不是“旧进程缓存”导致。

### 5.4 ad-hoc 签名与 DR

NoSleepLab 的说明与本机结构完全一致：

- TCC 把 Accessibility 授权与 App 的 Designated Requirement 绑定；
- ad-hoc 的默认 DR 是 `cdhash H"…"`；
- 任何可执行文件/Info.plist/资源变化都会改变 CDHash，使旧授权不再匹配；
- 解决方式是稳定签名身份（Apple Development/Developer ID），其 DR 绑定 Team ID，而不是单次构建哈希。

来源：

- <https://nosleeplab.com/notes/axisprocesstrusted-false-after-rebuild-ad-hoc-signing>
- Apple TN3127（官方入口，页面正文为 JS 壳，未作为唯一证据）：<https://developer.apple.com/documentation/technotes/tn3127-inside-code-signing-requirements>

这解释了为什么“系统设置里看起来开着，但当前 App 返回 false”：系统设置中的记录可能属于旧 CDHash，当前构建 `c994…` 不满足旧记录的 DR。

## 6. 根因判定

| 假设 | 证据 | 判定 |
|---|---|---|
| UI 未刷新 / `@Published` 不发布 | 刷新调用链存在；`permissionStates` 赋值会发布 | **排除** |
| prompt=true 导致不检测 | 代码显式 false | **排除** |
| 历史把 true 覆盖成 false | 历史只写 authorized，不会写 false | **排除** |
| 同进程缓存 | 进程 19:46 启动，TCC 修改 19:37；新进程仍 false | **排除** |
| 屏幕录制与辅助功能混淆 | 两个独立 API、独立状态；本次只讨论 Accessibility | **排除** |
| 当前 ad-hoc CDHash 与 TCC 记录不匹配 | ad-hoc DR=cdhash；当前 c994；从未记录 authorized；系统设置可能保留旧构建记录 | **首要根因（高置信度）** |
| macOS 27.0 AX/TCC 系统不一致 | Espanso 同类报告；本机无 MDM；无法读 TCC 行 | **不能排除（次要保留）** |
| 授权的是面板其他子权限，而非 Accessibility | 27.0 面板统一；27.3 才拆分；未能读取 TCC 行确认 | **可能，需人工核对** |

**最终表述：**

> 当前 App 的 Accessibility 检测确实返回 false；应用侧状态映射、刷新和历史逻辑没有把它错误地改成 false。最强解释是当前 ad-hoc 构建的 CDHash 与系统设置中保留的授权记录不匹配（旧构建授权仍显示为开启）。由于本机 TCC 数据库不可读、`tccutil list` 不可用，无法直接证明该 TCC 行的 `csreq` 是旧 CDHash；因此不能排除 macOS 27.0 的 AX/TCC 不一致。标记 ROOT CAUSE PARTIAL，而不是纯系统 bug 或纯 UI bug。

## 7. 最小风险修复方案（未执行）

### 方案 A（最小、无需改代码）：重新建立当前构建的授权记录

由用户手动执行，不由脚本/自动化执行：

1. 退出 LingoBar（确认进程结束）。
2. 打开“系统设置 → 隐私与安全性 → 设备控制和数据访问”。
3. 找到 LingoBar，先关闭/移除旧条目（如果系统允许移除）。
4. 重新添加当前 `/Users/zhizhengju/Documents/LingoBar/build/LingoBar.app`。
5. 启动 App，确认 UI 显示“已授权”；`defaults read com.lingobar.LingoBar` 应出现 `accessibility.authorized = 1`。

注意：这不是 `tccutil reset`；是用户在系统 UI 中删除旧记录并添加当前构建。若系统没有删除按钮，可先尝试关闭再开启，并重启 App；仍不行再用 `tccutil reset Accessibility com.lingobar.LingoBar`（需用户明确同意，本轮未执行）。

### 方案 B（推荐用于本地开发，需改构建脚本，未执行）

给 ad-hoc 构建嵌入稳定的 Designated Requirement，使其不随 CDHash 变化：

```bash
codesign --force --sign - \
  --requirements '=designated => identifier "com.lingobar.LingoBar"' \
  build/LingoBar.app
```

然后重新授权一次。之后同 Bundle ID 的本地重建可继续匹配该 DR。

**风险**：identifier-only DR 比 Developer ID 弱，任何同 Bundle ID 的 ad-hoc 构建都可继承该授权；只适合本机开发，不应作为分发方案。修改前需要用户批准；本轮未改。

### 方案 C（正式方案，需证书，未执行）

使用 Apple Development 或 Developer ID 证书签名。TCC 的 DR 会锚定 Team ID/证书，重建不再失效。当前机器 `security find-identity -v -p codesigning` 为 0 个有效身份，无法执行。

### 方案 D（若确认 macOS 27 系统 bug）

若方案 A/B 后、在全新进程且 TCC 明确授权的情况下仍返回 false，则按 macOS 27 AX/TCC 不一致处理：

- 收集 sysdiagnose、`tccutil` 可用版本输出、代码签名/DR、进程启动时间；
- 向 Apple Feedback 报告，附 Espanso #2813 交叉引用；
- 应用侧不伪造授权，只显示“系统未返回授权”与重试/重启引导。

## 8. 修复后验证

1. `codesign -d -r- build/LingoBar.app`：确认 DR 是稳定身份（方案 B/C），不是旧 CDHash。
2. `codesign -dvv build/LingoBar.app`：记录新 CDHash、TeamIdentifier、Signature。
3. 完全退出 App，重新启动，确认是全新 PID。
4. 系统设置中仅保留当前构建的 LingoBar 记录。
5. App 内“系统权限 → 辅助功能”显示“已授权”；点击刷新仍为已授权。
6. `defaults read com.lingobar.LingoBar | grep PermissionHistory` 出现 `accessibility.authorized = 1`。
7. 用划词翻译做一次真实取词（需用户手动；本轮未执行），确认 AX 读取成功。
8. 屏幕录制单独验证，不能与 Accessibility 混在一起。

## 9. 本轮未执行

- 未执行 `tccutil reset`。
- 未删除/重新添加系统权限记录。
- 未修改 TCC 数据库。
- 未修改 Keychain 或读取 API Key。
- 未重新构建/重新签名。
- 未启动 GUI 或进行前台自动化。
- 未修改生产源码。
- 未提交 Git（本轮仅诊断；报告文件为工作区新文件）。

## 10. 参考

- Apple News：<https://developer.apple.com/news/?id=oqng0zjk>
- Apple TN3127：<https://developer.apple.com/documentation/technotes/tn3127-inside-code-signing-requirements>
- Espanso #2813：<https://github.com/espanso/espanso/issues/2813>
- TryCua PR #1567（进程缓存）：<https://github.com/trycua/cua/pull/1567>
- NoSleepLab（ad-hoc DR）：<https://nosleeplab.com/notes/axisprocesstrusted-false-after-rebuild-ad-hoc-signing>
- Apple AXIsProcessTrustedWithOptions：<https://developer.apple.com/documentation/applicationservices/1459186-axisprocesstrustedwithoptions>