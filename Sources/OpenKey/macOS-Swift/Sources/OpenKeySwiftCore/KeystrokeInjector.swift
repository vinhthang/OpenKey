import Foundation
import CoreGraphics
import Darwin

public enum ReplacementStrategy: Sendable, Equatable {
    case emptyCharBreaker(emptyChar: UInt16)
    case standardBackspace
    case pacedBackspace(delayMicroseconds: UInt32)
}

public final class KeystrokeInjector: @unchecked Sendable {
    public static let shared = KeystrokeInjector()
    public static let eventSourceUserData: Int64 = 0xBEEF
    
    // Key codes
    public static let keyCodeDelete: CGKeyCode = 51
    // Valid Carbon printable keycode (kVK_JIS_KeypadComma = 0x5F) that never collides with
    // physically held ANSI/ISO typing keys (notably kVK_ANSI_A = 0x00 during fast 'a'+tone rollover).
    public static let keyCodeUnicode: CGKeyCode = 0x5F
    
    // Special empty breaker characters
    public static let narrowNoBreakSpace: UInt16 = 0x202F // Standard browsers / recommendation (U+202F)
    public static let zeroWidthNonJoiner: UInt16 = 0x200C // Sublime Text breaker (U+200C)
    public static let defaultPacedDelayMicroseconds: UInt32 = 2_000
    public static let maxTotalPacedDelayMicroseconds: UInt32 = 60_000

    public static let pacedBackspaceBundlePrefixes: [String] = [
        "app.rusty-teams"
    ]
    
    public static let browserBundlePrefixes: [String] = [
        "com.google.Chrome",
        "org.chromium",
        "com.apple.Safari",
        "org.mozilla",
        "app.zen-browser",
        "com.microsoft.edgemac",
        "com.brave",
        "company.thebrowser",
        "com.operasoftware",
        "com.vivaldi",
        "com.kagi",
        "com.microsoft.Excel",
        "com.google.GeminiMacOS"
    ]
    
    public init() {}
    
    public static func determineStrategy(
        backspaceCount: Int,
        fixRecommendBrowser: Bool,
        bundleId: String? = nil,
        extCode: Int = 0
    ) -> ReplacementStrategy {
        guard backspaceCount > 0 else {
            return .standardBackspace
        }
        if let bundleId = bundleId,
           pacedBackspaceBundlePrefixes.contains(where: { bundleId.hasPrefix($0) }) {
            return .pacedBackspace(delayMicroseconds: defaultPacedDelayMicroseconds)
        }
        guard fixRecommendBrowser, extCode != Int(HookExtCode.noEmptyBreaker) else {
            return .standardBackspace
        }
        if let bundleId = bundleId {
            if bundleId.hasPrefix("com.sublimetext") {
                return .emptyCharBreaker(emptyChar: zeroWidthNonJoiner)
            }
            if browserBundlePrefixes.contains(where: { bundleId.hasPrefix($0) }) {
                return .emptyCharBreaker(emptyChar: narrowNoBreakSpace)
            }
            return .standardBackspace
        }
        return .emptyCharBreaker(emptyChar: narrowNoBreakSpace)
    }

    public static func determineStrategy(
        backspaceCount: Int,
        fixRecommendBrowser: Bool,
        bundleId: String? = nil,
        extCode: Int32
    ) -> ReplacementStrategy {
        return determineStrategy(backspaceCount: backspaceCount, fixRecommendBrowser: fixRecommendBrowser, bundleId: bundleId, extCode: Int(extCode))
    }
    
    public var sourceStateID: CGEventSourceStateID {
        return .privateState
    }
    
    private let timestampLock = NSLock()
    private var lastTimestamp: CGEventTimestamp = 0

    private let eventSource: CGEventSource? = {
        let source = CGEventSource(stateID: .privateState)
        source?.userData = KeystrokeInjector.eventSourceUserData
        return source
    }()

    private func nextTimestamp() -> CGEventTimestamp {
        let now = CGEventTimestamp(clock_gettime_nsec_np(CLOCK_UPTIME_RAW))
        return timestampLock.withLock {
            let next = (now > lastTimestamp) ? now : (lastTimestamp &+ 1)
            lastTimestamp = next
            return next
        }
    }

    public func makeKeyboardEvent(
        virtualKey: CGKeyCode,
        keyDown: Bool,
        flags: CGEventFlags? = nil,
        unicodeUnits: [UInt16]? = nil
    ) -> CGEvent? {
        guard let source = eventSource,
              let event = CGEvent(keyboardEventSource: source, virtualKey: virtualKey, keyDown: keyDown) else {
            return nil
        }
        event.timestamp = nextTimestamp()
        event.flags = (flags ?? []).union(.maskNonCoalesced)
        if var units = unicodeUnits, !units.isEmpty {
            event.keyboardSetUnicodeString(stringLength: units.count, unicodeString: &units)
        }
        event.setIntegerValueField(.eventSourceUserData, value: Self.eventSourceUserData)
        return event
    }

    private func postUnicodeChunks(_ utf16CodeUnits: [UInt16], postEvent: (CGEvent) -> Void) {
        guard !utf16CodeUnits.isEmpty else { return }
        let chunkSize = 16
        var startIndex = 0
        while startIndex < utf16CodeUnits.count {
            let endIndex = min(startIndex + chunkSize, utf16CodeUnits.count)
            let chunk = Array(utf16CodeUnits[startIndex..<endIndex])
            if let down = makeKeyboardEvent(virtualKey: Self.keyCodeUnicode, keyDown: true, unicodeUnits: chunk) {
                postEvent(down)
            }
            if let up = makeKeyboardEvent(virtualKey: Self.keyCodeUnicode, keyDown: false, unicodeUnits: chunk) {
                postEvent(up)
            }
            startIndex = endIndex
        }
    }

    public func postBackspaces(count: Int, proxy: CGEventTapProxy) {
        guard count > 0 else { return }
        for _ in 0..<count {
            if let down = makeKeyboardEvent(virtualKey: Self.keyCodeDelete, keyDown: true) {
                down.tapPostEvent(proxy)
            }
            if let up = makeKeyboardEvent(virtualKey: Self.keyCodeDelete, keyDown: false) {
                up.tapPostEvent(proxy)
            }
        }
    }
    
    public func postUnicodeString(_ utf16CodeUnits: [UInt16], proxy: CGEventTapProxy) {
        postUnicodeChunks(utf16CodeUnits) { $0.tapPostEvent(proxy) }
    }

    public func executeReplacement(
        strategy: ReplacementStrategy,
        backspaceCount: Int,
        newChars: [UInt16],
        postEvent: (CGEvent) -> Void,
        sleepMicroseconds: (UInt32) -> Void = { usleep($0) }
    ) {
        switch strategy {
        case .emptyCharBreaker(let emptyChar):
            postUnicodeChunks([emptyChar], postEvent: postEvent)
            for _ in 0..<max(0, backspaceCount + 1) {
                if let down = makeKeyboardEvent(virtualKey: Self.keyCodeDelete, keyDown: true) { postEvent(down) }
                if let up = makeKeyboardEvent(virtualKey: Self.keyCodeDelete, keyDown: false) { postEvent(up) }
            }
            postUnicodeChunks(newChars, postEvent: postEvent)

        case .standardBackspace:
            for _ in 0..<max(0, backspaceCount) {
                if let down = makeKeyboardEvent(virtualKey: Self.keyCodeDelete, keyDown: true) { postEvent(down) }
                if let up = makeKeyboardEvent(virtualKey: Self.keyCodeDelete, keyDown: false) { postEvent(up) }
            }
            postUnicodeChunks(newChars, postEvent: postEvent)

        case .pacedBackspace(let delayMicroseconds):
            let count = max(0, backspaceCount)
            let perStepDelay: UInt32 = (count > 0 && delayMicroseconds > 0)
                ? min(delayMicroseconds, Self.maxTotalPacedDelayMicroseconds / UInt32(count))
                : 0
            for _ in 0..<count {
                if let down = makeKeyboardEvent(virtualKey: Self.keyCodeDelete, keyDown: true) { postEvent(down) }
                if let up = makeKeyboardEvent(virtualKey: Self.keyCodeDelete, keyDown: false) { postEvent(up) }
                if perStepDelay > 0 {
                    sleepMicroseconds(perStepDelay)
                }
            }
            postUnicodeChunks(newChars, postEvent: postEvent)
        }
    }

    public func executeReplacement(
        strategy: ReplacementStrategy,
        backspaceCount: Int,
        newChars: [UInt16],
        proxy: CGEventTapProxy
    ) {
        OpenKeyLogger.shared.log(.injector, "executeReplacement: strategy=\(strategy), bs=\(backspaceCount), chars=\(String(utf16CodeUnits: newChars, count: newChars.count))")
        executeReplacement(
            strategy: strategy,
            backspaceCount: backspaceCount,
            newChars: newChars,
            postEvent: { $0.tapPostEvent(proxy) }
        )
    }
    
    public func injectReplacementWithoutProxy(backspaceCount: Int, chars: [UInt16]) {
        executeReplacement(
            strategy: .standardBackspace,
            backspaceCount: backspaceCount,
            newChars: chars,
            postEvent: { $0.post(tap: .cghidEventTap) }
        )
    }
    
    public func postKeyCode(_ keyCode: UInt16, flags: CGEventFlags = [], proxy: CGEventTapProxy? = nil) {
        if let down = makeKeyboardEvent(virtualKey: CGKeyCode(keyCode), keyDown: true, flags: flags) {
            if let proxy = proxy {
                down.tapPostEvent(proxy)
            } else {
                down.post(tap: .cghidEventTap)
            }
        }
        if let up = makeKeyboardEvent(virtualKey: CGKeyCode(keyCode), keyDown: false, flags: flags) {
            if let proxy = proxy {
                up.tapPostEvent(proxy)
            } else {
                up.post(tap: .cghidEventTap)
            }
        }
    }
}
