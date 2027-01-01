import AppKit
import Carbon
import InputMethodKit
import MonacaConversion
import MonacaCore
import UniformTypeIdentifiers

/// 入力欄ごとに IMKServer が生成する。Info.plist の InputMethodServerControllerClass と名前を揃える。
@objc(MonacaInputController)
final class MonacaInputController: IMKInputController {
    private static let noReplacement = NSRange(location: NSNotFound, length: 0)
    /// 打ち間違いを調べるときに、続けて調べる読みの数。1 つ約 20ms かかり、その間は次のキーを待たせる。
    private static let typoCorrectionLimit = 2
    /// 入力を始めるたびに読み直す。
    private var configuration = Configuration()
    /// 最後にキーが押された時刻。
    private var lastKeyTime: TimeInterval = 0
    private var session = InputSession(converter: Converter.shared)

    override func handle(_ event: NSEvent!, client sender: Any!) -> Bool {
        guard let event, event.type == .keyDown, let client = sender as? IMKTextInput else {
            return false
        }
        // 「英数」「かな」は 0x10（Ctrl+P）の文字を持ち、ターミナルでは上矢印相当になるので、アプリに渡さない。
        if event.keyCode == 102 || event.keyCode == 104 { return true }
        cancelPendingUpdate()
        lastKeyTime = ProcessInfo.processInfo.systemUptime
        session.usesPrediction = Settings.isPredictionEnabled
        session.correctsTypos = Settings.isTypoCorrectionEnabled
        let wasComposing = session.isComposing
        let response = session.handle(InputKey(event)) { Self.leftContext(in: client) }
        if let text = response.commit {
            client.insertText(text, replacementRange: Self.noReplacement)
        }
        // 確定で未確定文字は消えるので、続きがあるときだけ表示し直す。
        if session.isComposing || (wasComposing && response.commit == nil) {
            updateMarkedText(in: client)
        }
        updateCandidatePanel(in: client)
        SystemShortcut.suspend(session.isComposing)
        if !wasComposing, session.isComposing { configuration = Settings.configuration }
        scheduleUpdate()
        return response.consumed
    }

    private var needsLiveConversion: Bool {
        Settings.isLiveConversionEnabled && session.needsLiveConversion
    }

    /// 残っている処理があれば、打鍵が途切れるのを待って行う。
    private func scheduleUpdate() {
        let pause: Int
        if needsLiveConversion || session.needsPredictions || session.isTypoCorrectionOverdue {
            pause = configuration.conversionDelay
        } else if session.needsTypoCorrection {
            pause = max(configuration.typoCorrectionDelay, configuration.conversionDelay)
        } else {
            return
        }
        let elapsed = ProcessInfo.processInfo.systemUptime - lastKeyTime
        perform(
            #selector(updateAfterPause), with: nil,
            afterDelay: max(Double(pause) / 1000 - elapsed, 0), inModes: [.common])
    }

    @objc private func updateAfterPause() {
        guard let client = client() else { return }
        if needsLiveConversion {
            session.updateLiveConversion(leftContext: Self.leftContext(in: client))
            updateMarkedText(in: client)
        } else if session.needsPredictions {
            session.updatePredictions()
            updateCandidatePanel(in: client)
        } else if session.needsTypoCorrection {
            let shown = session.markedText
            session.updateTypoCorrection(
                leftContext: Self.leftContext(in: client), limit: Self.typoCorrectionLimit)
            if session.markedText != shown { updateMarkedText(in: client) }
        }
        // 続けて行うと待たせる時間が延びるので、間に打たれたキーを先に受け取る。
        scheduleUpdate()
    }

    private func cancelPendingUpdate() {
        NSObject.cancelPreviousPerformRequests(
            withTarget: self, selector: #selector(updateAfterPause), object: nil)
    }

    /// フォーカス移動やクリックなどで、システムから確定を求められたとき。
    override func commitComposition(_ sender: Any!) {
        cancelPendingUpdate()
        defer { SystemShortcut.suspend(false) }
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

    /// 入力メニューに出す項目。
    override func menu() -> NSMenu! {
        let menu = NSMenu()
        for (title, action, isOn) in [
            ("ライブ変換", #selector(toggleLiveConversion(_:)), Settings.isLiveConversionEnabled),
            ("予測変換", #selector(togglePrediction(_:)), Settings.isPredictionEnabled),
            (
                "打ち間違いの訂正", #selector(toggleTypoCorrection(_:)),
                Settings.isTypoCorrectionEnabled
            ),
        ] {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
            item.target = self
            item.state = isOn ? .on : .off
            menu.addItem(item)
        }
        menu.addItem(.separator())
        for (title, action) in [
            ("ユーザー辞書を開く", #selector(openUserDictionary(_:))),
            ("ローカル辞書を開く", #selector(openLocalDictionary(_:))),
            ("macOSの辞書から読み込む", #selector(reloadSystemDictionary(_:))),
            ("学習をリセット…", #selector(resetLearning(_:))),
        ] {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
            item.target = self
            menu.addItem(item)
        }
        return menu
    }

    @objc private func toggleLiveConversion(_ sender: Any?) {
        Settings.isLiveConversionEnabled.toggle()
    }

    @objc private func togglePrediction(_ sender: Any?) {
        Settings.isPredictionEnabled.toggle()
    }

    @objc private func toggleTypoCorrection(_ sender: Any?) {
        Settings.isTypoCorrectionEnabled.toggle()
    }

    @objc private func openUserDictionary(_ sender: Any?) {
        Self.openDictionary(at: Converter.userDictionaryURL)
    }

    @objc private func openLocalDictionary(_ sender: Any?) {
        Self.openDictionary(at: Converter.localDictionaryURL)
    }

    /// なければ説明付きで作ってから開く。
    private static func openDictionary(at url: URL) {
        try? FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        // すでにあれば失敗して、中身はそのまま残る。
        try? Data(UserDictionary.template.utf8).write(to: url, options: .withoutOverwriting)
        // .tsv は表計算アプリに関連付いていることが多いので、テキストエディターで開く。
        guard let editor = NSWorkspace.shared.urlForApplication(toOpen: UTType.plainText) else {
            NSWorkspace.shared.open(url)
            return
        }
        NSWorkspace.shared.open(
            [url], withApplicationAt: editor, configuration: NSWorkspace.OpenConfiguration())
    }

    @objc private func reloadSystemDictionary(_ sender: Any?) {
        guard !Converter.shared.reloadSystemDictionary() else { return }
        MainActor.assumeIsolated {
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = "macOSのユーザ辞書を読み込めませんでした"
            alert.informativeText = "前に読み込んだ単語は、そのまま使えます。"
            NSApplication.shared.activate()
            alert.runModal()
        }
    }

    @objc private func resetLearning(_ sender: Any?) {
        MainActor.assumeIsolated {
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = "学習した内容をすべて消しますか？"
            alert.informativeText = "これまでに選んだ候補の記録が消えます。元には戻せません。"
            alert.addButton(withTitle: "キャンセル")
            alert.addButton(withTitle: "消す").hasDestructiveAction = true
            NSApplication.shared.activate()
            if alert.runModal() == .alertSecondButtonReturn { Converter.shared.resetLearning() }
        }
    }

    /// 未確定文字の直前にある、同じ行の文字列。読み取れないアプリでは空。
    private static func leftContext(in client: IMKTextInput) -> String {
        let marked = client.markedRange()
        let end = marked.location != NSNotFound ? marked.location : client.selectedRange().location
        guard end != NSNotFound, end > 0 else { return "" }
        let length = min(end, 40)
        let range = NSRange(location: end - length, length: length)
        let text = client.attributedSubstring(from: range)?.string ?? ""
        return text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).last
            .map(String.init) ?? ""
    }

    /// システム設定のアクセントカラー。別のプロセスに渡すので、具体的な色に直しておく。
    private static var accentColor: NSColor {
        NSColor.controlAccentColor.usingColorSpace(.sRGB) ?? .controlAccentColor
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
            attributes: [
                .underlineStyle: NSUnderlineStyle.single.rawValue,
                .markedClauseSegment: kTSMHiliteConvertedText,
            ]
        )
        let active = NSRange(
            location: session.leadingText.utf16.count, length: session.activeText.utf16.count)
        let isSelecting = session.selectedText != nil
        marked.addAttributes(
            [
                .underlineColor: Self.accentColor,
                .underlineStyle: NSUnderlineStyle.thick.rawValue,
                // 範囲の区切りをアプリに伝える。
                .markedClauseSegment:
                    isSelecting ? kTSMHiliteSelectedConvertedText : kTSMHiliteSelectedRawText,
            ], range: active)
        client.setMarkedText(
            marked,
            selectionRange: NSRange(location: session.textBeforeCursor.utf16.count, length: 0),
            replacementRange: Self.noReplacement
        )
    }

    private func updateCandidatePanel(in client: IMKTextInput) {
        let page = session.candidatePage
        let reading = session.editedReading
        var lineRect = NSRect.zero
        var level = NSWindow.Level.popUpMenu
        if page != nil || reading != nil {
            let index = session.leadingText.utf16.count
            _ = client.attributes(forCharacterIndex: index, lineHeightRectangle: &lineRect)
            if lineRect == .zero, index > 0 {
                // 途中の位置を答えられないアプリでは、先頭に出す。
                _ = client.attributes(forCharacterIndex: 0, lineHeightRectangle: &lineRect)
            }
            level = NSWindow.Level(rawValue: max(level.rawValue, Int(client.windowLevel()) + 1))
        }
        MainActor.assumeIsolated {
            if let page {
                CandidatePanel.shared.show(page, near: lineRect, level: level)
            } else if let reading {
                CandidatePanel.shared.show(reading, near: lineRect, level: level)
            } else {
                CandidatePanel.shared.hide()
            }
        }
    }
}

extension InputKey {
    init(_ event: NSEvent) {
        let modifiers = event.modifierFlags.intersection([.command, .control, .option, .shift])
        switch (modifiers, event.keyCode, event.charactersIgnoringModifiers?.lowercased()) {
        case (.shift, 124, _), (.control, _, "o"):
            self = .expand
            return
        case (.shift, 49, _):
            self = .shiftSpace
            return
        case (.control, 36, _), (.control, 76, _):
            self = .controlEnter
            return
        case (.control, 49, _):
            self = .controlSpace
            return
        case (.shift, 48, _):
            self = .up
            return
        case (.shift, 123, _), (.control, _, "i"):
            self = .shrink
            return
        case (.control, _, "n"):
            self = .down
            return
        case (.control, _, "p"):
            self = .up
            return
        case (.control, _, "f"):
            self = .forward
            return
        case (.control, _, "b"):
            self = .backward
            return
        case (.control, _, "a"):
            self = .moveToStart
            return
        case (.control, _, "e"):
            self = .moveToEnd
            return
        case (.control, _, "d"):
            self = .deleteForward
            return
        case (.control, _, "w"):
            self = .deleteWord
            return
        case (.control, _, "h"):
            self = .backspace
            return
        case (.control, _, "j"):
            self = .convert(.hiragana)
            return
        case (.control, _, "k"):
            self = .convert(.katakana)
            return
        case (.control, _, "l"):
            self = .convert(.fullwidthAlphanumeric)
            return
        case (.control, _, ";"):
            self = .convert(.halfwidth)
            return
        default: break
        }
        if !event.modifierFlags.isDisjoint(with: [.command, .control, .option]) {
            self = .shortcut
            return
        }
        switch event.keyCode {
        case 36, 76: self = .enter
        case 48: self = .tab
        case 49: self = .space
        case 51: self = .backspace
        case 53: self = .escape
        case 117: self = .deleteForward
        case 125: self = .down
        case 126: self = .up
        default:
            if let characters = event.characters, characters.count == 1,
                let character = characters.first,
                // JIS キーボードの「¥」は ASCII ではない。
                character == "¥" || character.asciiValue.map((0x21...0x7E).contains) == true
            {
                self = .character(character)
            } else {
                self = .other
            }
        }
    }
}
