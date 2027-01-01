import Foundation
import Testing

@testable import MonacaConversion

@Test func parsesEntries() {
    let text = "\u{FEFF}# 説明\r\nもなか\tMonaca\r\n\nカタカナ\t片仮名\t名詞\tコメント\n読みだけ\n\t単語だけ\nやま\t \n"
    #expect(
        UserDictionary.parse(text) == [
            .init(reading: "もなか", word: "Monaca"),
            .init(reading: "かたかな", word: "片仮名"),
        ])
}

@Test func keepsLongVowelMarksInReadings() {
    let text = "コントロール\t⌃\nらーめん\t拉麺\nー\t長音\n"
    #expect(
        UserDictionary.parse(text) == [
            .init(reading: "こんとろーる", word: "⌃"),
            .init(reading: "らーめん", word: "拉麺"),
            .init(reading: "ー", word: "長音"),
        ])
}

@Test func templateHasNoEntries() {
    #expect(UserDictionary.parse(UserDictionary.template).isEmpty)
    #expect(UserDictionary.template.contains("# もなか\tMonaca\n"))
}

@Test func reloadsThroughSymbolicLink() throws {
    let directory = FileManager.default.temporaryDirectory
        .appending(path: "monaca-userdict-\(UUID().uuidString)", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let target = directory.appending(path: "target.tsv")
    let link = directory.appending(path: "dictionary.tsv")
    try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)

    var dictionary = UserDictionary(fileURL: link)
    _ = dictionary.reloadIfChanged()
    #expect(dictionary.entries.isEmpty)
    try Data("もなか\tMonaca\nもなか\t最中\n".utf8).write(to: target)
    var reloaded = dictionary.reloadIfChanged()
    #expect(reloaded)
    #expect(dictionary.entries.map(\.word) == ["Monaca", "最中"])
    reloaded = dictionary.reloadIfChanged()
    #expect(!reloaded)
    try FileManager.default.removeItem(at: target)
    reloaded = dictionary.reloadIfChanged()
    #expect(reloaded)
    #expect(dictionary.entries.isEmpty)
}
