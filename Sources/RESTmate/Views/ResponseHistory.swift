import SwiftUI

struct ResponseHistory: View {
    @Environment(\.appTypography) private var typography
    let requestName: String
    let history: [Run]
    let isSending: Bool
    @Binding var shown: UUID?
    let confirmClear: () -> Void
    let deleteRun: (Run) -> Void
    let close: () -> Void
    @State private var runToDelete: Run?
    @State private var confirmingDelete = false

    private var current: Run? { history.first { $0.id == shown } ?? history.first }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("\(requestName) history").font(typography.font(.title, weight: .bold))
                Spacer()
                Button("Clear History…", action: confirmClear).disabled(history.isEmpty || isSending)
                Button("Done", action: close).buttonStyle(PrimaryButtonStyle())
            }
            .controlSize(.large)
            .padding(16)
            .frame(height: 68)
            .background(WorkspaceColors.panel)
            Divider()
            HStack(spacing: 0) {
                ScrollView {
                    VStack(spacing: 2) {
                        ForEach(history) { run in
                            Button { shown = run.id } label: {
                                HStack {
                                    Text(run.started, format: .dateTime.hour().minute().second()).monospacedDigit()
                                    Spacer(minLength: 6)
                                    statusBadge(run)
                                }
                                .padding(8)
                                .background(current?.id == run.id ? WorkspaceColors.accent.opacity(0.18) : .clear, in: RoundedRectangle(cornerRadius: 7))
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button("Delete…", role: .destructive) {
                                    runToDelete = run
                                    confirmingDelete = true
                                }
                                .disabled(run.pending)
                            }
                        }
                    }
                    .padding(5)
                }
                .frame(width: max(220, typography.size(172)))
                Divider()
                if let run = current {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 20) {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    statusBadge(run, showReason: false).font(typography.font(24, weight: .bold))
                                    Text(run.status.map(statusReason) ?? (run.pending ? "Sending…" : "Request failed"))
                                        .font(typography.font(22, weight: .bold))
                                    Spacer()
                                    Label(duration(run), systemImage: "clock").foregroundStyle(.secondary)
                                }
                                Text(run.started, format: .dateTime.hour().minute().second())
                                    .font(typography.font(16))
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                            }
                            .padding(.bottom, 6)
                            historyCard("Request snapshot", copy: run.snapshot) {
                                snapshotView(run.snapshot)
                            }
                            historyCard("Response body", copy: display(run, formatted: true)) {
                                if run.truncated { Text("Truncated preview · first 1 MiB only").foregroundStyle(.orange) }
                                CodeBlock(text: display(run, formatted: true), json: true, maxHeight: 240, minHeight: 88, historyColors: true)
                            }
                            let details = snapshotMetadata(run.snapshot)
                            if !details.isEmpty || !run.headers.isEmpty {
                                DisclosureGroup("Headers and request details") {
                                    if !details.isEmpty {
                                        Text("Request").font(typography.font(.headline))
                                        CodeBlock(text: details, json: false, maxHeight: 150)
                                    }
                                    if !run.headers.isEmpty {
                                        Text("Response").font(typography.font(.headline))
                                        CodeBlock(text: run.headers, json: false, maxHeight: 180)
                                    }
                                }
                                .font(typography.font(.callout))
                                .foregroundStyle(.secondary)
                            }
                        }
                        .padding(14)
                        .id(run.id)
                    }
                } else {
                    ContentUnavailableView("No runs yet", systemImage: "clock")
                }
            }
        }
        .background(Color(nsColor: .textBackgroundColor))
        .alert("Delete this run?", isPresented: $confirmingDelete, presenting: runToDelete) { run in
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) { deleteRun(run) }
        } message: { run in
            Text("The run from \(run.started, format: .dateTime.hour().minute().second()) will be permanently removed from history.")
        }
    }

    private func snapshotView(_ snapshot: String) -> some View {
        let sections = snapshot.components(separatedBy: "\n\n")
        let metadata = sections[0]
        let body = sections.dropFirst().joined(separator: "\n\n")
        let lines = metadata.split(separator: "\n", maxSplits: 1).map(String.init)
        let endpoint = lines.first?.split(separator: " ", maxSplits: 1).map(String.init) ?? []
        return VStack(alignment: .leading, spacing: 10) {
            if endpoint.count == 2 {
                HStack {
                    TintedBadge(endpoint[0], color: methodColor(endpoint[0]))
                    Text(endpoint[1]).font(typography.font(16, design: .monospaced)).textSelection(.enabled)
                }
            }
            if !body.isEmpty {
                CodeBlock(text: body, json: metadata.contains("\nBody: JSON,"), maxHeight: 150, minHeight: 88, historyColors: true)
            } else if lines.count == 2 {
                CodeBlock(text: lines[1], json: false, maxHeight: 150)
            } else if endpoint.count != 2 {
                CodeBlock(text: snapshot, json: false, maxHeight: 150)
            }
        }
    }

    private func snapshotMetadata(_ snapshot: String) -> String {
        let metadata = snapshot.components(separatedBy: "\n\n")[0]
        return metadata.split(separator: "\n", maxSplits: 1).dropFirst().first.map(String.init) ?? ""
    }

    private func historyCard<Content: View>(
        _ title: String, copy: String, @ViewBuilder content: () -> Content
    ) -> some View {
        HistoryCard(title: title, copy: copy, content: content())
            .background(WorkspaceColors.panel)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(WorkspaceColors.border).allowsHitTesting(false))
    }
}

private struct HistoryCard<Content: View>: View {
    @Environment(\.appTypography) private var typography
    let title: String
    let copy: String
    let content: Content
    @State private var expanded = true

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button {
                    expanded.toggle()
                } label: {
                    Label(title, systemImage: expanded ? "chevron.down" : "chevron.right")
                        .font(typography.font(17, weight: .semibold))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(copy, forType: .string)
                } label: {
                    Image(systemName: "document.on.document")
                }
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)
                .accessibilityLabel("Copy \(title)")
                .help("Copy \(title)")
            }
            .padding(.horizontal, 14)
            .frame(height: 46)
            .background(Color.gray.opacity(0.07))
            if expanded {
                Divider()
                content.frame(maxWidth: .infinity, alignment: .leading).padding(12)
            }
        }
    }
}
