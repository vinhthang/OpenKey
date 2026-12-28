//
//  VietnameseEngine+LiveEscape.swift
//  OpenKeySwiftCore
//
//  Live mid-word phonotactic auto-escape and raw-keystroke restoration helpers (REQ-021, ADR-022).
//

import Foundation

extension VietnameseEngineState {
    public static let doubleConsonantEnglishStems: Set<String> = [
        "err", "corr", "curr", "sorr", "morr", "tomorr", "borr", "carr", "marr",
        "hurr", "worr", "arr", "narr", "mirr", "terr", "horr", "occurr", "recurr",
        "off", "eff", "diff", "buff", "suff", "coff", "traff", "aff", "stiff",
        "cliff", "staff", "stuff", "mess", "iss", "tiss", "sess", "less", "poss",
        "pass", "ass", "press", "express", "impress", "compress", "address",
        "process", "success", "access", "assess", "discuss", "miss", "loss",
        "cross", "boss", "class", "glass", "grass", "mass", "dress", "stress", "guess"
    ]

    func restoreWordFromRawKeys(oldScreenLength: Int) {
        let targetLen = min(Int(rawStateIndex), maxBuff)
        var diffIdx = 0
        while diffIdx < oldScreenLength && diffIdx < targetLen {
            if GET(typingWord[diffIdx]) != GET(rawKeyStates[diffIdx]) {
                break
            }
            diffIdx += 1
        }
        for i in 0..<targetLen {
            typingWord[i] = rawKeyStates[i]
            keyStates[i] = rawKeyStates[i]
        }
        for i in targetLen..<maxBuff {
            typingWord[i] = UInt32(KEY_EMPTY)
            keyStates[i] = UInt32(KEY_EMPTY)
        }
        index = UInt8(targetLen)
        stateIndex = UInt8(targetLen)
        droppedKeys.removeAll()
        tempDisableKey = true
        if vCheckSpelling != 0 {
            checkSpelling(forceCheckVowel: true)
        }
        let bsCount = max(0, oldScreenLength - diffIdx)
        let newCount = max(0, targetLen - diffIdx)
        hookOutput.code = HookCodeState.willProcess
        hookOutput.backspaceCount = UInt8(bsCount)
        hookOutput.newCharCount = UInt8(newCount)
        hookOutput.extCode = HookExtCode.characterOrSeparator
        for i in diffIdx..<targetLen {
            hookOutput.charData[targetLen - 1 - i] = GET(typingWord[i])
        }
    }

    func checkLiveMidWordAutoEscape(keyCode: UInt16) -> Bool {
        guard vInputType == 0 else { return false }
        if tryRestoreDoubleConsonantEnglishStem(keyCode: keyCode) { return true }
        if tryEscapeCompoundToneAndCircumflex(keyCode: keyCode) { return true }
        if tryRestorePostToneE(keyCode: keyCode) { return true }
        if tryRestoreStandaloneWR(keyCode: keyCode) { return true }
        if tryRestoreInvalidPostVowelCoda(keyCode: keyCode) { return true }
        return false
    }

    /// 1. Double-consonant rr/ff/ss + vowel live mid-word restore ("correct", "error", "sorry", "issue").
    private func tryRestoreDoubleConsonantEnglishStem(keyCode: UInt16) -> Bool {
        guard tempDisableKey && !droppedKeys.isEmpty && Int(rawStateIndex) >= 4 else { return false }
        guard [KEY_A, KEY_E, KEY_I, KEY_O, KEY_U, KEY_Y].contains(keyCode) else { return false }
        let rawBeforeLen = Int(rawStateIndex) - 1
        guard rawBeforeLen >= 2 else { return false }
        let c1 = UInt16(rawKeyStates[rawBeforeLen - 1] & CHAR_MASK)
        let c2 = UInt16(rawKeyStates[rawBeforeLen - 2] & CHAR_MASK)
        guard c1 == c2 && [KEY_R, KEY_F, KEY_S, KEY_J, KEY_X].contains(c1) else { return false }

        var stemChars: [Character] = []
        for i in 0..<rawBeforeLen {
            let charCode = keyCodeToCharacter(rawKeyStates[i])
            if charCode != 0, let scalar = UnicodeScalar(charCode) {
                stemChars.append(Character(scalar))
            }
        }
        guard Self.doubleConsonantEnglishStems.contains(String(stemChars).lowercased()) else { return false }
        restoreWordFromRawKeys(oldScreenLength: Int(index))
        return true
    }

    /// 2. Compound interleaved tone + circumflex Telex escape ("these" + s/e -> "these").
    private func tryEscapeCompoundToneAndCircumflex(keyCode: UInt16) -> Bool {
        guard !tempDisableKey && index >= 2 && Int(rawStateIndex) - 1 > Int(index) else { return false }
        findAndCalculateVowel()
        guard vowelCount > 0 else { return false }
        let vsi = Int(vowelStartIndex)
        let vei = Int(vowelEndIndex)
        for vi in vsi...vei {
            let tw = typingWord[vi]
            guard (tw & TONE_MASK) != 0 && (tw & MARK_MASK) != 0 else { continue }
            let markKey: UInt16? = {
                if (tw & MARK1_MASK) != 0 { return KEY_S }
                if (tw & MARK2_MASK) != 0 { return KEY_F }
                if (tw & MARK3_MASK) != 0 { return KEY_R }
                if (tw & MARK4_MASK) != 0 { return KEY_X }
                if (tw & MARK5_MASK) != 0 { return KEY_J }
                return nil
            }()
            guard let mk = markKey else { continue }
            let vKey = CHR(vi)
            let isRepeatingKey = (keyCode == vKey || keyCode == mk)
            let rsi = Int(rawStateIndex)
            if isRepeatingKey && rsi >= 3 {
                let prevKey1 = UInt16(rawKeyStates[rsi - 3] & CHAR_MASK)
                let prevKey2 = UInt16(rawKeyStates[rsi - 2] & CHAR_MASK)
                if prevKey1 == mk && prevKey2 == vKey {
                    if rawStateIndex > 0 { rawStateIndex -= 1 }
                    if stateIndex > 0 { stateIndex -= 1 }
                    restoreWordFromRawKeys(oldScreenLength: Int(index))
                    return true
                }
            }
        }
        return false
    }

    /// 3. Post-tone KEY_E mid-word auto-restore ("more", "core", "store", "care", "case", "use", "life").
    private func tryRestorePostToneE(keyCode: UInt16) -> Bool {
        guard !tempDisableKey && keyCode == KEY_E && index >= 1 && Int(rawStateIndex) >= 3 else { return false }
        findAndCalculateVowel()
        guard vowelCount > 0 && Int(vowelEndIndex) == Int(index) - 1 else { return false }
        let vRange = Int(vowelStartIndex)...Int(vowelEndIndex)
        let noEY = !vRange.contains { CHR($0) == KEY_E || CHR($0) == KEY_Y }
        let noCircumflexOrHorn = !vRange.contains { (typingWord[$0] & (TONE_MASK | TONEW_MASK)) != 0 }
        let hasMark = vRange.contains { (typingWord[$0] & MARK_MASK) != 0 }
        guard noEY && noCircumflexOrHorn && hasMark && Int(rawStateIndex) >= 2 else { return false }
        let lastRawBeforeE = UInt16(rawKeyStates[Int(rawStateIndex) - 2] & CHAR_MASK)
        guard [KEY_F, KEY_S, KEY_R, KEY_X, KEY_J].contains(lastRawBeforeE) else { return false }
        restoreWordFromRawKeys(oldScreenLength: Int(index))
        return true
    }

    /// 3b. Standalone word-initial 'w' + 'r' + English vowel ("wrong", "write") while preserving "wr " -> "ử ".
    private func tryRestoreStandaloneWR(keyCode: UInt16) -> Bool {
        guard !tempDisableKey && index == 1 && CHR(0) == KEY_U &&
              typingWord[0].isStandaloneW && (typingWord[0] & MARK3_MASK) != 0 && Int(rawStateIndex) == 3 else {
            return false
        }
        let raw0 = UInt16(rawKeyStates[0] & CHAR_MASK)
        let raw1 = UInt16(rawKeyStates[1] & CHAR_MASK)
        guard raw0 == KEY_W && raw1 == KEY_R && [KEY_O, KEY_E, KEY_I, KEY_Y].contains(keyCode) else { return false }
        restoreWordFromRawKeys(oldScreenLength: Int(index))
        return true
    }

    /// 4. Invalid post-vowel coda consonant mid-word auto-restore ("needed", "good", "work", "part", "text").
    private func tryRestoreInvalidPostVowelCoda(keyCode: UInt16) -> Bool {
        guard !tempDisableKey && index >= 2 else { return false }
        findAndCalculateVowel()
        guard vowelCount > 0 && Int(vowelEndIndex) == Int(index) - 1 else { return false }
        let vRange = Int(vowelStartIndex)...Int(vowelEndIndex)
        let hasVowelMod = vRange.contains { (typingWord[$0] & (TONE_MASK | TONEW_MASK | MARK_MASK)) != 0 }
        guard hasVowelMod else { return false }
        let isImpossibleCoda = [KEY_B, KEY_K, KEY_L, KEY_Q, KEY_V].contains(keyCode) || (keyCode == KEY_D && CHR(0) != KEY_D)
        let hasNonEnteringMark = vRange.contains { (typingWord[$0] & (MARK2_MASK | MARK3_MASK | MARK4_MASK)) != 0 }
        let isIncompatibleStopCoda = [KEY_C, KEY_P, KEY_T].contains(keyCode) && hasNonEnteringMark
        guard isImpossibleCoda || isIncompatibleStopCoda else { return false }
        restoreWordFromRawKeys(oldScreenLength: Int(index))
        return true
    }
}
