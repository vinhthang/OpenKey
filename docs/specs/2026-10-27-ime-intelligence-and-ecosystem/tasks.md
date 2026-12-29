# Execution Tasks: IME Intelligence, Secure Input, Ecosystem Compatibility & Adaptive Learning (`2026-10-27-ime-intelligence-and-ecosystem`)

---

## Task 1: Secure Input, Launcher Overlay Detection & English Auto-Restore (`REQ-001`, `REQ-002`, `REQ-004`)
- [x] **1.1**: Update `Sources/OpenKey/macOS-Swift/Sources/OpenKeySwiftCore/VietnameseEngine.swift` (`checkRestoreIfWrongSpelling`) so `KEY_D` with `TONE_MASK` (`đ`) and any modified vowel/consonant restores raw `keyStates` when `tempDisableKey` (`!spellingOK || !spellingVowelOK`) is true (`REQ-004`, `ADR-004`).
- [x] **1.2**: Update `Sources/OpenKey/macOS-Swift/Sources/OpenKeySwiftCore/EventTapCoordinator.swift` to:
  - Add `isSecureInput: Bool = false` to `KeyEventContext` and `EventTapCoordinator.isSecureEventInputActive()` querying `IsSecureEventInputEnabled()`, bypassing Vietnamese composition and clearing candidates when `isSecureInput == true` (`REQ-001`, `ADR-001`).
  - Add `EventTapCoordinator.isLauncherApp(bundleId:)` and extend `isSpotlightOverlayVisible(frontmostBundleId:)` to detect Spotlight, Raycast (`com.raycast.macos`), and Alfred (`com.runningwithcrayons.Alfred*`) (`REQ-002`, `ADR-002`).
  - Add `passThroughTrailingKey: Bool = false` to `EventTapAction.replaceKeystroke` populated from `snapshot.shouldSendControlKey` (`REQ-004`, `ADR-004`).

## Task 2: Adaptive Candidate Frequency Learning & Custom Shorthands (`REQ-005`, `REQ-006`)
- [x] **2.1**: Update `Sources/OpenKey/macOS-Swift/Sources/OpenKeySwiftCore/AutoWordingEngine.swift` to:
  - Expand `shorthandTable` with `k`, `j`, `bh`, `mn`, `cty`, `nv`, `gd`, `sdt`, `tks` and check `customShorthands[lower]` before `shorthandTable[lower]` (`REQ-006`, `ADR-005`).
  - Implement `userFrequencies: [String: Int]`, `recordCandidateAcceptance(text:)`, `resetLearnedFrequencies()`, and frequency-boosted ranking in `computeCurrentWordCandidates` and `computeNextWordCandidates` (`REQ-005`, `ADR-005`).
- [x] **2.2**: Update `Sources/OpenKey/macOS-Swift/Sources/OpenKeySwiftCore/OpenKeySettingsStore.swift` to persist `customShorthands: [String: String]` (`"CustomShorthandsData"`), `setCustomShorthand(trigger:replacement:)`, and `removeCustomShorthand(trigger:)` (`REQ-006`, `ADR-005`).

## Task 3: Electron/Chromium Caret Accessibility, Multi-Monitor Clamping & Settings UI (`REQ-003`, `REQ-005`, `REQ-006`)
- [x] **3.1**: Update `Sources/OpenKey/macOS-Swift/Sources/OpenKeySwiftApp/CandidateBarController.swift` to:
  - Implement `CaretPositionResolver.enableManualAccessibilityIfNeeded(for:pid:)` setting `"AXManualAccessibility" = kCFBooleanTrue` once per PID (`REQ-003`, `ADR-003`).
  - Implement `CaretPositionResolver.screenContaining(point:)` and use it for multi-monitor candidate bar clamping (`REQ-003`, `ADR-003`).
  - Record candidate acceptance via `AutoWordingEngine.shared.recordCandidateAcceptance(text:)` when a candidate is clicked (`REQ-005`).
- [x] **3.2**: Update `Sources/OpenKey/macOS-Swift/Sources/OpenKeySwiftApp/SettingsView.swift` to add custom shorthand management (add/delete trigger & replacement) and a button to reset learned word frequencies (`REQ-005`, `REQ-006`).

## Task 4: Automated Test Suite, App Bundle Deployment & Verification Evidence (`REQ-001`..`REQ-006`)
- [x] **4.1**: Add unit tests in `Sources/OpenKey/macOS-Swift/Tests/OpenKeySwiftTests/OpenKeySwiftTests.swift` covering `REQ-001` through `REQ-006` and run `rtk swift test --package-path Sources/OpenKey/macOS-Swift`.
- [x] **4.2**: Rebuild and deploy `/Applications/OpenKeySwift.app` via `build-app.sh` and record verbatim test/build evidence in `docs/specs/2026-10-27-ime-intelligence-and-ecosystem/verification.md`.

## Task 5: Multi-Delete, Diphthong Tone Replacement & Subsequent Character Entry State Integrity (`REQ-007`)
- [x] **5.1**: Update `VietnameseEngine.swift`, `AutoWordingEngine.swift`, and `EventTapCoordinator.swift` to fix all multi-delete, diphthong tone replacement (`"tiiếng"`), and subsequent character entry state bugs (`handleModernMark()`/`handleOldMark()` `hookOutput` purity & Rule 3.1 check, `insertMark` `canModifyFlag == false` guard, `CHR(_:)` bounds & `KEY_EMPTY`, `keyStates`/`stateIndex` synchronization on `KEY_DELETE` & `restoreLastTypingState()`, `resetSession()`/`startNewSessionInternal()`/`KEY_SPACE` state preservation, `checkGrammar` phonotactic repair guard, and asynchronous candidate bar updates) (`REQ-007`, `ADR-006`).
- [x] **5.2**: Add TDD regression and simulated screen buffer tests in `OpenKeySwiftTests.swift` for `REQ-007` (`"kiểm tra tiếng v, "` screen simulation with zero `"tiiếng"` duplication, toned word multi-delete pass-through, partial delete + new character entry, multi-word cross-space delete + re-typing, and post-shorthand delete + re-typing), run `rtk swift test`, rebuild `/Applications/OpenKeySwift.app`, and update `verification.md`.

## Task 6: Auto Wording Module Isolation, Master Toggle Sub-Feature Sync & Live Candidate Generation (`REQ-008`)
- [x] **6.1**: Isolate all Auto Wording logic into `AutoWordingEngine.swift` (`interceptBeforeKeyEvent`, `didProcessKeyEvent`, `handleSessionReset`, `repairPhonotacticCluster`) and expose `OKWordContext` / `OKEngineGetWordContext` / `OKEngineCommitExternalExpansion` on `VietnameseEngine.swift` (`REQ-008`, `ADR-007`).
- [x] **6.2**: Update `OpenKeySettingsStore.swift` so enabling `autoWordingEnabled` auto-activates `grammarRepairEnabled`, `shorthandExpansionEnabled`, and `candidateSuggestionsEnabled` when all three are `false`, and update `CandidateBarController.swift` with `hidesOnDeactivate = false`, `level = .statusBar`, and `orderFrontRegardless()` (`REQ-008`, `ADR-007`).
- [x] **6.3**: Add TDD unit tests in `OpenKeySwiftTests.swift` verifying `REQ-008` (master toggle auto-enables sub-toggles, plain `.doNothing` keystrokes populate live candidates, `KEY_DELETE` recomputes candidates, and `OKWordContext` isolation), run `rtk swift test`, rebuild `/Applications/OpenKeySwift.app`, restart the live daemon, and update `verification.md`.
- [x] **6.4**: Implement second-pass architectural review fixes for `REQ-008` / `ADR-007`: (a) remove all `AutoWordingEngine` references from `VietnameseEngineState` via `phonotacticRepairHook`, fast-path disabled mode in `OKEngineHandleKeyEvent`, and execute enabled keystroke context snapshots atomically; (b) lock-isolate all properties in `AutoWordingEngine`, make `updateCandidates(_:)` idempotent, and add `CandidateKind.stemCompletion` so `Tab` only accepts `.correction` while `Ctrl+1..3` accepts all candidate kinds; (c) fix `CaretPositionResolver` zero-width insertion caret check (`rect.width >= 0 && rect.height > 0`) and `40ms` `AXUIElementSetMessagingTimeout`, resolve caret coordinates off the main thread in `CandidateBarController` with `level = .popUpMenu`, and protect candidate bar mouse clicks from session reset; (d) add unit tests in `OpenKeySwiftTests.swift`, run `rtk swift test`, rebuild `/Applications/OpenKeySwift.app`, restart the daemon, and update `verification.md`.

## Task 7: Codebase Modularization, Complexity Reduction & Readability (`REQ-009`, `ADR-008`)
- [x] **7.1**: Decompose `VietnameseData.swift` (`646` lines) into `VietnameseData.swift` (`< 400` lines, adding `UInt32` syllable bitmask helpers and `NSLock.withLock`) and `VietnameseUnicodeTable.swift` (`< 200` lines).
- [x] **7.2**: Decompose `VietnameseEngine.swift` (`1,851` lines) into `VietnameseEngine.swift` (`< 400` lines), `VietnameseEngine+SpellingAndGrammar.swift` (`< 350` lines), `VietnameseEngine+MarkAndTone.swift` (`< 420` lines), `VietnameseEngine+KeyEventDispatcher.swift` (`< 300` lines, with named phase handlers `handleWordBreakOrControlKey`, `handleSpaceKey`, `handleDeleteKey`, `handleCharacterKey`, `buildOutputSnapshot`), and `SmartSwitchStore.swift` (`< 150` lines).
- [x] **7.3**: Modularize `AutoWordingEngine.swift` (`580` lines -> `AutoWordingTypes.swift` + `AutoWordingEngine.swift`), `VietnameseDictionary.swift` (`665` lines -> `VietnameseDictionaryCorpus.swift` + `VietnameseDictionary.swift`), and `EventTapCoordinator.swift` (`669` lines -> `SystemEnvironmentDetector.swift` + `EventTapCoordinator.swift`), ensuring every source file is `< 500` lines.
- [x] **7.4**: Split `OpenKeySwiftTests.swift` (`1,602` lines) into focused domain test files (`OpenKeyEngineTests.swift`, `OpenKeyEventTapTests.swift`, `OpenKeyAutoWordingTests.swift`) so every test file is `< 500` lines, add a `REQ-009` architectural fitness test verifying modularized components and `< 500` line limits, run `rtk swift test`, rebuild `/Applications/OpenKeySwift.app`, verify `real-system-load-test.swift` (`10/10`), and update `verification.md`.

## Task 8: `"giới"` & `gi-` Initial Consonant Vowel Boundary, Phonotactic Validation & Candidate Ranking (`REQ-010`, `ADR-009`)
- [x] **8.1**: Write failing TDD unit tests first in `OpenKeyEngineTests.swift` and `OpenKeyAutoWordingTests.swift` covering `"giới"` in all Telex/VNI orders (`giowis` emitting `bs=2, new=2, "ới"`, double-`w` undo `gioiww`/`giowiw`/`giowisw`, `"gièo"`/`"giéo"`, `"giường"`/`"giướng"`/`"giười"`/`"giưới"`, `giswoi`/`giswi`/`gisiow`, and `AutoWordingEngine` candidate ranking for `"gioi"` and `"giơi"`), then implement the fixes in `VietnameseEngine+SpellingAndGrammar.swift`, `VietnameseEngine+KeyEventDispatcher.swift`, `AutoWordingEngine.swift`, and `VietnameseDictionaryCorpus.swift` (`REQ-010`, `ADR-009`).
- [x] **8.2**: Verify all `.swift` files remain `< 500` lines (`REQ-009`), run `rtk swift test`, rebuild and deploy `/Applications/OpenKeySwift.app`, run `scripts/real-system-load-test.swift` (including `"thế giới"` / `"giới thiệu"`), and append verbatim evidence to `verification.md` (`REQ-010`).

## Task 9: GitHub Actions macOS 26 CI/CD Pipeline & Documentation (`REQ-011`, `ADR-010`)
- [x] **9.1**: Update `Sources/OpenKey/macOS-Swift/Package.swift` so the `CommandLineTools` `Testing` plugin path flag is applied conditionally when running outside Xcode/GitHub Actions (`REQ-011`, `ADR-010`).
- [x] **9.2**: Remove obsolete `.github/workflows/msbuild.yml` and create `.github/workflows/macos-ci.yml` targeting `macos-26` to verify `< 500` line limits, run `swift test`, build and verify `OpenKeySwift.app` via `build-app.sh`, package `OpenKeySwift-macOS-arm64.zip` and `OpenKeySwift.dmg`, upload artifacts (`actions/upload-artifact@v4`), and publish GitHub Releases on `v*` tags (`REQ-011`, `ADR-010`).
- [x] **9.3**: Update `README.md` with the GitHub Actions CI/CD badge and CI build/release documentation, verify local `swift test` and `build-app.sh`, commit all changes (`REQ-010` + `REQ-011`), push to `origin/master` (`vinhthang/OpenKey`), and verify the GitHub Actions workflow run (`REQ-011`).

## Task 10: Settings `Esc`-to-Close, Single-Language UI Switcher (`VI | EN`) & Implementor/Version Attribution (`REQ-012`, `ADR-011`)
- [x] **10.1**: Add `uiLanguage` (`Keys.uiLanguage = "UILanguage"`, default `1`) to `OpenKeySettingsStore.swift` and add TDD unit tests in `OpenKeyEventTapTests.swift` verifying `uiLanguage` persistence and clamping (`REQ-012`, `ADR-011`).
- [x] **10.2**: Create `Sources/OpenKey/macOS-Swift/Sources/OpenKeySwiftApp/OpenKeyL10n.swift` with concise Vietnamese (`VI`) and English (`EN`) strings, including version (`v2.0.0 (Build 1)`) and implementor attribution (`Antigravity — Gemini 4 Argon (High)`) (`REQ-012`, `ADR-011`).
- [x] **10.3**: Update `SettingsView.swift` and `OpenKeySwiftApp.swift` to add the compact `VI | EN` header toggle, replace all dual-language labels with `OpenKeyL10n`, implement `Esc`-to-close when not recording a shortcut, and display the updated About section (`REQ-012`, `ADR-011`).
- [x] **10.4**: Update `SettingsView.openAccessibilitySettings()` and `build-app.sh` for automatic TCC stale-CDHash reset and certificate-anchored code signing (`--setup-cert`), verify all `.swift` files are `< 500` lines (`REQ-009`), run `rtk swift test`, update `verification.md`, commit, and push to `origin/master` (`REQ-012`).

## Task 11: Debug Mode & Version-Scoped Persistent File Logging (`REQ-013`, `ADR-012`)
- [x] **11.1**: Write failing TDD unit tests first in `OpenKeyEventTapTests.swift` covering `REQ-013`: (a) zero file writes / zero `@autoclosure` evaluation when `debugModeEnabled == false`; (b) multi-subsystem log emission (`LIFECYCLE`, `SETTINGS`, `EVENT_TAP`, `ENGINE`, `AUTO_WORDING`) when `debugModeEnabled == true`; (c) strict keystroke redaction when `isSecureInput == true`; (d) automatic log truncation/purging when the app version/build stamp changes (`"2.0.0-build1"` → `"2.0.0-build2"`); and (e) automatic rotation when `maxFileSizeBytes` is exceeded (`REQ-013`, `ADR-012`).
- [x] **11.2**: Implement `OpenKeyLogger.swift` (`< 250` lines) and wire `debugModeEnabled` and subsystem logging across `OpenKeySettingsStore.swift`, `EventTapCoordinator.swift`, `VietnameseEngine.swift`, `AutoWordingEngine.swift`, `KeystrokeInjector.swift`, `CandidateBarController.swift`, `SmartSwitchStore.swift`, `OpenKeyL10n.swift`, `SettingsView.swift`, `OpenKeySwiftApp.swift`, and `build-app.sh` while keeping all `.swift` files strictly `< 500` lines (`REQ-009`, `REQ-013`, `ADR-012`).
- [x] **11.3**: Run `rtk swift test --package-path Sources/OpenKey/macOS-Swift`, rebuild and deploy `/Applications/OpenKeySwift.app` via `build-app.sh`, verify live daemon startup and `scripts/real-system-load-test.swift`, and record verbatim evidence in `verification.md` (`REQ-013`).
- [x] **11.4**: Remove the hard `< 500` line-count rule from `OpenKeyEngineTests.swift` (`codebaseModularizationAndSub500LineInvariant`), `.github/workflows/macos-ci.yml`, and specification documents (`REQ-009`, `REQ-011`, `REQ-012`, `ADR-008`, `ADR-010`), keeping modularization purely cohesion-driven (`REQ-009`).
- [x] **11.5**: Consolidate artificially split `< 500`-line companion files by logical cohesion: (1) merge `VietnameseUnicodeTable.swift` into `VietnameseData.swift`; (2) merge `VietnameseDictionaryCorpus.swift` into `VietnameseDictionary.swift`; (3) merge `AutoWordingTypes.swift` into `AutoWordingEngine.swift`; (4) merge `SystemEnvironmentDetector.swift` into `EventTapCoordinator.swift`; (5) merge `VietnameseEngine+KeyEventDispatcher.swift` into `VietnameseEngine.swift` and merge `VietnameseEngine+SpellingAndGrammar.swift` + `VietnameseEngine+MarkAndTone.swift` into `VietnameseEngine+Phonotactics.swift`; verify `37/37` tests and rebuild `/Applications/OpenKeySwift.app` (`REQ-009`, `ADR-008`).

## Task 12: Canonical Telex Key Normalization & Bilingual English/Developer Dictionary (`REQ-014`, `ADR-013`)
- [x] **12.1**: Write failing TDD unit tests in `OpenKeyEngineTests.swift` for `VietnameseDictionary.canonicalTelexKey(for:)`, `englishWords`, `englishPriorityWords`, `englishLookbackStems`, and `isValidVietnameseSyllable(_:)` (`REQ-014`).
- [x] **12.2**: Implement `canonicalTelexKey(for:)`, `englishWords`, `englishPriorityWords`, `englishLookbackStems`, `teencodeWhitelist`, and `isValidVietnameseSyllable(_:)` in `VietnameseDictionary.swift` (`REQ-014`, `ADR-013`).

## Task 13: Swallowed Telex Modifier Key Tracking & Full Raw Word Reconstruction (`REQ-015`, `ADR-014`)
- [x] **13.1**: Write failing TDD unit tests in `OpenKeyEngineTests.swift` for English words with doubled letters that trigger mid-word Telex undo (`"cheese "`, `"seemed "`, `"needed "`, `"deepseek "`, `"google "`, `"choose "`, `"process "`, `"success "`, `"message "`, `"issue "`, `"office "`, `"coffee "`, `"error "`, `"array "`, `"current "`, `"correct "`, `"tomorrow "`, `"sorry "`, `"address "`, `"middle "`, `"reddit "`) and mid-word `KEY_DELETE` pruning (`REQ-015`).
- [x] **13.2**: Implement `droppedKeys` tracking and `reconstructedRawKeys()` in `VietnameseEngine.swift` and `VietnameseEngine+Phonotactics.swift` (`REQ-015`, `ADR-014`).

## Task 14: Doubled-Tone Escape Repair, Acronym Protection & Contraction/Hyphen Handling (`REQ-016`, `ADR-015`)
- [x] **14.1**: Write failing TDD unit tests in `OpenKeyEngineTests.swift` for doubled-tone escapes (`"mixx "` → `"mix "`, `"fixx "` → `"fix "`, `"boxx "` → `"box "` vs. `"boss "`, `"class "`, `"terrible "`), contractions (`"doesn't "`, `"isn't "`), hyphenated `w-` words (`"Wi-Fi "`), and multi-capital acronyms (`"NAS "`, `"GoPro "` vs. Vietnamese `"VĐV "`, `"BĐS "`) (`REQ-016`).
- [x] **14.2**: Implement doubled-tone escape repair, contraction stem checking on `KEY_QUOTE`, `w-` hyphen restoration on `KEY_MINUS`, and multi-capital acronym restoration in `VietnameseEngine.swift` and `VietnameseEngine+Phonotactics.swift` (`REQ-016`, `ADR-015`).

## Task 15: Standalone English Collision Priority & Invalid Vietnamese Diphthong Rejection (`REQ-017`, `ADR-016`)
- [x] **15.1**: Write failing TDD unit tests in `OpenKeyEngineTests.swift` for standalone English/tech collision words (`"anh đang test cái list này "`, `"xem more info ở docs "`, `"code có vars và chars "`) and false-positive phonotactic diphthongs (`"more "`, `"core "`, `"case "`, `"user "`, `"pure "`, `"sure "`, `"true "`) while verifying genuine Vietnamese words (`"có "`, `"bạn "`, `"anh "`, `"ăn "`, `"ở "`, `"ạ "`) stay Vietnamese (`REQ-017`).
- [x] **15.2**: Implement dictionary-backed `shouldRestoreToEnglishAtBreak` in `VietnameseEngine+Phonotactics.swift` (`REQ-017`, `ADR-016`).

## Task 16: 1–2 Word Context Look-Back for Multi-Word English Phrases (`REQ-018`, `ADR-017`)
- [x] **16.1**: Write failing TDD unit tests in `OpenKeyEngineTests.swift` for 2-word English phrases starting with ambiguous Vietnamese homographs (`"is good "`, `"of course "`, `"for sure "`, `"if needed "`, `"or not "`, `"us all "`, `"car play "`) vs. Vietnamese phrases (`"em í ạ "`, `"cả nhà "`, `"bán hàng "`) (`REQ-018`).
- [x] **16.2**: Implement the 2-word `previousWords` look-back buffer and multi-word atomic restoration in `VietnameseEngine.swift` and `VietnameseEngine+Phonotactics.swift` (`REQ-018`, `ADR-017`).

## Task 17: Inline Mode Retention (1–2 English Words), 3+ Word Auto-Switch & Single-Backspace Undo (`REQ-019`, `REQ-020`, `ADR-018`)
- [x] **17.1**: Write failing TDD unit tests in `OpenKeyEngineTests.swift` for: (a) 1–2 English words keeping `vLanguage == 1` (`languageSwitchRequest == -1`); (b) 3+ consecutive English words emitting `languageSwitchRequest == 0` and English-mode Vietnamese Telex replay (`"cho anh nhows "` → `"cho anh nhớ "`, `languageSwitchRequest == 1`); and (c) Single-Backspace Undo (`"test "` + `KEY_DELETE` → `"tét"`, and subsequent `Space` keeping `"tét "`) (`REQ-019`, `REQ-020`).
- [x] **17.2**: Implement `languageSwitchRequest` in `VietnameseData.swift`, `consecutiveEnglishWordCount`, `OKEngineHandleEnglishModeKeyEvent`, and `autoRestoreUndoState` in `VietnameseEngine.swift`, and wire `languageSwitchRequest` and English-mode routing in `EventTapCoordinator.swift` (`REQ-019`, `REQ-020`, `ADR-018`).
- [x] **17.3**: Run `rtk swift test --package-path Sources/OpenKey/macOS-Swift`, rebuild and deploy `/Applications/OpenKeySwift.app` via `build-app.sh`, run `scripts/real-system-load-test.swift`, and record verbatim verification evidence for `REQ-014` through `REQ-020` in `verification.md`.

## Task 18: `KeepWords` Do-Not-Autocorrect Safe-List for `AutoWordingEngine` (`REQ-021`, `ADR-019`)
- [x] **18.1**: Write failing TDD unit tests in `OpenKeyEngineTests.swift` verifying that short valid tokens, chat interjections, and tech abbreviations (`"ok"`, `"uh"`, `"ah"`, `"oh"`, `"ko"`, `"dc"`, `"vs"`, `"vip"`, `"pro"`, `"app"`, `"web"`, `"api"`, `"sdk"`, `"cpu"`, `"gpu"`, `"ram"`, `"ssd"`, `"ssh"`, `"sql"`, `"jwt"`, `"pdf"`, `"mac"`, `"ios"`, `"bot"`, `"llm"`) are in `VietnameseDictionary.shared.keepWords` and are never rewritten by `AutoWordingEngine` when `teencodeEnabled == false` (`REQ-021`).
- [x] **18.2**: Implement `keepWords` in `VietnameseDictionary.swift` and the `keepWords` guard in `AutoWordingEngine.swift` (`REQ-021`, `ADR-019`).

## Task 19: Removal of Built-In Teencode & Chat Shorthands (Custom-Only Shorthands) (`REQ-022`, `REQ-006`, `ADR-020`, `ADR-022`)
- [x] **19.1**: Update TDD unit tests in `OpenKeyEngineTests.swift` and `OpenKeyAutoWordingTests.swift` verifying that built-in teencode and chat shorthands (`"ko"`, `"dc"`, `"ng"`, `"bt"`, `"ntn"`, `"khog"`, `"nhug"`, `"cty"`, `"mn"`) are NOT expanded unless explicitly registered in `customShorthands` (`REQ-022`, `REQ-006`).
- [x] **19.2**: Remove `teencodeExpansions` and `teencodeSuffixGWhitelist` from `VietnameseDictionary.swift`, remove `teencodeEnabled` from `OpenKeySettingsStore.swift` and `AutoWordingEngine.swift`, and empty `AutoWordingShorthandCatalog.builtInTable` so only user-defined `customShorthands` expand (`REQ-022`, `REQ-006`, `ADR-022`).

## Task 20: Engine Context Guards: Digit-After-Space (`D33`), Arrow Navigation Recovery (`D51`), & Compound-Token Boundary (`REQ-023`, `ADR-021`)
- [x] **20.1**: Write failing TDD unit tests in `OpenKeyEngineTests.swift` verifying: (a) digit-prefixed Vietnamese units (`"1casi "` → `"1cái "`, `"2ngayf "` → `"2ngày "`) vs. technical/hex tokens (`"0xdeadbeef "`, `"base64 "`, `"h264 "`); (b) single-step `KEY_LEFT` (`123`) + `KEY_RIGHT` (`124`) mid-word navigation snapshot recovery (`"vie"` + `Left` + `Right` + `"ejt "` → `"việt "`); and (c) compound-token boundaries (`"foo.bar "`, `"my_var "`) clearing cross-word look-back and skipping false conversions (`REQ-023`).
- [x] **20.2**: Implement `hasDigitPrefix` (`D33`), `navSavedState` (`D51`), and `wordStartOk` compound-token boundary guards in `VietnameseEngine.swift` and `VietnameseEngine+Phonotactics.swift` (`REQ-023`, `ADR-021`).
- [x] **20.3**: Run `rtk swift test --package-path Sources/OpenKey/macOS-Swift`, rebuild and deploy `/Applications/OpenKeySwift.app` via `build-app.sh`, run `scripts/real-system-load-test.swift`, and record verbatim verification evidence for `REQ-014` through `REQ-023` in `verification.md`.

## Task 21: Hybrid `E`/`V` Context-Ordered Wrong-Word Auto-Correction & Bilingual Candidate Ranking (`REQ-024`, `ADR-023`)
- [x] **21.1**: Write failing TDD unit tests in `OpenKeyEngineTests.swift` verifying: (a) `effectiveLanguagePriority` resolves `.englishFirst` after an English word (or at sentence start in `E` mode) and `.vietnameseFirst` after a Vietnamese word (or at sentence start in `V` mode); (b) high-confidence English typos (`"this teh "` → `"this the "`, `"async fucntion "` → `"async function "`, `"recieve "` → `"receive "`, `"seperate "` → `"separate "`) and Vietnamese typos (`"mọi ngươi "` → `"mọi người "`, `"làm đươc "` → `"làm được "`) auto-correct on `Space` and revert in 1 `Backspace` (`REQ-020`); and (c) `AutoWordingEngine` orders `E` vs. `V` candidates by `effectiveLanguagePriority` (`REQ-024`).
- [x] **21.2**: Implement `LanguagePriority`, `englishTypoCorrections`, `vietnameseTypoCorrections`, and `findEnglishTranspositionMatch` in `VietnameseDictionary.swift`, inline wrong-word auto-correction in `BilingualAutoSwitchEngine.swift`, and `E`/`V` candidate ordering in `AutoWordingEngine.swift` (`REQ-024`, `ADR-023`).

## Task 22: Sub-Millisecond Inline Bilingual Grammar, Agreement & Sentence Formatting Engine (`REQ-025`, `ADR-024`)
- [x] **22.1**: Write failing TDD unit tests in `OpenKeyEngineTests.swift` verifying: (a) Vietnamese contextual 2-word bigram grammar (`"đang làm việt "` → `"đang làm việc "`, `"suy nghỉ "` → `"suy nghĩ "`, `"sữa chữa "` → `"sửa chữa "`, `"phát triễn "` → `"phát triển "`, `"chia sẽ "` → `"chia sẻ "`, `"vui vẽ "` → `"vui vẻ "`) with 1-Backspace Undo; (b) English contraction, pronoun `"I"`, article (`"a"`/`"an"`), and subject-verb agreement (`"i dont think a error occured "` → `"I don't think an error occurred "`, `"he dont know "` → `"he doesn't know "`, `"an user "` → `"a user "`, `"they was "` → `"they were "`); (c) duplicate English function-word collapse (`"the the "` → `"the "`, `"is is "` → `"is "` vs. Vietnamese `"luôn luôn "` preserved); and (d) double-space period + sentence-start auto-capitalization (`"xin chào  em "` → `"xin chào. Em "` when `grammarRepairEnabled == true`) (`REQ-025`).
- [x] **22.2**: Implement `vietnameseBigramGrammar`, `englishContractionGrammar`, `englishBigramGrammar`, and `englishDuplicateCollapseWords` in `VietnameseDictionary.swift` and `applyInlineBilingualGrammarIfNeeded` + double-space period + sentence-start capitalization in `BilingualAutoSwitchEngine.swift` (`REQ-025`, `ADR-024`).

## Task 23: Cohesion Refactoring (`BilingualAutoSwitchEngine.swift`) & `OpenKeyLogger` Queue Serialization (`REQ-026`, `ADR-025`)
- [x] **23.1**: Extract bilingual disambiguation, 2-word look-back, wrong-word/grammar auto-correction, single-backspace undo, navigation snapshots, and English-mode keystroke replay from `VietnameseEngine.swift` and `VietnameseEngine+Phonotactics.swift` into `BilingualAutoSwitchEngine.swift`, and serialize `OpenKeyLogger` file lifecycle methods onto `self.queue` (`REQ-026`, `ADR-025`).
- [x] **23.2**: Run `rtk swift test --package-path Sources/OpenKey/macOS-Swift`, rebuild and deploy `/Applications/OpenKeySwift.app` via `build-app.sh`, run `scripts/real-system-load-test.swift`, and record verbatim verification evidence for `REQ-022`, `REQ-024`, `REQ-025`, and `REQ-026` in `verification.md`.

## Task 24: Independent Double-Space Period Option & Double-Tap Threshold (`REQ-025`, `ADR-026`)
- [x] **24.1**: Write failing TDD unit tests in `OpenKeyAutoWordingTests.swift` and `OpenKeyEngineTests.swift` verifying:
  - `doubleSpacePeriodEnabled` defaults to `false` in `OpenKeySettingsStore` and `AutoWordingEngine`.
  - When `doubleSpacePeriodEnabled == false` (even if `grammarRepairEnabled == true`), typing word + space + space does NOT produce a period (`"."`).
  - When `doubleSpacePeriodEnabled == true`, rapid double space ($\le 500\text{ms}$) emits `". "`, and slow double space ($> 500\text{ms}$) leaves spaces intact.
  - Toggling `doubleSpacePeriodEnabled` synchronizes via `OKEngineSyncConfig`.
- [x] **24.2**: Implement `doubleSpacePeriodEnabled` property and defaults in `OpenKeySettingsStore.swift`, `AutoWordingEngine.swift`, `VietnameseEngine.swift`, and wire the $\le 500\text{ms}$ double-tap timing threshold in `BilingualAutoSwitchEngine.swift`.
- [x] **24.3**: Expose the `doubleSpacePeriodEnabled` Toggle in `SettingsView.swift` and add English/Vietnamese labels in `OpenKeyL10n.swift`.
- [x] **24.4**: Run `rtk swift test --package-path Sources/OpenKey/macOS-Swift`, build and test via `build-app.sh`, verify live app behavior, and record verbatim verification evidence in `verification.md`.

## Task 25: Escape Keystroke Consumption, Composed Word Protection & History Synchronization (`REQ-027`, `REQ-028`, `ADR-027`, `ADR-028`)
- [x] **25.1**: Write failing TDD unit tests in `OpenKeyEngineTests.swift` verifying:
  - (a) `testTrailingModifierAppendedOnSpace`: typing `c-h-a-o-s-s` (Telex `chaos`) + `Space` produces `"chaos "` (not `"chaoss "`), and typing `t-h-o-i-w-f` + `i` + `Space` preserves `"thời "` (not `"thoiwfi "`).
  - (b) `testEnglishWordRestoreWithToneCancelEscape`: typing `s-e-r-r-v-i-c-e` + `,` produces `"service,"` (not `"serrvice,"`).
  - (c) `testDuplicateWordExpansionOnSpace`: typing `ò` + `Space`, backspacing over the space and the word, then typing `o-f-f` + `Space` outputs `"of "` with `bs=0` (not `"of off "`).
  - (d) `testEnglishDoubleLetterPreserved`: typing `c-o-f-f-e-e` + `Space` and `p-r-o-c-e-s-s` + `Space` correctly restores `"coffee "` and `"process "` (`REQ-015`).
- [x] **25.2**: Update `BilingualAutoSwitchEngine.swift`:
  - Enforce composed English word protection and restrict swallowed-key restoration in `evaluateWordBreakRestore`: `dict.englishWords.contains(fullRawLower) && !dict.englishWords.contains(composedLower)`.
  - In `previousWords.append` on `KEY_SPACE`, if `composedLower` is in `englishWords` without diacritics, set `rawString = composed`, `rawKeys = stdRawKeys`, and `wasRestoredToEnglish = true`.
- [x] **25.3**: Update `VietnameseEngine.swift`:
  - In `handleDeleteKey()`, pop `previousWords.removeLast()` when `spaceCount` decrements to `0`, and call `previousWords.removeAll()` when `index == 0 && typingStates.isEmpty`.
  - In `restoreLastTypingState()`, call `previousWords.removeAll()` when `typingStates.isEmpty`.
- [x] **25.4**: Run `rtk swift test --package-path Sources/OpenKey/macOS-Swift`, rebuild and deploy `/Applications/OpenKeySwift.app` via `build-app.sh`, run `scripts/real-system-load-test.swift`, and record verbatim verification evidence in `verification.md`.

## Task 26: English Mode Pure Passthrough & Elimination of Autonomous Mode Switching (`REQ-029`, `ADR-029`)
- [x] **26.1**: Write failing TDD unit tests in `OpenKeyEventTapTests.swift` and `OpenKeyEngineTests.swift` verifying:
  - (a) `testEnglishModePurePassthroughNeverSwitchesToVietnamese`: When `context.language == 0`, typing `"did "`, `"as "`, `"war "`, `"code "` returns `.passThrough(resetSession: false)` with zero backspaces, zero replacements, and `settings.language` remaining 0.
  - (b) `testHighFrequencyEnglishVerbsPreservedInVietnameseMode`: Verify `"did"`, `"said"`, `"went"`, `"got"`, `"made"`, `"came"`, `"took"`, `"gave"`, `"saw"`, etc. are present in `dict.englishWords` and `keepWords`, and typing `"did you "` in Vietnamese mode produces `"did you "` (not `"đi you "`).
  - (c) `testZeroAutonomousLanguageFlippingOnInlineTyping`: Typing 3+ English words in Vietnamese mode does not mutate `settings.language`.
- [x] **26.2**: Implement pure passthrough in `EventTapCoordinator.swift`:
  - When `context.language == 0`: immediately return `.passThrough(resetSession: false)`.
  - Remove autonomous `settings.language = newLang` on `snapshot.languageSwitchRequest`.
- [x] **26.3**: Expand English dictionary in `VietnameseDictionary.swift`:
  - Add missing common verbs and vocabulary (`did`, `said`, `went`, `got`, `made`, `came`, `took`, `gave`, `saw`, `told`, `felt`, `kept`, `began`, `held`, `wrote`, `sat`, `stood`, `paid`, `spent`, `grew`, `won`, `bought`, `fell`, `cut`, `sold`, `ate`, `drew`, `chose`, `fought`, `threw`, `hid`, `done`, `seen`, `gone`) to `extraEngRaw`.
- [x] **26.4**: Run `rtk swift test --package-path Sources/OpenKey/macOS-Swift`, rebuild and deploy `/Applications/OpenKeySwift.app` via `build-app.sh`, run `scripts/real-system-load-test.swift`, and record verbatim verification evidence in `verification.md`.

## Task 27: Onset-Preserving Transposition Matching, Word-Initial Standalone `w` Auto-Revert, Idempotent `"I"` Replacement & Candidate Bar Race Elimination (`REQ-030`, `ADR-030`)
- [x] **27.1**: Write failing TDD unit tests in `OpenKeyAutoWordingTests.swift` and `OpenKeyEngineTests.swift` verifying:
  - (a) `testOnsetPreservingTranspositionCandidates`: `computeCurrentWordCandidates` for `"muo"`, `"phuo"`, and `"phuow"` returns zero coda-scrambled anagrams (`"uôm"`, `"hướp"` are excluded), while valid same-onset rime transpositions (`"tineg"` → `"tiếng"`, `"veit"` → `"việt"`, `"ngheing"` → `"nghiêng"`, `"taon"` → `"toàn"`) still match.
  - (b) `testUppercaseIDoesNotTriggerRedundantReplacement`: Typing uppercase `"I"` (`Shift+I`) + `Space` emits `backspaceCount == 0` (`code == HookCodeState.doNothing`) and sets `OKEngineGetEffectiveLanguagePriority() == .englishFirst`, while lowercase `"i "` still auto-capitalizes to `"I "`.
  - (c) `testStandaloneWImmediateAutoRevertOnEnglishSecondLetters`: Typing `"we"`, `"with"`, `"what"`, `"when"`, `"where"`, `"which"`, `"while"`, or `"window"` in Vietnamese Telex mode immediately reverts `"ư"` to `"w"` on the 2nd keystroke (`"we"`, `"wi"`, `"wh"`) without leaving `"ưe"`, `"ưi"`, or `"ưh"` on screen, and typing `"I think we need "` in Vietnamese mode produces `"I think we need "` without requiring `w-w`.
- [x] **27.2**: Implement `extractVietnameseOnset(_:)` and expand `prioRaw` (`englishPriorityWords`) in `VietnameseDictionary.swift`, and filter `telexSignatureToWords` matches by onset + guard stale async candidate callbacks in `AutoWordingEngine.swift`.
- [x] **27.3**: Implement idempotent `"I"` / `replacementWord == composed` handling in `BilingualAutoSwitchEngine.swift`, word-initial standalone `w` auto-revert + startup dictionary pre-warming + dirty-gated `OKEngineResetSession` logging in `VietnameseEngine.swift`, and candidate staleness check in `CandidateBarController.swift`.
- [x] **27.4**: Run `rtk swift test --package-path Sources/OpenKey/macOS-Swift`, rebuild and deploy `/Applications/OpenKeySwift.app` via `build-app.sh`, run `scripts/real-system-load-test.swift`, and record verbatim verification evidence in `verification.md`.

## Task 28: Edit Integrity, Log Privacy & Undocumented Injection Rules (`REQ-031`..`REQ-033`, `ADR-031`..`ADR-033`)
- [x] **28.1**: Write failing tests in `OpenKeyEditIntegrityTests.swift` for `REQ-032` and `REQ-033`, including the seeded `midSentenceEditingFuzz`.
- [x] **28.2**: Fix `REQ-032` in `VietnameseEngine.swift`, `VietnameseEngine+Phonotactics.swift` and `BilingualAutoSwitchEngine.swift`.
- [x] **28.3**: Fix `REQ-033` in `EventTapCoordinator.swift` and `OpenKeyLogger.swift`; isolate the logger in `cohesionAndLoggerQueueSerialization`.
- [x] **28.4**: Remove the unreachable English-mode replay and annotate `REQ-019`.
- [x] **28.5**: Document the shipped injection rules as `REQ-031`.
- [x] **28.6**: Build with `build-app.sh` and install over `/Applications/OpenKeySwift.app`, approved by the owner on 2026-12-30 (`verification.md` 24.5).
- [x] **28.7**: Limit the English exclusion in `isVietnameseWord(composed:raw:)` to `englishPriorityWords`, and cover reopened segments (`homographCompoundsAreKept`, `reopenedSegmentStaysInCompound`).
- [ ] **28.8**: Run `scripts/real-system-load-test.swift` and check mid-sentence typing in Gemini.
- [x] **28.9**: Restore English compounds whose toned parts are all English homographs (`CompoundSegmentRecord.isEnglishHomograph`, `tryRestoreCompoundToken`, `englishHomographCompoundsAreRestored`).
- [x] **28.10**: Keep raw keystrokes when a closed word is reopened (`handleDeleteKey`, `reopenedWordKeepsRawKeystrokes`).
- [x] **28.11**: Remove the unread `languageSwitchRequest` and `consecutiveEnglishWordCount` (`REQ-019`, `REQ-029`).
- [x] **28.12**: Install the build containing 28.9 to 28.11, approved by the owner on 2026-12-30 (`verification.md` 24.7).
