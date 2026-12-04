import AppKit
import SwiftData
import SwiftUI

struct Workspace: View {
    @Environment(\.appTypography) private var typography
    @AppStorage("requestSidebarWidth") private var sidebarWidth = 0.0
    @Environment(\.modelContext) private var context
    @Query(sort: \SavedRequest.created) private var requests: [SavedRequest]
    @Query(sort: \RequestFolder.created) private var folders: [RequestFolder]
    @Query(sort: \Run.started, order: .reverse) private var runs: [Run]
    @State private var session = RequestSession()
    @State private var selectedHeader: UUID?
    @State private var responseTab = "Response"
    @State private var viewingHistory = false
    @State private var confirmClear = false
    @State private var newRequestFolderID: UUID?

    private var selectedRequest: SavedRequest? { requests.first { $0.id == session.selected } }
    private var draftFolderID: UUID? { folders.first { $0.id == newRequestFolderID }?.id }
    private var history: [Run] { runs.filter { $0.requestID == session.selected } }

    var body: some View {
        @Bindable var session = session
        ResizablePane(
            edge: .leading,
            name: "Saved Requests width",
            preferredSize: $sidebarWidth,
            defaultSize: max(224, typography.size(194)),
            minimumSize: max(200, typography.size(187)),
            minimumRemainingSize: max(560, typography.size(420))
        ) {
            RequestSidebar(requests: requests, folders: folders, selected: $session.selected, viewingHistory: viewingHistory) { folderID in
                newRequestFolderID = folderID
                session.newRequest()
                selectedHeader = nil
                viewingHistory = false
            }
        } remaining: {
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
                    save: { session.save(selectedRequest, in: context, folderID: draftFolderID) },
                    duplicate: { session.duplicate(in: context, folderID: selectedRequest?.folderID ?? draftFolderID) },
                    chooseFile: session.chooseFile,
                    send: { session.send(selectedRequest, in: context, folderID: draftFolderID) },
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
            if session.selected != nil { newRequestFolderID = nil }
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

struct ResizablePane<Pane: View, Remaining: View>: View {
    enum Edge {
        case leading
        case bottom
    }

    let edge: Edge
    let name: String
    @Binding var preferredSize: Double
    let defaultSize: CGFloat
    let minimumSize: CGFloat
    let minimumRemainingSize: CGFloat
    @ViewBuilder let pane: () -> Pane
    @ViewBuilder let remaining: () -> Remaining

    @GestureState private var dragOffset: CGFloat = 0
    @GestureState private var dragging = false
    @State private var hovering = false

    private let dividerThickness: CGFloat = 7

    var body: some View {
        GeometryReader { geometry in
            let available = edge == .leading ? geometry.size.width : geometry.size.height
            let upper = max(0, available - dividerThickness - minimumRemainingSize)
            let limits = min(minimumSize, upper)...upper
            let startingSize = clamp(preferredSize > 0 ? CGFloat(preferredSize) : defaultSize, to: limits)
            let size = clamp(startingSize + dragOffset, to: limits)
            if edge == .leading {
                HStack(spacing: 0) {
                    pane().frame(width: size)
                    divider(size: size, startingSize: startingSize, limits: limits)
                    remaining().frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            } else {
                VStack(spacing: 0) {
                    remaining().frame(maxWidth: .infinity, maxHeight: .infinity)
                    divider(size: size, startingSize: startingSize, limits: limits)
                    pane().frame(height: size)
                }
            }
        }
    }

    private func divider(size: CGFloat, startingSize: CGFloat, limits: ClosedRange<CGFloat>) -> some View {
        let highlighted = hovering || dragging
        return Rectangle()
            .fill(Color.clear)
            .frame(width: edge == .leading ? dividerThickness : nil,
                   height: edge == .bottom ? dividerThickness : nil)
            .overlay {
                Rectangle()
                    .fill(highlighted ? WorkspaceColors.accent : WorkspaceColors.border)
                    .frame(width: edge == .leading ? (highlighted ? 2 : 1) : nil,
                           height: edge == .bottom ? (highlighted ? 2 : 1) : nil)
                    .allowsHitTesting(false)
            }
            .contentShape(Rectangle())
            .onHover { inside in
                hovering = inside
                updateCursor()
            }
            .onChange(of: dragging) { _, _ in updateCursor() }
            .onDisappear {
                if hovering || dragging { NSCursor.arrow.set() }
            }
            .gesture(
                DragGesture(minimumDistance: 2, coordinateSpace: .global)
                    .updating($dragOffset) { value, offset, _ in offset = resizeOffset(value.translation) }
                    .updating($dragging) { _, active, _ in active = true }
                    .onEnded { value in
                        adjust(by: resizeOffset(value.translation), from: startingSize, limits: limits)
                    }
            )
            .onTapGesture(count: 2) { preferredSize = 0 }
            .focusable()
            .onKeyPress(keys: edge == .leading ? [.leftArrow, .rightArrow] : [.upArrow, .downArrow],
                        phases: [.down, .repeat]) { press in
                adjust(by: press.key == .rightArrow || press.key == .upArrow ? 16 : -16,
                       from: size, limits: limits)
                return .handled
            }
            .accessibilityElement()
            .accessibilityLabel(name)
            .accessibilityValue("\(Int(size.rounded())) points")
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: adjust(by: 16, from: size, limits: limits)
                case .decrement: adjust(by: -16, from: size, limits: limits)
                @unknown default: break
                }
            }
            .accessibilityAction(named: Text("Reset Size")) { preferredSize = 0 }
    }

    private func resizeOffset(_ translation: CGSize) -> CGFloat {
        edge == .leading ? translation.width : -translation.height
    }

    private func clamp(_ size: CGFloat, to limits: ClosedRange<CGFloat>) -> CGFloat {
        min(max(size, limits.lowerBound), limits.upperBound)
    }

    private func adjust(by amount: CGFloat, from size: CGFloat, limits: ClosedRange<CGFloat>) {
        let adjusted = clamp(size + amount, to: limits)
        if adjusted != size { preferredSize = Double(adjusted) }
    }

    private func updateCursor() {
        let cursor = edge == .leading ? NSCursor.resizeLeftRight : NSCursor.resizeUpDown
        (hovering || dragging ? cursor : .arrow).set()
    }
}
