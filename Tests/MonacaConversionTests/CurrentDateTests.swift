import Foundation
import Testing

@testable import MonacaConversion

private let tokyo = TimeZone(identifier: "Asia/Tokyo")!

private func texts(_ reading: String, _ date: String) throws -> [String] {
    CurrentDate.texts(
        for: reading, at: try Date(date, strategy: .iso8601), timeZone: tokyo)
}

@Test func formatsDate() throws {
    let now = "2026-12-31T23:59:59+09:00"
    #expect(try texts("きょう", now) == texts("ひづけ", now))
    #expect(try texts("あした", now) == texts("ひづけ", "2027-01-01T00:00:00+09:00"))
    #expect(
        try texts("ひづけ", "2027-01-05T09:04:03+09:00") == [
            "2027/01/05", "2027-01-05", "2027年1月5日", "2027年1月5日(火)", "1月5日", "1月5日(火)", "1/5",
            "20270105", "令和9年1月5日",
        ])
    // 週の年ではなく、暦の年を使う。
    #expect(try texts("ひづけ", "2027-01-01T00:00:00+09:00").first == "2027/01/01")
    #expect(try texts("ひづけ", "2026-12-31T23:59:59+09:00").first == "2026/12/31")
}

@Test(arguments: ["じかん", "じこく", "いま"])
func formatsTime(reading: String) throws {
    #expect(
        try texts(reading, "2027-01-05T21:04:03+09:00") == [
            "21:04", "21:04:03", "21時4分", "午後9時4分", "2027/01/05 21:04", "2027-01-05 21:04",
            "2027年1月5日 21時4分", "2027-01-05T21:04:03+09:00",
        ])
}

@Test func ignoresOtherReadings() throws {
    #expect(try texts("ひづけを", "2027-01-05T21:04:03+09:00").isEmpty)
}
