import Testing

@testable import MonacaCore

/// 「きょう」で始まる 2 つの言葉を予測する。
private final class PredictingConverter: KanaKanjiConverting {
    static let all = [
        Prediction(text: "今日も", reading: "きょうも"),
        Prediction(text: "今日もいい天気", reading: "きょうもいいてんき"),
    ]
    var requests: [String] = []
    var learned: [Prediction] = []

    func candidates(for reading: String, leftContext: String) -> [ConversionCandidate] {
        [ConversionCandidate(text: "【\(reading)】", readingCount: reading.count)]
    }
    func predictions(for reading: String) -> [Prediction] {
        requests.append(reading)
        return Self.all.filter { $0.reading.hasPrefix(reading) && $0.reading != reading }
    }
    func learn(_ prediction: Prediction) { learned.append(prediction) }
}

private func type(_ input: String, into session: inout InputSession) {
    for character in input {
        _ = session.handle(.character(character))
        session.updateLiveConversion(leftContext: "")
        session.updatePredictions()
    }
}

private func session(
    typing input: String, converter: PredictingConverter = PredictingConverter()
) -> InputSession {
    var session = InputSession(converter: converter)
    type(input, into: &session)
    return session
}

@Test func showsPredictionsWithoutChangingInput() {
    let converter = PredictingConverter()
    var session = session(typing: "kyou", converter: converter)
    // 1 文字では求めない。「きょ」は 2 文字。
    #expect(converter.requests == ["きょ", "きょう"])
    #expect(
        session.candidatePage
            == CandidatePage(
                texts: ["今日も", "今日もいい天気"], selectedRow: nil, pageNumber: 1, pageCount: 1))
    #expect(session.markedText == "【きょう】")
    #expect(session.selectedText == nil)
    // 選択キーと同じ文字も、入力として扱う。
    type("d", into: &session)
    #expect(session.markedText == "【きょう】d")
    #expect(session.handle(.enter).commit == "【きょう】d")
    #expect(session.candidatePage == nil)
    #expect(converter.learned.isEmpty)
}

@Test func narrowsPredictionsUntilUpdated() {
    var session = session(typing: "kyou")
    for character in "mo" { _ = session.handle(.character(character)) }
    #expect(session.candidatePage?.texts == ["今日もいい天気"])
    #expect(session.needsPredictions)
    for character in "ka" { _ = session.handle(.character(character)) }
    #expect(session.candidatePage == nil)
}

@Test(arguments: [InputKey.tab, .down])
func choosesPrediction(key: InputKey) {
    let converter = PredictingConverter()
    var session = session(typing: "kyou", converter: converter)
    #expect(session.handle(key) == InputResponse(consumed: true))
    #expect(session.markedText == "今日も")
    #expect(session.selectedText == "今日も")
    #expect(session.textBeforeCursor == "今日も")
    #expect(session.candidatePage?.selectedRow == 0)
    #expect(!session.needsPredictions && !session.needsLiveConversion)
    _ = session.handle(.tab)
    #expect(session.markedText == "今日もいい天気")
    _ = session.handle(.controlSpace)
    #expect(session.markedText == "今日も")
    _ = session.handle(.controlSpace)
    #expect(session.handle(.enter) == InputResponse(consumed: true, commit: "今日もいい天気"))
    #expect(converter.learned == [PredictingConverter.all[1]])
    #expect(!session.isComposing && session.candidatePage == nil)
}

@Test func choosesPredictionByKey() {
    var session = session(typing: "kyou")
    _ = session.handle(.tab)
    // 3 番目の候補はない。
    #expect(session.handle(.character("d")) == InputResponse(consumed: true))
    #expect(session.markedText == "今日も")
    #expect(session.handle(.character("j")).commit == "今日もいい天気")
    #expect(!session.isComposing)
}

@Test func choosesPredictionRightAfterTyping() {
    var session = InputSession(converter: PredictingConverter())
    // 打鍵の合間の更新を待たずに押す。
    for character in "kyoumo" { _ = session.handle(.character(character)) }
    _ = session.handle(.tab)
    #expect(session.markedText == "今日もいい天気")
}

@Test(arguments: [InputKey.backspace, .escape])
func returnsToTypingFromPrediction(key: InputKey) {
    var session = session(typing: "kyou")
    _ = session.handle(.tab)
    _ = session.handle(key)
    #expect(session.markedText == "【きょう】")
    #expect(session.candidatePage?.selectedRow == nil)
    type("mo", into: &session)
    #expect(session.markedText == "【きょうも】")
}

@Test func typingCommitsPrediction() {
    let converter = PredictingConverter()
    var session = session(typing: "kyou", converter: converter)
    _ = session.handle(.tab)
    #expect(session.handle(.character("n")) == InputResponse(consumed: true, commit: "今日も"))
    #expect(session.markedText == "n")
    #expect(converter.learned.count == 1)
    type("a", into: &session)
    #expect(session.markedText == "な")
}

@Test func shortcutAndFocusChangeCommitPrediction() {
    let converter = PredictingConverter()
    var session = session(typing: "kyou", converter: converter)
    _ = session.handle(.tab)
    #expect(session.handle(.shortcut) == InputResponse(consumed: false, commit: "今日も"))
    type("kyou", into: &session)
    _ = session.handle(.tab)
    #expect(session.commit() == "今日も")
    // 選び終えたとは限らないので、覚えない。
    #expect(converter.learned.count == 1)
}

@Test func predictsOnlyAtEndOfInput() {
    var session = session(typing: "kyou")
    _ = session.handle(.backward)
    #expect(session.candidatePage == nil)
    #expect(!session.needsPredictions)
    _ = session.handle(.tab)
    #expect(session.markedText == "きょう")
    _ = session.handle(.moveToEnd)
    #expect(session.needsPredictions)
    // 変換を始めたら、変換候補に切り替わる。
    session.updatePredictions()
    _ = session.handle(.controlSpace)
    #expect(session.candidatePage?.texts == ["【きょう】"])
}

@Test func predictionCanBeTurnedOff() {
    var session = InputSession(converter: PredictingConverter())
    session.usesPrediction = false
    type("kyou", into: &session)
    _ = session.handle(.tab)
    #expect(session.candidatePage == nil)
    #expect(session.markedText == "【きょう】")
}
