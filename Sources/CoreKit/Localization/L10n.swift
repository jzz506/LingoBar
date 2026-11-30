import Foundation

/// Single source of truth for every user-visible application string.
///
/// LingoBar ships as a Simplified Chinese (`zh-Hans`) application. Keeping the
/// catalog in one typed namespace avoids scattered literals while remaining
/// compatible with the Command Line Tools-only, manually assembled app bundle
/// used by this project. Technical values (URLs, model IDs, HTTP status codes,
/// provider brand names, and user content) are never localized here.
public enum L10n {
    // MARK: - Application and menus

    public static let appName = "LingoBar"
    public static let applicationLaunched = "应用已启动"
    public static let mainMenu = "主菜单"
    public static let aboutApp = "关于 LingoBar"
    public static let settingsMenu = "设置…"
    public static let services = "服务"
    public static let hideApp = "隐藏 LingoBar"
    public static let hideOthers = "隐藏其他应用"
    public static let showAll = "全部显示"
    public static let quitApp = "退出 LingoBar"
    public static let editMenu = "编辑"
    public static let undo = "撤销"
    public static let redo = "重做"
    public static let cut = "剪切"
    public static let copy = "复制"
    public static let paste = "粘贴"
    public static let selectAll = "全选"
    public static let windowMenu = "窗口"
    public static let minimize = "最小化"
    public static let zoom = "缩放"
    public static let bringAllToFront = "全部置于顶层"
    public static let unavailable = "此构建中不可用"

    // MARK: - Commands

    public static let translateSelection = "划词翻译"
    public static let translateInput = "输入翻译"
    public static let translateScreenshot = "截图翻译"
    public static let screenshotOCR = "截图文字识别"
    public static let silentScreenshotOCR = "静默截图文字识别"
    public static let about = "关于"
    public static let quit = "退出"

    // MARK: - Common controls and states

    public static let refresh = "刷新"
    public static let retry = "重试"
    public static let clear = "清除"
    public static let export = "导出…"
    public static let save = "保存"
    public static let cancel = "取消"
    public static let translate = "翻译"
    public static let show = "显示"
    public static let hide = "隐藏"
    public static let saveKey = "保存 Key"
    public static let removeKey = "删除 Key"
    public static let setDefault = "设为默认"
    public static let defaultLabel = "默认"
    public static let enabled = "已启用"
    public static let disabled = "已禁用"
    public static let test = "测试"
    public static let openSystemSettings = "打开系统设置…"
    public static let closePanel = "关闭面板"
    public static let pinPanel = "钉住面板"
    public static let unpinPanel = "取消钉住面板"
    public static let autoDetect = "自动检测"
    public static let streaming = "流式输出"
    public static let unknown = "未知"
    public static let automatic = "自动"
    public static let positionNearMouse = "鼠标附近"
    public static let positionCenter = "屏幕中央"
    public static let positionTop = "顶部"
    public static let positionBottom = "底部"
    public static let positionLeft = "左侧"
    public static let positionRight = "右侧"
    public static let positionPrevious = "上次位置"
    public static let manualNotSelected = "手动输入 / 未选择"
    public static let restoreDefaults = "恢复默认设置"
    public static let version = "版本"

    // MARK: - Translation panel

    public static let noProvider = "未连接模型服务"
    public static let noTranslation = "暂无翻译"
    public static let selectTextHint = "选择文本后，使用菜单栏或已配置的快捷键。"
    public static let translating = "正在翻译…"
    public static let waitingForResult = "正在等待结果。"
    public static let errorNotRetryable = "此错误无法重试。"
    public static let translationFailed = "翻译失败"
    public static let previewOnly = "预览模式 — 未连接模型服务"
    public static let ready = "就绪"
    public static let previewData = "条结果 • 预览数据，未连接模型服务"
    public static let retryTranslation = "重试翻译"
    public static let copyTranslation = "复制翻译"
    public static let translationPanelAccessibility = "LingoBar 翻译面板"
    public static let ocrPanelAccessibility = "LingoBar 文字识别结果"

    public static func resultSummary(count: Int, provider: String) -> String {
        "\(count) 条结果 • \(provider)"
    }

    public static func translationFrom(_ provider: String) -> String {
        "由 \(provider) 翻译"
    }

    // MARK: - Settings tabs and sections

    public static let tabGeneral = "通用"
    public static let tabProviders = "模型服务"
    public static let tabShortcuts = "快捷键"
    public static let tabOCR = "文字识别"
    public static let tabPermissions = "系统权限"
    public static let tabDiagnostics = "诊断日志"
    public static let settingsWindowTitle = "LingoBar 设置"

    public static let languages = "语言"
    public static let sourceLanguage = "原文语言"
    public static let targetLanguage = "目标语言"
    public static let english = "英语"
    public static let simplifiedChinese = "简体中文"
    public static let japanese = "日语"
    public static let applicationBehavior = "应用行为"
    public static let autoCopyOCR = "自动复制文字识别结果"
    public static let allowClipboardFallback = "允许通过剪贴板回退取词"
    public static let saveTranslationHistory = "保存翻译历史"
    public static let historyP1 = "历史记录属于 P1 功能；此开关当前仅展示为禁用状态，不会创建数据库或写入文本。"
    public static let menuBar = "菜单栏"
    public static let statusItem = "状态栏图标"
    public static let alwaysAvailable = "此构建中始终可用"
    public static let menuBarDescription = "菜单栏提供设置与退出；翻译和文字识别命令在应用链路接线后可用。"
    public static let settingsSaveFailed = "设置无法保存。"

    public static let providersIntro = "API Key 仅保存在钥匙串中。配置、模型 ID 和接口地址不包含密钥。只有点击“刷新”或“测试”时才会连接模型服务。"
    public static let endpoint = "接口地址"
    public static let region = "区域"
    public static let workspaceID = "工作区 ID（可选）"
    public static let alibabaRegionHelp = "接口地址与 API Key 必须属于同一地域。北京地域使用 cn-beijing。"
    public static let apiFormat = "API 格式"
    public static let commandCodeFormatHelp = "“自动”会为 Claude/Anthropic 模型选择 Messages，其余模型选择 Chat Completions。无法识别的元数据会被拒绝，不会静默降级。"
    public static let apiKey = "API Key"
    public static let keyStored = "Key 已保存在钥匙串中。"
    public static let keyMissing = "尚未保存 Key；远程调用会返回明确的凭证错误。"
    public static let modelID = "模型 ID"
    public static let availableModels = "可用模型"
    public static let enterAPIKey = "请输入 API Key，或使用“删除 Key”。"
    public static let apiKeySaved = "API Key 已保存到钥匙串。"
    public static let apiKeySaveFailed = "API Key 保存失败。"
    public static let apiKeyRemoved = "API Key 已删除。"
    public static let apiKeyRemoveFailed = "API Key 删除失败。"
    public static let loadingModels = "正在加载模型…"
    public static let testingConnection = "正在测试连接…"
    public static let endpointRejected = "请使用不含凭证的 HTTPS 接口地址。"
    public static let tokyoNeedsWorkspace = "东京地域需要工作区 ID。"
    public static let endpointUpdated = "接口地址已更新。请刷新模型以验证访问权限。"
    public static let providerUnreachable = "无法连接模型服务。"
    public static let chooseModelAgain = "保存的模型无法唯一匹配，请重新选择。"
    public static let connectedNoModels = "连接成功，但服务未返回模型。"
    public static let connectionFailed = "连接失败"

    public static func modelsAvailable(_ count: Int) -> String {
        "可用模型：\(count) 个。"
    }

    public static func modelsRestored(_ count: Int) -> String {
        "可用模型：\(count) 个；已恢复 API 模型 ID。"
    }

    public static func modelsNeedSelection(_ count: Int) -> String {
        "可用模型：\(count) 个；\(chooseModelAgain)"
    }

    public static func connectedModels(_ count: Int) -> String {
        "连接成功 — 可用模型 \(count) 个。"
    }

    public static let shortcutsTitle = "默认全局快捷键"
    public static let shortcutsIntro = "这里展示默认配置。打开设置不会注册任何快捷键；快捷键编辑属于 P1 功能。"
    public static let shortcutsAdvisory = "在 macOS 15 上，部分 Option+字母快捷键可能与系统输入源冲突。请改用 Control+字母，或在系统设置中调整输入源。"
    public static let shortcutsSelection = translateSelection
    public static let shortcutsInput = translateInput
    public static let shortcutsScreenshot = translateScreenshot
    public static let shortcutsOCR = screenshotOCR
    public static let shortcutsSilentOCR = silentScreenshotOCR

    public static let results = "结果"
    public static let ocrAutoCopySetting = "自动复制识别文本"
    public static let ocrAutoCopyHelp = "启用后，文字识别会把当前显示模式复制到剪贴板。段落与原始模式可在每个结果窗口中分别选择。"
    public static let accuracy = "准确性"
    public static let ocrAccuracyText = "Vision 文字识别在本机运行。段落分组是后处理步骤；原始识别文本会完整保留，不会被静默修正。"
    public static let ocrOfflineText = "离线语言资源由 macOS 提供。截图和识别文本都不会上传。"
    public static let diagnosticsTitle = "诊断日志"
    public static let level = "级别"
    public static let allLevels = "全部"
    public static let debugLevel = "调试"
    public static let infoLevel = "信息"
    public static let warningLevel = "警告"
    public static let errorLevel = "错误"
    public static let warnings = "警告"
    public static let errors = "错误"
    public static let searchLabel = "搜索"
    public static let category = "类别"
    public static let message = "消息"
    public static let time = "时间"
    public static let filterMessages = "筛选日志"
    public static let noDiagnostics = "暂无诊断日志"
    public static let noDiagnosticsDescription = "应用记录事件后，日志会显示在这里。"
    public static let exportRedactionNotice = "导出前会再次脱敏；Key、Cookie 和 Authorization 值不会被导出。"
    public static let diagnosticsExportFailed = "诊断日志导出失败"
    public static let diagnosticsExportFailedDetail = "文件未写入；敏感值仍保持脱敏。"

    // MARK: - Input translation

    public static let inputWindowTitle = "输入翻译"
    public static let inputHeading = "翻译文本"
    public static let inputPlaceholder = "输入要翻译的文本…"
    public static let inputEmpty = "请输入要翻译的文本。"

    // MARK: - OCR result

    public static let ocrResult = "文字识别结果"
    public static let ocrTextMode = "文字识别文本模式"
    public static let paragraphs = "段落"
    public static let rawOCR = "原始识别"
    public static let autoCopy = "自动复制"
    public static let autoCopyHelp = "将当前文字识别视图以纯文本复制；这会替换剪贴板内容。"
    public static let lowConfidence = "低置信度"
    public static let lowConfidenceHelp = "低置信度的识别行会原样保留并标记。"
    public static let rawOCRNotCopied = "原始识别文本未复制。请调整裁剪范围或更换更清晰的图片后重试。"
    public static let tryBetterImage = "请尝试更紧的裁剪范围或更清晰的图片。原始识别文本未被修改。"
    public static let rawOCRNotice = "原始识别输出按识别顺序拼接，字符未修正。"
    public static let paragraphNotice = "段落由原始识别行分组生成，字符未修正。"
    public static let ocrFailedRetry = "文字识别失败；可以重试。"
    public static let ocrFailedNoRetry = "文字识别失败；此错误无法重试。"
    public static let autoCopyOff = "自动复制已关闭；请手动复制。"
    public static let autoCopyOn = "自动复制已开启；会用纯文本替换剪贴板。"
    public static let noTextRecognized = "图片中未识别到文字。"
    public static let ocrCancelled = "文字识别已取消。"
    public static let offlineVision = "本地 Vision"
    public static let copiedToClipboard = "已复制到剪贴板"
    public static let copyFailed = "复制失败"
    public static let copiedParagraphs = "已将段落复制到剪贴板。"
    public static let copiedRawOCR = "已将原始识别文本复制到剪贴板。"
    public static let noOCRTextToCopy = "没有可复制的文字识别文本。"
    public static let ocrProviderIncomplete = "文字识别服务未完成请求。"

    public static func lowConfidenceCount(_ count: Int) -> String {
        "\(count) 处低置信度"
    }

    public static func lineCount(_ count: Int) -> String {
        "\(count) 行"
    }

    public static func ocrParagraphSummary(count: Int, provider: String) -> String {
        "\(count) 个段落 • \(provider)"
    }

    // MARK: - Permissions

    public static let permissionsHeading = "系统权限"
    public static let permissionsIntro = "LingoBar 仅检查权限状态，不会在此窗口请求权限，也不会自动弹出系统授权窗口。"
    public static let permissionRefresh = "刷新"
    public static let permissionAccessibility = "辅助功能"
    public static let permissionScreenRecording = "屏幕录制"
    public static let permissionAutomation = "自动化"
    public static let permissionPurposeAccessibility = "划词翻译时读取其他应用中选中的文本。"
    public static let permissionPurposeScreenRecording = "截图翻译和文字识别时捕获你选择的屏幕区域。"
    public static let permissionPurposeAutomation = "预留给外部自动化集成；当前构建不会请求此权限。"
    public static let permissionGuidanceAccessibility = "打开“系统设置 → 隐私与安全性 → 辅助功能”，启用 LingoBar。LingoBar 只在此处检查状态，不会自动弹出授权窗口。若已开启仍显示未授权，请退出并重新打开 LingoBar，或在列表中移除后重新添加。"
    public static let permissionGuidanceScreenRecording = "打开“系统设置 → 隐私与安全性 → 屏幕录制”，启用 LingoBar。只有开始截图时才会由系统显示捕获提示。"
    public static let permissionGuidanceAutomation = "自动化属于 P2 集成，此构建不会请求。若以后加入，macOS 会逐应用弹出提示，结果显示在“系统设置 → 隐私与安全性 → 自动化”。"
    public static let permissionAuthorized = "已授权"
    public static let permissionDenied = "未授权"
    public static let permissionNotDetermined = "尚未确定"
    public static let permissionUnknown = "无法检测"
    public static let permissionStatusAuthorizedDetail = "系统返回已授权。"
    public static let permissionStatusNotDeterminedDetail = "尚未检测到授权记录；如已在系统设置中开启，请点击“刷新”或重新打开应用。"
    public static let permissionStatusDeniedDetail = "系统未返回授权。可能尚未授予、已被关闭，或当前构建与系统设置中的旧条目不匹配。请检查系统设置后重新打开应用。"
    public static let permissionStatusRevokedDetail = "此前检测到已授权，本次检测未通过；权限可能已被撤销，或应用重新构建后需要重新添加。"
    public static let permissionStatusUnknownDetail = "该系统权限无法通过当前 API 检测；请查看系统设置。"

    public static func permissionTitle(_ kind: PermissionKind) -> String {
        switch kind {
        case .accessibility: return permissionAccessibility
        case .screenRecording: return permissionScreenRecording
        case .automation: return permissionAutomation
        }
    }

    public static func permissionPurpose(_ kind: PermissionKind) -> String {
        switch kind {
        case .accessibility: return permissionPurposeAccessibility
        case .screenRecording: return permissionPurposeScreenRecording
        case .automation: return permissionPurposeAutomation
        }
    }

    public static func permissionGuidance(_ kind: PermissionKind) -> String {
        switch kind {
        case .accessibility: return permissionGuidanceAccessibility
        case .screenRecording: return permissionGuidanceScreenRecording
        case .automation: return permissionGuidanceAutomation
        }
    }

    public static func permissionStatusLabel(_ status: PermissionStatus) -> String {
        switch status {
        case .authorized: return permissionAuthorized
        case .denied: return permissionDenied
        case .notDetermined: return permissionNotDetermined
        case .unknown: return permissionUnknown
        }
    }

    // MARK: - Workflow errors

    public static let noTextSelected = "未选中文本"
    public static let noTextSelectedDetail = "请在其他应用中选择文本后重试。"
    public static let nothingToTranslate = "没有可翻译的文本"
    public static let nothingToTranslateDetail = "请输入文本后再翻译。"
    public static let noTextRecognizedTitle = "未识别到文字"
    public static let noTextRecognizedDetail = "所选区域没有可识别的文字。"
    public static let screenshotTranslationFailed = "截图翻译失败"
    public static let screenshotOCRFailed = "截图文字识别失败"
    public static let noProviderEnabled = "未启用任何模型服务"
    public static let noProviderEnabledDetail = "请先在设置中配置并启用模型服务。"
    public static let modelSelectionNeedsAttention = "模型选择需要处理"
    public static let modelSelectionDetail = "保存的模型名称无法唯一对应到 API 模型 ID。请打开“设置 → 模型服务”重新选择模型。"
    public static func modelNotFound(_ selection: String) -> String {
        "保存的模型“\(selection)”不在服务目录中，请重新选择模型。"
    }

    public static func modelAmbiguous(_ selection: String) -> String {
        "保存的模型“\(selection)”匹配多个 API 模型，请重新选择模型。"
    }
    public static let accessibilityRequired = "需要辅助功能权限"
    public static let accessibilityRequiredDetail = "请在“系统设置 → 隐私与安全性 → 辅助功能”中启用 LingoBar，然后重试。"
    public static let selectionCaptureFailed = "取词失败"
    public static let selectionTimeout = "取词超时"
    public static let selectionUnsupportedApplication = "当前应用不支持直接取词"
    public static let selectionUnsupportedApplicationDetail = "该应用没有提供可读取的选中文本属性。剪贴板回退当前未启用，可换一个应用重试。"
    public static let selectionFocusChanged = "前台应用已切换"
    public static let operationFailed = "操作无法完成。"
    public static let ocrFailed = "文字识别失败"

    // MARK: - Technical error descriptions

    public static let missingCredential = "此模型服务需要 API Key。"
    public static let invalidImage = "图片为空或无效。"
    public static let shortcutNeedsModifier = "请至少按住 Command、Option、Control 或 Shift 中的一个修饰键。"
    public static let shortcutNeedsKey = "请再按一个非修饰键。"
    public static let shortcutUnsupportedModifier = "不支持该修饰键。"
    public static let shortcutUnsupportedKey = "该按键不能用于全局快捷键。"
    public static let hotkeyUnknownAction = "未知的快捷键动作。"
    public static let hotkeyInvalidCombination = "快捷键组合无效。"
    public static let hotkeyDuplicate = "该快捷键已分配给 LingoBar 的其他动作。"
    public static let hotkeyCarbonConflict = "该快捷键已被 macOS 或其他应用占用。"
    public static let hotkeyRegistrarFailed = "快捷键注册器失败。"
    public static let hotkeyUnregisterFailed = "无法注销现有快捷键。"

    public static func malformedShortcut(_ reason: String) -> String {
        "快捷键格式无效：\(reason)"
    }

    public static func unsupportedShortcutModifier(_ modifier: String) -> String {
        "不支持该修饰键：\(modifier)"
    }

    public static func unsupportedShortcutKey(_ key: String) -> String {
        "不支持该按键：\(key)"
    }

    public static func carbonHotkeyStatus(_ status: Int32) -> String {
        "Carbon 快捷键操作失败（OSStatus \(status)）。"
    }
    public static let providerRejectedKey = "模型服务拒绝了 API Key。"
    public static let providerRateLimited = "已达到模型服务的请求频率限制。"
    public static let providerEmptyCatalog = "模型服务未返回任何模型。"
    public static let providerHTTPFailure = "模型服务返回错误。"
    public static let credentialUnavailable = "无法从钥匙串读取 API Key。"
    public static let invalidEndpoint = "接口地址无效。"
    public static let insecureEndpoint = "接口地址必须使用 HTTPS（本地回环地址除外）。"
    public static let providerTimedOut = "模型服务请求超时。"
    public static let providerCancelled = "模型服务请求已取消。"
    public static let providerEmptyResponse = "模型服务返回了空响应。"
    public static let providerResponseTooLarge = "模型服务响应超过大小限制。"
    public static let providerStreamIncomplete = "模型服务流式响应提前结束。"
    public static let serverUnavailable = "服务器不可用。"
    public static let appleTranslationFailed = "Apple 翻译失败。"

    public static func localServerUnavailable(_ service: String) -> String {
        "无法连接本地 \(service) 服务，请确认它正在运行。"
    }

    public static func invalidProviderConfiguration(_ reason: String) -> String {
        "模型服务配置无效：\(reason)"
    }

    public static func unknownProvider(_ id: String) -> String {
        "未知的模型服务：\(id)"
    }

    public static func duplicateProvider(_ id: String) -> String {
        "模型服务标识重复：\(id)"
    }

    public static func providerDisabled(_ id: String) -> String {
        "模型服务已禁用：\(id)"
    }

    public static func providerUnauthorized(_ status: Int, _ requestID: String?) -> String {
        var text = "认证失败（HTTP \(status)"
        if let requestID { text += "，请求 \(requestID)" }
        return text + "）。请检查 API Key。"
    }

    public static func providerForbidden(_ status: Int, _ requestID: String?) -> String {
        var text = "权限不足（HTTP \(status)"
        if let requestID { text += "，请求 \(requestID)" }
        return text + "）。"
    }

    public static func providerRateLimited(_ seconds: Int?) -> String {
        if let seconds {
            return "请求频率受限，请在 \(seconds) 秒后重试。"
        }
        return "模型服务限制了请求频率。"
    }

    public static func providerServerError(_ status: Int, _ requestID: String?) -> String {
        var text = "模型服务内部错误（HTTP \(status)"
        if let requestID { text += "，请求 \(requestID)" }
        return text + "）。"
    }

    public static func providerRejectedRequest(_ status: Int, _ requestID: String?, _ message: String?) -> String {
        var text = "模型服务拒绝了请求（HTTP \(status)"
        if let requestID { text += "，请求 \(requestID)" }
        text += "）。"
        if let message, !message.isEmpty { text += " \(message)" }
        return text
    }

    public static func providerConnectionFailed(_ reason: String) -> String {
        "无法连接模型服务：\(reason)"
    }

    public static func providerDecodingFailed(_ reason: String) -> String {
        "无法解析模型服务响应：\(reason)"
    }

    public static func unsupportedProviderOperation(_ reason: String) -> String {
        "模型服务不支持此操作：\(reason)"
    }
    public static let clipboardItemUnreadable = "剪贴板项目无法读取。"
    public static let clipboardRepresentationUnreadable = "无法读取剪贴板中的一种数据格式。"
    public static let clipboardChanged = "剪贴板在捕获过程中发生了变化。"
    public static let clipboardRestoreFailed = "无法恢复原剪贴板内容。"
    public static let screenRecordingPermissionRequired = "需要屏幕录制权限。"
    public static let displayUnavailable = "所选显示器已不可用。"
    public static let emptySelection = "所选区域为空。"
    public static let screenCaptureFailed = "屏幕捕获失败。"
    public static let noSelection = "未选中可读取的文本。"
    public static let accessibilityPermissionRequired = "读取选区需要辅助功能权限。"
    public static let secureInputActive = "当前处于安全输入状态，已禁用取词。"
    public static let selectionTimedOut = "取词请求超时。"
    public static let frontmostChanged = "取词过程中前台应用发生了变化。"
    public static let clipboardFallbackDisabled = "剪贴板回退已关闭。"
    public static let clipboardUnsafe = "无法安全捕获剪贴板。"
    public static let copiedTextUnreadable = "无法读取复制后的文本。"
    public static let copyCommandFailed = "无法发送复制命令。"
    public static let keychainOperationFailed = "钥匙串操作失败。"
    public static let invalidUTF8 = "钥匙串项目包含无效文本数据。"
    public static let databaseClosed = "数据库已关闭。"
    public static let databaseUnknownTable = "未知的数据表。"

    public static func providerHTTPStatus(_ status: Int) -> String {
        "模型服务返回 HTTP \(status)。"
    }

    public static func accessibilityRequestFailed(_ code: Int32) -> String {
        "辅助功能请求失败（代码 \(code)）。"
    }

    public static func databaseOpenFailed(_ code: Int32) -> String {
        "数据库打开失败（SQLite \(code)）。"
    }

    public static func databaseError(_ code: Int32) -> String {
        "SQLite 错误 \(code)。"
    }

    public static func keychainStatus(_ status: Int32) -> String {
        "钥匙串操作失败（OSStatus \(status)）。"
    }

    public static func clipboardItemHasNoRepresentations(_ index: Int) -> String {
        "剪贴板第 \(index + 1) 项没有可读取的数据格式。"
    }

    public static func clipboardRepresentationUnreadable(_ type: String) -> String {
        "无法读取剪贴板数据格式 \(type)。"
    }

    public static func displayUnavailable(_ id: UInt32) -> String {
        "显示器 \(id) 已不可用。"
    }

    public static func screenCaptureFailedReason(_ reason: String) -> String {
        "屏幕捕获失败：\(reason)"
    }

    public static func accessibilityRequestFailedDetail(_ code: Int32) -> String {
        "辅助功能请求失败（代码 \(code)）。"
    }

    public static func databaseOpenFailedDetail(_ code: Int32, _ message: String) -> String {
        "数据库打开失败（SQLite \(code)）：\(message)"
    }

    public static func databaseErrorDetail(_ code: Int32, _ message: String) -> String {
        "SQLite 错误 \(code)：\(message)"
    }

    public static func invalidMigrationPlan(_ reason: String) -> String {
        "迁移计划无效：\(reason)"
    }

    public static func migrationFailed(_ version: Int, _ message: String) -> String {
        "迁移 \(version) 失败：\(message)"
    }

    public static func unknownTable(_ table: String) -> String {
        "未知的数据表：\(table)"
    }

    public static func ocrFailedReason(_ reason: String) -> String {
        "文字识别失败：\(reason)"
    }

    public static func unsupportedOCRLanguage(_ language: String) -> String {
        "不支持的文字识别语言：\(language)"
    }
}