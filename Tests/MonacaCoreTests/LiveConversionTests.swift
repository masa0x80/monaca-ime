import Testing

@testable import MonacaCore

/// 読みを【】で囲んで返す。
private final class RecordingConverter: KanaKanjiConverting {
    var contexts: [String] = []
    var learned: [String] = []

    func candidates(for reading: String, leftContext: String) -> [ConversionCandidate] {
        contexts.append(leftContext)
        return [
            ConversionCandidate(text: "部分", readingCount: 1),
            ConversionCandidate(text: "【\(reading)】", readingCount: reading.count),
        ]
    }

    func learn(_ candidate: ConversionCandidate, for reading: String) { learned.append(candidate.text) }
}

/// 1 文字打つごとに、ライブ変換が追いついた状態にする。
private func type(_ input: String, into session: inout InputSession) {
    for character in input {
        _ = session.handle(.character(character))
        session.updateLiveConversion(leftContext: "")
    }
}

@Test func convertsWhileTyping() {
    var session = InputSession(converter: RecordingConverter())
    type("ka", into: &session)
    #expect(session.markedText == "か")
    type("na", into: &session)
    #expect(session.markedText == "【かな】")
    #expect(session.selectedText == nil)
    #expect(session.candidatePage == nil)
    // 変換が追いつくまでは、続きをかなやローマ字のまま見せる。
    _ = session.handle(.character("k"))
    #expect(session.markedText == "【かな】k")
    #expect(!session.needsLiveConversion)
    _ = session.handle(.character("a"))
    #expect(session.markedText == "【かな】か")
    #expect(session.needsLiveConversion)
    session.updateLiveConversion(leftContext: "")
    #expect(session.markedText == "【かなか】")
}

@Test func retypesAfterLeftoverRomaji() {
    var session = InputSession(converter: RecordingConverter())
    session.correctsTypos = false
    type("kyouhakmi", into: &session)
    #expect(session.markedText == "【きょうはkみ】")
    _ = session.handle(.backspace)
    #expect(session.markedText == "【きょうは】k")
    type("a", into: &session)
    #expect(session.markedText == "【きょうはか】")
}

@Test func commitsLiveConversionAsShown() {
    let converter = RecordingConverter()
    var session = InputSession(converter: converter)
    type("kanan", into: &session)
    #expect(session.handle(.enter) == InputResponse(consumed: true, commit: "【かな】ん"))
    #expect(!session.isComposing)
    // 候補を選んだわけではないので、学習しない。
    #expect(converter.learned.isEmpty)
    type("kana", into: &session)
    #expect(session.commit() == "【かな】")
    type("kana", into: &session)
    #expect(session.handle(.shortcut) == InputResponse(consumed: false, commit: "【かな】"))
}

@Test func backspaceReturnsToPreviousLiveResult() {
    let converter = RecordingConverter()
    var session = InputSession(converter: converter)
    type("kanada", into: &session)
    let count = converter.contexts.count
    _ = session.handle(.backspace)
    #expect(session.markedText == "【かな】")
    #expect(!session.needsLiveConversion)
    #expect(converter.contexts.count == count)
    _ = session.handle(.backspace)
    #expect(session.markedText == "か")
    _ = session.handle(.backspace)
    #expect(!session.isComposing)
}

@Test func escapeSuspendsLiveConversionUntilCommit() {
    var session = InputSession(converter: RecordingConverter())
    type("kana", into: &session)
    #expect(session.handle(.escape) == InputResponse(consumed: true))
    #expect(session.markedText == "かな")
    type("ka", into: &session)
    #expect(session.markedText == "かなか")
    #expect(session.handle(.enter) == InputResponse(consumed: true, commit: "かなか"))
    type("kana", into: &session)
    #expect(session.markedText == "【かな】")
    _ = session.handle(.escape)
    _ = session.handle(.escape)
    #expect(!session.isComposing)
}

@Test(arguments: [InputKey.escape, .backspace])
func returningFromSelectionShowsReading(key: InputKey) {
    var session = InputSession(converter: RecordingConverter())
    type("kana", into: &session)
    _ = session.handle(.controlSpace)
    #expect(session.candidatePage?.texts == ["部分", "【かな】"])
    #expect(!session.needsLiveConversion)
    _ = session.handle(key)
    #expect(session.markedText == "かな")
    #expect(!session.needsLiveConversion)
}

@Test func directConversionUsesWholeReading() {
    var session = InputSession(converter: RecordingConverter())
    type("kana", into: &session)
    _ = session.handle(.convert(.halfwidth))
    #expect(session.markedText == "kana")
    _ = session.handle(.convert(.katakana))
    #expect(session.handle(.enter) == InputResponse(consumed: true, commit: "カナ"))
}

@Test func typingAfterSelectionStartsNewLiveConversion() {
    let converter = RecordingConverter()
    var session = InputSession(converter: converter)
    type("kana", into: &session)
    _ = session.handle(.controlSpace)
    #expect(session.handle(.character("t")).commit == "部分な")
    type("ora", into: &session)
    #expect(session.markedText == "【とら】")
}
