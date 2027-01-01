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
    private let systemDictionaryURL: URL?
    private var systemEntries: [UserDictionary.Entry] = []
    /// 登録された単語を、エンジンに渡し直す必要があるか。
    private var needsImport = false
    /// 辞書に登録された単語。優先する順に並ぶ。
    private var registeredEntries: [UserDictionary.Entry] {
        userDictionaries.flatMap(\.entries) + systemEntries
    }
    private typealias Result = (candidate: ConversionCandidate, source: Candidate?)
    /// 最近の変換結果。新しい順に並ぶ。学習にはエンジン側の候補がいる。
    private var recent: [(reading: String, results: [Result])] = []
    /// 最後に返した予測候補のうち、エンジンが出したもの。
    private var recentPredictions: [(prediction: Prediction, source: Candidate)] = []
    /// 予測候補の上限。多すぎると、入力の邪魔になる。
    private static let predictionLimit = 5
    /// 1 文の中で範囲を移りながら選んだ候補を、まとめて学習できるだけ残す。
    private static let recentLimit = 32
    /// これより短い読みの単語は、言い回しとはみなさない。
    private static let minimumPhraseCount = 6

    /// 辞書が見つからなければ nil。
    /// - Parameters:
    ///   - modelURL: zenz のモデル（gguf）。nil なら辞書だけで変換する。
    ///   - inferenceLimit: 1 回の変換で行う推論の上限。大きいほど正確で遅い。
    ///   - learningDirectoryURL: 学習データの保存先。書き込めるディレクトリを渡す。nil なら学習しない。
    ///   - userDictionaryURLs: ユーザー辞書のファイル。先にあるものを優先する。まだなくてもよい。
    ///   - systemDictionaryURL: macOSの「ユーザ辞書」のデータベース。ここで一度だけ読む。nilなら使わない。
    public init?(
        dictionaryURL: URL, modelURL: URL? = nil, inferenceLimit: Int = 10,
        learningDirectoryURL: URL? = nil, userDictionaryURLs: [URL] = [],
        systemDictionaryURL: URL? = nil
    ) {
        let louds = dictionaryURL.appending(path: "louds", directoryHint: .isDirectory)
        guard FileManager.default.fileExists(atPath: louds.path) else { return nil }
        self.modelURL = modelURL
        self.inferenceLimit = inferenceLimit
        history = learningDirectoryURL.map(ChoiceHistory.init(directoryURL:))
        userDictionaries = userDictionaryURLs.map(UserDictionary.init(fileURL:))
        self.systemDictionaryURL = systemDictionaryURL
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
        reloadSystemDictionary()
    }

    public func candidates(for reading: String, leftContext: String) -> [ConversionCandidate] {
        let (composing, candidates) = request(reading, leftContext: leftContext, options: options)
        var results: [Result] = candidates.map {
            var rest = composing
            rest.prefixComplete(composingCount: $0.composingCount)
            let candidate = ConversionCandidate(
                text: $0.text, readingCount: reading.count - rest.convertTarget.count,
                firstClauseCount: Self.firstClauseCount(of: $0), clauses: Self.clauses(of: $0))
            return (candidate, $0)
        }
        if let first = results.first?.candidate {
            // エンジンはこの 2 つだけ半角を先に出すので、打ったとおりの全角を優先する。
            var text = first.text
            for (narrow, wide) in [("@", "＠"), ("`", "｀")] where reading.contains(wide) {
                text = text.replacingOccurrences(of: narrow, with: wide)
            }
            Self.moveToFront(text, readingCount: first.readingCount, in: &results)
        }
        // 先頭から、前回選んだ候補、ユーザー辞書の単語、エンジンの順に並べる。
        for word in registeredEntries.filter({ $0.reading == reading }).map(\.word).reversed() {
            let isMoved = Self.moveToFront(word, readingCount: reading.count, in: &results)
            guard !isMoved else { continue }
            // 長い読みなどでは、登録した単語をエンジンが返さないことがある。
            let element = Self.element(word: word, reading: reading)
            let source = Candidate(
                text: word, value: element.value(), composingCount: .surfaceCount(reading.count),
                lastMid: element.mid, data: [element])
            results.insert(
                (ConversionCandidate(text: word, readingCount: reading.count), source), at: 0)
        }
        if let chosen = history?[reading] {
            Self.moveToFront(chosen, readingCount: reading.count, in: &results)
        }
        // 「日付」という言葉そのものも使うので、上の候補は譲る。エンジンの候補ではないため、学習されない。
        let dates = CurrentDate.texts(for: reading, at: Date())
        results.insert(
            contentsOf: dates.map {
                (ConversionCandidate(text: $0, readingCount: reading.count), nil)
            }, at: min(CurrentDate.precedingCount(for: reading), results.count))
        if history != nil {
            recent.insert((reading, results), at: 0)
            if recent.count > Self.recentLimit { recent.removeLast() }
        }
        return results.map(\.candidate)
    }

    /// モデルを使わない変換の候補と、第 1 候補の文節を 1 つだけ差し替えた候補を返す。
    ///
    /// エンジンは読み全体の候補を 5 件までしか返さないが、直したいのは 1 か所だけのことが多い。
    public func moreCandidates(for reading: String) -> [ConversionCandidate] {
        func alternatives(for reading: String) -> [Candidate] {
            request(reading, leftContext: "", options: options, usesModel: false).candidates
                .filter { $0.rubyCount == reading.count && !$0.data.isEmpty }
        }
        var sources = alternatives(for: reading)
        let index = recent.firstIndex { $0.reading == reading }
        let first = index.flatMap { index in
            recent[index].results.lazy.compactMap(\.source).first {
                $0.rubyCount == reading.count
            }
        }
        let clauses = Self.clauseData(of: unlearned(first, for: reading))
        if clauses.count > 1 {
            let choices = clauses.map {
                alternatives(for: $0.map(\.ruby).joined().hiragana)
            }
            // どの文節の候補も早めに出るよう、順位の高いものから交互に並べる。
            for rank in 0..<(choices.map(\.count).max() ?? 0) {
                for (position, choice) in choices.enumerated() where rank < choice.count {
                    var replaced = clauses
                    replaced[position] = choice[rank].data
                    let data = replaced.flatMap { $0 }
                    sources.append(
                        Candidate(
                            text: data.map(\.word).joined(), value: choice[rank].value,
                            composingCount: .surfaceCount(reading.count),
                            lastMid: data.last?.mid ?? MIDData.一般.mid, data: data))
                }
            }
        }
        let results: [Result] = sources.map {
            let candidate = ConversionCandidate(
                text: $0.text, readingCount: reading.count,
                firstClauseCount: Self.firstClauseCount(of: $0), clauses: Self.clauses(of: $0))
            return (candidate, $0)
        }
        // 選ばれたときに学習できるようにする。
        if let index { recent[index].results += results }
        return results.map(\.candidate)
    }

    /// 過去に選んだ候補、ユーザー辞書、エンジンの予測の順に並べる。
    ///
    /// 打鍵のたびに求めるので、モデルは使わない。使っても候補はほとんど変わらない。
    public func predictions(for reading: String) -> [Prediction] {
        var options = options
        options.requireJapanesePrediction = true
        recentPredictions = request(reading, leftContext: "", options: options, usesModel: false)
            .candidates.map {
                let reading = $0.data.map(\.ruby).joined().hiragana
                return (Prediction(text: $0.text, reading: reading), $0)
            }
        let chosen = (history?.entries(withPrefix: reading) ?? [])
            .map { Prediction(text: $0.text, reading: $0.reading) }
        let registered = registeredEntries
            .map { Prediction(text: $0.word, reading: $0.reading) }
        // 日付や時刻は、前に選んだときのまま出すと誤りになる。数字を打っていなければ出さない。
        let allowsDigits = reading.contains(where: \.isNumber)
        var results: [Prediction] = []
        for prediction in chosen + registered + recentPredictions.map(\.prediction) {
            guard results.count < Self.predictionLimit else { break }
            guard prediction.reading.hasPrefix(reading), prediction.reading != reading,
                allowsDigits || !prediction.text.contains(where: { $0.isASCII && $0.isNumber }),
                !results.contains(where: { $0.text == prediction.text })
            else { continue }
            results.append(prediction)
        }
        return results
    }

    private func request(
        _ reading: String, leftContext: String, options: ConvertRequestOptions,
        usesModel: Bool = true
    ) -> (composing: ComposingText, candidates: [Candidate]) {
        importUserDictionaryIfChanged()
        var composing = ComposingText()
        composing.insertAtCursorPosition(reading, inputStyle: .direct)
        var options = options
        if usesModel, let modelURL {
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
        return (composing, converter.requestCandidates(composing, options: options).mainResults)
    }

    /// 辞書だけで解析したときの評価値。
    public func plausibility(of reading: String) -> Double? {
        var options = options
        options.learningType = .nothing
        options.N_best = 1
        let katakana = reading.applyingTransform(.hiraganaToKatakana, reverse: false) ?? reading
        // 読みをそのまま仮名にしただけの候補は、どの読みにも高い評価値で付くので除く。
        return request(reading, leftContext: "", options: options, usesModel: false).candidates.lazy
            .filter {
                $0.rubyCount == reading.count
                    && ($0.data.count > 1
                        || ![reading, katakana].contains(
                            $0.text.applyingTransform(.fullwidthToHalfwidth, reverse: true)
                                ?? $0.text))
            }
            .map { Double($0.value) }.max()
    }

    /// 学習した内容を使わずに、読み全体を変換した候補。
    ///
    /// 学習すると、エンジンは文節をまたいで 1 語として覚えるため、単語や文節の切れ目がなくなる。
    private func candidatesWithoutLearning(
        for reading: String, usesModel: Bool = true
    ) -> [Candidate] {
        var options = options
        options.learningType = .nothing
        return request(reading, leftContext: "", options: options, usesModel: usesModel).candidates
            .filter { $0.rubyCount == reading.count && !$0.data.isEmpty }
    }

    /// 学習した単語を含む候補を、単語や文節の切れ目が残っているものに替える。
    /// - Parameter text: 探す表記。省略すると、候補の表記を使う。
    private func unlearned(
        _ candidate: Candidate?, text: String? = nil, for reading: String
    ) -> Candidate? {
        if let candidate, !candidate.data.contains(where: { $0.metadata.contains(.isLearned) }) {
            return candidate
        }
        let analyzed = candidatesWithoutLearning(for: reading)
        return analyzed.first { $0.text == text ?? candidate?.text } ?? analyzed.first
    }

    /// 「今日もいい天気」のように、辞書に 1 語で載っている言い回しの切れ目。
    ///
    /// 同じ読みのほかの候補から切れ目を借りる。「楽しい」を「楽」と「しい」に分けたりしないよう、
    /// 表記にも助詞が残っている切れ目だけを使う。
    /// - Returns: 区切れなければ、全体を 1 つにして返す。
    private func splitPhrase(_ word: DicdataElement) -> [ConversionCandidate.Clause] {
        let whole = [ConversionCandidate.Clause(text: word.word, readingCount: word.ruby.count)]
        guard word.ruby.count >= Self.minimumPhraseCount else { return whole }
        let reading = word.ruby.hiragana
        let kana = Array(reading)
        // モデルを使うと候補が絞られ、ほかの区切り方が残らない。
        for candidate in candidatesWithoutLearning(for: reading, usesModel: false) {
            var counts: [Int] = []
            var count = 0
            var rest = candidate.data[...]
            while !rest.isEmpty {
                let clause = Candidate.makePrefixClauseCandidate(data: rest)
                guard let last = clause.data.last else { break }
                count += clause.rubyCount
                rest = rest.dropFirst(clause.data.count)
                if rest.isEmpty || CIDData.isJoshi(cid: last.rcid) {
                    counts.append(count)
                    count = 0
                }
            }
            // 1 文字だけの切れ端ができる区切り方は、まず誤り。
            guard counts.count > 1, counts.allSatisfy({ $0 > 1 }) else { continue }
            let clauses = ReadingAlignment(text: word.word, reading: reading)
                .clauses(readingCounts: counts)
            var end = 0
            let keepsParticles = clauses.dropLast().allSatisfy {
                end += $0.readingCount
                return $0.text.last == kana[end - 1]
            }
            if clauses.count > 1, keepsParticles {
                return clauses.map { .init(text: $0.text, readingCount: $0.readingCount) }
            }
        }
        return whole
    }

    /// 言い回しも区切った、文節ごとの内訳。
    private func clausesSplittingPhrases(of candidate: Candidate) -> [ConversionCandidate.Clause] {
        var result: [ConversionCandidate.Clause] = []
        var rest = candidate.data[...]
        while !rest.isEmpty {
            let words = Candidate.makePrefixClauseCandidate(data: rest).data
            guard !words.isEmpty else { return [] }
            var clause = ConversionCandidate.Clause(text: "", readingCount: 0)
            for word in words {
                for (index, part) in splitPhrase(word).enumerated() {
                    if index > 0 {
                        result.append(clause)
                        clause = .init(text: "", readingCount: 0)
                    }
                    clause.text += part.text
                    clause.readingCount += part.readingCount
                }
            }
            result.append(clause)
            rest = rest.dropFirst(words.count)
        }
        return result
    }

    /// 日付のように毎回変わる候補があるので、今の候補にあるときだけ先頭に移す。
    /// - Returns: 今の候補になければ false。
    @discardableResult
    private static func moveToFront(
        _ text: String, readingCount: Int, in results: inout [Result]
    ) -> Bool {
        let index = results.firstIndex {
            $0.candidate.text == text && $0.candidate.readingCount == readingCount
        }
        guard let index else { return false }
        results.insert(results.remove(at: index), at: 0)
        return true
    }

    /// 辞書に登録した単語を、エンジンの形式にする。
    private static func element(word: String, reading: String) -> DicdataElement {
        DicdataElement(
            word: word,
            ruby: reading.applyingTransform(.hiraganaToKatakana, reverse: false) ?? reading,
            cid: CIDData.固有名詞.cid, mid: MIDData.一般.mid, value: -5)
    }

    private func importUserDictionaryIfChanged() {
        for index in userDictionaries.indices where userDictionaries[index].reloadIfChanged() {
            needsImport = true
        }
        guard needsImport else { return }
        needsImport = false
        converter.importDynamicUserDictionary(
            registeredEntries.map {
                Self.element(word: $0.word, reading: $0.reading)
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

    /// 候補の単語を、文節ごとに分けたもの。
    private static func clauseData(of candidate: Candidate?) -> [[DicdataElement]] {
        var result: [[DicdataElement]] = []
        var rest = candidate?.data[...] ?? []
        while !rest.isEmpty {
            let words = Candidate.makePrefixClauseCandidate(data: rest).data
            guard !words.isEmpty else { return [] }
            result.append(words)
            rest = rest.dropFirst(words.count)
        }
        return result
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

    public func refiningClauses(
        of candidate: ConversionCandidate, for reading: String
    ) -> ConversionCandidate {
        let source = source(of: candidate, for: reading)
        guard let match = unlearned(source, text: candidate.text, for: reading) else {
            return candidate
        }
        var clauses = clausesSplittingPhrases(of: match)
        if clauses.map(\.text).joined() != candidate.text {
            // 同じ表記がなければ、切れ目だけを借りる。
            clauses = ReadingAlignment(text: candidate.text, reading: reading)
                .clauses(readingCounts: clauses.map(\.readingCount))
                .map { .init(text: $0.text, readingCount: $0.readingCount) }
        }
        var result = candidate
        if clauses.count > 1, clauses.map(\.readingCount).reduce(0, +) == reading.count {
            result.clauses = clauses
            result.firstClauseCount = clauses[0].readingCount
        } else {
            result.clauses = []
            result.firstClauseCount = Self.firstClauseCount(of: match) ?? candidate.readingCount
        }
        return result
    }

    public func lastWordCount(of reading: String) -> Int {
        guard let last = candidatesWithoutLearning(for: reading).first?.data.last else {
            return reading.count
        }
        return splitPhrase(last).last?.readingCount ?? last.ruby.count
    }

    /// 最近の変換結果から、エンジン側の候補を探す。
    private func source(of candidate: ConversionCandidate, for reading: String) -> Candidate? {
        // 文節の内訳はあとから直すことがあるので、比べない。
        recent.lazy.filter { $0.reading.hasPrefix(reading) }
            .compactMap {
                $0.results.first {
                    $0.candidate.text == candidate.text
                        && $0.candidate.readingCount == candidate.readingCount
                }?.source
            }.first
    }

    public func learn(_ candidate: ConversionCandidate, for reading: String) {
        guard history != nil, let source = source(of: candidate, for: reading) else { return }
        history?.record(candidate.text, for: reading)
        converter.updateLearningData(source)
        // IME はいつ終了させられるかわからないので、その都度保存する。
        converter.commitUpdateLearningData()
    }

    public func learn(_ prediction: Prediction) {
        guard history != nil else { return }
        history?.record(prediction.text, for: prediction.reading)
        guard let source = recentPredictions.first(where: { $0.prediction == prediction })?.source
        else { return }
        converter.updateLearningData(source)
        converter.commitUpdateLearningData()
    }

    @discardableResult
    public func reloadSystemDictionary() -> Bool {
        guard let systemDictionaryURL else { return true }
        // 読めなければ、前の内容を使い続ける。
        guard let entries = SystemDictionary.load(systemDictionaryURL) else { return false }
        systemEntries = entries
        needsImport = true
        return true
    }

    public func resetLearning() {
        guard history != nil else { return }
        history?.removeAll()
        // エンジンは最初の変換で保存先を知るため、一度変換してから消す。
        _ = candidates(for: "あ", leftContext: "")
        converter.resetMemory()
        recent = []
        recentPredictions = []
    }
}
