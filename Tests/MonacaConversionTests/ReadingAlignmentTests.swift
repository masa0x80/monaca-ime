import Testing

@testable import MonacaConversion

@Test(arguments: [
    ("京もいい天気", "きょうもいいてんき", [4, 5], ["京も", "いい天気"]),
    ("今日もいい天気", "きょうもいいてんき", [4, 2, 3], ["今日も", "いい", "天気"]),
    // かなの手がかりがない切れ目は使わない。
    ("東京都庁", "とうきょうとちょう", [6, 3], ["東京都庁"]),
    ("学校", "がっこう", [4], ["学校"]),
])
func splitsTextAlongReading(text: String, reading: String, counts: [Int], expected: [String]) {
    let clauses = ReadingAlignment(text: text, reading: reading).clauses(readingCounts: counts)
    #expect(clauses.map(\.text) == expected)
    #expect(clauses.map(\.readingCount).reduce(0, +) == reading.count)
}
