import AppKit
import SwiftUI

struct RequestCodeEditor: NSViewRepresentable {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appTypography) private var typography
    @Binding var text: String
    let json: Bool
    let editable: Bool
    var accessibilityName = "Request body"

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false

        let editor = CodeTextView(frame: NSRect(x: 0, y: 0, width: 400, height: 80))
        editor.delegate = context.coordinator
        editor.textColor = .labelColor
        editor.drawsBackground = false
        editor.isRichText = false
        editor.allowsUndo = true
        editor.isAutomaticQuoteSubstitutionEnabled = false
        editor.isAutomaticDashSubstitutionEnabled = false
        editor.isAutomaticTextReplacementEnabled = false
        editor.isContinuousSpellCheckingEnabled = false
        editor.isVerticallyResizable = true
        editor.autoresizingMask = [.width]
        editor.textContainer?.widthTracksTextView = true
        editor.textContainerInset = NSSize(width: 6, height: 8)
        editor.setAccessibilityLabel(accessibilityName)
        scroll.documentView = editor
        let gutter = LineNumberRuler(scrollView: scroll, orientation: .verticalRuler)
        gutter.clientView = editor
        scroll.verticalRulerView = gutter
        scroll.hasVerticalRuler = true
        scroll.rulersVisible = true
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let editor = scroll.documentView as? CodeTextView else { return }
        context.coordinator.parent = self
        editor.isEditable = editable
        editor.updateTypography(typography)
        scroll.verticalRulerView?.ruleThickness = typography.size(40)
        if editor.string != text { editor.string = text }
        editor.updateHighlighting(json: json, colorScheme: colorScheme)
        scroll.verticalRulerView?.needsDisplay = true
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: RequestCodeEditor

        init(_ parent: RequestCodeEditor) { self.parent = parent }

        func textDidChange(_ notification: Notification) {
            guard let editor = notification.object as? CodeTextView else { return }
            parent.text = editor.string
            editor.updateHighlighting(json: parent.json, colorScheme: parent.colorScheme)
            editor.enclosingScrollView?.verticalRulerView?.needsDisplay = true
        }
    }
}

private final class CodeTextView: NSTextView {
    func updateTypography(_ typography: AppTypography) {
        let pointSize = typography.size(14)
        guard font?.pointSize != pointSize || defaultParagraphStyle == nil else { return }
        let codeFont = NSFont.monospacedSystemFont(ofSize: pointSize, weight: .regular)
        let paragraph = NSMutableParagraphStyle()
        paragraph.minimumLineHeight = typography.size(20)
        paragraph.maximumLineHeight = typography.size(20)
        font = codeFont
        defaultParagraphStyle = paragraph
        if let storage = textStorage {
            storage.addAttribute(.paragraphStyle, value: paragraph,
                                 range: NSRange(location: 0, length: storage.length))
        }
        typingAttributes[.paragraphStyle] = paragraph
    }

    private var highlightedText: String?
    private var highlightedAsJSON: Bool?

    private var highlightColorScheme: ColorScheme?

    func updateHighlighting(json: Bool, colorScheme: ColorScheme) {
        guard let layoutManager,
              highlightedText != string || highlightedAsJSON != json || highlightColorScheme != colorScheme else { return }
        highlightedText = string
        highlightedAsJSON = json
        highlightColorScheme = colorScheme
        let range = NSRange(string.startIndex..., in: string)
        layoutManager.removeTemporaryAttribute(.foregroundColor, forCharacterRange: range)
        if json {
            let highlighted = JSONHighlighting.highlight(string, colorScheme: colorScheme)
            var offset = 0
            for run in highlighted.runs {
                let length = String(highlighted.characters[run.range]).utf16.count
                if let color = run.foregroundColor {
                    layoutManager.addTemporaryAttribute(.foregroundColor, value: NSColor(color),
                                                        forCharacterRange: NSRange(location: offset, length: length))
                }
                offset += length
            }
        }
        needsDisplay = true
    }

}

private final class LineNumberRuler: NSRulerView {
    override var isFlipped: Bool { true }

    override func drawHashMarksAndLabels(in rect: NSRect) {
        WorkspaceColors.gutter.setFill()
        bounds.fill()
        NSColor.separatorColor.setFill()
        NSRect(x: bounds.maxX - 0.5, y: 0, width: 0.5, height: bounds.height).fill()

        guard let editor = clientView as? CodeTextView,
              let font = editor.font, let layout = editor.layoutManager,
              let container = editor.textContainer else { return }
        let source = editor.string as NSString
        let origin = convert(editor.textContainerOrigin, from: editor)
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font, .foregroundColor: NSColor.secondaryLabelColor
        ]

        func drawNumber(_ number: Int, at y: CGFloat) {
            let label = String(number) as NSString
            label.draw(at: NSPoint(x: max(2, bounds.width - 11 - label.size(withAttributes: attributes).width), y: y),
                       withAttributes: attributes)
        }

        layout.ensureLayout(for: container)
        var offset = 0
        var line = 1
        while offset < source.length {
            let glyph = layout.glyphIndexForCharacter(at: offset)
            let fragment = layout.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
            let y = origin.y + fragment.minY
            if y > rect.maxY { return }
            if origin.y + fragment.maxY >= rect.minY { drawNumber(line, at: y) }
            offset = NSMaxRange(source.lineRange(for: NSRange(location: offset, length: 0)))
            line += 1
        }
        if source.length == 0 || source.hasSuffix("\n") {
            drawNumber(line, at: origin.y + layout.extraLineFragmentRect.minY)
        }
    }
}
