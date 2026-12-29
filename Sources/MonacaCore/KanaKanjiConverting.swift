public struct ConversionCandidate: Equatable, Sendable {
    public var text: String
    /// この候補が読みの先頭から何文字分を変換したものか。
    public var readingCount: Int

    public init(text: String, readingCount: Int) {
        self.text = text
        self.readingCount = readingCount
    }
}

public protocol KanaKanjiConverting {
    /// 読みに対する候補を、よい順に返す。
    /// - Parameter leftContext: 読みの直前にある文字列。わからなければ空。
    func candidates(for reading: String, leftContext: String) -> [ConversionCandidate]
    /// 確定した候補を覚える。直前の candidates(for:leftContext:) が返した候補だけが対象。
    func learn(_ candidate: ConversionCandidate)
    /// 覚えた内容をすべて消す。
    func resetLearning()
}

/// 学習しない変換器のための既定の実装。
extension KanaKanjiConverting {
    public func learn(_ candidate: ConversionCandidate) {}
    public func resetLearning() {}
}
