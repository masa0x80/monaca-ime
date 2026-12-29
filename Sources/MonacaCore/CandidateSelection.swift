/// 候補選択中の状態。
struct CandidateSelection {
    static let pageSize = 9

    let reading: String
    let candidates: [ConversionCandidate]
    private(set) var index = 0

    init(reading: String, candidates: [ConversionCandidate]) {
        var seen = Set<String>()
        let usable = candidates.filter {
            !$0.text.isEmpty && (1...reading.count).contains($0.readingCount)
                && seen.insert($0.text).inserted
        }
        self.reading = reading
        // 候補がなくても、読みのまま確定できるようにする。
        self.candidates =
            usable.isEmpty
            ? [ConversionCandidate(text: reading, readingCount: reading.count)] : usable
    }

    var selected: ConversionCandidate { candidates[index] }
    /// 選択中の候補に含まれない、残りの読み。
    var rest: String { String(reading.dropFirst(selected.readingCount)) }
    var page: CandidatePage {
        let start = index / Self.pageSize * Self.pageSize
        return CandidatePage(
            texts: candidates[start..<min(start + Self.pageSize, candidates.count)].map(\.text),
            selectedRow: index - start,
            pageNumber: index / Self.pageSize + 1,
            pageCount: (candidates.count + Self.pageSize - 1) / Self.pageSize
        )
    }

    mutating func move(by offset: Int) {
        index = (index + offset + candidates.count) % candidates.count
    }

    /// 表示中のページから番号（1 始まり）で選ぶ。その番号がなければ false。
    mutating func select(number: Int) -> Bool {
        let target = index / Self.pageSize * Self.pageSize + number - 1
        guard (1...Self.pageSize).contains(number), target < candidates.count else { return false }
        index = target
        return true
    }
}

/// 候補ウィンドウに表示する 1 ページ分。
public struct CandidatePage: Equatable, Sendable {
    public var texts: [String]
    public var selectedRow: Int
    public var pageNumber: Int
    public var pageCount: Int
}
