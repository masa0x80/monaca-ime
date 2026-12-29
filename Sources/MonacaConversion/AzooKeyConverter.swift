public import Foundation
import KanaKanjiConverterModule
public import MonacaCore

/// AzooKeyKanaKanjiConverter による変換。学習と Zenzai はまだ使わない。
public final class AzooKeyConverter: KanaKanjiConverting {
    private let converter: KanaKanjiConverter
    private let options: ConvertRequestOptions

    /// 辞書が見つからなければ nil。
    public init?(dictionaryURL: URL) {
        let louds = dictionaryURL.appending(path: "louds", directoryHint: .isDirectory)
        guard FileManager.default.fileExists(atPath: louds.path) else { return nil }
        converter = KanaKanjiConverter(dictionaryURL: dictionaryURL)
        // 学習しないので書き込みは起きないが、API がディレクトリの指定を求める。
        let unused = FileManager.default.temporaryDirectory
        options = ConvertRequestOptions(
            needTypoCorrection: false,
            requireJapanesePrediction: false,
            requireEnglishPrediction: false,
            keyboardLanguage: .ja_JP,
            learningType: .nothing,
            memoryDirectoryURL: unused,
            sharedContainerURL: unused,
            textReplacer: .empty,
            specialCandidateProviders: nil,
            metadata: nil
        )
    }

    public func candidates(for reading: String) -> [ConversionCandidate] {
        var composing = ComposingText()
        composing.insertAtCursorPosition(reading, inputStyle: .direct)
        // 前回の変換の続きとして扱われないようにする。
        defer { converter.stopComposition() }
        return converter.requestCandidates(composing, options: options).mainResults.map {
            var rest = composing
            rest.prefixComplete(composingCount: $0.composingCount)
            return ConversionCandidate(
                text: $0.text, readingCount: reading.count - rest.convertTarget.count)
        }
    }
}
