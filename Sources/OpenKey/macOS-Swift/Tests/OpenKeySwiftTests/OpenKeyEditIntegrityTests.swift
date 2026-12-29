//
//  OpenKeyEditIntegrityTests.swift
//  OpenKeySwiftTests
//
//  Mid-text edit integrity and diagnostic log regression tests (REQ-031, REQ-032, REQ-033).
//

import Foundation
import CoreGraphics
import Testing
@testable import OpenKeySwiftCore

extension OpenKeySwiftTests {

@Suite("OpenKeyEditIntegrityTests", .serialized)
struct OpenKeyEditIntegrityTests {

    init() {
        // Loading the store pushes persisted preferences into the engine, so it must happen before the explicit config.
        _ = OpenKeySettingsStore.shared
        OKEngineInit()
        OKEngineSyncConfig(1, 0, 1, 1, 1, 1, 1, 0, 0, 0, 0)
        OKEngineResetSession()
    }

    /// `<` in `input` is Backspace, `\n` is Return.
    private func type(_ input: String, into initial: String = "") -> (text: String, last: OKHookSnapshot) {
        var screen = VirtualScreen(text: initial)
        var last = OKHookSnapshot()
        for ch in input {
            switch ch {
            case "<": last = screen.typeKey(51)
            case " ": last = screen.typeKey(49)
            case ",": last = screen.typeKey(43)
            case "\n": last = screen.typeKey(36)
            default: screen.typeASCII(String(ch))
            }
        }
        return (screen.text, last)
    }

    // MARK: - REQ-032

    @Test("REQ-032: valid Vietnamese compounds joined by '/' or '-' survive a word break")
    func vietnameseCompoundsAreKept() {
        for (input, expected) in [
            ("vaf/hoawcj ", "và/hoặc "), ("vaf/hoawcj,", "và/hoặc,"), ("anh/chij ", "anh/chị "),
            ("nam-nuwx ", "nam-nữ "), ("vaf/ok ", "và/ok "), ("ddi/veef ", "đi/về "), ("boos/mej/con ", "bố/mẹ/con ")
        ] {
            #expect(type(input).text == expected, "\(input)")
        }
    }

    @Test("REQ-032: compounds keep Vietnamese words whose keystrokes also spell a look-back English word")
    func homographCompoundsAreKept() {
        for (input, expected) in [
            ("max-soos ", "mã-số "), ("sex/ddax ", "sẽ/đã "), ("vex-tooi ", "vẽ-tôi "), ("anh/sex ", "anh/sẽ "),
            ("cos/docs ", "có/docs ")
        ] {
            #expect(type(input).text == expected, "\(input)")
        }
    }

    @Test("REQ-032: English compounds made of look-back homographs restore when another part cannot be Vietnamese")
    func englishHomographCompoundsAreRestored() {
        for token in [
            "max-width ", "if/else ", "low-level ", "row-height ", "tax-free ", "six-pack ", "major/minor ", "char/string ",
            "max-min-width ", "max-width-min ", "MAX-WIDTH ", "max/docs "
        ] {
            #expect(type(token).text == token, "\(token)")
        }
        #expect(type("max-width ", into: "xin chào ").text == "xin chào max-width ")
        // Every part can be Vietnamese, or another part can only be Vietnamese: the token stays Vietnamese.
        for (input, expected) in [
            ("max-soos ", "mã-số "), ("sex/ddax ", "sẽ/đã "), ("soos/max-width ", "số/mã-width "), ("vaf/ok ", "và/ok ")
        ] {
            #expect(type(input).text == expected, "\(input)")
        }
    }

    @Test("REQ-032: a word reopened by deleting its separator keeps its original keystrokes")
    func reopenedWordKeepsRawKeystrokes() {
        // Closing a word and reopening it must end up exactly where typing straight through does.
        for (detour, direct) in [
            ("docs/<-foo ", "docs-foo "), ("test/<-foo ", "test-foo "), ("max/<-width ", "max-width "), ("docs/< ", "docs "),
            ("vaf/< ", "vaf "), ("vaf/<n ", "vafn "), ("cas/<< ", "cas< "), ("sex/<x ", "sexx ")
        ] {
            #expect(type(detour).text == type(direct).text, "\(detour)")
        }
        #expect(type("docs/<-foo ").text == "docs-foo ")
    }

    @Test("REQ-032: reopening a later segment keeps it inside its compound")
    func reopenedSegmentStaysInCompound() {
        // The tone key comes after the reopen: an earlier one is already restored by the second separator.
        #expect(type("foo/ca/<s ").text == "foo/cas ")
        #expect(type("foo.ba.<s ").text == "foo.bas ")
        #expect(type("ca/<s ").text == "cá ")
    }

    @Test("REQ-032: code and path tokens still restore to raw keystrokes")
    func codeCompoundsAreRestored() {
        for token in ["foo.bars ", "my_vars ", "test/docs ", "src/docs ", "my-vars ", "app/logs ", "docs/foo ", "cas.foo "] {
            #expect(type(token).text == token, "\(token)")
        }
    }

    @Test("REQ-032: a word break that would retype identical text injects nothing")
    func identicalRestoreIsNoOp() {
        for (input, expected) in [
            ("essim ", "esim "), ("conffiguration ", "configuration "), ("conffiguration,", "configuration,"),
            ("refferal\n", "referal"), ("inssane ", "insane ")
        ] {
            let result = type(input)
            #expect(result.text == expected, "\(input)")
            #expect(result.last.code == HookCodeState.doNothing, "\(input)")
            #expect(result.last.backspaceCount == 0, "\(input)")
        }
    }

    @Test("REQ-032: deleting a compound separator forgets its segment")
    func deletedSeparatorNeverEatsEarlierText() {
        #expect(type("casi/<<< ", into: "xin chào ").text == "xin chào c ")
        #expect(type("casi/<< foo ", into: "xin chào ").text == "xin chào cá foo ")
        #expect(type("ca/<s ").text == "cá ")
        #expect(type("@<cas ").text == "cá ")
        #expect(type("vaf/hoawcj<<<<<or ").text == "vảo ")
    }

    @Test("REQ-032: repeated separators and digits are counted when a compound is restored")
    func irregularSeparatorsAreCounted() {
        #expect(type("test//docs ", into: "ab ").text == "ab test//docs ")
        #expect(type("test/1docs ", into: "ab ").text == "ab test/1docs ")
        #expect(type("test//<docs ", into: "ab ").text == "ab test/docs ")
    }

    @Test("REQ-032: backspacing into a restored compound does not reopen its composed state")
    func restoredCompoundForgetsComposedState() {
        #expect(type("nguwowif.ban ", into: "ab ").text == "ab nguwowif.ban ")
        #expect(type("nguwowif.ban <<<<<", into: "ab ").text == "ab nguwowif")
        #expect(OKEngineGetWordContext().composedWord.isEmpty)
        OKEngineResetSession()
        #expect(type("nguwowif.ban <<<<<s", into: "ab ").text == "ab nguwowifs")
    }

    @Test("REQ-032: circumflex after 'ươ' redraws every vowel it changed")
    func circumflexAfterHornClusterRedrawsWholeCluster() {
        for input in ["dduwowco", "dduwowcjo", "nguwowio", "tuwowngo", "muwowno", "thuwowngo", "luwowto"] {
            let screen = type(input).text
            #expect(screen == OKEngineGetWordContext().composedWord, "\(input) shows '\(screen)'")
            #expect(!screen.contains("ư"), "\(input) shows '\(screen)'")
        }
    }

    @Test("REQ-032: seeded mid-sentence editing never touches text outside the current edit")
    func midSentenceEditingFuzz() {
        let codes: [Character: Int64] = [
            "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "x": 7, "c": 8, "v": 9, "b": 11, "w": 13, "e": 14,
            "r": 15, "y": 16, "t": 17, "1": 18, "-": 27, "o": 31, "u": 32, "i": 34, "l": 37, "j": 38, "k": 40,
            ",": 43, "/": 44, "n": 45, "m": 46, ".": 47, " ": 49, "<": 51
        ]
        // Weighted toward separators, deletions and vowel clusters, where the engine rewrites earlier output.
        let words = ["casi", "vaf", "dduwowc", "nguwow", "co", "o", "test", "docs", "foo", "esim", "1"]
        let coordinator = EventTapCoordinator()
        var replacements = 0

        func send(_ keyCode: Int64, _ type: EventTapEventType = .keyDown, _ flags: CGEventFlags = []) -> EventTapAction {
            let action = coordinator.evaluateKeyEvent(KeyEventContext(
                eventType: type, keyCode: keyCode, flags: flags, language: 1,
                activeAppBundleId: "com.google.GeminiMacOS", excludedBundleIds: []
            ))
            if case .passThrough(resetSession: true) = action { OKEngineResetSession() }
            return action
        }

        sessions: for seed in UInt64(0)..<600 {
            var rng = SplitMix64(state: seed)
            OKEngineResetSession()
            var text = Array("xin chào các bạn của tôi")
            var caret = Int.random(in: 0...text.count, using: &rng)
            var editStart = caret
            var trace = "caret \(caret): "

            for _ in 0..<10 {
                var keys: [Character]
                switch Int.random(in: 0..<12, using: &rng) {
                case 0:
                    _ = send(0, .leftMouseDown)
                    caret = Int.random(in: 0...text.count, using: &rng)
                    editStart = caret
                    trace += "[click \(caret)]"
                    continue
                case 1:
                    _ = send(123, .keyDown, [.maskSecondaryFn, .maskNumericPad])
                    caret = max(0, caret - 1)
                    editStart = caret
                    trace += "[left]"
                    continue
                case 2, 3: keys = Array(repeating: "<", count: Int.random(in: 1...5, using: &rng))
                case 4, 5, 6: keys = [["/", "-", ".", ","].randomElement(using: &rng)!]
                case 7: keys = [" "]
                default:
                    keys = Array(words.randomElement(using: &rng)!)
                    if Bool.random(using: &rng) { keys.append(" ") }
                }

                for key in keys {
                    trace.append(key)
                    let suffix = Array(text[caret...])
                    let protected = Array(text[..<editStart])
                    var overran = false
                    var userDeleted = false
                    if case .replaceKeystroke(let backspaces, let chars, _, _) = send(codes[key]!) {
                        replacements += 1
                        overran = backspaces > caret
                        let removed = min(backspaces, caret)
                        let inserted = Array(String(utf16CodeUnits: chars, count: chars.count))
                        text.replaceSubrange((caret - removed)..<caret, with: inserted)
                        caret += inserted.count - removed
                    } else if key == "<" {
                        userDeleted = true
                        if caret > 0 { caret -= 1; text.remove(at: caret) }
                    } else {
                        text.insert(key, at: caret)
                        caret += 1
                    }

                    let keptPrefix = userDeleted || text.starts(with: protected)
                    if userDeleted { editStart = min(editStart, caret) }
                    let context = OKEngineGetWordContext()
                    let inSync = context.composedWord.isEmpty || context.spaceCount > 0 ||
                        String(text[..<caret]).hasSuffix(context.composedWord)
                    guard !overran, keptPrefix, Array(text[caret...]) == suffix, inSync else {
                        Issue.record("seed \(seed) \(trace) -> '\(String(text))', engine '\(context.composedWord)'")
                        break sessions
                    }
                }
            }
        }
        #expect(replacements > 0, "the fuzz must exercise engine rewrites")
    }

    // MARK: - REQ-033

    private func withTemporaryLog(_ body: (OpenKeyLogger, () throws -> String) throws -> Void) throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("OpenKeyIntegrityLogs-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let logger = OpenKeyLogger()
        logger.configureForTesting(logDirectoryURL: dir, appVersionStamp: "integrity-test")
        logger.isEnabled = true
        defer { try? FileManager.default.removeItem(at: dir) }
        try body(logger) {
            logger.flushForTesting()
            return try String(contentsOf: dir.appendingPathComponent("openkey-debug.log"), encoding: .utf8)
        }
    }

    @Test("REQ-033: keycodes are never logged for keys the engine does not process")
    func bypassedKeysAreNotLogged() throws {
        try withTemporaryLog { logger, read in
            let coordinator = EventTapCoordinator(logger: logger)
            let contexts = [
                KeyEventContext(eventType: .keyDown, keyCode: 87, activeAppBundleId: "com.googlecode.iterm2"),
                KeyEventContext(eventType: .keyDown, keyCode: 87, activeAppBundleId: "com.example.ex", excludedBundleIds: ["com.example.ex"]),
                KeyEventContext(eventType: .keyDown, keyCode: 87, language: 0, activeAppBundleId: "com.example.en", excludedBundleIds: []),
                KeyEventContext(eventType: .keyDown, keyCode: 87, flags: .maskCommand, activeAppBundleId: "com.example.cmd", excludedBundleIds: []),
                KeyEventContext(eventType: .keyDown, keyCode: 87, activeAppBundleId: "com.example.sp", isSpotlightVisible: true, excludedBundleIds: [])
            ]
            for context in contexts { _ = coordinator.evaluateKeyEvent(context) }
            let content = try read()
            let messages = content.split(separator: "\n").map { $0.dropFirst(26) }
            #expect(!messages.contains { $0.contains("87") }, "\(content)")
            for reason in ["terminalApp", "excludedApp", "englishMode", "shortcut", "launcherOrSpotlight"] {
                #expect(content.contains("reason=\(reason)"), "missing \(reason)")
            }
        }
    }

    @Test("REQ-033: tap disable and recovery is logged and resets the session")
    func tapDisableIsLogged() throws {
        try withTemporaryLog { logger, read in
            let coordinator = EventTapCoordinator(logger: logger)
            typeKeys([17, 34])
            coordinator.recoverFromTapDisable(.tapDisabledByTimeout)
            coordinator.recoverFromTapDisable(.tapDisabledByUserInput)
            let content = try read()
            #expect(content.contains("Event tap disabled: reason=timeout"))
            #expect(content.contains("Event tap disabled: reason=userInput"))
            #expect(OKEngineGetWordContext().charCount == 0)
        }
    }

    @Test("REQ-033: entries carry the time of the call, not of the disk write")
    func timestampsAreCapturedAtCallSite() throws {
        try withTemporaryLog { logger, read in
            logger.queue.suspend()
            logger.log(.lifecycle, "first")
            Thread.sleep(forTimeInterval: 0.08)
            logger.log(.lifecycle, "second")
            logger.queue.resume()
            let formatter = DateFormatter()
            formatter.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
            formatter.locale = Locale(identifier: "en_US_POSIX")
            let times = try read().split(separator: "\n")
                .filter { $0.hasSuffix("first") || $0.hasSuffix("second") }
                .compactMap { formatter.date(from: String($0.dropFirst().prefix(23))) }
            try #require(times.count == 2)
            #expect(times[1].timeIntervalSince(times[0]) >= 0.07)
        }
    }

    @Test("REQ-033: only the installed app writes to the user's log directory")
    func nonAppProcessesDoNotUseTheLiveLog() {
        #expect(!OpenKeyLogger().logDirectoryURL.path.hasSuffix("Library/Logs/OpenKeySwift"))
        #expect(OpenKeyLogger.defaultLogDirectory(bundleIdentifier: "com.tuyenmai.openkey.swift").path.hasSuffix("Library/Logs/OpenKeySwift"))
    }
}
}

private struct SplitMix64: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
