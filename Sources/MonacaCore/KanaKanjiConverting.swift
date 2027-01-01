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
    /// candidates(for:leftContext:) に期待する候補がなかったときのための、読み全体を変換した候補。
    ///
    /// 時間がかかることがあるので、必要になってから呼ぶ。すでに返した候補と重なってもよい。
    func moreCandidates(for reading: String) -> [ConversionCandidate]
    /// 候補の文節の内訳を、正確なものに直して返す。文字列と範囲は変えない。
    ///
    /// 時間がかかることがあるので、文節の内訳を使う直前に呼ぶ。
    /// - Parameter reading: 候補が変換した部分の読み。
    func refiningClauses(
        of candidate: ConversionCandidate, for reading: String
    ) -> ConversionCandidate
    /// 読みの末尾にある単語の文字数。
    func lastWordCount(of reading: String) -> Int
    /// 読みが日本語としてどれくらい自然か。大きいほど自然で、わからなければ nil。
    ///
    /// 1 文字違いの読みを比べるために、続けて何度も呼ぶ。
    func plausibility(of reading: String) -> Double?
    /// 確定した候補を覚える。最近の candidates(for:leftContext:) が返した候補だけが対象。
    /// - Parameter reading: 候補が変換した部分の読み。
    func learn(_ candidate: ConversionCandidate, for reading: String)
    /// 読みに続きを補った候補を、よい順に返す。打鍵の合間に呼ぶので、速く返す。
    func predictions(for reading: String) -> [Prediction]
    /// 確定した予測候補を覚える。
    func learn(_ prediction: Prediction)
    /// 覚えた内容をすべて消す。
    func resetLearning()
    /// macOSの「ユーザ辞書」を読み直す。
    /// - Returns: 読めなければfalse。
    func reloadSystemDictionary() -> Bool
}

/// 学習も予測も単語の解析もしない変換器のための既定の実装。
extension KanaKanjiConverting {
    public func moreCandidates(for reading: String) -> [ConversionCandidate] { [] }
    public func refiningClauses(
        of candidate: ConversionCandidate, for reading: String
    ) -> ConversionCandidate { candidate }
    public func lastWordCount(of reading: String) -> Int { reading.count }
    public func learn(_ candidate: ConversionCandidate, for reading: String) {}
    public func predictions(for reading: String) -> [Prediction] { [] }
    public func plausibility(of reading: String) -> Double? { nil }
    public func learn(_ prediction: Prediction) {}
    public func resetLearning() {}
    public func reloadSystemDictionary() -> Bool { true }
}
