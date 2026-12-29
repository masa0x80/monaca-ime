import Testing

@testable import MonacaConversion

@Test(arguments: [
    ("渡しは学生です", "わたしはがくせいです", [4, 6], ["渡しは", "学生です"]),
    ("今日はいい天気です", "きょうはいいてんきです", [4, 2, 5], ["今日は", "いい", "天気です"]),
    // かなの手がかりがない切れ目は使わない。
    ("東京都庁", "とうきょうとちょう", [6, 3], ["東京都庁"]),
    ("学校", "がっこう", [4], ["学校"]),
])
func splitsTextAlongReading(text: String, reading: String, counts: [Int], expected: [String]) {
    let clauses = ReadingAlignment(text: text, reading: reading).clauses(readingCounts: counts)
    #expect(clauses.map(\.text) == expected)
    #expect(clauses.map(\.readingCount).reduce(0, +) == reading.count)
}
