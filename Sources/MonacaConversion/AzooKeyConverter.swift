public import Foundation
import KanaKanjiConverterModule
public import MonacaCore

/// AzooKeyKanaKanjiConverter による変換。
public final class AzooKeyConverter: KanaKanjiConverting {
    private let converter: KanaKanjiConverter
    private let options: ConvertRequestOptions
    private let modelURL: URL?
    private let inferenceLimit: Int
    /// 学習しないなら nil。
    private var history: ChoiceHistory?
    private var userDictionaries: [UserDictionary]
    private typealias Result = (candidate: ConversionCandidate, source: Candidate)
    /// 最近の変換結果。新しい順に並ぶ。学習にはエンジン側の候補がいる。
    private var recent: [(reading: String, results: [Result])] = []
    /// 1 文の中で範囲を移りながら選んだ候補を、まとめて学習できるだけ残す。
    private static let recentLimit = 32

    /// 辞書が見つからなければ nil。
    /// - Parameters:
    ///   - modelURL: zenz のモデル（gguf）。nil なら辞書だけで変換する。
    ///   - inferenceLimit: 1 回の変換で行う推論の上限。大きいほど正確で遅い。
    ///   - learningDirectoryURL: 学習データの保存先。書き込めるディレクトリを渡す。nil なら学習しない。
    ///   - userDictionaryURLs: ユーザー辞書のファイル。先にあるものを優先する。まだなくてもよい。
    public init?(
        dictionaryURL: URL, modelURL: URL? = nil, inferenceLimit: Int = 10,
        learningDirectoryURL: URL? = nil, userDictionaryURLs: [URL] = []
    ) {
        let louds = dictionaryURL.appending(path: "louds", directoryHint: .isDirectory)
        guard FileManager.default.fileExists(atPath: louds.path) else { return nil }
        self.modelURL = modelURL
        self.inferenceLimit = inferenceLimit
        history = learningDirectoryURL.map(ChoiceHistory.init(directoryURL:))
        userDictionaries = userDictionaryURLs.map(UserDictionary.init(fileURL:))
        converter = KanaKanjiConverter(dictionaryURL: dictionaryURL)
        // 学習しない場合は書き込みが起きないが、API がディレクトリの指定を求める。
        let directory = learningDirectoryURL ?? FileManager.default.temporaryDirectory
        options = ConvertRequestOptions(
            needTypoCorrection: false,
            requireJapanesePrediction: false,
            requireEnglishPrediction: false,
            keyboardLanguage: .ja_JP,
            learningType: learningDirectoryURL == nil ? .nothing : .inputAndOutput,
            memoryDirectoryURL: directory,
            sharedContainerURL: directory,
            textReplacer: .empty,
            specialCandidateProviders: nil,
            metadata: nil
        )
    }

    public func candidates(for reading: String, leftContext: String) -> [ConversionCandidate] {
        importUserDictionaryIfChanged()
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
        var results: [Result] = converter.requestCandidates(composing, options: options).mainResults.map {
            var rest = composing
            rest.prefixComplete(composingCount: $0.composingCount)
            let candidate = ConversionCandidate(
                text: $0.text, readingCount: reading.count - rest.convertTarget.count,
                firstClauseCount: Self.firstClauseCount(of: $0), clauses: Self.clauses(of: $0))
            return (candidate, $0)
        }
        // 先頭から、前回選んだ候補、ユーザー辞書の単語、エンジンの順に並べる。
        for word in userDictionaries.flatMap({ $0.words(for: reading) }).reversed() {
            Self.moveToFront(word, readingCount: reading.count, in: &results)
        }
        if let chosen = history?[reading] {
            Self.moveToFront(chosen, readingCount: reading.count, in: &results)
        }
        if history != nil {
            recent.insert((reading, results), at: 0)
            if recent.count > Self.recentLimit { recent.removeLast() }
        }
        return results.map(\.candidate)
    }

    /// 日付のように毎回変わる候補があるので、今の候補にあるときだけ先頭に移す。
    private static func moveToFront(
        _ text: String, readingCount: Int, in results: inout [Result]
    ) {
        let index = results.firstIndex {
            $0.candidate.text == text && $0.candidate.readingCount == readingCount
        }
        if let index { results.insert(results.remove(at: index), at: 0) }
    }

    private func importUserDictionaryIfChanged() {
        var changed = false
        for index in userDictionaries.indices where userDictionaries[index].reloadIfChanged() {
            changed = true
        }
        guard changed else { return }
        converter.importDynamicUserDictionary(
            userDictionaries.flatMap(\.entries).map {
                DicdataElement(
                    word: $0.word,
                    ruby: $0.reading.applyingTransform(.hiraganaToKatakana, reverse: false)
                        ?? $0.reading,
                    cid: CIDData.固有名詞.cid, mid: MIDData.一般.mid, value: -5)
            })
    }

    /// 最初の文節の読みの長さ。文節の境目がなければ、最初の単語の長さ。
    private static func firstClauseCount(of candidate: Candidate) -> Int? {
        let clause = Candidate.makePrefixClauseCandidate(data: candidate.data)
        let count =
            clause.data.count < candidate.data.count
            ? clause.rubyCount : candidate.data.first?.ruby.count
        return count.flatMap { $0 > 0 ? $0 : nil }
    }

    /// 文節ごとの内訳。1 文節だけのときや、単語の並びと表記が合わない候補では空。
    private static func clauses(of candidate: Candidate) -> [ConversionCandidate.Clause] {
        var result: [ConversionCandidate.Clause] = []
        var rest = candidate.data[...]
        while !rest.isEmpty {
            let clause = Candidate.makePrefixClauseCandidate(data: rest)
            guard !clause.data.isEmpty, clause.rubyCount > 0 else { return [] }
            result.append(.init(text: clause.text, readingCount: clause.rubyCount))
            rest = rest.dropFirst(clause.data.count)
        }
        guard result.count > 1, result.map(\.text).joined() == candidate.text,
            result.map(\.readingCount).reduce(0, +) == candidate.rubyCount
        else { return [] }
        return result
    }

    public func learn(_ candidate: ConversionCandidate, for reading: String) {
        guard history != nil,
            let source = recent.lazy.filter({ $0.reading.hasPrefix(reading) })
                .compactMap({ $0.results.first { $0.candidate == candidate }?.source }).first
        else { return }
        history?.record(candidate.text, for: reading)
        converter.updateLearningData(source)
        // IME はいつ終了させられるかわからないので、その都度保存する。
        converter.commitUpdateLearningData()
    }

    public func resetLearning() {
        guard history != nil else { return }
        history?.removeAll()
        // エンジンは最初の変換で保存先を知るため、一度変換してから消す。
        _ = candidates(for: "あ", leftContext: "")
        converter.resetMemory()
        recent = []
    }
}
