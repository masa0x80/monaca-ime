/// IME が受け取るキー。
public enum InputKey: Equatable, Sendable {
    case character(Character)
    /// 入力中は空白を挟み、候補の選択中は次の候補に移る。未確定文字がなければ、全角スペースを入力する。
    case space
    /// 候補の選択中は up、入力中は space と同じ。未確定文字がなければ、半角スペースを入力する。
    case shiftSpace
    /// 入力中は変換し、候補の選択中は次の候補に移る。
    case controlSpace
    /// 候補の選択中は、操作中の範囲までを確定して次の範囲に移る。入力中は、すべて確定する。
    case enter
    /// どの範囲を操作していても、表示どおりにすべて確定する。
    case controlEnter
    case backspace
    /// カーソルの直後の 1 文字を消す。
    case deleteForward
    /// カーソルの直前の単語を消す。
    case deleteWord
    case escape
    /// 予測候補を選び始める。選択中は次の予測候補に移る。
    case tab
    case up
    case down
    /// 変換範囲を伸ばす、縮める。
    case expand
    case shrink
    /// 候補選択中は前後の変換範囲に移る。入力中はカーソルを 1 文字動かす。
    /// カーソルが末尾にあるときの forward は、変換を始める。
    case forward
    case backward
    /// 読みの先頭、末尾にカーソルを動かす。
    case moveToStart
    case moveToEnd
    /// 文字種を直接指定して変換する。
    case convert(CharacterForm)
    /// Command、Control、Option を伴うキー。
    case shortcut
    /// 左右の矢印など、そのほかのキー。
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

/// 編集中の読みを、カーソルの前後に分けたもの。
public struct EditedReading: Equatable, Sendable {
    public var beforeCursor: String
    public var afterCursor: String
}

/// 1 つの入力欄に対する状態遷移。
///
/// 未確定文字は「前の範囲、操作中の範囲、後ろの範囲」の順に並ぶ。
/// 操作中の範囲は、selection があれば候補選択中、なければ入力中。
/// 入力中は predictions に予測候補があり、その中から選んでいることもある。
public struct InputSession {
    private let converter: any KanaKanjiConverting
    private var before: [Segment] = []
    private var composer = RomajiComposer()
    private var selection: CandidateSelection?
    private var live = LiveConversion()
    private var corrector = TypoCorrector()
    private var predictions = PredictionList()
    private var after: [Segment] = []
    /// 入力中に予測候補を出すか。
    public var usesPrediction = true
    /// 打ち間違いを直して変換するか。
    public var correctsTypos = true

    public init(converter: any KanaKanjiConverting) {
        self.converter = converter
    }

    public var isComposing: Bool { selection != nil || !composer.isEmpty || hasSurroundings }
    public var markedText: String { before.text + currentText + after.text }
    /// markedText のうち、操作中の範囲より前にある部分。
    public var leadingText: String { before.text }
    /// 選択中の候補か予測候補。markedText の中で leadingText の直後にある。
    public var selectedText: String? { selection?.selected.text ?? predictions.selected?.text }
    /// 選択中の候補か、入力中の読み。markedText の中で leadingText の直後にある。
    public var activeText: String { selectedText ?? currentText }
    /// markedText のうち、カーソルより前にある部分。
    public var textBeforeCursor: String {
        guard selectedText == nil else { return markedText }
        // ライブ変換を表示している間、カーソルは必ず末尾にある。
        return before.text
            + (composer.isCursorAtEnd ? currentText : composer.textBeforeCursor)
    }
    public var candidatePage: CandidatePage? {
        guard let selection else { return predictions.page }
        return selection.isDirect ? nil : selection.page
    }

    /// カーソルが未確定文字の途中にあるときの、編集中の読み。
    /// 途中のカーソルを表示しないアプリがあるので、候補ウィンドウで見せる。
    public var editedReading: EditedReading? {
        guard selection == nil, !composer.isEmpty,
            !composer.isCursorAtEnd || !after.isEmpty
        else { return nil }
        return EditedReading(
            beforeCursor: composer.textBeforeCursor, afterCursor: composer.textAfterCursor)
    }

    private var hasSurroundings: Bool { !before.isEmpty || !after.isEmpty }
    private var currentText: String {
        selection.map { $0.selected.text + $0.rest } ?? predictions.selected?.text
            ?? live.apply(to: composer.displayText)
    }

    /// ライブ変換で、まだ変換していない読みがあるか。
    public var needsLiveConversion: Bool {
        selectedText == nil && live.needsUpdate(for: composer.kana)
    }

    /// 今の読みに対する予測候補を、まだ求めていないか。
    public var needsPredictions: Bool {
        canPredict && !predictions.isSelecting && predictions.reading != composer.kana
    }

    /// 続きを補えるのは、未確定文字の末尾に入力しているときだけ。
    private var canPredict: Bool {
        usesPrediction && selection == nil && after.isEmpty && composer.isCursorAtEnd
            && composer.kana.count >= PredictionList.minimumReadingCount
    }

    /// 予測候補を求め、candidatePage に反映する。ライブ変換と同じく、打鍵の合間に呼んでもらう。
    public mutating func updatePredictions() {
        guard needsPredictions else { return }
        let reading = composer.kana
        predictions = PredictionList(converter.predictions(for: reading), for: reading)
    }

    /// 読みが変わったあと、合わなくなった予測候補を片付ける。
    private mutating func discardStalePredictions() {
        guard !predictions.isSelecting else { return }
        if canPredict {
            predictions.narrow(to: composer.kana)
        } else {
            predictions = PredictionList()
        }
    }

    /// 入力中の読みを変換し、markedText に反映する。末尾のローマ字は変換しない。
    ///
    /// 変換には時間がかかるため、handle(_:leftContext:) では行わず、打鍵の合間に呼んでもらう。
    public mutating func updateLiveConversion(leftContext: String) {
        guard needsLiveConversion else { return }
        let source = composer.source
        let canCorrect = canCorrectTypos(in: source)
        // 新しい間違いは時間をかけて調べるので、ここでは前に直したところだけを直す。
        let reading = (canCorrect ? corrector.reapply(to: source) : nil)?.kana ?? source.kana
        convertLive(reading, needsCorrection: canCorrect, leftContext: leftContext)
    }

    /// ライブ変換した読みの打ち間違いを、まだ調べていないか。
    public var needsTypoCorrection: Bool {
        selectedText == nil && live.needsCorrection(for: composer.kana)
            && canCorrectTypos(in: composer.source)
    }

    /// 調べていない打鍵が溜まり、手が止まるのを待たずに調べたほうがよいか。
    /// 溜めすぎると、変換の操作をしたときに長く待たせる。
    public var isTypoCorrectionOverdue: Bool {
        needsTypoCorrection
            && corrector.unsettledCount(of: composer.source) >= Self.overdueKeyCount
    }
    private static let overdueKeyCount = 16

    /// ライブ変換した読みの打ち間違いを調べ、見つかれば markedText に反映する。
    ///
    /// 長い読みでは時間がかかる。needsTypoCorrection が false になるまで、打鍵の合間に繰り返し呼んでもらう。
    /// - Parameter limit: 一度に調べる読みの数。
    public mutating func updateTypoCorrection(leftContext: String, limit: Int = .max) {
        guard needsTypoCorrection else { return }
        let source = composer.source
        do {
            let corrected = try corrector.correct(source, limit: limit) { [converter] in
                converter.plausibility(of: $0)
            }
            let reading = (corrected ?? source).kana
            guard live.finishCorrection(reading: reading) else { return }
            convertLive(reading, needsCorrection: false, leftContext: leftContext)
        } catch {
            // 調べた分は覚えているので、次に続きから調べる。
        }
    }

    private mutating func convertLive(
        _ reading: String, needsCorrection: Bool, leftContext: String
    ) {
        let candidate = converter.candidates(for: reading, leftContext: leftContext + before.text)
            .first { $0.readingCount == reading.count && !$0.text.isEmpty }
        live.record(
            candidate?.text ?? reading, readingCount: composer.kana.count,
            convertedReading: reading, needsCorrection: needsCorrection)
    }

    /// 打ち間違いを直した読み。打ったままの読みは composer に残るので、Esc で戻せる。
    private mutating func correctingTypos(in source: KanaText) -> KanaText {
        guard canCorrectTypos(in: source) else { return source }
        let corrected = try? corrector.correct(source) { [converter] in
            converter.plausibility(of: $0)
        }
        return corrected ?? source
    }

    private func canCorrectTypos(in source: KanaText) -> Bool {
        // 読みに戻したあとは、打ったとおりに変換したいとみなす。
        // 空白を挟んだ入力は「make run」のような英文のことが多く、ローマ字としては直せない。
        correctsTypos && !live.isSuspended && !source.kana.contains(" ")
    }

    /// - Parameter leftContext: 未確定文字の直前にある文字列。変換するときだけ呼ばれる。
    public mutating func handle(
        _ key: InputKey, leftContext: () -> String = { "" }
    ) -> InputResponse {
        if !isComposing, key == .space || key == .shiftSpace {
            return InputResponse(consumed: true, commit: key == .space ? "\u{3000}" : " ")
        }
        if key == .shiftSpace {
            return handle(selectedText == nil ? .space : .up, leftContext: leftContext)
        }
        if key == .controlSpace, selectedText != nil {
            return handle(.space, leftContext: leftContext)
        }
        defer { discardStalePredictions() }
        if selection != nil { return handleWhileSelecting(key, leftContext: leftContext) }
        if predictions.isSelecting { return handleWhilePredicting(key, leftContext: leftContext) }

        if case .character(let character) = key, isComposing || Self.startsComposition(character) {
            composer.append(character)
            return InputResponse(consumed: true)
        }
        guard isComposing else { return InputResponse(consumed: false) }

        switch key {
        case .space where !composer.isEmpty:
            composer.appendSpace()
        case .space, .controlSpace,
            .forward where !composer.isEmpty && composer.isCursorAtEnd:
            if composer.isEmpty {
                // 消して空にした範囲には変換するものがないので、隣に移る。
                moveSegment(by: after.isEmpty ? -1 : 1, leftContext: leftContext)
            } else {
                startSelection(
                    source: correctingTypos(in: composer.flushed), leftContext: leftContext)
            }
        case .convert(let form):
            let source = composer.flushed
            guard !source.isEmpty else { break }
            convert(source, count: source.kana.count, to: form, current: source.kana)
        case .backward where !composer.isEmpty:
            // 変換した表示の中では位置が決まらないので、読みに戻してから動かす。
            live.suspend()
            composer.moveCursor(by: -1)
        case .moveToStart where !composer.isEmpty:
            live.suspend()
            composer.moveCursorToStart()
        case .forward where !composer.isCursorAtEnd:
            composer.moveCursor(by: 1)
        case .moveToEnd:
            composer.moveCursorToEnd()
        case .enter, .controlEnter:
            return InputResponse(consumed: true, commit: commitChosen())
        case .backspace:
            deleteBackward { $0.deleteBackward() }
        case .deleteWord:
            deleteBackward { [converter] in
                $0.deleteWordBackward(lastWordCount: converter.lastWordCount(of:))
            }
        case .deleteForward:
            composer.deleteForward()
            if composer.isEmpty { live = LiveConversion() }
        case .escape:
            if live.isShown || hasSurroundings { returnToReading() } else { clear() }
        case .shortcut:
            // 入力中の文字を失わないよう確定してから、ショートカットをアプリに渡す。
            return InputResponse(consumed: false, commit: commitChosen())
        case .tab, .down:
            // 打ってすぐに押しても、今の読みに合う候補から選べるようにする。
            updatePredictions()
            predictions.move(by: 1)
        case .shiftSpace, .up, .expand, .shrink, .forward, .backward, .moveToStart, .other,
            .character:
            // 未確定文字を壊さないよう受け止める。
            break
        }
        return InputResponse(consumed: true)
    }

    private mutating func handleWhilePredicting(
        _ key: InputKey, leftContext: () -> String
    ) -> InputResponse {
        switch key {
        case .tab, .space, .down:
            predictions.move(by: 1)
        case .up:
            predictions.move(by: -1)
        case .enter, .controlEnter:
            return InputResponse(consumed: true, commit: commitChosen())
        case .backspace, .escape:
            // 打った読みは残してあるので、続きを打てる。
            predictions.deselect()
        case .shortcut, .moveToStart, .moveToEnd:
            return InputResponse(consumed: false, commit: commitChosen())
        case .character(let character):
            if let row = CandidatePage.selectionKeys.firstIndex(of: character) {
                guard predictions.select(row: row) else { break }
                return InputResponse(consumed: true, commit: commitChosen())
            }
            let text = commitChosen()
            return InputResponse(
                consumed: handle(key, leftContext: leftContext).consumed, commit: text)
        case .deleteForward, .deleteWord, .expand, .shrink, .forward, .backward, .convert,
            .shiftSpace, .controlSpace, .other:
            // 補った部分には打鍵がないので、範囲や文字種は変えられない。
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
            if let current = selection, current.needsMoreCandidates {
                let more = converter.moreCandidates(for: current.targetReading)
                selection?.widen(with: more)
            }
            selection?.move(by: 1)
        case .up:
            selection?.move(by: -1)
        case .expand:
            expand(leftContext: leftContext)
        case .shrink:
            refineSelected()
            resize(to: selection?.shrunkCount, leftContext: leftContext)
        case .forward:
            moveSegment(by: 1, leftContext: leftContext)
        case .backward:
            moveSegment(by: -1, leftContext: leftContext)
        case .enter:
            return InputResponse(consumed: true, commit: commitSelected(leftContext: leftContext))
        case .controlEnter:
            return InputResponse(consumed: true, commit: commitChosen())
        case .backspace:
            editSelected()
        case .escape:
            returnToReading()
        case .shortcut, .moveToStart, .moveToEnd:
            return InputResponse(consumed: false, commit: commitChosen())
        case .character(let character):
            if let row = CandidatePage.selectionKeys.firstIndex(of: character),
                selection?.isDirect == false
            {
                guard selection?.select(row: row) == true else { break }
                return InputResponse(consumed: true, commit: commitSelected(leftContext: leftContext))
            }
            // 続けて打ち始めたら、表示どおりに確定して次の入力に移る。
            let text = commitChosen()
            return InputResponse(consumed: handle(key).consumed, commit: text)
        case .shiftSpace, .controlSpace, .tab, .deleteForward, .deleteWord, .other:
            // 確定してからアプリに渡すと、確定したばかりの文字が消えてしまうことがある。
            break
        }
        return InputResponse(consumed: true)
    }

    /// 表示中の未確定文字をすべて取り出して空にする。未確定文字がなければ nil。
    /// キー操作で選んだとは限らないため、学習はしない。
    public mutating func commit() -> String? {
        guard isComposing else { return nil }
        let text =
            selectedText == nil
            ? before.text + live.apply(to: composer.committedText) + after.text : markedText
        clear()
        // 範囲をすべて消したあとなど、確定する文字がないこともある。
        return text.isEmpty ? nil : text
    }

    private mutating func clear() {
        before = []
        composer = RomajiComposer()
        selection = nil
        live = LiveConversion()
        corrector = TypoCorrector()
        predictions = PredictionList()
        after = []
    }

    /// 選んだ候補を学習しながら、表示どおりにすべて確定する。
    private mutating func commitChosen() -> String? {
        learn(before + (selection.map { [$0.headSegment] } ?? []) + after)
        if let prediction = predictions.selected { converter.learn(prediction) }
        return commit()
    }

    /// 操作中の範囲までを確定し、次の範囲に移る。まだ変換していなければ変換する。
    private mutating func commitSelected(leftContext: () -> String) -> String? {
        guard let current = selection else { return nil }
        let rest = current.source.split(at: current.selected.readingCount).tail
        let remaining = (rest.isEmpty ? [] : [Segment(reading: rest)]) + after
        guard !remaining.isEmpty else { return commitChosen() }
        learn(before + [current.headSegment])
        let text = before.text + current.selected.text
        clear()
        // 今から確定する文字は、まだアプリ側の文字列に入っていない。
        focus(0, of: remaining, leftContext: { leftContext() + text })
        return text
    }

    private func learn(_ segments: [Segment]) {
        // 直接変換した文字列や、文節に分けただけの範囲には候補がないため、学習できない。
        for segment in segments {
            if let candidate = segment.candidate {
                converter.learn(candidate, for: segment.source.kana)
            }
        }
    }

    /// 全体を 1 つの読みに戻す。
    private mutating func returnToReading() {
        var source = before.source
        source.append(selection?.source ?? composer.flushed)
        source.append(after.source)
        clear()
        composer = RomajiComposer(text: source)
        live.suspend()
    }

    /// 操作中の範囲だけを読みに戻す。前後の範囲はそのまま残る。
    private mutating func editSelected() {
        guard let current = selection else { return }
        let (head, rest) = current.source.split(at: current.selected.readingCount)
        if !rest.isEmpty { after.insert(Segment(reading: rest), at: 0) }
        edit(head)
    }

    private mutating func edit(_ source: KanaText) {
        composer = RomajiComposer(text: source)
        selection = nil
        live = LiveConversion()
        live.suspend()
    }

    private mutating func deleteBackward(_ delete: (inout RomajiComposer) -> Void) {
        if composer.isEmpty {
            // この範囲は消し終えたので、前の範囲を直せるようにする。
            if let previous = before.popLast() { edit(previous.source) }
            return
        }
        delete(&composer)
        if composer.isEmpty {
            // 打ち直す文字は、またライブ変換する。
            live = LiveConversion()
        } else {
            live.truncate(to: composer.kana.count)
        }
    }

    /// 選択中の候補を文節で区切れるようにする。範囲を区切り直したあとは、文節を使わない。
    private mutating func refineSelected() {
        guard let current = selection, !current.isDirect, current.resizedCount == nil else {
            return
        }
        let refined = converter.refiningClauses(
            of: current.selected, for: current.headSegment.source.kana)
        selection?.updateSelected(refined)
    }

    /// 前後の範囲に移る。端まで行くと反対側に回る。
    private mutating func moveSegment(by offset: Int, leftContext: () -> String) {
        refineSelected()
        // 候補選択中でなければ、読みをすべて消した範囲にいる。
        let current = selection?.segments ?? []
        let all = before + current + after
        // 操作中の範囲が空なら、その位置にはもう次の範囲がある。
        let step = current.isEmpty && offset > 0 ? offset - 1 : offset
        guard !all.isEmpty, all.count > 1 || current.isEmpty else { return }
        focus((before.count + step + all.count) % all.count, of: all, leftContext: leftContext)
    }

    private mutating func focus(
        _ index: Int, of segments: [Segment], leftContext: () -> String
    ) {
        clear()
        before = Array(segments[..<index])
        after = Array(segments[(index + 1)...])
        let segment = segments[index]
        let count = segment.source.kana.count
        switch segment.kind {
        case .reading:
            startSelection(source: segment.source, leftContext: leftContext)
        case .converted:
            selection = CandidateSelection(
                source: segment.source,
                candidates: converter.candidates(
                    for: segment.source.kana, leftContext: leftContext() + before.text),
                resizedCount: count, shownText: segment.text)
        case .direct:
            selection = CandidateSelection(
                source: segment.source, directText: segment.text, count: count)
        }
    }

    /// 変換範囲を 1 文字伸ばす。足りなければ、後ろの範囲から取り込む。
    private mutating func expand(leftContext: () -> String) {
        guard let current = selection else { return }
        if let count = current.expandedCount {
            resize(to: count, leftContext: leftContext)
        } else if !after.isEmpty {
            var source = current.source
            source.append(after.removeFirst().source)
            resize(source, to: current.selected.readingCount + 1, leftContext: leftContext)
        }
    }

    /// 読みの先頭 count 文字だけを変換し直す。nil なら何もしない。
    private mutating func resize(to count: Int?, leftContext: () -> String) {
        guard let count, let source = selection?.source else { return }
        resize(source, to: count, leftContext: leftContext)
    }

    private mutating func resize(_ source: KanaText, to count: Int, leftContext: () -> String) {
        selection = CandidateSelection(
            source: source,
            candidates: converter.candidates(
                for: String(source.kana.prefix(count)), leftContext: leftContext() + before.text),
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

    private mutating func startSelection(source: KanaText, leftContext: () -> String) {
        composer = RomajiComposer()
        live = LiveConversion()
        selection = CandidateSelection(
            source: source,
            candidates: converter.candidates(
                for: source.kana, leftContext: leftContext() + before.text))
        // 文全体の候補を選び直すことは少ないので、初めから最初の文節を選べるようにする。
        refineSelected()
        guard let current = selection, current.selected.clauses.count > 1 else { return }
        focus(
            before.count, of: before + current.segments + after, leftContext: leftContext)
    }

    private static func startsComposition(_ character: Character) -> Bool {
        // 「URL」のような英単語も、確定する前に変換できるようにする。
        if ("A"..."Z").contains(character) { return true }
        let key = String(character)
        return RomajiTable.entries[key] != nil || RomajiTable.prefixes.contains(key)
    }
}
