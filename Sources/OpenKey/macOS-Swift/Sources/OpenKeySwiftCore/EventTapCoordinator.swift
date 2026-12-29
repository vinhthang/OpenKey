import Cocoa
import CoreGraphics
import ApplicationServices
#if canImport(Carbon)
import Carbon
#endif

public final class EventTapCoordinator: @unchecked Sendable {
    public static let shared = EventTapCoordinator()
    
    // Environment detection forwarding for backward compatibility (REQ-009, ADR-008)
    public static func isSecureEventInputActive() -> Bool { SystemEnvironmentDetector.isSecureEventInputActive() }
    public static func isLauncherApp(bundleId: String?) -> Bool { SystemEnvironmentDetector.isLauncherApp(bundleId: bundleId) }
    public static func isTerminalApp(bundleId: String?) -> Bool { SystemEnvironmentDetector.isTerminalApp(bundleId: bundleId) }
    public static func markSpotlightNeedsRecheck() { SystemEnvironmentDetector.markSpotlightNeedsRecheck() }
    public static func invalidateSpotlightCache() { SystemEnvironmentDetector.invalidateSpotlightCache() }
    public static func isSpotlightOverlayVisible(frontmostBundleId: String? = nil) -> Bool { SystemEnvironmentDetector.isSpotlightOverlayVisible(frontmostBundleId: frontmostBundleId) }
    
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var trustPollingTimer: Timer?
    private var notificationTokens: [NSObjectProtocol] = []
    private let settings = OpenKeySettingsStore.shared
    private let injector = KeystrokeInjector.shared
    private let logger: OpenKeyLogger
    
    // State tracking for hotkey handling
    private var swallowNextKeyUp: Bool = false
    private var pendingModifierTap: Bool = false
    private var modifierTapCancelled: Bool = false
    
    public private(set) var isRunning: Bool = false
    public var isTrustedProvider: () -> Bool = { AXIsProcessTrusted() }
    public var customTapSetup: (() -> Bool)? = nil
    public var promptOnUntrusted: Bool = true
    public var isTrustPollingActive: Bool { trustPollingTimer != nil }
    
    public init(logger: OpenKeyLogger = .shared) {
        self.logger = logger
        if let frontmost = NSWorkspace.shared.frontmostApplication?.bundleIdentifier,
           frontmost != "com.tuyenmai.openkey.swift" {
            settings.activeAppBundleId = frontmost
        }
        setupAppSwitchObserver()
        setupWakeObserver()
    }
    
    deinit {
        for token in notificationTokens {
            NotificationCenter.default.removeObserver(token)
            NSWorkspace.shared.notificationCenter.removeObserver(token)
        }
    }
    
    public func start() {
        checkAccessibilityAndSetupTap()
    }
    
    public func stop() {
        trustPollingTimer?.invalidate(); trustPollingTimer = nil
        if let runLoopSource = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
            self.runLoopSource = nil
        }
        if let eventTap = eventTap {
            CGEvent.tapEnable(tap: eventTap, enable: false)
            self.eventTap = nil
        }
        isRunning = false
    }
    
    public func resetAndCheckAccessibility() {
        stop()
        checkAccessibilityAndSetupTap()
    }

    public func pollAccessibilityTrustOnce() {
        if setupEventTap() {
            settings.isAccessibilityTrusted = true
            trustPollingTimer?.invalidate()
            trustPollingTimer = nil
        }
    }

    public func checkAccessibilityAndSetupTap() {
        if setupEventTap() {
            settings.isAccessibilityTrusted = true
            trustPollingTimer?.invalidate(); trustPollingTimer = nil
            return
        }
        if promptOnUntrusted {
            let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
            _ = AXIsProcessTrustedWithOptions(options)
        }
        settings.isAccessibilityTrusted = false
        if trustPollingTimer == nil {
            trustPollingTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
                self?.pollAccessibilityTrustOnce()
            }
        }
    }
    
    @discardableResult
    private func setupEventTap() -> Bool {
        guard isTrustedProvider() else {
            if isRunning || eventTap != nil {
                stop()
            }
            return false
        }
        if let custom = customTapSetup {
            if isRunning {
                return true
            }
            if custom() {
                isRunning = true
                return true
            }
            return false
        }
        if eventTap != nil {
            return true
        }
        let eventMask: CGEventMask = (1 << CGEventType.keyDown.rawValue) | (1 << CGEventType.keyUp.rawValue) |
                                     (1 << CGEventType.flagsChanged.rawValue) | (1 << CGEventType.leftMouseDown.rawValue) |
                                     (1 << CGEventType.rightMouseDown.rawValue) | (1 << CGEventType.otherMouseDown.rawValue)
        let observer = UnsafeMutableRawPointer(Unmanaged.passUnretained(self).toOpaque())
        
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: eventMask,
            callback: eventTapCallback,
            userInfo: observer
        ) else {
            return false
        }
        
        self.eventTap = tap
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        self.runLoopSource = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        isRunning = true
        return true
    }
    
    public static func isBypassedApp(bundleId: String?) -> Bool {
        return isTerminalApp(bundleId: bundleId) ||
            isLauncherApp(bundleId: bundleId) ||
            SmartSwitchStore.shared.isExcluded(bundleId: bundleId)
    }

    private func setupAppSwitchObserver() {
        let token = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let self = self else { return }
            guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                  let bundleId = app.bundleIdentifier else { return }
            Self.invalidateSpotlightCache()
            self.handleAppSwitch(bundleId: bundleId)
        }
        notificationTokens.append(token)
    }
    
    private func setupWakeObserver() {
        let token = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self = self else { return }
            self.resetTapInteractionState()
            if let tap = self.eventTap {
                CGEvent.tapEnable(tap: tap, enable: true)
            } else {
                self.setupEventTap()
            }
        }
        notificationTokens.append(token)
    }
    
    public func handleAppSwitch(bundleId: String) {
        OKEngineResetSession()
        if bundleId == "com.tuyenmai.openkey.swift" { return }
        settings.activeAppBundleId = bundleId
        guard settings.useSmartSwitchKey && !EventTapCoordinator.isTerminalApp(bundleId: bundleId) && !SmartSwitchStore.shared.isExcluded(bundleId: bundleId) else { return }
        let currentLang = settings.language
        let appLang = OKGetAppInputMethodStatus(bundleId, Int32(currentLang))
        if appLang >= 0 && appLang != currentLang {
            settings.applySmartSwitchLanguage(Int(appLang))
        } else if appLang == -1 {
            settings.saveSmartSwitchData()
        }
    }
    
    public func saveLanguageForApp(bundleId: String, language: Int) {
        OKSetAppInputMethodStatus(bundleId, Int32(language))
        settings.saveSmartSwitchData()
    }

    public func resetTapInteractionState() {
        pendingModifierTap = false
        modifierTapCancelled = false
        swallowNextKeyUp = false
        OKEngineResetSession()
    }

    public func handleToggleLanguage(_ newLang: Int) {
        OKEngineResetSession()
        settings.language = newLang
        if settings.beepOnSwitch {
            #if canImport(AppKit)
            if Thread.isMainThread {
                NSSound.beep()
            } else {
                DispatchQueue.main.async { NSSound.beep() }
            }
            #endif
        }
    }
    
    // MARK: - Pure Testable Event Evaluation Pipeline
    public func evaluateKeyEvent(_ context: KeyEventContext) -> EventTapAction {
        // 1. Ignore self-generated synthetic events
        if context.isSelfEvent {
            return .passThrough(resetSession: false)
        }
        
        // 2. Mouse events reset session and cancel pending modifier tap
        if context.eventType == .leftMouseDown ||
           context.eventType == .rightMouseDown ||
           context.eventType == .otherMouseDown {
            pendingModifierTap = false
            modifierTapCancelled = false
            return .passThrough(resetSession: true)
        }
        
        let isModifierOnly = HotKeyMatcher.isModifierOnlyTap(config: context.switchKeyStatus)
        let modifierMask: CGEventFlags = [.maskControl, .maskAlternate, .maskCommand, .maskShift]
        let activeModifiers = context.flags.intersection(modifierMask)
        
        // 3. Modifier-Only HotKey (0xFE)
        if isModifierOnly {
            if context.eventType == .flagsChanged {
                let matchesModifier = HotKeyMatcher.matches(keyCode: 0xFE, flags: context.flags, config: context.switchKeyStatus)
                if matchesModifier {
                    if !modifierTapCancelled {
                        pendingModifierTap = true
                    }
                } else if activeModifiers.isEmpty {
                    let shouldToggle = pendingModifierTap && !modifierTapCancelled
                    pendingModifierTap = false
                    modifierTapCancelled = false
                    if shouldToggle {
                        let newLang = (context.language == 1) ? 0 : 1
                        return .toggleLanguage(newLanguage: newLang)
                    }
                } else {
                    modifierTapCancelled = true
                }
                return .passThrough(resetSession: false)
            } else if context.eventType == .keyDown {
                // If any regular key is pressed while modifier is held, cancel modifier tap
                if pendingModifierTap {
                    modifierTapCancelled = true
                }
            }
        }
        
        // 4. Regular HotKey (e.g. Option + Z)
        if !isModifierOnly && context.eventType == .flagsChanged && swallowNextKeyUp &&
           !HotKeyMatcher.modifiersMatch(flags: context.flags, config: context.switchKeyStatus) {
            swallowNextKeyUp = false
        }
        let matchesHotKey = HotKeyMatcher.matches(keyCode: UInt16(context.keyCode), flags: context.flags, config: context.switchKeyStatus)
        if !isModifierOnly && matchesHotKey {
            if context.eventType == .keyDown {
                if context.isAutoRepeat {
                    return .swallow // Swallow repeated keyDown without re-toggling
                }
                swallowNextKeyUp = true
                let newLang = (context.language == 1) ? 0 : 1
                return .toggleLanguage(newLanguage: newLang)
            } else if context.eventType == .keyUp {
                if swallowNextKeyUp {
                    swallowNextKeyUp = false
                    return .swallow // Swallow corresponding keyUp
                }
            }
        }
        
        if context.eventType == .keyUp || context.eventType == .flagsChanged {
            return .passThrough(resetSession: false)
        }
        
        // 4.1. Secure Input Protection (REQ-001, ADR-001, REQ-013)
        if context.isSecureInput {
            logger.log(.eventTap, "Secure input active — keystroke redacted, bypassing IME")
            AutoWordingEngine.shared.clearCandidates()
            return .passThrough(resetSession: true)
        }
        
        // 5. Bypass on Command/Control/Option shortcuts
        if context.flags.contains(.maskCommand) || context.flags.contains(.maskControl) || context.flags.contains(.maskAlternate) {
            logger.log(.eventTap, "Bypassing IME: reason=shortcut, app=\(context.activeAppBundleId ?? "none")")
            return .passThrough(resetSession: true)
        }
        
        // 6-9. Fast bypass checks
        if EventTapCoordinator.isTerminalApp(bundleId: context.activeAppBundleId) {
            logger.log(.eventTap, "Bypassing IME: reason=terminalApp, app=\(context.activeAppBundleId ?? "none")")
            return .passThrough(resetSession: true)
        }
        let isExcluded = context.excludedBundleIds.map { idSet in
            context.activeAppBundleId.map { idSet.contains($0) } ?? false
        } ?? SmartSwitchStore.shared.isExcluded(bundleId: context.activeAppBundleId)
        if isExcluded {
            logger.log(.eventTap, "Bypassing IME: reason=excludedApp, app=\(context.activeAppBundleId ?? "none")")
            return .passThrough(resetSession: true)
        }
        if context.isSpotlightVisible || EventTapCoordinator.isLauncherApp(bundleId: context.activeAppBundleId) {
            logger.log(.eventTap, "Bypassing IME: reason=launcherOrSpotlight, app=\(context.activeAppBundleId ?? "none")")
            return .passThrough(resetSession: true)
        }
        if context.otherLanguage && !context.isCompatibleInputSource {
            logger.log(.eventTap, "Bypassing IME: reason=incompatibleInputSource, app=\(context.activeAppBundleId ?? "none")")
            return .passThrough(resetSession: true)
        }
        
        let otherControlKey = context.flags.contains(.maskSecondaryFn) ||
                              context.flags.contains(.maskNumericPad) ||
                              context.flags.contains(.maskHelp)
        let capsStatus: UInt8 = context.flags.contains(.maskShift) ? 1 : (context.flags.contains(.maskAlphaShift) ? 2 : 0)
        
        if context.language == 0 {
            logger.log(.eventTap, "Bypassing IME: reason=englishMode, app=\(context.activeAppBundleId ?? "none")")
            return .passThrough(resetSession: false)
        }
        
        // 10. Engine Evaluation. The engine logs the key itself, so keycodes never reach the log on a bypass path.
        logger.log(.eventTap, "evaluateKeyEvent: type=\(context.eventType), app=\(context.activeAppBundleId ?? "none")")
        let snapshot = OKEngineHandleKeyEvent(UInt16(context.keyCode), capsStatus, otherControlKey)
        if snapshot.code == HookCodeState.doNothing {
            return .passThrough(resetSession: false)
        }
        let strategy = KeystrokeInjector.determineStrategy(
            backspaceCount: Int(snapshot.backspaceCount),
            fixRecommendBrowser: context.fixRecommendBrowser,
            bundleId: context.activeAppBundleId,
            extCode: Int32(snapshot.extCode)
        )
        return .replaceKeystroke(
            backspaces: Int(snapshot.backspaceCount),
            chars: snapshot.utf16Chars,
            strategy: strategy,
            passThroughTrailingKey: snapshot.shouldSendControlKey
        )
    }
    
    func recoverFromTapDisable(_ type: CGEventType) {
        logger.log(.eventTap, "Event tap disabled: reason=\(type == .tapDisabledByTimeout ? "timeout" : "userInput"), re-enabling")
        if let tap = eventTap { CGEvent.tapEnable(tap: tap, enable: true) }
        resetTapInteractionState()
    }

    // MARK: - Live Event Tap Callback Handler
    fileprivate func handleEvent(proxy: CGEventTapProxy, type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        // 1. Timeout / Disabled Recovery
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            recoverFromTapDisable(type)
            return Unmanaged.passUnretained(event)
        }
        
        let eventType: EventTapEventType
        switch type {
        case .keyDown: eventType = .keyDown
        case .keyUp: eventType = .keyUp
        case .flagsChanged: eventType = .flagsChanged
        case .leftMouseDown: eventType = .leftMouseDown
        case .rightMouseDown: eventType = .rightMouseDown
        case .otherMouseDown: eventType = .otherMouseDown
        default: return Unmanaged.passUnretained(event)
        }
        
        if event.getIntegerValueField(.eventSourceUserData) == KeystrokeInjector.eventSourceUserData {
            return Unmanaged.passUnretained(event)
        }
        
        let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
        let isAutoRepeat = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
        
        if eventType == .flagsChanged || eventType == .leftMouseDown || eventType == .rightMouseDown || eventType == .otherMouseDown ||
           event.flags.contains(.maskCommand) || event.flags.contains(.maskControl) || event.flags.contains(.maskAlternate) ||
           keyCode == 53 || keyCode == 36 || keyCode == 76 {
            EventTapCoordinator.markSpotlightNeedsRecheck()
        }
        
        let frontBundle = settings.activeAppBundleId ?? NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        let isCmdOrCtrlOrAlt = event.flags.contains(.maskCommand) || event.flags.contains(.maskControl) || event.flags.contains(.maskAlternate)
        let isSpotlight = (eventType == .keyDown) && !isCmdOrCtrlOrAlt && EventTapCoordinator.isSpotlightOverlayVisible(frontmostBundleId: frontBundle)
        let isCompatible = InputSourceGuard.isVietnameseProcessingAllowed(otherLanguageEnabled: settings.otherLanguage)
        let isSecure = EventTapCoordinator.isSecureEventInputActive()
        
        let context = KeyEventContext(
            eventType: eventType,
            keyCode: keyCode,
            flags: event.flags,
            isAutoRepeat: isAutoRepeat,
            isSelfEvent: false,
            language: settings.language,
            useSmartSwitchKey: settings.useSmartSwitchKey,
            otherLanguage: settings.otherLanguage,
            switchKeyStatus: settings.switchKeyStatus,
            fixRecommendBrowser: settings.fixRecommendBrowser,
            activeAppBundleId: frontBundle,
            isSpotlightVisible: isSpotlight,
            isCompatibleInputSource: isCompatible,
            autoWordingEnabled: settings.autoWordingEnabled,
            candidateSuggestionsEnabled: settings.candidateSuggestionsEnabled,
            activeCandidates: AutoWordingEngine.shared.activeCandidates,
            isSecureInput: isSecure
        )
        
        let action = evaluateKeyEvent(context)
        
        switch action {
        case .swallow:
            return nil
            
        case .passThrough(let resetSession):
            if resetSession {
                OKEngineResetSession()
            }
            return Unmanaged.passUnretained(event)
            
        case .toggleLanguage(let newLang):
            handleToggleLanguage(newLang)
            return nil // Swallow hotkey
            
        case .replaceKeystroke(let backspaces, let chars, let strategy, let passThroughTrailingKey):
            injector.executeReplacement(
                strategy: strategy,
                backspaceCount: backspaces,
                newChars: chars,
                proxy: proxy
            )
            if passThroughTrailingKey {
                injector.postKeyCode(UInt16(context.keyCode), flags: context.flags, proxy: proxy)
            }
            return nil // Swallow original keystroke
        }
    }
}

// C-convention callback for CGEventTap
private func eventTapCallback(
    proxy: CGEventTapProxy,
    type: CGEventType,
    event: CGEvent,
    userInfo: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    guard let userInfo = userInfo else {
        return Unmanaged.passUnretained(event)
    }
    let coordinator = Unmanaged<EventTapCoordinator>.fromOpaque(userInfo).takeUnretainedValue()
    return coordinator.handleEvent(proxy: proxy, type: type, event: event)
}
