import AppKit
import InputMethodKit
import MonacaCore

/// 入力欄ごとに IMKServer が生成する。Info.plist の InputMethodServerControllerClass と名前を揃える。
@objc(MonacaInputController)
final class MonacaInputController: IMKInputController {
    private static let noReplacement = NSRange(location: NSNotFound, length: 0)
    private var session = InputSession(converter: Converter.shared)

    override func handle(_ event: NSEvent!, client sender: Any!) -> Bool {
        guard let event, event.type == .keyDown, let client = sender as? IMKTextInput else {
            return false
        }
        let wasComposing = session.isComposing
        let response = session.handle(InputKey(event))
        if let text = response.commit {
            client.insertText(text, replacementRange: Self.noReplacement)
        }
        // 確定で未確定文字は消えるので、続きがあるときだけ表示し直す。
        if session.isComposing || (wasComposing && response.commit == nil) {
            updateMarkedText(in: client)
        }
        updateCandidatePanel(in: client)
        return response.consumed
    }

    /// フォーカス移動やクリックなどで、システムから確定を求められたとき。
    override func commitComposition(_ sender: Any!) {
        guard let text = session.commit() else { return }
        let client = (sender as? IMKTextInput) ?? self.client()
        client?.insertText(text, replacementRange: Self.noReplacement)
        MainActor.assumeIsolated { CandidatePanel.shared.hide() }
    }

    override func deactivateServer(_ sender: Any!) {
        commitComposition(sender)
        MainActor.assumeIsolated { CandidatePanel.shared.hide() }
        super.deactivateServer(sender)
    }

    private func updateMarkedText(in client: IMKTextInput) {
        let text = session.markedText
        guard !text.isEmpty else {
            // 取り消し。Chromium では、このあと unmarkText が呼ばれると元の文字が確定されてしまう。
            // 属性付きの空文字列ではなく、ただの空文字列を渡す。
            client.setMarkedText(
                "",
                selectionRange: NSRange(location: 0, length: 0),
                replacementRange: Self.noReplacement
            )
            return
        }
        let marked = NSMutableAttributedString(
            string: text,
            attributes: [.underlineStyle: NSUnderlineStyle.single.rawValue]
        )
        if let selected = session.selectedText {
            marked.addAttribute(
                .underlineStyle, value: NSUnderlineStyle.thick.rawValue,
                range: NSRange(location: 0, length: selected.utf16.count))
        }
        client.setMarkedText(
            marked,
            selectionRange: NSRange(location: text.utf16.count, length: 0),
            replacementRange: Self.noReplacement
        )
    }

    private func updateCandidatePanel(in client: IMKTextInput) {
        let page = session.candidatePage
        var lineRect = NSRect.zero
        var level = NSWindow.Level.popUpMenu
        if page != nil {
            _ = client.attributes(forCharacterIndex: 0, lineHeightRectangle: &lineRect)
            level = NSWindow.Level(rawValue: max(level.rawValue, Int(client.windowLevel()) + 1))
        }
        MainActor.assumeIsolated {
            if let page {
                CandidatePanel.shared.show(page, near: lineRect, level: level)
            } else {
                CandidatePanel.shared.hide()
            }
        }
    }
}

extension InputKey {
    init(_ event: NSEvent) {
        if !event.modifierFlags.isDisjoint(with: [.command, .control, .option]) {
            self = .shortcut
            return
        }
        switch event.keyCode {
        case 36, 76: self = .enter
        case 49: self = .space
        case 51: self = .backspace
        case 53: self = .escape
        case 125: self = .down
        case 126: self = .up
        default:
            if let characters = event.characters, characters.count == 1,
                let character = characters.first, let ascii = character.asciiValue,
                (0x21...0x7E).contains(ascii)
            {
                self = .character(character)
            } else {
                self = .other
            }
        }
    }
}
