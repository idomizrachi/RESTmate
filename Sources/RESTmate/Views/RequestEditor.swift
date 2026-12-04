import SwiftUI

struct RequestEditor<Response: View>: View {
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
    @State private var showingScript = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "doc")
                TextField("Name", text: $draft.name)
                    .textFieldStyle(.plain)
                    .font(.title3.weight(.semibold))
                Button("Save", systemImage: "square.and.arrow.down") { save() }.keyboardShortcut("s")
                Button("Duplicate", systemImage: "plus.square.on.square") { duplicate() }.keyboardShortcut("d")
            }
            .controlSize(.large)
            .padding(.horizontal, 14)
            .frame(height: 44)
            .background(WorkspaceColors.panel)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    endpoint
                    Text("Headers").font(.headline)
                    HeaderTable(headers: $draft.headers, selectedHeader: $selectedHeader)
                    Text("Body").font(.headline)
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
                        Text(issue).foregroundStyle(.red).font(.caption)
                    }
                    scriptEditor
                    if let error { Text(error).foregroundStyle(.red) }
                }
                .padding(14)
            }
            Divider()
            response
        }
        .background(Color(nsColor: .textBackgroundColor))
    }

    private var bodyDisabled: Bool { ["GET", "HEAD"].contains(draft.method) }

    private var endpoint: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .bottom, spacing: 12) {
                VStack(alignment: .leading) {
                    Text("Method")
                    Picker("Method", selection: $draft.method) {
                        ForEach(["GET", "HEAD", "POST", "PUT", "PATCH", "DELETE", "OPTIONS"], id: \.self) { Text($0) }
                    }
                    .labelsHidden()
                    .foregroundStyle(methodColor(draft.method))
                }
                .frame(width: 110)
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
                    .font(.system(.body, design: .monospaced))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(WorkspaceColors.panel, in: RoundedRectangle(cornerRadius: 6))
            }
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
                    .font(.system(.caption, design: .monospaced))
                    .textSelection(.enabled)
                Text("Use {{timestamp}} in a header value or body string.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.top, 8)
        } label: {
            Text(draft.scriptEnabled == true ? "Pre-request Script (On)" : "Pre-request Script")
                .font(.headline)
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
