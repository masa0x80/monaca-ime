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
    ("kyouhaiitenkidesu.", "きょうはいいてんきです。"),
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

/// 対応表のキーが別のキーの接頭辞だと、長いほうを入力できなくなる。
@Test func tableKeysArePrefixFree() {
    #expect(RomajiTable.prefixes.isDisjoint(with: RomajiTable.entries.keys))
}
