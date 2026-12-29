/// 入力中の読みに続きを補った候補。
public struct Prediction: Equatable, Sendable {
    public var text: String
    /// 補った部分も含む読み。
    public var reading: String

    public init(text: String, reading: String) {
        self.text = text
        self.reading = reading
    }
}

/// 入力中に見せる予測候補。選び始めるまでは、見せるだけで入力には影響しない。
struct PredictionList {
    /// 1 文字だけでは絞り込めず、関係のない候補ばかりになる。
    static let minimumReadingCount = 2

    /// どの読みに対して求めたものか。まだ求めていなければ nil。
    private(set) var reading: String?
    private var items: [Prediction] = []
    /// 選択中の候補の位置。選び始めていなければ nil。
    private var index: Int?

    var selected: Prediction? { index.map { items[$0] } }
    var isSelecting: Bool { index != nil }
    var page: CandidatePage? {
        guard !items.isEmpty else { return nil }
        return CandidatePage(
            texts: items.map(\.text), selectedRow: index, pageNumber: 1, pageCount: 1)
    }

    init() {}

    init(_ predictions: [Prediction], for reading: String) {
        self.reading = reading
        // 選択キーで選べる数に収める。
        items = Array(predictions.prefix(CandidatePage.selectionKeys.count))
    }

    /// 求め直すまでの間、読みに合わなくなった候補を除く。
    mutating func narrow(to reading: String) {
        items.removeAll { !$0.reading.hasPrefix(reading) || $0.reading == reading }
    }

    /// 選び始めるか、選択を動かす。
    mutating func move(by offset: Int) {
        guard !items.isEmpty else { return }
        index = index.map { ($0 + offset + items.count) % items.count } ?? 0
    }

    /// 上から row 番目（0 始まり）を選ぶ。候補がなければ false。
    mutating func select(row: Int) -> Bool {
        guard items.indices.contains(row) else { return false }
        index = row
        return true
    }

    mutating func deselect() { index = nil }
}
