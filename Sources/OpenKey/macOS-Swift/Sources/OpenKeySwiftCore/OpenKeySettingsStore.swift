import Foundation
import Observation
#if canImport(AppKit)
import AppKit
#endif

@Observable public final class OpenKeySettingsStore: @unchecked Sendable {
    public static let shared = OpenKeySettingsStore()
    
    // UserDefaults Keys
    public enum Keys {
        public static let language = "Language" // 0: English, 1: Vietnamese
        public static let inputType = "InputType" // 0: Telex, 1: VNI
        public static let checkSpelling = "Spelling"
        public static let restoreIfWrongSpelling = "RestoreIfInvalidWord"
        public static let useModernOrthography = "ModernOrthography"
        public static let fixRecommendBrowser = "FixRecommendBrowser"
        public static let useSmartSwitchKey = "UseSmartSwitchKey"
        public static let otherLanguage = "OtherLanguage"
        public static let switchKeyStatus = "SwitchKeyStatus"
        public static let beepOnSwitch = "BeepOnSwitch"
        public static let smartSwitchData = "SmartSwitchData"
        public static let autoWordingEnabled = "AutoWordingEnabled"
        public static let grammarRepairEnabled = "GrammarRepairEnabled"
        public static let doubleSpacePeriodEnabled = "DoubleSpacePeriodEnabled"
        public static let shorthandExpansionEnabled = "ShorthandExpansionEnabled"
        public static let candidateSuggestionsEnabled = "CandidateSuggestionsEnabled"
        public static let customShorthands = "CustomShorthandsData"
        public static let uiLanguage = "UILanguage" // 1: Vietnamese, 0: English
        public static let debugModeEnabled = "DebugModeEnabled"
        public static let quickTelexEnabled = "QuickTelexEnabled"
    }
    
    // Default switch key: Option + Z (0x7A000206)
    public static let defaultSwitchKey: Int = 0x7A000206
    
    public var activeAppBundleId: String?
    
    public func resolveTargetAppBundleId() -> String? {
        if let bundleId = activeAppBundleId {
            return bundleId
        }
        #if canImport(AppKit)
        if let front = NSWorkspace.shared.frontmostApplication?.bundleIdentifier,
           front != "com.tuyenmai.openkey.swift" {
            return front
        }
        #endif
        return nil
    }
    public var onLanguageChanged: (@MainActor @Sendable (Int) -> Void)?
    public var onStatusChanged: (@MainActor @Sendable () -> Void)?
    private var isApplyingSmartSwitch: Bool = false
    private var isBatchUpdatingAutoWording: Bool = false

    private func notifyStatusChanged() {
        if let callback = onStatusChanged {
            if Thread.isMainThread {
                MainActor.assumeIsolated { callback() }
            } else {
                DispatchQueue.main.async { callback() }
            }
        }
    }
    
    public var language: Int {
        didSet {
            UserDefaults.standard.set(language, forKey: Keys.language)
            OpenKeyLogger.shared.log(.settings, "Language changed to \(language == 1 ? "Vietnamese" : "English")")
            syncToEngine()
            if let callback = onLanguageChanged {
                if Thread.isMainThread {
                    MainActor.assumeIsolated { callback(language) }
                } else {
                    DispatchQueue.main.async { callback(self.language) }
                }
            }
            if !isApplyingSmartSwitch && useSmartSwitchKey {
                if let bundleId = resolveTargetAppBundleId() {
                    OKSetAppInputMethodStatus(bundleId, Int32(language))
                    saveSmartSwitchData()
                }
            }
        }
    }
    
    public var uiLanguage: Int {
        didSet {
            if uiLanguage != 0 && uiLanguage != 1 {
                uiLanguage = 1
                return
            }
            UserDefaults.standard.set(uiLanguage, forKey: Keys.uiLanguage)
            OpenKeyLogger.shared.log(.settings, "UILanguage changed to \(uiLanguage == 1 ? "Vietnamese" : "English")")
        }
    }
    
    public var debugModeEnabled: Bool {
        didSet {
            UserDefaults.standard.set(debugModeEnabled, forKey: Keys.debugModeEnabled)
            OpenKeyLogger.shared.isEnabled = debugModeEnabled
            OpenKeyLogger.shared.log(.settings, "DebugModeEnabled changed to \(debugModeEnabled)")
        }
    }
    
    public var inputType: Int {
        didSet {
            if inputType != 0 && inputType != 1 {
                inputType = 0
                return
            }
            UserDefaults.standard.set(inputType, forKey: Keys.inputType)
            syncToEngine()
        }
    }
    
    public var checkSpelling: Bool {
        didSet {
            UserDefaults.standard.set(checkSpelling, forKey: Keys.checkSpelling)
            syncToEngine()
        }
    }
    
    public var restoreIfWrongSpelling: Bool {
        didSet {
            UserDefaults.standard.set(restoreIfWrongSpelling, forKey: Keys.restoreIfWrongSpelling)
            syncToEngine()
        }
    }
    
    public var useModernOrthography: Bool {
        didSet {
            UserDefaults.standard.set(useModernOrthography, forKey: Keys.useModernOrthography)
            syncToEngine()
        }
    }
    
    public var fixRecommendBrowser: Bool {
        didSet {
            UserDefaults.standard.set(fixRecommendBrowser, forKey: Keys.fixRecommendBrowser)
            syncToEngine()
        }
    }
    
    public var useSmartSwitchKey: Bool {
        didSet {
            UserDefaults.standard.set(useSmartSwitchKey, forKey: Keys.useSmartSwitchKey)
            syncToEngine()
            if useSmartSwitchKey {
                if let bundleId = resolveTargetAppBundleId() {
                    OKSetAppInputMethodStatus(bundleId, Int32(language))
                    saveSmartSwitchData()
                }
            }
        }
    }
    
    public var otherLanguage: Bool {
        didSet {
            UserDefaults.standard.set(otherLanguage, forKey: Keys.otherLanguage)
        }
    }
    
    public var switchKeyStatus: Int {
        didSet {
            UserDefaults.standard.set(switchKeyStatus, forKey: Keys.switchKeyStatus)
        }
    }
    
    public var beepOnSwitch: Bool {
        didSet {
            UserDefaults.standard.set(beepOnSwitch, forKey: Keys.beepOnSwitch)
        }
    }
    
    public var autoWordingEnabled: Bool {
        didSet {
            UserDefaults.standard.set(autoWordingEnabled, forKey: Keys.autoWordingEnabled)
            if autoWordingEnabled && !grammarRepairEnabled && !shorthandExpansionEnabled && !candidateSuggestionsEnabled {
                isBatchUpdatingAutoWording = true
                grammarRepairEnabled = true
                shorthandExpansionEnabled = true
                candidateSuggestionsEnabled = true
                UserDefaults.standard.set(true, forKey: Keys.grammarRepairEnabled)
                UserDefaults.standard.set(true, forKey: Keys.shorthandExpansionEnabled)
                UserDefaults.standard.set(true, forKey: Keys.candidateSuggestionsEnabled)
                isBatchUpdatingAutoWording = false
            }
            if !autoWordingEnabled {
                AutoWordingEngine.shared.clearCandidates()
            }
            syncToEngine()
        }
    }
    
    public var grammarRepairEnabled: Bool {
        didSet {
            UserDefaults.standard.set(grammarRepairEnabled, forKey: Keys.grammarRepairEnabled)
            if !isBatchUpdatingAutoWording {
                syncToEngine()
            }
        }
    }
    
    public var doubleSpacePeriodEnabled: Bool {
        didSet {
            UserDefaults.standard.set(doubleSpacePeriodEnabled, forKey: Keys.doubleSpacePeriodEnabled)
            if !isBatchUpdatingAutoWording {
                syncToEngine()
            }
        }
    }
    
    public var shorthandExpansionEnabled: Bool {
        didSet {
            UserDefaults.standard.set(shorthandExpansionEnabled, forKey: Keys.shorthandExpansionEnabled)
            if !isBatchUpdatingAutoWording {
                syncToEngine()
            }
        }
    }
    
    public var candidateSuggestionsEnabled: Bool {
        didSet {
            UserDefaults.standard.set(candidateSuggestionsEnabled, forKey: Keys.candidateSuggestionsEnabled)
            if !candidateSuggestionsEnabled {
                AutoWordingEngine.shared.clearCandidates()
            }
            if !isBatchUpdatingAutoWording {
                syncToEngine()
            }
        }
    }
    
    public var customShorthands: [String: String] {
        didSet {
            UserDefaults.standard.set(customShorthands, forKey: Keys.customShorthands)
            syncToEngine()
        }
    }
    
    public var launchAtLogin: Bool = false
    public var isAccessibilityTrusted: Bool = false {
        didSet {
            notifyStatusChanged()
        }
    }
    public var quickTelexEnabled: Bool = false {
        didSet {
            UserDefaults.standard.set(quickTelexEnabled, forKey: Keys.quickTelexEnabled)
            syncToEngine()
        }
    }
    public var excludedBundleIds: Set<String> = [] {
        didSet {
            notifyStatusChanged()
        }
    }
    
    public func isAppExcluded(_ bundleId: String?) -> Bool {
        guard let bundleId = bundleId, !bundleId.isEmpty else { return false }
        return excludedBundleIds.contains(bundleId) || SmartSwitchStore.shared.isExcluded(bundleId: bundleId)
    }
    
    public func setAppExcluded(_ excluded: Bool, bundleId: String) {
        guard !bundleId.isEmpty else { return }
        SmartSwitchStore.shared.setExcluded(excluded, bundleId: bundleId)
        excludedBundleIds = SmartSwitchStore.shared.excludedBundleIds
    }

    public func clearExcludedApps() {
        SmartSwitchStore.shared.clearExcludedApps()
        excludedBundleIds = SmartSwitchStore.shared.excludedBundleIds
    }

    public func toggleAppExclusion(_ bundleId: String) {
        setAppExcluded(!isAppExcluded(bundleId), bundleId: bundleId)
    }
    
    public func resetSmartSwitchData() {
        SmartSwitchStore.shared.resetSmartSwitchData()
    }
    
    public init() {
        let defaults = UserDefaults.standard
        defaults.register(defaults: [
            Keys.language: 1, // Vietnamese by default
            Keys.uiLanguage: 1, // 1: Vietnamese, 0: English
            Keys.inputType: 0, // Telex by default
            Keys.checkSpelling: true,
            Keys.restoreIfWrongSpelling: true,
            Keys.useModernOrthography: true,
            Keys.fixRecommendBrowser: true,
            Keys.useSmartSwitchKey: true,
            Keys.otherLanguage: true,
            Keys.switchKeyStatus: Self.defaultSwitchKey,
            Keys.beepOnSwitch: false,
            Keys.quickTelexEnabled: false,
            Keys.autoWordingEnabled: false,
            Keys.grammarRepairEnabled: false,
            Keys.doubleSpacePeriodEnabled: false,
            Keys.shorthandExpansionEnabled: false,
            Keys.candidateSuggestionsEnabled: false,
            Keys.debugModeEnabled: false
        ])
        
        self.language = defaults.integer(forKey: Keys.language)
        let rawUILang = defaults.object(forKey: Keys.uiLanguage) != nil ? defaults.integer(forKey: Keys.uiLanguage) : 1
        self.uiLanguage = (rawUILang == 0) ? 0 : 1
        let rawInputType = defaults.integer(forKey: Keys.inputType)
        self.inputType = (rawInputType == 1) ? 1 : 0
        self.checkSpelling = defaults.bool(forKey: Keys.checkSpelling)
        self.restoreIfWrongSpelling = defaults.bool(forKey: Keys.restoreIfWrongSpelling)
        self.useModernOrthography = defaults.bool(forKey: Keys.useModernOrthography)
        self.fixRecommendBrowser = defaults.bool(forKey: Keys.fixRecommendBrowser)
        self.useSmartSwitchKey = defaults.bool(forKey: Keys.useSmartSwitchKey)
        self.otherLanguage = defaults.bool(forKey: Keys.otherLanguage)
        self.switchKeyStatus = defaults.integer(forKey: Keys.switchKeyStatus)
        self.beepOnSwitch = defaults.bool(forKey: Keys.beepOnSwitch)
        self.quickTelexEnabled = defaults.bool(forKey: Keys.quickTelexEnabled)
        self.excludedBundleIds = SmartSwitchStore.shared.excludedBundleIds
        defaults.set(false, forKey: Keys.autoWordingEnabled)
        defaults.set(false, forKey: Keys.grammarRepairEnabled)
        defaults.set(false, forKey: Keys.doubleSpacePeriodEnabled)
        defaults.set(false, forKey: Keys.shorthandExpansionEnabled)
        defaults.set(false, forKey: Keys.candidateSuggestionsEnabled)
        self.autoWordingEnabled = false
        self.grammarRepairEnabled = false
        self.doubleSpacePeriodEnabled = false
        self.shorthandExpansionEnabled = false
        self.candidateSuggestionsEnabled = false
        let debugMode = defaults.bool(forKey: Keys.debugModeEnabled)
        self.debugModeEnabled = debugMode
        self.customShorthands = defaults.dictionary(forKey: Keys.customShorthands) as? [String: String] ?? [:]
        OpenKeyLogger.shared.isEnabled = debugMode
        
        OKEngineInit()
        
        if let data = defaults.data(forKey: Keys.smartSwitchData) {
            data.withUnsafeBytes { rawBuffer in
                if let base = rawBuffer.baseAddress?.assumingMemoryBound(to: UInt8.self) {
                    OKInitSmartSwitchKey(base, Int32(rawBuffer.count))
                }
            }
        }
        
        syncToEngine()
    }
    
    public func applySmartSwitchLanguage(_ newLang: Int) {
        isApplyingSmartSwitch = true
        self.language = newLang
        isApplyingSmartSwitch = false
    }
    
    public func saveSmartSwitchData() {
        let size = OKGetSmartSwitchKeySaveData(nil, 0)
        guard size > 0 else { return }
        var buffer = [UInt8](repeating: 0, count: Int(size))
        _ = OKGetSmartSwitchKeySaveData(&buffer, Int32(size))
        UserDefaults.standard.set(Data(buffer), forKey: Keys.smartSwitchData)
    }
    
    public func syncToEngine() {
        OKEngineSyncConfig(
            Int32(language),
            Int32(inputType),
            checkSpelling ? 1 : 0,
            useModernOrthography ? 1 : 0,
            restoreIfWrongSpelling ? 1 : 0,
            fixRecommendBrowser ? 1 : 0,
            useSmartSwitchKey ? 1 : 0,
            autoWordingEnabled ? 1 : 0,
            grammarRepairEnabled ? 1 : 0,
            shorthandExpansionEnabled ? 1 : 0,
            candidateSuggestionsEnabled ? 1 : 0,
            doubleSpacePeriodEnabled ? 1 : 0,
            quickTelexEnabled ? 1 : 0
        )
        AutoWordingEngine.shared.customShorthands = customShorthands
    }
    
    public func setCustomShorthand(trigger: String, replacement: String) {
        let cleanTrigger = trigger.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let cleanReplacement = replacement.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanTrigger.isEmpty && !cleanReplacement.isEmpty else { return }
        customShorthands[cleanTrigger] = cleanReplacement
    }
    
    public func removeCustomShorthand(trigger: String) {
        let cleanTrigger = trigger.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        customShorthands.removeValue(forKey: cleanTrigger)
    }
    
    public func toggleLanguage() {
        language = (language == 1) ? 0 : 1
        if beepOnSwitch {
            #if canImport(AppKit)
            NSSound.beep()
            #endif
        }
    }
}
