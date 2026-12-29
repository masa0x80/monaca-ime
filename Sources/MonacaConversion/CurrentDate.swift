import Foundation

/// 「ひづけ」「きょう」「じかん」などを変換したときに出す、日付と時刻。
enum CurrentDate {
    /// 「ひづけ」「じかん」では候補ウィンドウの 1 ページ目に収まるよう、元の単語と合わせて 10 件までにする。
    /// ほかの読みでは後ろの書式が 2 ページ目に回るので、よく使うものを先に置く。
    private static let dateFormats = [
        "yyyy/MM/dd", "yyyy-MM-dd", "yyyy年M月d日", "yyyy年M月d日(E)", "M月d日", "M月d日(E)", "M/d",
        "yyyyMMdd",
    ]
    private static let timeFormats = [
        "HH:mm", "HH:mm:ss", "H時m分", "ah時m分", "yyyy/MM/dd HH:mm", "yyyy-MM-dd HH:mm",
        "yyyy年M月d日 H時m分", "yyyy-MM-dd'T'HH:mm:ssxxx",
    ]

    /// 日時より前に残す、通常の候補の数。
    ///
    /// 「京」「強」「居間」のように、日時と関係のない言葉も多い読みでは多めに残す。
    static func precedingCount(for reading: String) -> Int {
        ["きょう", "あした", "いま"].contains(reading) ? 3 : 1
    }

    /// 対象の読みでなければ空。
    static func texts(for reading: String, at date: Date, timeZone: TimeZone = .current) -> [String]
    {
        func format(
            _ pattern: String, _ date: Date, calendar: Calendar.Identifier = .gregorian
        ) -> String {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "ja_JP")
            formatter.calendar = Calendar(identifier: calendar)
            formatter.timeZone = timeZone
            formatter.dateFormat = pattern
            return formatter.string(from: date)
        }
        func dates(_ date: Date) -> [String] {
            dateFormats.map { format($0, date) } + [format("Gy年M月d日", date, calendar: .japanese)]
        }
        switch reading {
        case "ひづけ", "きょう":
            return dates(date)
        case "あした":
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = timeZone
            return calendar.date(byAdding: .day, value: 1, to: date).map(dates) ?? []
        case "じかん", "じこく", "いま":
            return timeFormats.map { format($0, date) }
        default:
            return []
        }
    }
}
