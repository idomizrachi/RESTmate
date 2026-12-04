import SwiftUI

private func lineNumbers(for text: String, typography: AppTypography) -> some View {
    let count = text.utf8.reduce(1) { $1 == 10 ? $0 + 1 : $0 }
    return Text((1...count).map(String.init).joined(separator: "\n"))
        .font(typography.font(14, design: .monospaced))
        .lineSpacing(3)
        .foregroundStyle(.secondary)
        .multilineTextAlignment(.trailing)
        .padding(.vertical, 8)
        .frame(minWidth: typography.size(40), maxHeight: .infinity, alignment: .top)
        .background(WorkspaceColors.sidebar.opacity(0.32))
        .accessibilityHidden(true)
}

struct CodeBlock: View {
    @Environment(\.appTypography) private var typography
    @Environment(\.colorScheme) private var colorScheme
    let text: String
    let json: Bool
    let maxHeight: CGFloat?
    var minHeight: CGFloat = 0
    var historyColors = false

    var body: some View {
        let height = maxHeight.map { maximum in
            let lineCount = text.prefix(4096).utf8.reduce(1) { $1 == 10 ? $0 + 1 : $0 }
            return min(maximum, max(minHeight, CGFloat(lineCount) * typography.size(20) + 16))
        }
        ScrollView([.vertical, .horizontal]) {
            HStack(alignment: .top, spacing: 0) {
                lineNumbers(for: text, typography: typography)
                Divider()
                let content = json
                    ? JSONHighlighting.highlight(text, historyColors: historyColors, colorScheme: colorScheme)
                    : AttributedString(text)
                Text(content)
                    .font(typography.font(14, design: .monospaced))
                    .lineSpacing(3)
                    .padding(8)
                    .textSelection(.enabled)
            }
        }
        .frame(height: height)
        .background(WorkspaceColors.panel.opacity(0.6))
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(WorkspaceColors.border).allowsHitTesting(false))
    }
}
