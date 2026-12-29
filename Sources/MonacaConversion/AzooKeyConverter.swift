public import Foundation
import KanaKanjiConverterModule
public import MonacaCore

/// AzooKeyKanaKanjiConverter による変換。学習はまだ使わない。
public final class AzooKeyConverter: KanaKanjiConverting {
    private let converter: KanaKanjiConverter
    private let options: ConvertRequestOptions
    private let modelURL: URL?
    private let inferenceLimit: Int

    /// 辞書が見つからなければ nil。
    /// - Parameters:
    ///   - modelURL: zenz のモデル（gguf）。nil なら辞書だけで変換する。
    ///   - inferenceLimit: 1 回の変換で行う推論の上限。大きいほど正確で遅い。
    public init?(dictionaryURL: URL, modelURL: URL? = nil, inferenceLimit: Int = 10) {
        let louds = dictionaryURL.appending(path: "louds", directoryHint: .isDirectory)
        guard FileManager.default.fileExists(atPath: louds.path) else { return nil }
        self.modelURL = modelURL
        self.inferenceLimit = inferenceLimit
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

    public func candidates(for reading: String, leftContext: String) -> [ConversionCandidate] {
        var composing = ComposingText()
        composing.insertAtCursorPosition(reading, inputStyle: .direct)
        var options = options
        if let modelURL {
            options.zenzaiMode = .on(
                weight: modelURL,
                inferenceLimit: inferenceLimit,
                personalizationMode: nil,
                versionDependentMode: .v3(
                    .init(leftSideContext: leftContext.isEmpty ? nil : leftContext))
            )
        }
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
