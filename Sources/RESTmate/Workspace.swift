import SwiftData
import SwiftUI

struct Workspace: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \SavedRequest.created) private var requests: [SavedRequest]
    @Query(sort: \RequestFolder.created) private var folders: [RequestFolder]
    @Query(sort: \Run.started, order: .reverse) private var runs: [Run]
    @State private var session = RequestSession()
    @State private var selectedHeader: UUID?
    @State private var responseTab = "Response"
    @State private var viewingHistory = false
    @State private var confirmClear = false

    private var selectedRequest: SavedRequest? { requests.first { $0.id == session.selected } }
    private var history: [Run] { runs.filter { $0.requestID == session.selected } }

    var body: some View {
        @Bindable var session = session
        HStack(spacing: 0) {
            RequestSidebar(requests: requests, folders: folders, selected: $session.selected, viewingHistory: viewingHistory) {
                session.newRequest()
                selectedHeader = nil
                viewingHistory = false
            }
            Divider()
            if viewingHistory {
                ResponseHistory(
                    requestName: session.draft.name,
                    history: history,
                    isSending: session.isSending,
                    shown: $session.shown,
                    confirmClear: { confirmClear = true },
                    deleteRun: { run in session.clear([run], in: context) },
                    close: { viewingHistory = false }
                )
            } else {
                RequestEditor(
                    draft: $session.draft,
                    selectedHeader: $selectedHeader,
                    isSending: session.isSending,
                    error: session.error,
                    save: { session.save(selectedRequest, in: context) },
                    duplicate: { session.duplicate(in: context, folderID: selectedRequest?.folderID) },
                    chooseFile: session.chooseFile,
                    send: { session.send(selectedRequest, in: context) },
                    cancel: session.cancel,
                    response: ResponsePane(run: history.first, responseTab: $responseTab) {
                        session.shown = nil
                        viewingHistory = true
                    }
                )
            }
        }
        .tint(WorkspaceColors.accent)
        .preferredColorScheme(.light)
        .onChange(of: session.selected) { _, _ in
            if session.load(selectedRequest) { selectedHeader = nil }
        }
        .confirmationDialog(
            "Clear \(history.count) runs for “\(session.draft.name)”?",
            isPresented: $confirmClear,
            titleVisibility: .visible
        ) {
            Button("Clear History", role: .destructive) {
                session.clear(history, in: context)
            }
        }
    }
}
