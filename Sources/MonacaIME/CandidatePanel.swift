import AppKit
import MonacaCore

/// 候補ウィンドウ。入力先のフォーカスを奪わない。
@MainActor
final class CandidatePanel {
    static let shared = CandidatePanel()

    /// 真っ白ではまぶしいので、少し黄みのある白にする。
    private static let offWhite = NSColor(srgbRed: 0.90, green: 0.88, blue: 0.84, alpha: 1)
    private static let textColor = NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? offWhite : .labelColor
    }

    private let keyColor = NSColor.secondaryLabelColor
    private let selectedKeyColor = offWhite.withAlphaComponent(0.65)

    private let panel = NSPanel(
        contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
        backing: .buffered, defer: true)
    private let rows = NSStackView()

    private init() {
        let background = NSVisualEffectView()
        background.material = .menu
        background.state = .active
        background.wantsLayer = true
        background.layer?.cornerRadius = 8
        background.layer?.masksToBounds = true

        rows.orientation = .vertical
        rows.alignment = .leading
        rows.spacing = 0
        rows.edgeInsets = NSEdgeInsets(top: 4, left: 4, bottom: 4, right: 4)
        rows.translatesAutoresizingMaskIntoConstraints = false
        background.addSubview(rows)
        NSLayoutConstraint.activate([
            rows.topAnchor.constraint(equalTo: background.topAnchor),
            rows.bottomAnchor.constraint(equalTo: background.bottomAnchor),
            rows.leadingAnchor.constraint(equalTo: background.leadingAnchor),
            rows.trailingAnchor.constraint(equalTo: background.trailingAnchor),
        ])

        panel.contentView = background
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    }

    /// - Parameters:
    ///   - lineRect: 未確定文字がある行の位置（画面座標）。
    ///   - level: 入力先のウィンドウより手前になるレベル。
    func show(_ page: CandidatePage, near lineRect: NSRect, level: NSWindow.Level) {
        rows.arrangedSubviews.forEach { $0.removeFromSuperview() }
        // 選び始めるまで、選択キーは入力に使われるので見せない。
        let keys = page.selectedRow == nil ? [] : CandidatePage.selectionKeys
        for (row, text) in page.texts.enumerated() {
            let selected = row == page.selectedRow
            // 候補より目立たないよう、一段暗くする。幅を揃えるため等幅にする。
            let content = NSMutableAttributedString(
                string: keys.isEmpty ? " " : String(keys[row]),
                attributes: [
                    .font: NSFont.monospacedSystemFont(ofSize: 15, weight: .regular),
                    .foregroundColor: selected ? selectedKeyColor : keyColor,
                ])
            content.append(NSAttributedString(string: "  \(text)"))
            let view = Self.makeRow(content, selected: selected)
            rows.addArrangedSubview(view)
            view.widthAnchor.constraint(equalTo: rows.widthAnchor, constant: -8).isActive = true
        }
        let footer: String? =
            if page.selectedRow == nil {
                "Tab で選択"
            } else if page.pageCount > 1 {
                "\(page.pageNumber) / \(page.pageCount)"
            } else {
                nil
            }
        if let footer {
            let label = NSTextField(labelWithString: "  \(footer)")
            label.font = .systemFont(ofSize: 11)
            label.textColor = .secondaryLabelColor
            rows.addArrangedSubview(label)
        }
        place(near: lineRect, level: level)
    }

    /// 編集中の読みを、カーソルを挟んで 1 行で表示する。
    func show(_ reading: EditedReading, near lineRect: NSRect, level: NSWindow.Level) {
        rows.arrangedSubviews.forEach { $0.removeFromSuperview() }
        // 長い読みでもカーソルが隠れないよう、その周りだけを見せる。
        let limit = 14
        let before = reading.beforeCursor
        let after = reading.afterCursor
        let text = NSMutableAttributedString(
            string: (before.count > limit ? "…" : "") + before.suffix(limit))
        text.append(
            NSAttributedString(
                string: "|",
                attributes: [
                    .foregroundColor: NSColor.controlAccentColor,
                    .font: NSFont.systemFont(ofSize: 15, weight: .bold),
                ]))
        text.append(
            NSAttributedString(string: after.prefix(limit) + (after.count > limit ? "…" : "")))
        rows.addArrangedSubview(Self.makeRow(text, selected: false))
        place(near: lineRect, level: level)
    }

    private func place(near lineRect: NSRect, level: NSWindow.Level) {
        rows.layoutSubtreeIfNeeded()
        let size = rows.fittingSize
        panel.level = level
        panel.setFrame(
            NSRect(origin: Self.origin(for: size, near: lineRect), size: size), display: true)
        panel.orderFrontRegardless()
    }

    func hide() {
        panel.orderOut(nil)
    }

    /// - Parameter text: 書体や色を指定していない部分には、標準のものを使う。
    private static func makeRow(_ text: NSAttributedString, selected: Bool) -> NSView {
        let styled = NSMutableAttributedString(
            string: text.string,
            attributes: [
                .font: NSFont.systemFont(ofSize: 15),
                .foregroundColor: selected ? offWhite : textColor,
            ])
        text.enumerateAttributes(in: NSRange(location: 0, length: text.length)) { attributes, range, _ in
            styled.addAttributes(attributes, range: range)
        }
        // labelWithAttributedString で作ると、折り返したり幅が縮んだりする。
        let label = NSTextField(labelWithString: "")
        label.attributedStringValue = styled
        label.lineBreakMode = .byTruncatingTail
        label.translatesAutoresizingMaskIntoConstraints = false
        let row = NSView()
        row.wantsLayer = true
        row.layer?.cornerRadius = 4
        row.layer?.backgroundColor = selected ? NSColor.selectedContentBackgroundColor.cgColor : nil
        row.addSubview(label)
        NSLayoutConstraint.activate([
            label.topAnchor.constraint(equalTo: row.topAnchor, constant: 3),
            label.bottomAnchor.constraint(equalTo: row.bottomAnchor, constant: -3),
            label.leadingAnchor.constraint(equalTo: row.leadingAnchor, constant: 8),
            label.trailingAnchor.constraint(equalTo: row.trailingAnchor, constant: -8),
            label.widthAnchor.constraint(lessThanOrEqualToConstant: 480),
        ])
        return row
    }

    /// 行のすぐ下。画面に収まらなければ上に出す。
    private static func origin(for size: NSSize, near lineRect: NSRect) -> NSPoint {
        let gap: CGFloat = 4
        var origin = NSPoint(x: lineRect.minX, y: lineRect.minY - gap - size.height)
        let screen = NSScreen.screens.first { $0.frame.contains(lineRect.origin) } ?? NSScreen.main
        guard let visible = screen?.visibleFrame else { return origin }
        if origin.y < visible.minY { origin.y = lineRect.maxY + gap }
        origin.x = max(visible.minX, min(origin.x, visible.maxX - size.width))
        return origin
    }
}
