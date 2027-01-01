import Testing

@testable import MonacaCore

/// 2 文字ごとに 1 文節とし、文節ごとに【】で囲む。2 番目の候補は〈〉で囲む。
private final class ClauseConverter: KanaKanjiConverting {
    var learned: [String] = []
    var contexts: [String] = []

    func candidates(for reading: String, leftContext: String) -> [ConversionCandidate] {
        contexts.append(leftContext)
        let characters = Array(reading)
        let chunks = stride(from: 0, to: characters.count, by: 2).map {
            String(characters[$0..<min($0 + 2, characters.count)])
        }
        return [("【", "】"), ("〈", "〉")].map { open, close in
            let clauses = chunks.map {
                ConversionCandidate.Clause(text: open + $0 + close, readingCount: $0.count)
            }
            return ConversionCandidate(
                text: clauses.map(\.text).joined(), readingCount: reading.count,
                firstClauseCount: clauses[0].readingCount,
                clauses: clauses.count > 1 ? clauses : [])
        }
    }

    func lastWordCount(of reading: String) -> Int { 2 }

    func learn(_ candidate: ConversionCandidate, for reading: String) {
        learned.append("\(reading)=\(candidate.text)")
    }
}

/// 「あいうえおか」を変換した状態。
private func converted(_ converter: ClauseConverter = ClauseConverter()) -> InputSession {
    var session = InputSession(converter: converter)
    for character in "aiueoka" { _ = session.handle(.character(character)) }
    _ = session.handle(.controlSpace)
    return session
}

@Test func movesBetweenClausesAndWraps() {
    var session = converted()
    // 変換した時点で、最初の文節を選んでいる。
    #expect(session.markedText == "【あい】【うえ】【おか】")
    #expect(session.selectedText == "【あい】")
    #expect(session.candidatePage?.texts == ["【あい】", "〈あい〉"])
    for (leading, selected) in [("【あい】", "【うえ】"), ("【あい】【うえ】", "【おか】"), ("", "【あい】")] {
        #expect(session.handle(.forward) == InputResponse(consumed: true))
        #expect(session.markedText == "【あい】【うえ】【おか】")
        #expect(session.leadingText == leading)
        #expect(session.selectedText == selected)
    }
    _ = session.handle(.backward)
    #expect(session.selectedText == "【おか】")
}

@Test func singleClauseDoesNotMove() {
    var session = InputSession(converter: ClauseConverter())
    for character in "ai" { _ = session.handle(.character(character)) }
    _ = session.handle(.controlSpace)
    _ = session.handle(.down)
    _ = session.handle(.forward)
    #expect(session.selectedText == "〈あい〉")
    #expect(session.candidatePage?.selectedRow == 1)
}

@Test func commitsAndLearnsEveryChosenSegment() {
    let converter = ClauseConverter()
    var session = converted(converter)
    _ = session.handle(.forward) { "左" }
    #expect(converter.contexts.last == "左【あい】")
    _ = session.handle(.down)
    _ = session.handle(.forward)
    // 移っても、選んだ候補は残る。
    #expect(session.markedText == "【あい】〈うえ〉【おか】")
    _ = session.handle(.backward)
    #expect(session.selectedText == "〈うえ〉")
    #expect(converter.learned.isEmpty)
    #expect(
        session.handle(.controlEnter)
            == InputResponse(consumed: true, commit: "【あい】〈うえ〉【おか】"))
    #expect(!session.isComposing)
    #expect(converter.learned == ["あい=【あい】", "うえ=〈うえ〉", "おか=【おか】"])
}

@Test func backspaceEditsOnlySelectedSegment() {
    var session = converted()
    _ = session.handle(.forward)
    _ = session.handle(.backspace)
    #expect(session.markedText == "【あい】うえ【おか】")
    #expect(session.textBeforeCursor == "【あい】うえ")
    #expect(session.leadingText == "【あい】")
    #expect(session.activeText == "うえ")
    #expect(session.candidatePage == nil)
    _ = session.handle(.backspace)
    _ = session.handle(.backspace)
    #expect(session.markedText == "【あい】【おか】")
    #expect(session.textBeforeCursor == "【あい】")
    // 打ち直した文字は、ライブ変換も普通の変換もできる。
    for character in "kiku" { _ = session.handle(.character(character)) }
    #expect(session.markedText == "【あい】きく【おか】")
    session.updateLiveConversion(leftContext: "")
    #expect(session.markedText == "【あい】【きく】【おか】")
    _ = session.handle(.controlSpace)
    _ = session.handle(.down)
    #expect(session.markedText == "【あい】〈きく〉【おか】")
    #expect(session.handle(.controlEnter).commit == "【あい】〈きく〉【おか】")
    #expect(!session.isComposing)
}

@Test func enterWhileEditingCommitsAsShown() {
    var session = converted()
    _ = session.handle(.forward)
    _ = session.handle(.backspace)
    #expect(session.handle(.enter).commit == "【あい】うえ【おか】")
    #expect(!session.isComposing)
}

@Test func backspaceContinuesIntoPreviousSegment() {
    var session = converted()
    _ = session.handle(.forward)
    for _ in 0..<4 { _ = session.handle(.backspace) }
    #expect(session.markedText == "あい【おか】")
    for _ in 0..<2 { _ = session.handle(.backspace) }
    #expect(session.markedText == "【おか】")
    // 先頭まで消したら、それ以上は何も起きない。
    #expect(session.handle(.backspace) == InputResponse(consumed: true))
    #expect(session.markedText == "【おか】")
    _ = session.handle(.controlSpace)
    #expect(session.selectedText == "【おか】")
}

@Test func spaceLeavesEmptiedSegment() {
    var session = converted()
    _ = session.handle(.forward)
    for _ in 0..<3 { _ = session.handle(.backspace) }
    // 空の範囲では、カーソルを動かすキーは何もしない。
    for key in [InputKey.forward, .backward, .moveToStart, .moveToEnd] {
        #expect(session.handle(key) == InputResponse(consumed: true))
        #expect(session.markedText == "【あい】【おか】")
    }
    _ = session.handle(.character("u"))
    session.updateLiveConversion(leftContext: "")
    _ = session.handle(.backspace)
    _ = session.handle(.controlSpace)
    #expect(session.markedText == "【あい】【おか】")
    #expect(session.selectedText == "【おか】")
}

@Test func deletingEverythingEndsComposition() {
    var session = InputSession(converter: ClauseConverter())
    for character in "aiue" { _ = session.handle(.character(character)) }
    _ = session.handle(.controlSpace)
    _ = session.handle(.backward)
    for _ in 0..<6 { _ = session.handle(.backspace) }
    #expect(!session.isComposing)
    #expect(session.markedText.isEmpty)
}

@Test func escapeRestoresWholeReading() {
    var session = converted()
    _ = session.handle(.forward)
    _ = session.handle(.escape)
    #expect(session.markedText == "あいうえおか")
    session = converted()
    _ = session.handle(.forward)
    _ = session.handle(.backspace)
    _ = session.handle(.escape)
    #expect(session.markedText == "あいうえおか")
    _ = session.handle(.escape)
    #expect(!session.isComposing)
}

@Test func resizesMiddleSegment() {
    var session = converted()
    _ = session.handle(.forward)
    _ = session.handle(.expand)
    #expect(session.markedText == "【あい】【うえ】【お】か")
    #expect(session.selectedText == "【うえ】【お】")
    _ = session.handle(.shrink)
    _ = session.handle(.shrink)
    #expect(session.markedText == "【あい】【う】えおか")
    #expect(session.activeText == "【う】")
    // まだ変換していない部分に移ると、変換する。
    _ = session.handle(.forward)
    #expect(session.markedText == "【あい】【う】【えお】【か】")
    #expect(session.leadingText == "【あい】【う】")
}

@Test func controlEnterCommitsEverything() {
    let converter = ClauseConverter()
    var session = converted(converter)
    _ = session.handle(.forward)
    _ = session.handle(.shrink)
    #expect(session.markedText == "【あい】【う】え【おか】")
    // 変換していない「え」が残っていても、続きを変換せずに確定する。
    #expect(
        session.handle(.controlEnter)
            == InputResponse(consumed: true, commit: "【あい】【う】え【おか】"))
    #expect(!session.isComposing)
    #expect(converter.learned == ["あい=【あい】", "う=【う】"])

    // 入力中も、キーをアプリに渡さずに確定する。
    _ = session.handle(.character("a"))
    #expect(session.handle(.controlEnter) == InputResponse(consumed: true, commit: "あ"))
}

@Test func enterCommitsUpToSelectedSegment() {
    let converter = ClauseConverter()
    var session = converted(converter)
    _ = session.handle(.forward) { "左" }
    _ = session.handle(.down)
    #expect(session.handle(.enter) { "左" }.commit == "【あい】〈うえ〉")
    // 変換済みの範囲に移っても、表示は変わらない。
    #expect(session.selectedText == "【おか】")
    #expect(session.markedText == "【おか】")
    #expect(converter.contexts.last == "左【あい】〈うえ〉")
    #expect(converter.learned == ["あい=【あい】", "うえ=〈うえ〉"])
    // 最後の範囲では、すべて確定する。
    #expect(session.handle(.enter).commit == "【おか】")
    #expect(!session.isComposing)

    // 変換した直後は、最初の文節から順に確定する。
    session = converted()
    for text in ["【あい】", "【うえ】", "【おか】"] {
        #expect(session.handle(.enter).commit == text)
    }
    #expect(!session.isComposing)
}

@Test func enterConvertsRemainingReading() {
    var session = converted()
    _ = session.handle(.forward)
    _ = session.handle(.shrink)
    #expect(session.handle(.enter).commit == "【あい】【う】")
    #expect(session.selectedText == "【え】")
    #expect(session.markedText == "【え】【おか】")
    #expect(session.handle(.enter).commit == "【え】")
    #expect(session.handle(.enter).commit == "【おか】")
    #expect(!session.isComposing)
}

@Test func directConversionStaysAfterMoving() {
    var session = converted()
    _ = session.handle(.forward)
    _ = session.handle(.convert(.fullwidthAlphanumeric))
    #expect(session.markedText == "【あい】ｕｅ【おか】")
    _ = session.handle(.forward)
    _ = session.handle(.backward)
    #expect(session.selectedText == "ｕｅ")
    #expect(session.candidatePage == nil)
}

@Test func movesCursorWithinEditedSegment() {
    var session = converted()
    _ = session.handle(.forward)
    _ = session.handle(.backspace)
    #expect(session.handle(.moveToStart) == InputResponse(consumed: true))
    #expect(session.markedText == "【あい】うえ【おか】")
    #expect(session.textBeforeCursor == "【あい】")
    // 先頭では消すものがない。前の範囲も変わらない。
    #expect(session.handle(.backspace) == InputResponse(consumed: true))
    #expect(session.markedText == "【あい】うえ【おか】")
    for character in "kik" { _ = session.handle(.character(character)) }
    #expect(session.markedText == "【あい】きkうえ【おか】")
    #expect(session.textBeforeCursor == "【あい】きk")
    _ = session.handle(.backspace)
    _ = session.handle(.moveToEnd)
    #expect(session.textBeforeCursor == "【あい】きうえ")
    _ = session.handle(.backspace)
    #expect(session.markedText == "【あい】きう【おか】")
    _ = session.handle(.moveToStart)
    _ = session.handle(.controlSpace)
    #expect(session.selectedText == "【きう】")
    #expect(session.handle(.controlEnter).commit == "【あい】【きう】【おか】")
}

@Test func movingToStartStopsLiveConversion() {
    var session = InputSession(converter: ClauseConverter())
    for character in "ain" { _ = session.handle(.character(character)) }
    session.updateLiveConversion(leftContext: "")
    #expect(session.markedText == "【あい】n")
    // 末尾にいるので、何も変わらない。
    _ = session.handle(.moveToEnd)
    #expect(session.markedText == "【あい】n")
    _ = session.handle(.moveToStart)
    #expect(session.markedText == "あいん")
    #expect(session.textBeforeCursor.isEmpty)
    for character in "ka" { _ = session.handle(.character(character)) }
    #expect(!session.needsLiveConversion)
    _ = session.handle(.convert(.fullwidthAlphanumeric))
    #expect(session.markedText == "ｋａａｉｎ")
    _ = session.handle(.backspace)
    #expect(session.handle(.enter).commit == "かあいん")
}

@Test(arguments: [InputKey.moveToStart, .moveToEnd])
func cursorKeysCommitWhileSelecting(key: InputKey) {
    var session = converted()
    #expect(session.handle(key) == InputResponse(consumed: false, commit: "【あい】【うえ】【おか】"))
    #expect(!session.isComposing)
}

@Test func deletesForwardAndByWord() {
    var session = converted()
    _ = session.handle(.escape)
    // 末尾では、後ろに消すものがない。
    _ = session.handle(.deleteForward)
    #expect(session.markedText == "あいうえおか")
    _ = session.handle(.character("k"))
    _ = session.handle(.deleteWord)
    #expect(session.markedText == "あいうえおか")
    _ = session.handle(.deleteWord)
    #expect(session.markedText == "あいうえ")
    _ = session.handle(.moveToStart)
    _ = session.handle(.deleteWord)
    #expect(session.markedText == "あいうえ")
    _ = session.handle(.deleteForward)
    #expect(session.markedText == "いうえ")
    #expect(session.textBeforeCursor.isEmpty)
    for _ in 0..<3 { _ = session.handle(.deleteForward) }
    #expect(!session.isComposing)
}

@Test func deletingWordKeepsOtherSegments() {
    var session = converted()
    _ = session.handle(.forward)
    _ = session.handle(.backspace)
    _ = session.handle(.deleteWord)
    #expect(session.markedText == "【あい】【おか】")
    #expect(session.textBeforeCursor == "【あい】")
}

@Test(arguments: [InputKey.deleteForward, .deleteWord])
func deletionKeysDoNothingWhileSelecting(key: InputKey) {
    var session = converted()
    #expect(session.handle(key) == InputResponse(consumed: true))
    #expect(session.markedText == "【あい】【うえ】【おか】")
    #expect(session.selectedText == "【あい】")
}

@Test func deletingWordReturnsToPreviousLiveResult() {
    var session = InputSession(converter: ClauseConverter())
    for character in "aiue" {
        _ = session.handle(.character(character))
        session.updateLiveConversion(leftContext: "")
    }
    #expect(session.markedText == "【あい】【うえ】")
    _ = session.handle(.deleteWord)
    #expect(session.markedText == "【あい】")
}

@Test func movesCursorByCharacterWhileEditing() {
    var session = converted()
    _ = session.handle(.forward)
    _ = session.handle(.backspace)
    _ = session.handle(.backward)
    #expect(session.markedText == "【あい】うえ【おか】")
    #expect(session.textBeforeCursor == "【あい】う")
    for character in "ka" { _ = session.handle(.character(character)) }
    #expect(session.markedText == "【あい】うかえ【おか】")
    // 端で止まり、隣の範囲には移らない。
    for _ in 0..<5 { _ = session.handle(.backward) }
    #expect(session.textBeforeCursor == "【あい】")
    _ = session.handle(.forward)
    _ = session.handle(.deleteForward)
    #expect(session.markedText == "【あい】うえ【おか】")
    _ = session.handle(.backspace)
    #expect(session.markedText == "【あい】え【おか】")
    _ = session.handle(.forward)
    #expect(session.textBeforeCursor == "【あい】え")
    // 末尾まで動かしたあとは、変換してから次の範囲に移る。
    _ = session.handle(.forward)
    #expect(session.selectedText == "【え】")
    _ = session.handle(.forward)
    #expect(session.selectedText == "【おか】")
}

@Test func movingBackwardStopsLiveConversion() {
    var session = InputSession(converter: ClauseConverter())
    for character in "ai" { _ = session.handle(.character(character)) }
    session.updateLiveConversion(leftContext: "")
    #expect(session.markedText == "【あい】")
    _ = session.handle(.backward)
    #expect(session.markedText == "あい")
    #expect(session.textBeforeCursor == "あ")
}

@Test func movingCursorKeepsOriginalKeys() {
    var session = InputSession(converter: ClauseConverter())
    for character in "kyan" { _ = session.handle(.character(character)) }
    for _ in 0..<2 { _ = session.handle(.backward) }
    #expect(session.textBeforeCursor == "き")
    _ = session.handle(.moveToEnd)
    _ = session.handle(.convert(.halfwidth))
    #expect(session.markedText == "kyan")
}

@Test func showsEditedReadingOnlyWhenCursorIsInside() {
    var session = InputSession(converter: ClauseConverter())
    for character in "aiu" { _ = session.handle(.character(character)) }
    #expect(session.editedReading == nil)
    _ = session.handle(.backward)
    #expect(session.editedReading == EditedReading(beforeCursor: "あい", afterCursor: "う"))
    _ = session.handle(.character("k"))
    #expect(session.editedReading == EditedReading(beforeCursor: "あいk", afterCursor: "う"))
    _ = session.handle(.moveToEnd)
    #expect(session.editedReading == nil)

    // 後ろに別の範囲があれば、読みの末尾でも途中になる。
    session = converted()
    _ = session.handle(.forward)
    #expect(session.editedReading == nil)
    _ = session.handle(.backspace)
    #expect(session.editedReading == EditedReading(beforeCursor: "うえ", afterCursor: ""))
    _ = session.handle(.enter)
    #expect(session.editedReading == nil)
}
