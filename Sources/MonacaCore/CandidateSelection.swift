/// 候補選択中の状態。
struct CandidateSelection {
    static let pageSize = CandidatePage.selectionKeys.count

    /// 変換対象の読み全体。
    let source: KanaText
    let reading: String
    /// 文字種を直接指定した変換か。候補の一覧はない。
    let isDirect: Bool
    /// 区切り直した範囲（先頭からの文字数）。区切り直していなければ nil。
    let resizedCount: Int?
    private(set) var candidates: [ConversionCandidate]
    private(set) var index = 0
    /// 候補を追加したか。追加は 1 度だけでよい。
    private var isWidened = false

    /// - Parameters:
    ///   - resizedCount: 指定すると、ちょうどその範囲を変換した候補だけを使う。
    ///   - shownText: 指定すると、その文字列を選んだ状態から始める。
    init(
        source: KanaText, candidates: [ConversionCandidate], resizedCount: Int? = nil,
        shownText: String? = nil
    ) {
        let reading = source.kana
        let accepted = resizedCount.map { $0...$0 } ?? 1...reading.count
        var seen = Set<String>()
        var usable = candidates.filter {
            !$0.text.isEmpty && accepted.contains($0.readingCount)
                && seen.insert($0.text).inserted
        }
        let count = resizedCount ?? reading.count
        if let shownText {
            // 文全体の中で変換した結果なので、その部分だけの候補にはないことがある。
            if let shown = usable.firstIndex(where: { $0.text == shownText }) {
                index = shown
            } else {
                usable.insert(ConversionCandidate(text: shownText, readingCount: count), at: 0)
            }
        }
        self.source = source
        self.reading = reading
        isDirect = false
        self.resizedCount = resizedCount
        // 候補がなくても、読みのまま確定できるようにする。
        self.candidates =
            usable.isEmpty
            ? [ConversionCandidate(text: String(reading.prefix(count)), readingCount: count)]
            : usable
    }

    /// 読みの先頭 count 文字を、指定した文字列に変換した状態にする。
    init(source: KanaText, directText: String, count: Int) {
        self.source = source
        reading = source.kana
        isDirect = true
        resizedCount = count
        candidates = [ConversionCandidate(text: directText, readingCount: count)]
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

    /// 今の表示を、範囲ごとに分けたもの。移動できるように、区切り直していなければ文節で分ける。
    var segments: [Segment] {
        let (head, tail) = source.split(at: selected.readingCount)
        var result: [Segment] = []
        if resizedCount == nil, selected.clauses.count > 1 {
            var remaining = head
            for clause in selected.clauses {
                let parts = remaining.split(at: clause.readingCount)
                result.append(Segment(source: parts.head, text: clause.text, kind: .converted))
                remaining = parts.tail
            }
        } else {
            result.append(headSegment)
        }
        if !tail.isEmpty { result.append(Segment(reading: tail)) }
        return result
    }
    /// 選択中の候補を、文節で分けずに 1 つの範囲にしたもの。
    var headSegment: Segment {
        Segment(
            source: source.split(at: selected.readingCount).head, text: selected.text,
            kind: isDirect ? .direct : .converted, candidate: isDirect ? nil : selected)
    }

    /// 変換範囲を 1 文字伸ばした長さ。これ以上伸ばせなければ nil。
    var expandedCount: Int? {
        selected.readingCount < reading.count ? selected.readingCount + 1 : nil
    }
    /// 変換範囲を縮めた長さ。最初は先頭の文節まで、そのあとは 1 文字ずつ縮める。
    var shrunkCount: Int? {
        if resizedCount == nil, (1..<selected.readingCount).contains(selected.firstClauseCount) {
            return selected.firstClauseCount
        }
        return selected.readingCount > 1 ? selected.readingCount - 1 : nil
    }

    /// 選択中の候補の、文節の内訳を差し替える。
    mutating func updateSelected(_ candidate: ConversionCandidate) {
        candidates[index] = candidate
    }

    /// 次に進む前に、候補を追加すべきか。
    ///
    /// 読みの一部だけを変換した候補が後ろに何百件も並ぶので、末尾までは待たない。
    /// 見えている候補が動かないよう、最初のページを見終えたときに追加する。
    var needsMoreCandidates: Bool {
        !isDirect && !isWidened && index + 1 == min(Self.pageSize, candidates.count)
    }
    /// 変換の対象にしている読み。
    var targetReading: String { String(reading.prefix(resizedCount ?? reading.count)) }

    /// 選択中の候補のすぐ後ろに、まだない候補を追加する。
    mutating func widen(with more: [ConversionCandidate]) {
        isWidened = true
        let count = targetReading.count
        var seen = Set(candidates.map(\.text))
        candidates.insert(
            contentsOf: more.filter {
                !$0.text.isEmpty && $0.readingCount == count && seen.insert($0.text).inserted
            }, at: index + 1)
    }

    mutating func move(by offset: Int) {
        index = (index + offset + candidates.count) % candidates.count
    }

    /// 表示中のページから、上から row 番目（0 始まり）を選ぶ。候補がなければ false。
    mutating func select(row: Int) -> Bool {
        let target = index / Self.pageSize * Self.pageSize + row
        guard target < candidates.count else { return false }
        index = target
        return true
    }
}

/// 候補ウィンドウに表示する 1 ページ分。
public struct CandidatePage: Equatable, Sendable {
    /// 候補を選ぶキー。上から順に対応する。
    public static let selectionKeys = Array("fjdksla;gh")

    public var texts: [String]
    /// 予測候補を見せているだけで、まだ選び始めていなければ nil。
    public var selectedRow: Int?
    public var pageNumber: Int
    public var pageCount: Int
}
