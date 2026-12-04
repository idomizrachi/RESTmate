import SwiftUI

struct HeaderTable: View {
    @Environment(\.appTypography) private var typography
    @Binding var headers: [Header]
    @Binding var selectedHeader: UUID?

    private var enabledWidth: CGFloat { max(74, typography.size(58)) }
    private var rowHeight: CGFloat { max(28, typography.size(22)) }

    var body: some View {
        GeometryReader { geometry in
            let nameWidth = geometry.size.width * 0.31
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    Text("Enabled").frame(width: enabledWidth)
                    Divider()
                    Text("Name").padding(.horizontal, 12).frame(width: nameWidth, alignment: .leading)
                    Divider()
                    Text("Value").padding(.horizontal, 12)
                    Spacer()
                }
                .fontWeight(.medium)
                .frame(height: rowHeight)
                .background(WorkspaceColors.sidebar.opacity(0.7))
                Divider()
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach($headers) { $header in
                            HStack(spacing: 0) {
                                Toggle("Enabled", isOn: $header.enabled)
                                    .labelsHidden()
                                    .toggleStyle(.checkbox)
                                    .frame(width: enabledWidth)
                                Divider()
                                TextField("Header name", text: $header.name, onEditingChanged: { if $0 { selectedHeader = header.id } })
                                    .padding(.horizontal, 12)
                                    .frame(width: nameWidth)
                                Divider()
                                Group {
                                    if header.sensitive { SecureField("Value", text: $header.value) }
                                    else { TextField("Value", text: $header.value, onEditingChanged: { if $0 { selectedHeader = header.id } }) }
                                }
                                .font(typography.font(.body, design: .monospaced))
                                .padding(.horizontal, 12)
                            }
                            .textFieldStyle(.plain)
                            .frame(height: rowHeight)
                            .background(selectedHeader == header.id ? WorkspaceColors.accent.opacity(0.09) : .clear)
                            .contentShape(Rectangle())
                            .simultaneousGesture(TapGesture().onEnded { selectedHeader = header.id })
                            Divider()
                        }
                    }
                }
                HStack {
                    Button {
                        let header = Header()
                        headers.append(header)
                        selectedHeader = header.id
                    } label: { Image(systemName: "plus") }
                    .help("Add Header")
                    Button {
                        headers.removeAll { $0.id == selectedHeader }
                        selectedHeader = headers.last?.id
                    } label: { Image(systemName: "minus") }
                    .disabled(selectedHeader == nil)
                    .help("Remove selected header")
                    Spacer()
                }
                .padding(6)
                .background(WorkspaceColors.panel)
            }
        }
        .frame(height: 33 + rowHeight + CGFloat(min(headers.count, 4)) * (rowHeight + 1))
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(WorkspaceColors.border).allowsHitTesting(false))
    }
}
