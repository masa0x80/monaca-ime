import Testing

@testable import MonacaCore

private func compose(_ input: String) -> RomajiComposer {
    var composer = RomajiComposer()
    for character in input { composer.append(character) }
    return composer
}

@Test(arguments: [
    ("aiueo", "あいうえお"),
    ("monaka", "もなか"),
    ("kyoumoiitenki.", "きょうもいいてんき。"),
    ("gakkou", "がっこう"),
    ("matcha", "まっちゃ"),
    ("shinbun", "しんぶん"),
    ("honnya", "ほんや"),
    ("hon'ya", "ほんや"),
    ("honya", "ほにゃ"),
    ("konnnichiha", "こんにちは"),
    ("ko-hi-", "こーひー"),
    ("thi-", "てぃー"),
    ("xtu", "っ"),
    ("[zh]", "「←」"),
    ("hon1", "ほん1"),
    ("(hon)", "（ほん）"),
    ("k@", "k＠"),
    ("'n'", "’ん"),
    ("k1", "k1"),
])
func convertsRomaji(input: String, expected: String) {
    #expect(compose(input).committedText == expected)
}

@Test func keepsUnfinishedRomajiVisible() {
    #expect(compose("kak").displayText == "かk")
    #expect(compose("hon").displayText == "ほn")
    #expect(compose("hon").committedText == "ほん")
}

@Test func deletesPendingRomajiBeforeKana() {
    var composer = compose("kaky")
    composer.deleteBackward()
    #expect(composer.displayText == "かk")
    composer.deleteBackward()
    #expect(composer.displayText == "か")
    composer.deleteBackward()
    #expect(composer.isEmpty)
    composer.deleteBackward()
    #expect(composer.isEmpty)
}

@Test func resumesLeftoverRomajiAfterDeleting() {
    // 2 打鍵目が違っていても、消して打ち直せばかなになる。
    for (input, deletions, next, expected) in [
        ("kyouhakmi", 1, "a", "きょうはか"), ("kyouhakm", 1, "a", "きょうはか"),
        ("kymi", 1, "a", "きゃ"), ("kyouhakmi", 2, "ka", "きょうはか"),
    ] {
        var composer = compose(input)
        for _ in 0..<deletions { composer.deleteBackward() }
        for character in next { composer.append(character) }
        #expect(composer.displayText == expected)
    }
}

@Test func resumesLeftoverRomajiAtCursor() {
    var composer = compose("kyouhakmi")
    composer.moveCursor(by: -1)
    #expect(composer.displayText == "きょうはkみ")
    composer.moveCursor(by: -1)
    #expect(composer.textBeforeCursor == "きょうは")
    #expect(composer.textAfterCursor == "kみ")
    composer.moveCursor(by: 1)
    composer.append("a")
    #expect(composer.textBeforeCursor == "きょうはか")
    #expect(composer.textAfterCursor == "み")
}

/// 記号が 1 つでも抜けると、半角のままアプリに渡ってしまう。
@Test func startsCompositionWithEverySymbol() {
    let symbols = (0x21...0x7E).map { Character(Unicode.Scalar($0)) }
        .filter { !$0.isLetter && !$0.isNumber } + ["¥"]
    #expect(symbols.count == 33)
    for symbol in symbols {
        let kana = compose(String(symbol)).committedText
        #expect(kana.count == 1 && kana != String(symbol), "\(symbol)")
    }
}

/// 対応表のキーが別のキーの接頭辞だと、長いほうを入力できなくなる。
@Test func tableKeysArePrefixFree() {
    #expect(RomajiTable.prefixes.isDisjoint(with: RomajiTable.entries.keys))
}
