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
}
