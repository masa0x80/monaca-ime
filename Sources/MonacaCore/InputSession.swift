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

    public init(converter: any KanaKanjiConverting) {
        self.converter = converter
    }

    public var isComposing: Bool { selection != nil || !composer.isEmpty }
    public var markedText: String {
        selection.map { $0.selected.text + $0.rest } ?? composer.displayText
    }
    /// markedText のうち、選択中の候補が占める先頭部分。
    public var selectedText: String? { selection?.selected.text }
    public var candidatePage: CandidatePage? { selection?.page }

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
            startSelection(reading: composer.committedText, leftContext: leftContext())
        case .enter:
            return InputResponse(consumed: true, commit: commit())
        case .backspace:
            composer.deleteBackward()
        case .escape:
            composer = RomajiComposer()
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
            composer = RomajiComposer(kana: selection?.reading ?? "")
            selection = nil
        case .shortcut:
            learnSelected()
            return InputResponse(consumed: false, commit: commit())
        case .character(let character):
            if let number = character.wholeNumberValue {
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
        let text = selection == nil ? composer.committedText : markedText
        composer = RomajiComposer()
        selection = nil
        return text
    }

    /// 選択中の候補だけを確定し、残りの読みがあれば続けて変換する。
    private mutating func commitSelected(leftContext: () -> String) -> String? {
        guard let current = selection else { return nil }
        learnSelected()
        composer = RomajiComposer()
        selection = nil
        if !current.rest.isEmpty {
            // 今から確定する文字は、まだアプリ側の文字列に入っていない。
            startSelection(
                reading: current.rest, leftContext: leftContext() + current.selected.text)
        }
        return current.selected.text
    }

    /// 読みの先頭 count 文字だけを変換し直す。nil なら何もしない。
    private mutating func resize(to count: Int?, leftContext: () -> String) {
        guard let count, let reading = selection?.reading else { return }
        selection = CandidateSelection(
            reading: reading,
            candidates: converter.candidates(
                for: String(reading.prefix(count)), leftContext: leftContext()),
            resizedCount: count)
    }

    private func learnSelected() {
        if let selection { converter.learn(selection.selected) }
    }

    private mutating func startSelection(reading: String, leftContext: String) {
        selection = CandidateSelection(
            reading: reading,
            candidates: converter.candidates(for: reading, leftContext: leftContext))
    }

    private static func startsComposition(_ character: Character) -> Bool {
        let key = String(character)
        return RomajiTable.entries[key] != nil || RomajiTable.prefixes.contains(key)
    }
}
