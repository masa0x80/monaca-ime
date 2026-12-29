/// IME が受け取るキー。
public enum InputKey: Equatable, Sendable {
    case character(Character)
    case space
    case enter
    case backspace
    case escape
    case up
    case down
    /// 変換範囲を伸ばす、縮める。
    case expand
    case shrink
    /// 文字種を直接指定して変換する。
    case convert(CharacterForm)
    /// Command、Control、Option を伴うキー。
    case shortcut
    /// 左右の矢印や Tab など、そのほかのキー。
    case other
}

public struct InputResponse: Equatable, Sendable {
    /// true ならアプリにはキーを渡さない。
    public var consumed: Bool
    /// アプリに挿入する文字列。未確定文字の表示を更新する前に挿入する。
    public var commit: String?

    public init(consumed: Bool, commit: String? = nil) {
        self.consumed = consumed
        self.commit = commit
    }
}

/// 1 つの入力欄に対する状態遷移。
public struct InputSession {
    private let converter: any KanaKanjiConverting
    private var composer = RomajiComposer()
    /// nil なら入力中、値があれば候補選択中。
    private var selection: CandidateSelection?
    private var live = LiveConversion()

    public init(converter: any KanaKanjiConverting) {
        self.converter = converter
    }

    public var isComposing: Bool { selection != nil || !composer.isEmpty }
    public var markedText: String {
        selection.map { $0.selected.text + $0.rest } ?? live.apply(to: composer.displayText)
    }
    /// markedText のうち、選択中の候補が占める先頭部分。
    public var selectedText: String? { selection?.selected.text }
    public var candidatePage: CandidatePage? {
        selection.flatMap { $0.isDirect ? nil : $0.page }
    }

    /// ライブ変換で、まだ変換していない読みがあるか。
    public var needsLiveConversion: Bool {
        selection == nil && live.needsUpdate(for: composer.kana)
    }

    /// 入力中の読みを変換し、markedText に反映する。末尾のローマ字は変換しない。
    ///
    /// 変換には時間がかかるため、handle(_:leftContext:) では行わず、打鍵の合間に呼んでもらう。
    public mutating func updateLiveConversion(leftContext: String) {
        guard needsLiveConversion else { return }
        let reading = composer.kana
        let candidate = converter.candidates(for: reading, leftContext: leftContext)
            .first { $0.readingCount == reading.count && !$0.text.isEmpty }
        live.record(candidate?.text ?? reading, readingCount: reading.count)
    }

    /// - Parameter leftContext: 未確定文字の直前にある文字列。変換するときだけ呼ばれる。
    public mutating func handle(
        _ key: InputKey, leftContext: () -> String = { "" }
    ) -> InputResponse {
        if selection != nil { return handleWhileSelecting(key, leftContext: leftContext) }

        if case .character(let character) = key, isComposing || Self.startsComposition(character) {
            composer.append(character)
            return InputResponse(consumed: true)
        }
        guard isComposing else { return InputResponse(consumed: false) }

        switch key {
        case .space:
            startSelection(source: composer.flushed, leftContext: leftContext())
        case .convert(let form):
            let source = composer.flushed
            convert(source, count: source.kana.count, to: form, current: source.kana)
        case .enter:
            return InputResponse(consumed: true, commit: commit())
        case .backspace:
            composer.deleteBackward()
            if composer.isEmpty { clear() } else { live.truncate(to: composer.kana.count) }
        case .escape:
            if live.isShown { live.suspend() } else { clear() }
        case .shortcut:
            // 入力中の文字を失わないよう確定してから、ショートカットをアプリに渡す。
            return InputResponse(consumed: false, commit: commit())
        case .up, .down, .expand, .shrink, .other, .character:
            // 未確定文字を壊さないよう受け止める。
            break
        }
        return InputResponse(consumed: true)
    }

    private mutating func handleWhileSelecting(
        _ key: InputKey, leftContext: () -> String
    ) -> InputResponse {
        switch key {
        case .space where selection?.isDirect == true,
            .up where selection?.isDirect == true,
            .down where selection?.isDirect == true:
            // 候補の一覧がないので、同じ範囲を普通に変換する。
            resize(to: selection?.selected.readingCount, leftContext: leftContext)
        case .convert(let form):
            if let selection {
                convert(
                    selection.source, count: selection.selected.readingCount, to: form,
                    current: selection.selected.text)
            }
        case .space, .down:
            selection?.move(by: 1)
        case .up:
            selection?.move(by: -1)
        case .expand:
            resize(to: selection?.expandedCount, leftContext: leftContext)
        case .shrink:
            resize(to: selection?.shrunkCount, leftContext: leftContext)
        case .enter:
            return InputResponse(consumed: true, commit: commitSelected(leftContext: leftContext))
        case .backspace, .escape:
            // 読みに戻す。
            composer = RomajiComposer(text: selection?.source ?? KanaText())
            selection = nil
            live.suspend()
        case .shortcut:
            learnSelected()
            return InputResponse(consumed: false, commit: commit())
        case .character(let character):
            if let number = character.wholeNumberValue, selection?.isDirect == false {
                guard selection?.select(number: number) == true else { break }
                return InputResponse(consumed: true, commit: commitSelected(leftContext: leftContext))
            }
            // 続けて打ち始めたら、表示どおりに確定して次の入力に移る。
            learnSelected()
            let text = commit()
            return InputResponse(consumed: handle(key).consumed, commit: text)
        case .other:
            break
        }
        return InputResponse(consumed: true)
    }

    /// 表示中の未確定文字をすべて取り出して空にする。未確定文字がなければ nil。
    /// キー操作で選んだとは限らないため、学習はしない。
    public mutating func commit() -> String? {
        guard isComposing else { return nil }
        let text = selection == nil ? live.apply(to: composer.committedText) : markedText
        clear()
        return text
    }

    private mutating func clear() {
        composer = RomajiComposer()
        selection = nil
        live = LiveConversion()
    }

    /// 選択中の候補だけを確定し、残りの読みがあれば続けて変換する。
    private mutating func commitSelected(leftContext: () -> String) -> String? {
        guard let current = selection else { return nil }
        learnSelected()
        clear()
        if !current.rest.isEmpty {
            // 今から確定する文字は、まだアプリ側の文字列に入っていない。
            startSelection(
                source: current.source.split(at: current.selected.readingCount).tail,
                leftContext: leftContext() + current.selected.text)
        }
        return current.selected.text
    }

    /// 読みの先頭 count 文字だけを変換し直す。nil なら何もしない。
    private mutating func resize(to count: Int?, leftContext: () -> String) {
        guard let count, let source = selection?.source else { return }
        selection = CandidateSelection(
            source: source,
            candidates: converter.candidates(
                for: String(source.kana.prefix(count)), leftContext: leftContext()),
            resizedCount: count)
    }

    /// 読みの先頭 count 文字を、指定した文字種にする。
    private mutating func convert(
        _ source: KanaText, count: Int, to form: CharacterForm, current: String
    ) {
        let text = form.apply(to: source.split(at: count).head, current: current)
        composer = RomajiComposer()
        selection = CandidateSelection(source: source, directText: text, count: count)
    }

    private func learnSelected() {
        // 直接変換した文字列は変換エンジンの候補ではないため、学習できない。
        if let selection, !selection.isDirect { converter.learn(selection.selected) }
    }

    private mutating func startSelection(source: KanaText, leftContext: String) {
        selection = CandidateSelection(
            source: source,
            candidates: converter.candidates(for: source.kana, leftContext: leftContext))
    }

    private static func startsComposition(_ character: Character) -> Bool {
        let key = String(character)
        return RomajiTable.entries[key] != nil || RomajiTable.prefixes.contains(key)
    }
}
