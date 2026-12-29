public struct ConversionCandidate: Equatable, Sendable {
    /// 候補の中の 1 文節。
    public struct Clause: Equatable, Sendable {
        public var text: String
        public var readingCount: Int

        public init(text: String, readingCount: Int) {
            self.text = text
            self.readingCount = readingCount
        }
    }

    public var text: String
    /// この候補が読みの先頭から何文字分を変換したものか。
    public var readingCount: Int
    /// そのうち、最初の文節にあたる文字数。
    public var firstClauseCount: Int
    /// 文節ごとの内訳。文節が 1 つだけなら空。
    public var clauses: [Clause]

    /// - Parameter firstClauseCount: 省略すると、全体を 1 つの文節とみなす。
    public init(
        text: String, readingCount: Int, firstClauseCount: Int? = nil, clauses: [Clause] = []
    ) {
        self.clauses = clauses
        self.text = text
        self.readingCount = readingCount
        self.firstClauseCount = firstClauseCount ?? readingCount
    }
}

public protocol KanaKanjiConverting {
    /// 読みに対する候補を、よい順に返す。
    /// - Parameter leftContext: 読みの直前にある文字列。わからなければ空。
    func candidates(for reading: String, leftContext: String) -> [ConversionCandidate]
    /// 確定した候補を覚える。最近の candidates(for:leftContext:) が返した候補だけが対象。
    /// - Parameter reading: 候補が変換した部分の読み。
    func learn(_ candidate: ConversionCandidate, for reading: String)
    /// 覚えた内容をすべて消す。
    func resetLearning()
}

/// 学習しない変換器のための既定の実装。
extension KanaKanjiConverting {
    public func learn(_ candidate: ConversionCandidate, for reading: String) {}
    public func resetLearning() {}
}
