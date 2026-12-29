/// 今は操作していない、前後の変換範囲。
struct Segment {
    enum Kind {
        /// まだ変換していない。
        case reading
        case converted
        /// 文字種を直接指定して変換した。
        case direct
    }

    var source: KanaText
    var text: String
    var kind: Kind
    /// 選んだ候補。確定したときに学習する。
    var candidate: ConversionCandidate?

    init(source: KanaText, text: String, kind: Kind, candidate: ConversionCandidate? = nil) {
        self.source = source
        self.text = text
        self.kind = kind
        self.candidate = candidate
    }

    init(reading: KanaText) {
        self.init(source: reading, text: reading.kana, kind: .reading)
    }
}

extension [Segment] {
    var text: String { map(\.text).joined() }
    var source: KanaText { reduce(into: KanaText()) { $0.append($1.source) } }
}
