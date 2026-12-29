import Foundation
import MonacaCore
import Testing

@testable import MonacaConversion

/// SwiftPM が取得した辞書をそのまま使う。
private let dictionaryURL = URL(filePath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .appending(
        path: ".build/checkouts/AzooKeyKanaKanjiConverter/Sources/"
            + "KanaKanjiConverterModuleWithDefaultDictionary/azooKey_dictionary_storage/Dictionary")

@Test(arguments: [
    ("がっこう", "学校"),
    ("にほんご", "日本語"),
    ("きょうはいいてんきです", "今日はいい天気です"),
])
func offersExpectedCandidateNearTop(reading: String, expected: String) throws {
    let converter = try #require(AzooKeyConverter(dictionaryURL: dictionaryURL))
    // 1 位かどうかはエンジンの精度の問題なので、上位に出ることだけを確かめる。
    let top = converter.candidates(for: reading, leftContext: "").prefix(3)
    #expect(top.contains(ConversionCandidate(text: expected, readingCount: reading.count)))
}

@Test func offersPartialCandidates() throws {
    let converter = try #require(AzooKeyConverter(dictionaryURL: dictionaryURL))
    let candidates = converter.candidates(for: "きょうはいいてんきです", leftContext: "")
    #expect(candidates.contains { $0.text == "今日" && $0.readingCount == 3 })
}

@Test func missingDictionaryFails() {
    #expect(AzooKeyConverter(dictionaryURL: URL(filePath: "/nonexistent")) == nil)
}
