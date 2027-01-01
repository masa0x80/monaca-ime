import Testing

@testable import MonacaCore

/// 「きょうもいいてんきです」に現れない 2 文字のつながりがあるたびに減点する。
private final class PlausibilityConverter: KanaKanjiConverting {
    var penalty = 20.0
    var learned: [String] = []
    var checked: [String] = []

    func candidates(for reading: String, leftContext: String) -> [ConversionCandidate] {
        [ConversionCandidate(text: "【\(reading)】", readingCount: reading.count)]
    }
    func plausibility(of reading: String) -> Double? {
        checked.append(reading)
        let pairs = zip(reading, reading.dropFirst()).map { "\($0)\($1)" }
        return -penalty * Double(pairs.filter { !"きょうもいいてんきです".contains($0) }.count)
    }
    func learn(_ candidate: ConversionCandidate, for reading: String) { learned.append(reading) }
}

private func session(
    typing input: String, converter: PlausibilityConverter = PlausibilityConverter(),
    correctsTypos: Bool = true
) -> InputSession {
    var session = InputSession(converter: converter)
    session.correctsTypos = correctsTypos
    for character in input {
        _ = session.handle(.character(character))
        session.updateLiveConversion(leftContext: "")
        session.updateTypoCorrection(leftContext: "")
    }
    return session
}

@Test(arguments: [
    "kyoumoiitneki",  // 入れ替え
    "kyoumoiitnki",  // 抜け
    "kyoumoiitwenki",  // 余分
    "kyoumoiitemki",  // 隣のキー
    "kyuomoiitenki",  // かなとして成り立つ入れ替え
    "kyuomoiitneki",  // 2 か所
    "kyoumoiitenki",
])
func correctsTyposWhileTyping(input: String) {
    #expect(session(typing: input).markedText == "【きょうもいいてんき】")
}

@Test func keepsReadingWithoutClearGain() {
    let converter = PlausibilityConverter()
    // 不自然なつながりは「きゅ」「ゅお」「おも」の 3 つ。
    converter.penalty = 4
    #expect(
        session(typing: "kyuomoiitenki", converter: converter).markedText == "【きゅおもいいてんき】")
}

@Test func convertsCorrectedReading() {
    let converter = PlausibilityConverter()
    var session = session(typing: "kyoumoiitneki", converter: converter)
    _ = session.handle(.controlSpace)
    #expect(session.selectedText == "【きょうもいいてんき】")
    _ = session.handle(.enter)
    #expect(converter.learned == ["きょうもいいてんき"])
}

@Test func correctsWhenConvertedWithoutLiveConversion() {
    var session = InputSession(converter: PlausibilityConverter())
    for character in "kyoumoiitneki" { _ = session.handle(.character(character)) }
    #expect(session.markedText == "きょうもいいtねき")
    _ = session.handle(.controlSpace)
    #expect(session.selectedText == "【きょうもいいてんき】")
}

@Test func escapeRestoresTypedReading() {
    var session = session(typing: "kyoumoiitneki")
    _ = session.handle(.escape)
    #expect(session.markedText == "きょうもいいtねき")
    // 読みに戻したあとは、打ったとおりに変換する。
    _ = session.handle(.controlSpace)
    #expect(session.selectedText == "【きょうもいいtねき】")
}

@Test func directConversionUsesTypedKeys() {
    var session = session(typing: "kyoumoiitneki")
    _ = session.handle(.convert(.halfwidth))
    #expect(session.markedText == "kyoumoiitneki")
}

@Test func typoCorrectionCanBeTurnedOff() {
    var session = session(typing: "kyoumoiitneki", correctsTypos: false)
    #expect(session.markedText == "【きょうもいいtねき】")
    _ = session.handle(.controlSpace)
    #expect(session.selectedText == "【きょうもいいtねき】")
}

@Test func leavesWordsWithUppercase() {
    let text = session(typing: "kiGitneki").markedText
    #expect(text.contains("tねき"))
}

@Test func keepsEarlierCorrections() {
    let session = session(typing: "kyoumoiitneki" + "kyoumoiitneki")
    #expect(session.markedText == "【きょうもいいてんききょうもいいてんき】")
}

@Test func correctsTyposAfterPause() {
    let converter = PlausibilityConverter()
    var session = InputSession(converter: converter)
    func type(_ input: String) {
        for character in input {
            _ = session.handle(.character(character))
            session.updateLiveConversion(leftContext: "")
        }
    }
    type("kyoumoiitneki")
    // ライブ変換だけでは調べない。
    #expect(session.markedText == "【きょうもいいtねき】")
    #expect(converter.checked.isEmpty)
    #expect(session.needsTypoCorrection)
    // 少しずつ調べても、同じ読みは 1 度しか調べない。
    var rounds = 0
    while session.needsTypoCorrection, rounds < 1000 {
        session.updateTypoCorrection(leftContext: "", limit: 2)
        rounds += 1
    }
    #expect(rounds > 1)
    #expect(session.markedText == "【きょうもいいてんき】")
    #expect(Set(converter.checked).count == converter.checked.count)
    // 続きを打っても、直したところは戻らない。
    converter.checked = []
    type("desu")
    #expect(session.markedText == "【きょうもいいてんきです】")
    #expect(converter.checked.isEmpty)
    _ = session.handle(.controlSpace)
    #expect(session.selectedText == "【きょうもいいてんきです】")
}

@Test func typoCorrectionBecomesOverdue() {
    var session = InputSession(converter: PlausibilityConverter())
    func type(_ input: String) {
        for character in input { _ = session.handle(.character(character)) }
        session.updateLiveConversion(leftContext: "")
    }
    type("kyoumoiitenki")
    #expect(!session.isTypoCorrectionOverdue)
    type("desu")
    #expect(session.isTypoCorrectionOverdue)
    session.updateTypoCorrection(leftContext: "")
    #expect(!session.isTypoCorrectionOverdue)
    // 調べ終えた部分は数えない。
    type("yo")
    #expect(session.needsTypoCorrection)
    #expect(!session.isTypoCorrectionOverdue)
    session.correctsTypos = false
    #expect(!session.needsTypoCorrection)
}
