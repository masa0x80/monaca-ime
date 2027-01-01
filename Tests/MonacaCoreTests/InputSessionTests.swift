import Testing

@testable import MonacaCore

/// 「かな」は全体と先頭 1 文字の候補、「な」は 12 件の候補を返す。
private struct StubConverter: KanaKanjiConverting {
    func candidates(for reading: String, leftContext: String) -> [ConversionCandidate] {
        switch reading {
        case "かな":
            [("仮名", 2), ("カナ", 2), ("蚊", 1), ("仮名", 2)].map {
                ConversionCandidate(text: $0.0, readingCount: $0.1)
            }
        case "な": (1...12).map { ConversionCandidate(text: "名\($0)", readingCount: 1) }
        default: []
        }
    }
}

private func session(typing input: String) -> InputSession {
    var session = InputSession(converter: StubConverter())
    for character in input { _ = session.handle(.character(character)) }
    return session
}

@Test(arguments: [
    InputKey.enter, .controlEnter, .backspace, .escape, .shortcut, .expand, .shrink,
    .forward, .backward, .moveToStart, .moveToEnd, .deleteForward, .deleteWord, .tab, .up, .down, .controlSpace, .other,
    .character("1"),
])
func passesKeysThroughWhenIdle(key: InputKey) {
    var session = InputSession(converter: StubConverter())
    #expect(session.handle(key) == InputResponse(consumed: false))
    #expect(!session.isComposing)
}

@Test(arguments: [(InputKey.space, "\u{3000}"), (.shiftSpace, " ")])
func insertsSpaceWhenIdle(key: InputKey, space: String) {
    var session = InputSession(converter: StubConverter())
    #expect(session.handle(key) == InputResponse(consumed: true, commit: space))
    #expect(!session.isComposing)

    // 確定した直後も、続けて入力できる。
    _ = session.handle(.character("a"))
    _ = session.handle(.enter)
    #expect(session.handle(key) == InputResponse(consumed: true, commit: space))
}

@Test func startsCompositionWithUppercase() {
    var session = session(typing: "URL")
    #expect(session.markedText == "URL")
    _ = session.handle(.convert(.fullwidthAlphanumeric))
    #expect(session.markedText == "ＵＲＬ")
    _ = session.handle(.escape)
    #expect(session.handle(.enter) == InputResponse(consumed: true, commit: "URL"))
}

@Test func shiftSpaceMovesBackOnlyWhileSelecting() {
    var session = session(typing: "na")
    // 入力中は Space と同じで、変換しない。
    #expect(session.handle(.shiftSpace) == InputResponse(consumed: true))
    #expect(session.markedText == "な ")
    _ = session.handle(.backspace)
    #expect(session.handle(.controlSpace) == InputResponse(consumed: true))
    #expect(session.selectedText == "名1")
    _ = session.handle(.controlSpace)
    #expect(session.selectedText == "名2")
    _ = session.handle(.shiftSpace)
    #expect(session.selectedText == "名1")
    _ = session.handle(.space)
    #expect(session.selectedText == "名2")
    _ = session.handle(.shiftSpace)
    #expect(session.selectedText == "名1")
    _ = session.handle(.shiftSpace)
    #expect(session.selectedText == "名12")
}

@Test func enterCommits() {
    var session = session(typing: "nihon")
    #expect(session.markedText == "にほn")
    #expect(session.handle(.enter) == InputResponse(consumed: true, commit: "にほん"))
    #expect(!session.isComposing)
}

@Test func escapeCancels() {
    var session = session(typing: "kana")
    #expect(session.handle(.escape) == InputResponse(consumed: true))
    #expect(!session.isComposing)
}

@Test func backspaceIsConsumedUntilEmpty() {
    var session = session(typing: "a")
    #expect(session.handle(.backspace) == InputResponse(consumed: true))
    #expect(!session.isComposing)
    #expect(session.handle(.backspace) == InputResponse(consumed: false))
}

@Test func shortcutCommitsAndReachesApp() {
    var session = session(typing: "kana")
    #expect(session.handle(.shortcut) == InputResponse(consumed: false, commit: "かな"))
    #expect(!session.isComposing)
}

@Test(arguments: [InputKey.up, .down, .expand, .shrink, .backward,
    .moveToStart, .moveToEnd, .deleteForward, .other])
func otherKeysKeepComposition(key: InputKey) {
    var session = session(typing: "kana")
    #expect(session.handle(key) == InputResponse(consumed: true))
    #expect(session.markedText == "かな")
}

@Test func commitWithoutCompositionReturnsNil() {
    var session = InputSession(converter: StubConverter())
    #expect(session.commit() == nil)
}

@Test func spaceConvertsAndMovesThroughCandidates() {
    var session = session(typing: "kana")
    #expect(session.handle(.controlSpace) == InputResponse(consumed: true))
    #expect(session.markedText == "仮名")
    #expect(session.candidatePage?.texts == ["仮名", "カナ", "蚊"])
    _ = session.handle(.space)
    #expect(session.markedText == "カナ")
    _ = session.handle(.up)
    _ = session.handle(.up)
    #expect(session.markedText == "蚊な")
    #expect(session.selectedText == "蚊")
    _ = session.handle(.down)
    #expect(session.markedText == "仮名")
    #expect(session.handle(.enter) == InputResponse(consumed: true, commit: "仮名"))
    #expect(!session.isComposing)
}

@Test func partialCommitConvertsRest() {
    var session = session(typing: "kana")
    _ = session.handle(.controlSpace)
    #expect(session.handle(.character("d")) == InputResponse(consumed: true, commit: "蚊"))
    #expect(session.markedText == "名1")
    #expect(session.handle(.enter) == InputResponse(consumed: true, commit: "名1"))
    #expect(!session.isComposing)
}

@Test func selectionKeyChoosesWithinPage() {
    var session = session(typing: "na")
    _ = session.handle(.controlSpace)
    _ = session.handle(.up)
    #expect(
        session.candidatePage
            == CandidatePage(texts: ["名11", "名12"], selectedRow: 1, pageNumber: 2, pageCount: 2))
    // 対応する候補がないキーでは、選択を続ける。
    #expect(session.handle(.character("d")) == InputResponse(consumed: true))
    #expect(session.handle(.character("f")) == InputResponse(consumed: true, commit: "名11"))
}

@Test func lastSelectionKeyChoosesTenthCandidate() {
    var session = session(typing: "na")
    _ = session.handle(.controlSpace)
    #expect(session.handle(.character("h")) == InputResponse(consumed: true, commit: "名10"))
}

@Test func digitCommitsSelectionAndReachesApp() {
    var session = session(typing: "kana")
    _ = session.handle(.controlSpace)
    #expect(session.handle(.character("2")) == InputResponse(consumed: false, commit: "仮名"))
}

@Test(arguments: [InputKey.escape, .backspace])
func cancellingSelectionReturnsToReading(key: InputKey) {
    var session = session(typing: "kana")
    _ = session.handle(.controlSpace)
    #expect(session.handle(key) == InputResponse(consumed: true))
    #expect(session.candidatePage == nil)
    #expect(session.markedText == "かな")
    _ = session.handle(.backspace)
    #expect(session.markedText == "か")
}

@Test func typingCommitsSelectionAndStartsNext() {
    var session = session(typing: "kana")
    _ = session.handle(.controlSpace)
    #expect(session.handle(.character("n")) == InputResponse(consumed: true, commit: "仮名"))
    #expect(session.markedText == "n")
    #expect(session.candidatePage == nil)
}

@Test func commitDuringSelectionKeepsRest() {
    var session = session(typing: "kana")
    _ = session.handle(.controlSpace)
    _ = session.handle(.up)
    #expect(session.commit() == "蚊な")
    #expect(!session.isComposing)
}

@Test func missingCandidatesFallBackToReading() {
    var session = session(typing: "hon")
    _ = session.handle(.controlSpace)
    #expect(session.handle(.enter) == InputResponse(consumed: true, commit: "ほん"))
}

private final class RecordingConverter: KanaKanjiConverting {
    var contexts: [String] = []
    var learned: [String] = []

    func candidates(for reading: String, leftContext: String) -> [ConversionCandidate] {
        contexts.append(leftContext)
        return [ConversionCandidate(text: "蚊", readingCount: 1)]
    }

    func learn(_ candidate: ConversionCandidate, for reading: String) { learned.append(candidate.text) }
}

@Test func passesLeftContextIncludingPartialCommit() {
    let converter = RecordingConverter()
    var session = InputSession(converter: converter)
    for character in "kana" { _ = session.handle(.character(character)) }
    _ = session.handle(.controlSpace) { "夏の" }
    _ = session.handle(.enter) { "夏の" }
    #expect(converter.contexts == ["夏の", "夏の蚊"])
}

@Test(arguments: [
    (InputKey.enter, ["蚊"]), (.character("f"), ["蚊"]), (.character("n"), ["蚊"]),
    (.shortcut, ["蚊"]), (.escape, []), (.down, []),
])
func learnsOnlyWhenCandidateIsChosen(key: InputKey, expected: [String]) {
    let converter = RecordingConverter()
    var session = InputSession(converter: converter)
    _ = session.handle(.character("a"))
    _ = session.handle(.controlSpace)
    _ = session.handle(key)
    #expect(converter.learned == expected)
}

@Test func doesNotLearnKanaOrForcedCommit() {
    let converter = RecordingConverter()
    var session = InputSession(converter: converter)
    _ = session.handle(.character("a"))
    _ = session.handle(.enter)
    _ = session.handle(.character("a"))
    _ = session.handle(.controlSpace)
    #expect(session.commit() == "蚊")
    #expect(converter.learned.isEmpty)
}

/// 読みを「」で囲んだ全体の候補と、先頭 1 文字だけの候補を返す。最初の文節は 3 文字。
private final class BracketConverter: KanaKanjiConverting {
    var learned: [ConversionCandidate] = []

    func candidates(for reading: String, leftContext: String) -> [ConversionCandidate] {
        [
            ConversionCandidate(
                text: "「\(reading)」", readingCount: reading.count,
                firstClauseCount: min(3, reading.count)),
            ConversionCandidate(text: String(reading.prefix(1)), readingCount: 1),
        ]
    }

    func learn(_ candidate: ConversionCandidate, for reading: String) { learned.append(candidate) }
}

@Test func resizesConversionRange() {
    let converter = BracketConverter()
    var session = InputSession(converter: converter)
    for character in "aiueo" { _ = session.handle(.character(character)) }
    _ = session.handle(.controlSpace)
    #expect(session.markedText == "「あいうえお」")
    // 全体を変換しているので、これ以上は伸びない。
    #expect(session.handle(.expand) == InputResponse(consumed: true))
    #expect(session.markedText == "「あいうえお」")
    // 最初は先頭の文節まで、次からは 1 文字ずつ。
    _ = session.handle(.shrink)
    #expect(session.markedText == "「あいう」えお")
    #expect(session.selectedText == "「あいう」")
    #expect(session.candidatePage?.texts == ["「あいう」"])
    _ = session.handle(.shrink)
    #expect(session.markedText == "「あい」うえお")
    _ = session.handle(.expand)
    _ = session.handle(.expand)
    #expect(session.markedText == "「あいうえ」お")
    // 確定すると、残りを続けて変換する。
    #expect(session.handle(.enter) == InputResponse(consumed: true, commit: "「あいうえ」"))
    #expect(converter.learned.map(\.readingCount) == [4])
    #expect(session.markedText == "「お」")
}

@Test func resizeStopsAtOneCharacterAndEscapeRestoresReading() {
    var session = InputSession(converter: BracketConverter())
    for character in "aiu" { _ = session.handle(.character(character)) }
    _ = session.handle(.controlSpace)
    for _ in 0..<5 { _ = session.handle(.shrink) }
    #expect(session.markedText == "「あ」いう")
    _ = session.handle(.escape)
    #expect(session.markedText == "あいう")
}

@Test func expandsFromPartialCandidate() {
    var session = InputSession(converter: BracketConverter())
    for character in "aiu" { _ = session.handle(.character(character)) }
    _ = session.handle(.controlSpace)
    _ = session.handle(.down)
    #expect(session.markedText == "あいう")
    #expect(session.selectedText == "あ")
    _ = session.handle(.expand)
    #expect(session.markedText == "「あい」う")
}

@Test(arguments: [
    ("make run", "まけ るn"),
    // 候補の選択キーや、「ん」になる前の「n」が続いてもよい。
    ("git diff", "ぎt ぢっf"), ("run make", "るん まけ"), ("make -j run", "まけ ーj るn"),
    ("a  b ", "あ  b "),
])
func spaceKeepsComposition(input: String, shown: String) {
    var session = InputSession(converter: BracketConverter())
    for character in input {
        let response = session.handle(character == " " ? .space : .character(character))
        #expect(response == InputResponse(consumed: true))
    }
    #expect(session.markedText == shown)
    #expect(session.candidatePage == nil)
    _ = session.handle(.convert(.halfwidth))
    #expect(session.handle(.enter) == InputResponse(consumed: true, commit: input))
    #expect(!session.isComposing)
}

@Test func convertsAndDeletesSpaceInComposition() {
    var session = InputSession(converter: BracketConverter())
    for character in "make" { _ = session.handle(.character(character)) }
    _ = session.handle(.space)
    _ = session.handle(.character("r"))
    _ = session.handle(.controlSpace)
    #expect(session.markedText == "「まけ r」")
    _ = session.handle(.escape)
    #expect(session.markedText == "まけ r")
    _ = session.handle(.backspace)
    #expect(session.markedText == "まけ ")
    _ = session.handle(.backspace)
    #expect(session.markedText == "まけ")
}

@Test func forwardAtEndStartsConversion() {
    var session = session(typing: "kana")
    // カーソルが途中にあれば、これまでどおり動かす。
    _ = session.handle(.backward)
    _ = session.handle(.forward)
    #expect(session.selectedText == nil)
    #expect(session.markedText == "かな")
    #expect(session.handle(.forward) == InputResponse(consumed: true))
    #expect(session.selectedText == "仮名")
    #expect(session.candidatePage?.texts == ["仮名", "カナ", "蚊"])
}

/// 「な」は 12 件、「かな」は全体の候補 1 件と部分的な候補を返す。
private final class WideningConverter: KanaKanjiConverting {
    var requests: [String] = []

    func candidates(for reading: String, leftContext: String) -> [ConversionCandidate] {
        reading == "な"
            ? (1...12).map { ConversionCandidate(text: "名\($0)", readingCount: 1) }
            : [
                ConversionCandidate(text: "仮名", readingCount: 2),
                ConversionCandidate(text: "蚊", readingCount: 1),
            ]
    }

    func moreCandidates(for reading: String) -> [ConversionCandidate] {
        requests.append(reading)
        return ["名1", "菜", "菜", ""].map {
            ConversionCandidate(text: $0, readingCount: reading.count)
        }
    }
}

@Test func widensCandidatesAfterFirstPage() {
    let converter = WideningConverter()
    var session = InputSession(converter: converter)
    for character in "na" { _ = session.handle(.character(character)) }
    _ = session.handle(.controlSpace)
    // 前に戻って末尾に回っただけなら、追加しない。
    _ = session.handle(.up)
    #expect(session.selectedText == "名12")
    _ = session.handle(.space)
    for _ in 1...9 { _ = session.handle(.space) }
    #expect(session.selectedText == "名10")
    #expect(converter.requests.isEmpty)
    // 重なる候補と空の候補は除いて、次のページの先頭に入れる。
    _ = session.handle(.down)
    #expect(session.candidatePage?.texts == ["菜", "名11", "名12"])
    #expect(session.selectedText == "菜")
    // 一周しても、追加は 1 度だけ。
    for _ in 1...13 { _ = session.handle(.space) }
    #expect(session.selectedText == "菜")
    #expect(converter.requests == ["な"])
}

@Test func widensOnlyResizedRange() {
    let converter = WideningConverter()
    var session = InputSession(converter: converter)
    for character in "kana" { _ = session.handle(.character(character)) }
    _ = session.handle(.controlSpace)
    _ = session.handle(.shrink)
    #expect(session.selectedText == "蚊")
    _ = session.handle(.space)
    #expect(session.selectedText == "名1")
    #expect(converter.requests == ["か"])
}
