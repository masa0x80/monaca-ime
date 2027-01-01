import Foundation
import MonacaCore
import Testing

@testable import MonacaConversion

/// SwiftPM が取得した辞書をそのまま使う。
private let repositoryURL = URL(filePath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
private let modelURL = repositoryURL.appending(path: "Models/zenz-v3.2-small-Q5_K_M.gguf")
private let dictionaryURL =
    repositoryURL
    .appending(
        path: ".build/checkouts/AzooKeyKanaKanjiConverter/Sources/"
            + "KanaKanjiConverterModuleWithDefaultDictionary/azooKey_dictionary_storage/Dictionary")

@Test(arguments: [
    ("がっこう", "学校"),
    ("にほんご", "日本語"),
    ("きょうもいいてんき", "今日もいい天気"),
])
func offersExpectedCandidateNearTop(reading: String, expected: String) throws {
    let converter = try #require(AzooKeyConverter(dictionaryURL: dictionaryURL))
    // 1 位かどうかはエンジンの精度の問題なので、上位に出ることだけを確かめる。
    let top = converter.candidates(for: reading, leftContext: "").prefix(3)
    #expect(top.contains { $0.text == expected && $0.readingCount == reading.count })
}

@Test func offersPartialCandidates() throws {
    let converter = try #require(AzooKeyConverter(dictionaryURL: dictionaryURL))
    let candidates = converter.candidates(for: "きょうもいいてんき", leftContext: "")
    #expect(candidates.contains { $0.text == "今日" && $0.readingCount == 3 })
}

@Test(arguments: [
    ("きょうもいいてんきです", "今日もいい天気です", 4),
    // 文節の境目がないときは、最初の単語。
    ("とうきょうとにすんでいます", "東京都に住んでいます", 6),
    ("がっこう", "学校", 4),
])
func reportsFirstClause(reading: String, text: String, expected: Int) throws {
    let converter = try #require(AzooKeyConverter(dictionaryURL: dictionaryURL))
    let candidate = try #require(
        converter.candidates(for: reading, leftContext: "").first { $0.text == text })
    #expect(converter.refiningClauses(of: candidate, for: reading).firstClauseCount == expected)
}

@Test func reportsClauses() throws {
    let converter = try #require(AzooKeyConverter(dictionaryURL: dictionaryURL))
    func clauses(_ reading: String, _ text: String) throws -> [ConversionCandidate.Clause] {
        let candidate = try #require(
            converter.candidates(for: reading, leftContext: "").first { $0.text == text })
        return converter.refiningClauses(of: candidate, for: reading).clauses
    }
    #expect(
        try clauses("きょうもいいてんきです", "今日もいい天気です") == [
            .init(text: "今日も", readingCount: 4), .init(text: "いい天気です", readingCount: 7),
        ])
    #expect(try clauses("がっこう", "学校").isEmpty)
}

@Test(arguments: [("ひづけ", "日付", 9), ("じかん", "時間", 8)])
func offersCurrentDateAfterWord(reading: String, word: String, count: Int) throws {
    let converter = try #require(AzooKeyConverter(dictionaryURL: dictionaryURL))
    let candidates = converter.candidates(for: reading, leftContext: "")
    #expect(candidates.first?.text == word)
    let year = Calendar(identifier: .gregorian).component(.year, from: Date())
    #expect(candidates.dropFirst().prefix(count).contains { $0.text.hasPrefix("\(year)/") })
    #expect(candidates.dropFirst().prefix(count).allSatisfy { $0.readingCount == reading.count })
}

@Test(arguments: [("きょう", "今日"), ("あした", "明日"), ("いま", "今")])
func keepsWordsBeforeCurrentDate(reading: String, word: String) throws {
    let converter = try #require(AzooKeyConverter(dictionaryURL: dictionaryURL))
    let texts = converter.candidates(for: reading, leftContext: "").map(\.text)
    #expect(texts.prefix(3).contains(word))
    #expect(texts.prefix(3).allSatisfy { !$0.contains(where: \.isNumber) })
    #expect(texts.dropFirst(3).first?.contains(where: \.isNumber) == true)
}

@Test(arguments: [
    ("kyoumoiitneki", "きょうもいいてんき"),
    ("arigatuogozaimasita", "ありがとうございました"),
    // 正しい文は変えない。
    ("asitanokaigihajuujikaradesu", "あしたのかいぎはじゅうじからです"),
    ("oufukunokippuwokatta", "おうふくのきっぷをかった"),
])
func correctsTypos(input: String, expected: String) throws {
    let converter = try #require(AzooKeyConverter(dictionaryURL: dictionaryURL))
    var session = InputSession(converter: converter)
    for character in input {
        _ = session.handle(.character(character))
        session.updateLiveConversion(leftContext: "")
    }
    _ = session.handle(.controlSpace)
    // 候補から読みに戻すと、直した読みがわかる。
    _ = session.handle(.escape)
    #expect(session.markedText == expected)
}

@Test func missingDictionaryFails() {
    #expect(AzooKeyConverter(dictionaryURL: URL(filePath: "/nonexistent")) == nil)
}

/// 複数のモデルを同時に読み込むと失敗するため、順に実行する。
@Suite(.serialized) struct ModelTests {
    /// 辞書だけでは 1 位にならない文。モデルは `make test` が用意する。
    @Test(arguments: [
        ("きょうもいいてんき", "今日もいい天気"),
        ("かんじへんかんをためす", "漢字変換を試す"),
    ])
    func zenzRanksExpectedCandidateFirst(reading: String, expected: String) throws {
        let converter = try #require(
            AzooKeyConverter(dictionaryURL: dictionaryURL, modelURL: modelURL, inferenceLimit: 5))
        #expect(converter.candidates(for: reading, leftContext: "").first?.text == expected)
    }

    @Test(arguments: [nil, modelURL])
    func learnsPersistsAndResets(model: URL?) throws {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "monaca-learning-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        func makeConverter() throws -> AzooKeyConverter {
            try #require(
                AzooKeyConverter(
                    dictionaryURL: dictionaryURL, modelURL: model, inferenceLimit: 5,
                    learningDirectoryURL: directory))
        }
        let reading = "きしゃ"
        let chosen = ConversionCandidate(text: "汽車", readingCount: 3)

        var converter = try makeConverter()
        let original = try #require(converter.candidates(for: reading, leftContext: "").first)
        #expect(original != chosen)
        converter.learn(chosen, for: reading)
        #expect(converter.candidates(for: reading, leftContext: "").first == chosen)

        // IME を起動し直しても残る。
        converter = try makeConverter()
        #expect(converter.candidates(for: reading, leftContext: "").first == chosen)

        // ほかの範囲を変換したあとでも、前に選んだ候補を覚えられる。
        let second = try #require(
            converter.candidates(for: "こうえん", leftContext: "").dropFirst()
                .first { $0.readingCount == 4 })
        _ = converter.candidates(for: "いく", leftContext: "")
        converter.learn(second, for: "こうえん")
        #expect(converter.candidates(for: "こうえん", leftContext: "").first == second)

        // 起動直後でも消せる。
        converter = try makeConverter()
        converter.resetLearning()
        #expect(converter.candidates(for: reading, leftContext: "").first == original)
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path).isEmpty)
    }

    @Test(arguments: [nil, modelURL])
    func convertsReadingWithSpace(model: URL?) throws {
        let converter = try #require(
            AzooKeyConverter(dictionaryURL: dictionaryURL, modelURL: model, inferenceLimit: 5))
        // 打っている途中は、空白で終わることもある。
        for (reading, text) in [("きょうも いいてんき", "今日も いい天気"), ("きょうも ", "今日も ")] {
            let first = try #require(converter.candidates(for: reading, leftContext: "").first)
            #expect(first.text == text)
            #expect(first.readingCount == reading.count)
        }
        // 単語を消すときに、空白の前まで消さない。
        #expect(converter.lastWordCount(of: "きょうも ") == 1)
        #expect(converter.lastWordCount(of: "きょうも てんき") == 3)
    }

    /// macOSの「ユーザ辞書」も使い、同じ読みならユーザー辞書を優先する。
    @Test func usesSystemDictionary() throws {
        let fixture = try SystemDictionaryFixture()
        try fixture.add("もなか", "Monaca")
        try fixture.add("もなか", "モナカ号")
        try fixture.add("☻", "(^^)")
        let file = fixture.directory.appending(path: "dictionary.tsv")
        try Data("もなか\tモナカ号\n".utf8).write(to: file)
        let converter = try #require(
            AzooKeyConverter(
                dictionaryURL: dictionaryURL, userDictionaryURLs: [file],
                systemDictionaryURL: fixture.url))
        func texts(_ reading: String) -> [String] {
            converter.candidates(for: reading, leftContext: "").map(\.text)
        }
        #expect(texts("もなか").prefix(2) == ["モナカ号", "Monaca"])
        #expect(texts("もなかをつかう").contains { $0.contains("Monaca") })
        #expect(converter.predictions(for: "もな").contains { $0.text == "Monaca" })

        // あとから足した単語は、読み直すまで使わない。
        try fixture.add("もなか", "モナカ二号")
        #expect(!texts("もなか").contains("モナカ二号"))
        #expect(converter.reloadSystemDictionary())
        #expect(texts("もなか").prefix(3) == ["モナカ号", "Monaca", "モナカ二号"])
        // 読めなければ、前の内容を使い続ける。
        try fixture.execute("ALTER TABLE ZTEXTREPLACEMENTENTRY RENAME TO OTHER;")
        #expect(!converter.reloadSystemDictionary())
        #expect(texts("もなか").contains("モナカ二号"))
    }

    @Test(arguments: [nil, modelURL])
    func usesUserDictionary(model: URL?) throws {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "monaca-userdict-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appending(path: "dictionary.tsv")
        let local = directory.appending(path: "local.tsv")
        let converter = try #require(
            AzooKeyConverter(
                dictionaryURL: dictionaryURL, modelURL: model, inferenceLimit: 5,
                learningDirectoryURL: directory, userDictionaryURLs: [local, file]))
        func texts(_ reading: String) -> [String] {
            converter.candidates(for: reading, leftContext: "").map(\.text)
        }
        #expect(!texts("もなか").contains("Monaca"))
        // 変換器を作ったあとに書いても使われる。
        try Data("もなか\tMonaca\nもなか\tモナカ号\n".utf8).write(to: file)
        #expect(texts("もなか").prefix(2) == ["Monaca", "モナカ号"])
        #expect(texts("もなかをつかう").prefix(3).contains("Monacaを使う"))
        // 読みがカタカナで、「ー」を含んでいてもよい。
        let keys = [
            ("コマンド", "⌘"), ("シフト", "⇧"), ("オプション", "⌥"), ("コントロール", "⌃"),
            ("リターン", "↩"), ("エンター", "⌤"), ("バックスペース", "⌫"), ("デリート", "⌦"),
            ("エスケープ", "⎋"),
        ]
        try Data(keys.map { "\($0)\t\($1)\n" }.joined().utf8).write(to: local)
        for (reading, symbol) in keys {
            #expect(texts(reading.hiragana).first == symbol, "\(reading)")
        }
        #expect(converter.predictions(for: "こんとろー").contains { $0.text == "⌃" })
        // エンジンが返さない単語も、選べば学習する。
        converter.learn(
            ConversionCandidate(text: "バックスペース", readingCount: 7), for: "ばっくすぺーす")
        #expect(texts("ばっくすぺーす").prefix(2) == ["バックスペース", "⌫"])
        converter.learn(ConversionCandidate(text: "⌫", readingCount: 7), for: "ばっくすぺーす")
        #expect(texts("ばっくすぺーす").first == "⌫")
        // 両方の辞書を使い、先に渡したほうを優先する。
        try Data("もなか\tモナカ号\nあいえむい\tIME\n".utf8).write(to: local)
        #expect(texts("もなか").prefix(2) == ["モナカ号", "Monaca"])
        #expect(texts("あいえむい").first == "IME")
        try FileManager.default.removeItem(at: local)
        #expect(texts("もなか").prefix(2) == ["Monaca", "モナカ号"])
        // 前回選んだ候補は、ユーザー辞書より優先される。
        converter.learn(
            try #require(
                converter.candidates(for: "もなか", leftContext: "").first { $0.text == "最中" }),
            for: "もなか")
        #expect(texts("もなか").prefix(2) == ["最中", "Monaca"])
    }

    /// エンジンは学習した文を 1 語として返すため、文節の切れ目が消える。
    @Test(arguments: [nil, modelURL])
    func keepsClausesAfterLearning(model: URL?) throws {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "monaca-clauses-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let converter = try #require(
            AzooKeyConverter(
                dictionaryURL: dictionaryURL, modelURL: model, inferenceLimit: 5,
                learningDirectoryURL: directory))
        // 「です」が付くと、辞書に 1 語では載っていない。
        let reading = "きょうもいいてんきです"
        for _ in 0..<2 {
            let candidate = try #require(
                converter.candidates(for: reading, leftContext: "")
                    .first { $0.text == "今日もいい天気です" })
            let refined = converter.refiningClauses(of: candidate, for: reading)
            #expect(refined.text == candidate.text)
            #expect(refined.firstClauseCount == 4)
            #expect(refined.clauses.map(\.text) == ["今日も", "いい天気です"])
            #expect(converter.lastWordCount(of: reading) == 2)
            #expect(converter.lastWordCount(of: "きょうもいいてんき") == 5)
            // 内訳を直した候補でも学習でき、そのあとも先頭に出る。
            converter.learn(refined, for: reading)
            #expect(
                converter.candidates(for: reading, leftContext: "").first?.text == "今日もいい天気です")
        }

        var session = InputSession(converter: converter)
        for character in "kyoumoiitenkidesu" { _ = session.handle(.character(character)) }
        _ = session.handle(.controlSpace)
        _ = session.handle(.forward)
        #expect(session.markedText == "今日もいい天気です")
        #expect(session.selectedText == "いい天気です")
        _ = session.handle(.backspace)
        _ = session.handle(.deleteWord)
        // 辞書では「天気です」が 1 語。
        #expect(session.markedText == "今日もいい")
    }

    /// 辞書には「今日もいい天気」が 1 語で載っている。
    @Test(arguments: [nil, modelURL])
    func splitsPhrasesRegisteredAsOneWord(model: URL?) throws {
        let converter = try #require(
            AzooKeyConverter(dictionaryURL: dictionaryURL, modelURL: model, inferenceLimit: 5))
        func refined(_ reading: String, _ text: String) throws -> ConversionCandidate {
            let candidate = try #require(
                converter.candidates(for: reading, leftContext: "").first { $0.text == text })
            return converter.refiningClauses(of: candidate, for: reading)
        }
        let phrase = try refined("きょうもいいてんき", "今日もいい天気")
        #expect(phrase.clauses.map(\.text) == ["今日も", "いい天気"])
        #expect(phrase.firstClauseCount == 4)
        #expect(converter.lastWordCount(of: "きょうもいいてんき") == 5)
        // 1 語のままであるべきもの。
        for (reading, text) in [
            ("たのしい", "楽しい"), ("がっこう", "学校"), ("あたらしい", "新しい"), ("ともだち", "友達"),
            ("こども", "子供"), ("もうしこみ", "申し込み"),
        ] {
            #expect(try refined(reading, text).clauses.isEmpty, "\(text)")
        }
    }

    @Test func predictsAndLearns() throws {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "monaca-predict-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appending(path: "dictionary.tsv")
        let converter = try #require(
            AzooKeyConverter(
                dictionaryURL: dictionaryURL, learningDirectoryURL: directory,
                userDictionaryURLs: [file]))
        let phrase = Prediction(text: "今日もいい天気", reading: "きょうもいいてんき")
        #expect(converter.predictions(for: "きょうもいい").contains(phrase))
        // 打った読みで終わるものは予測ではない。
        #expect(!converter.predictions(for: "きょうもいいてんき").contains(phrase))

        // 覚えた候補は、短い読みでも先頭に出る。途中までの読みの変換結果には影響しない。
        #expect(converter.predictions(for: "きょう").first != phrase)
        let original = converter.candidates(for: "きょうも", leftContext: "").first
        converter.learn(phrase)
        #expect(converter.predictions(for: "きょう").first == phrase)
        #expect(converter.candidates(for: "きょうも", leftContext: "").first == original)

        try Data("もなかあいす\tMonacaアイス\n".utf8).write(to: file)
        #expect(converter.predictions(for: "もなか").first?.text == "Monacaアイス")

        // 前に選んだ日付は、別の日には誤りになる。
        converter.learn(Prediction(text: "2026/12/29", reading: "きょうのひづけ"))
        #expect(!converter.predictions(for: "きょうの").contains { $0.text.contains("2026") })

        converter.resetLearning()
        #expect(converter.predictions(for: "きょう").first != phrase)
    }

    /// 記号は、打ったとおりの全角のまま変換結果に残る。
    @Test func keepsFullwidthSymbols() throws {
        let converter = try #require(
            AzooKeyConverter(
                dictionaryURL: dictionaryURL, modelURL: modelURL, inferenceLimit: 5))
        for symbol in "＠＃＄％＾＆＊（）｛｝＜＞＿＝＋｜＼￥；：”’｀" {
            for (reading, expected) in [
                ("\(symbol)", "\(symbol)"),
                ("\(symbol)きょうもいいてんき", "\(symbol)今日もいい天気"),
                ("きょうもいいてんき\(symbol)", "今日もいい天気\(symbol)"),
            ] {
                let candidates = converter.candidates(for: reading, leftContext: "")
                #expect(candidates.first?.text == expected, "\(candidates.prefix(4).map(\.text))")
                #expect(candidates.first?.readingCount == reading.count)
            }
        }
    }

    /// 大文字の英単語は、ライブ変換で別の表記にならない。
    @Test(arguments: [
        ("URL", "URL"), ("PDF", "PDF"), ("AI", "AI"), ("IME", "IME"), ("NG", "NG"),
        ("URLをひらく", "URLを開く"),
    ])
    func keepsUppercaseWords(reading: String, expected: String) throws {
        let converter = try #require(
            AzooKeyConverter(dictionaryURL: dictionaryURL, modelURL: modelURL, inferenceLimit: 5))
        let candidates = converter.candidates(for: reading, leftContext: "")
        #expect(candidates.first?.text == expected, "\(candidates.prefix(8).map(\.text))")
        #expect(candidates.first?.readingCount == reading.count)
    }
}

@Test func offersMoreCandidatesByReplacingOneClause() throws {
    let directory = FileManager.default.temporaryDirectory
        .appending(path: UUID().uuidString, directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let converter = try #require(
        AzooKeyConverter(dictionaryURL: dictionaryURL, learningDirectoryURL: directory))
    let reading = "かんじへんかんこうほ"
    let texts = converter.candidates(for: reading, leftContext: "").map(\.text)
    let more = converter.moreCandidates(for: reading)
    #expect(more.allSatisfy { $0.readingCount == reading.count })
    let chosen = try #require(more.first { $0.text == "監事返還候補" })
    #expect(!texts.contains(chosen.text))

    // 一度選べば、次からは広げなくても出る。
    converter.learn(chosen, for: reading)
    #expect(converter.candidates(for: reading, leftContext: "").first?.text == chosen.text)
    // 学習したあとも、文節に分けて広げられる。
    #expect(converter.moreCandidates(for: reading).contains { $0.text == "完治返還候補" })
}
