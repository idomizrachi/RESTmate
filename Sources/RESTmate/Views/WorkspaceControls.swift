import AppKit
import SwiftUI

enum WorkspaceColors {
    static let accent = Color(red: 0.25, green: 0.25, blue: 0.85)
    static let border = Color.gray.opacity(0.32)
    static let panel = adaptive(light: (0.97, 0.97, 0.98), dark: (0.15, 0.15, 0.18))
    static let sidebar = adaptive(light: (0.91, 0.91, 0.95), dark: (0.19, 0.19, 0.23))
    static let accentForeground = adaptive(light: (0.25, 0.25, 0.85), dark: (0.67, 0.68, 1))
    static let success = adaptive(light: (0.04, 0.4, 0.1), dark: (0.48, 0.84, 0.55))
    static let selectedBadgeFill = adaptive(light: (0.89, 0.89, 0.97), dark: (0.18, 0.18, 0.23))
    static let gutter = adaptiveNSColor(light: (0.95, 0.95, 0.97), dark: (0.18, 0.18, 0.21))

    private static func adaptive(light: (CGFloat, CGFloat, CGFloat), dark: (CGFloat, CGFloat, CGFloat)) -> Color {
        Color(nsColor: adaptiveNSColor(light: light, dark: dark))
    }

    private static func adaptiveNSColor(light: (CGFloat, CGFloat, CGFloat),
                                        dark: (CGFloat, CGFloat, CGFloat)) -> NSColor {
        NSColor(name: nil) { appearance in
            let (red, green, blue) = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: red, green: green, blue: blue, alpha: 1)
        }
    }
}

struct SegmentedControl: View {
    let options: [String]
    @Binding var selection: String
    let label: (String) -> String

    init(_ options: [String], selection: Binding<String>, label: @escaping (String) -> String = { $0 }) {
        self.options = options
        _selection = selection
        self.label = label
    }

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.self) { option in
                let active = selection == option
                Button { selection = option } label: {
                    Text(label(option))
                        .fontWeight(active ? .semibold : .regular)
                        .foregroundStyle(active ? .white : .primary)
                        .frame(maxWidth: .infinity, minHeight: 21)
                        .background(active ? WorkspaceColors.accent : .clear, in: RoundedRectangle(cornerRadius: 5))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(active ? .isSelected : [])
            }
        }
        .padding(2)
        .background(WorkspaceColors.sidebar.opacity(0.5), in: RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(WorkspaceColors.border).allowsHitTesting(false))
        .accessibilityElement(children: .contain)
    }
}

struct TintedBadge: View {
    let text: String
    let color: Color
    let fill: Color?

    init(_ text: String, color: Color, fill: Color? = nil) {
        self.text = text
        self.color = color
        self.fill = fill
    }

    var body: some View {
        Text(text)
            .fontWeight(.semibold)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .foregroundStyle(color)
            .background(fill ?? color.opacity(0.12), in: RoundedRectangle(cornerRadius: 6))
    }
}

func methodColor(_ method: String) -> Color {
    switch method {
    case "GET": .green
    case "POST": WorkspaceColors.accentForeground
    case "PATCH": .purple
    case "DELETE": .red
    default: .secondary
    }
}

@ViewBuilder func statusBadge(_ run: Run, showReason: Bool = true) -> some View {
    if let status = run.status {
        let success = (200..<300).contains(status)
        TintedBadge(showReason && success ? "\(status) \(statusReason(status))" : String(status),
                     color: success ? WorkspaceColors.success : .red)
    } else {
        TintedBadge(run.pending ? "Sending…" : "Error", color: run.pending ? .secondary : .red)
            .help(run.error ?? "")
    }
}

func statusReason(_ status: Int) -> String {
    if status == 422 { return "Unprocessable Content" }
    if status == 200 { return "OK" }
    return HTTPURLResponse.localizedString(forStatusCode: status).capitalized
}

func duration(_ run: Run) -> String {
    run.pending ? "In progress" : "\(Int((run.duration * 1000).rounded())) ms"
}


struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .fontWeight(.semibold)
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .foregroundStyle(.white)
            .background(WorkspaceColors.accent.opacity(configuration.isPressed ? 0.78 : 1),
                        in: RoundedRectangle(cornerRadius: 7))
    }
}
