import SwiftUI

struct RequestEditor<Response: View>: View {
    @Environment(\.appTypography) private var typography
    @Binding var draft: Draft
    @Binding var selectedHeader: UUID?
    let isSending: Bool
    let error: String?
    let save: () -> Void
    let duplicate: () -> Void
    let chooseFile: () -> Void
    let send: () -> Void
    let cancel: () -> Void
    let response: Response
    @AppStorage("responsePaneHeight") private var responseHeight = 0.0
    @State private var showingScript = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "doc")
                TextField("Name", text: $draft.name)
                    .textFieldStyle(.plain)
                    .font(typography.font(.title3, weight: .semibold))
                Button(action: save) {
                    Label("Save", systemImage: "square.and.arrow.down")
                        .foregroundStyle(.primary)
                }
                .keyboardShortcut("s")
                Button(action: duplicate) {
                    Label("Duplicate", systemImage: "plus.square.on.square")
                        .foregroundStyle(.primary)
                }
                .keyboardShortcut("d")
            }
            .controlSize(.large)
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .background(WorkspaceColors.panel)
            Divider()
            ResizablePane(
                edge: .bottom,
                name: "Response height",
                preferredSize: $responseHeight,
                defaultSize: max(220, typography.size(160)),
                minimumSize: max(155, typography.size(125)),
                minimumRemainingSize: max(225, typography.size(185))
            ) {
                response
            } remaining: {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        endpoint
                        Text("Headers").font(typography.font(.headline))
                        HeaderTable(headers: $draft.headers, selectedHeader: $selectedHeader)
                        Text("Body").font(typography.font(.headline))
                        SegmentedControl(["None", "Text", "JSON", "File"], selection: $draft.mode)
                            .frame(width: 360)
                            .disabled(bodyDisabled)
                        if draft.mode == "File" {
                            Button(draft.bookmark == nil ? "Choose File…" : "Replace File…") { chooseFile() }
                                .disabled(bodyDisabled)
                        } else if draft.mode != "None" {
                            editableCode
                        }
                        if draft.mode == "JSON", !bodyDisabled, draft.scriptEnabled != true, let issue = jsonError {
                            Text(issue).foregroundStyle(.red).font(typography.font(.caption))
                        }
                        scriptEditor
                        if let error { Text(error).foregroundStyle(.red) }
                    }
                    .padding(14)
                }
            }
        }
        .background(Color(nsColor: .textBackgroundColor))
    }

    private var bodyDisabled: Bool { ["GET", "HEAD"].contains(draft.method) }

    private var endpoint: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .bottom, spacing: 12) {
                VStack(alignment: .leading) {
                    Text("Method")
                    if typography.percent == AppTypography.standard {
                        methodPicker
                            .labelsHidden()
                            .foregroundStyle(methodColor(draft.method))
                    } else {
                        Menu {
                            methodPicker.pickerStyle(.inline)
                        } label: {
                            Text(draft.method)
                                .font(typography.font(.body))
                                .foregroundStyle(methodColor(draft.method))
                        }
                        .menuStyle(.borderedButton)
                        .accessibilityLabel("Method")
                        .accessibilityValue(draft.method)
                    }
                }
                .frame(width: max(110, typography.size(90)))
                VStack(alignment: .leading) {
                    Text("Host")
                    TextField("Host", text: $draft.origin)
                }
                VStack(alignment: .leading) {
                    Text("Path")
                    TextField("Path and query", text: $draft.path)
                }
                if isSending {
                    Button("Cancel", action: cancel)
                } else {
                    Button("Send", systemImage: "paperplane") { send() }
                        .buttonStyle(PrimaryButtonStyle())
                        .keyboardShortcut(.return, modifiers: .command)
                }
            }
            .controlSize(.large)
            HStack {
                Text("Resolved URL:").foregroundStyle(.secondary)
                Text((try? Builder.url(draft).absoluteString) ?? "Invalid endpoint")
                    .font(typography.font(.body, design: .monospaced))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(WorkspaceColors.panel, in: RoundedRectangle(cornerRadius: 6))
            }
        }
    }

    private var methodPicker: some View {
        Picker("Method", selection: $draft.method) {
            ForEach(["GET", "HEAD", "POST", "PUT", "PATCH", "DELETE", "OPTIONS"], id: \.self) { Text($0) }
        }
    }

    private var scriptEditor: some View {
        DisclosureGroup(isExpanded: $showingScript) {
            VStack(alignment: .leading, spacing: 8) {
                Toggle("Run before sending", isOn: Binding(
                    get: { draft.scriptEnabled == true },
                    set: { draft.scriptEnabled = $0 }
                ))
                RequestCodeEditor(text: Binding(
                    get: { draft.script ?? "" },
                    set: { draft.script = $0 }
                ), json: false, editable: true, accessibilityName: "Pre-request JavaScript")
                    .frame(height: 110)
                    .background(WorkspaceColors.panel.opacity(0.4))
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                    .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(WorkspaceColors.border).allowsHitTesting(false))
                Text(#"variables.set("timestamp", new Date().toISOString())"#)
                    .font(typography.font(.caption, design: .monospaced))
                    .textSelection(.enabled)
                Text("Use {{timestamp}} in a header value or body string.")
                    .font(typography.font(.caption))
                    .foregroundStyle(.secondary)
            }
            .padding(.top, 8)
        } label: {
            Text(draft.scriptEnabled == true ? "Pre-request Script (On)" : "Pre-request Script")
                .font(typography.font(.headline))
        }
    }

    private var editableCode: some View {
        RequestCodeEditor(text: $draft.text, json: draft.mode == "JSON", editable: !bodyDisabled)
            .frame(height: 80)
            .background(WorkspaceColors.panel.opacity(0.4))
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(WorkspaceColors.border).allowsHitTesting(false))
    }


    var jsonError: String? { do { _ = try JSONSerialization.jsonObject(with: Data(draft.text.utf8), options: [.fragmentsAllowed]); return nil } catch { return error.localizedDescription } }
}
