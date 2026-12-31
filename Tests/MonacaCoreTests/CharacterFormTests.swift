import Testing

@testable import MonacaCore

private struct NoCandidates: KanaKanjiConverting {
    func candidates(for reading: String, leftContext: String) -> [ConversionCandidate] { [] }
}

private func session(typing input: String) -> InputSession {
    var session = InputSession(converter: NoCandidates())
    for character in input { _ = session.handle(.character(character)) }
    return session
}

@Test(arguments: [
    ("gakkou", "がっこう", "ガッコウ", "ｇａｋｋｏｕ", "gakkou", "ｶﾞｯｺｳ"),
    ("ko-hi-", "こーひー", "コーヒー", "ｋｏ－ｈｉ－", "ko-hi-", "ｺｰﾋｰ"),
    ("hon", "ほん", "ホン", "ｈｏｎ", "hon", "ﾎﾝ"),
    ("gitHub", "ぎtHうb", "ギtHウb", "ｇｉｔＨｕｂ", "gitHub", "ｷﾞtHｳb"),
    ("vaiorin.", "ゔぁいおりん。", "ヴァイオリン。", "ｖａｉｏｒｉｎ．", "vaiorin.", "ｳﾞｧｲｵﾘﾝ｡"),
])
func convertsWholeInput(
    input: String, hiragana: String, katakana: String, wide: String, narrow: String,
    narrowKatakana: String
) {
    for (form, expected) in [
        (CharacterForm.hiragana, hiragana), (.katakana, katakana),
        (.fullwidthAlphanumeric, wide), (.halfwidth, narrow),
    ] {
        var session = session(typing: input)
        #expect(session.handle(.convert(form)) == InputResponse(consumed: true))
        #expect(session.markedText == expected)
        #expect(session.candidatePage == nil)
        #expect(session.handle(.enter) == InputResponse(consumed: true, commit: expected))
        #expect(!session.isComposing)
    }
    var session = session(typing: input)
    _ = session.handle(.convert(.katakana))
    _ = session.handle(.convert(.halfwidth))
    #expect(session.markedText == narrowKatakana)
}

@Test func halfwidthAfterNormalConversionIsAlphanumeric() {
    var session = session(typing: "kana")
    _ = session.handle(.controlSpace)
    _ = session.handle(.convert(.halfwidth))
    #expect(session.markedText == "kana")
}

@Test func halfwidthFollowsCurrentForm() {
    var session = session(typing: "kana")
    _ = session.handle(.convert(.fullwidthAlphanumeric))
    _ = session.handle(.convert(.halfwidth))
    #expect(session.markedText == "kana")
    _ = session.handle(.convert(.katakana))
    _ = session.handle(.convert(.halfwidth))
    #expect(session.markedText == "ｶﾅ")
    // もう一度押しても変わらない。
    _ = session.handle(.convert(.halfwidth))
    #expect(session.markedText == "ｶﾅ")
    _ = session.handle(.convert(.hiragana))
    #expect(session.markedText == "かな")
    _ = session.handle(.convert(.halfwidth))
    #expect(session.markedText == "kana")
}

@Test func convertPassesThroughWhenIdle() {
    var session = InputSession(converter: NoCandidates())
    #expect(session.handle(.convert(.katakana)) == InputResponse(consumed: false))
}

@Test func convertsOnlyResizedRange() {
    var session = session(typing: "kyouha")
    _ = session.handle(.controlSpace)
    _ = session.handle(.shrink)
    #expect(session.markedText == "きょうは")
    _ = session.handle(.convert(.katakana))
    #expect(session.markedText == "キョウは")
    _ = session.handle(.convert(.fullwidthAlphanumeric))
    #expect(session.markedText == "ｋｙｏｕは")
    #expect(session.handle(.enter) == InputResponse(consumed: true, commit: "ｋｙｏｕ"))
    _ = session.handle(.convert(.fullwidthAlphanumeric))
    #expect(session.markedText == "ｈａ")
}

@Test func keysSurviveDeletionAndEscape() {
    // 「きゃ」の「ゃ」だけを消すと、残りは「き」の綴りになる。
    var session = session(typing: "kya")
    _ = session.handle(.backspace)
    _ = session.handle(.character("t"))
    _ = session.handle(.character("a"))
    _ = session.handle(.convert(.katakana))
    _ = session.handle(.escape)
    #expect(session.markedText == "きた")
    _ = session.handle(.convert(.fullwidthAlphanumeric))
    #expect(session.markedText == "ｋｉｔａ")
}

@Test func spaceAfterDirectConversionStartsNormalConversion() {
    var session = session(typing: "kana")
    _ = session.handle(.convert(.katakana))
    _ = session.handle(.space)
    #expect(session.markedText == "かな")
    #expect(session.candidatePage != nil)
}

@Test func typingAfterDirectConversionCommits() {
    var session = session(typing: "kana")
    _ = session.handle(.convert(.katakana))
    #expect(session.handle(.character("1")) == InputResponse(consumed: false, commit: "カナ"))
    #expect(!session.isComposing)
}

@Test(arguments: [
    ("漢字", "kana"), ("カナ文字", "kana"), ("カナ", "ｶﾅ"), ("ｶﾞー", "ｶﾞｰ"),
    ("。", "kana"), ("Ｋａｎａ", "Kana"),
])
func halfwidthDependsOnDisplayedText(current: String, expected: String) {
    var source = KanaText()
    source.append("か", keys: "ka")
    source.append("な", keys: "na")
    #expect(CharacterForm.halfwidth.apply(to: source, current: current) == expected)
}
