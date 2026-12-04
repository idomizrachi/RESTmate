import SwiftUI
import SwiftData

private enum SidebarDropTarget: Hashable {
    case folder(UUID)
    case request(UUID)
    case ungrouped
}

private struct SidebarDropFrames: PreferenceKey {
    static let defaultValue: [SidebarDropTarget: CGRect] = [:]

    static func reduce(value: inout [SidebarDropTarget: CGRect], nextValue: () -> [SidebarDropTarget: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, latest in latest })
    }
}

private let sidebarCoordinateSpace = "request-sidebar"

private extension View {
    func sidebarDropFrame(_ target: SidebarDropTarget) -> some View {
        background {
            GeometryReader { geometry in
                Color.clear.preference(key: SidebarDropFrames.self,
                                       value: [target: geometry.frame(in: .named(sidebarCoordinateSpace))])
            }
        }
    }
}

struct RequestSidebar: View {
    @Environment(\.appTypography) private var typography
    @Environment(\.modelContext) private var context
    let requests: [SavedRequest]
    let folders: [RequestFolder]
    @Binding var selected: UUID?
    let viewingHistory: Bool
    let newRequest: (UUID?) -> Void

    @State private var editingFolder: RequestFolder?
    @State private var folderName = ""
    @State private var namingFolder = false
    @State private var storageError: String?
    @State private var dropFrames: [SidebarDropTarget: CGRect] = [:]
    @State private var sidebarSize: CGSize = .zero
    @GestureState private var drag: SidebarDrag?

    private struct SidebarDrag {
        let requestID: UUID
        let draft: Draft
        let location: CGPoint
    }

    private let rowHeight: CGFloat = 38

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if viewingHistory {
                HStack(spacing: 10) {
                    Image(systemName: "chevron.left.forwardslash.chevron.right")
                        .font(typography.font(16, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 32, height: 32)
                        .background(WorkspaceColors.accent, in: RoundedRectangle(cornerRadius: 8))
                        .accessibilityHidden(true)
                    Text("RESTmate").font(typography.font(.title3, weight: .bold))
                }
                .padding(.horizontal, 16)
                .frame(height: 48)
            }
            HStack(spacing: 12) {
                Text("Saved Requests").font(typography.font(15, weight: .semibold))
                Spacer(minLength: 0)
                Button { promptForFolder() } label: {
                    Image(systemName: "folder.badge.plus")
                }
                .buttonStyle(.borderless)
                .help("New Folder")
                .accessibilityLabel("New Folder")
                Button { newRequest(nil) } label: {
                    Image(systemName: "plus")
                }
                .buttonStyle(.borderless)
                .help("New Request")
                .accessibilityLabel("New Request")
                .keyboardShortcut("n")
            }
            .tint(WorkspaceColors.accentForeground)
            .padding(16)
            if !viewingHistory { Divider() }
            ScrollView {
                VStack(spacing: 2) {
                    ForEach(folders) { folder in
                        folderRow(folder)
                        if !folder.collapsed {
                            ForEach(orderedRequests(in: folder.id)) { item in
                                requestRow(item).padding(.leading, 16)
                            }
                        }
                    }
                    if !folders.isEmpty {
                        Text("Ungrouped")
                            .font(typography.font(.caption, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(8)
                            .modifier(DropHighlight(active: activeDropTarget == .ungrouped))
                            .contentShape(Rectangle())
                            .sidebarDropFrame(.ungrouped)
                    }
                    ForEach(orderedRequests(in: nil)) { item in
                        requestRow(item)
                    }
                }
                .padding(8)
            }
            .coordinateSpace(name: sidebarCoordinateSpace)
            .onGeometryChange(for: CGSize.self, of: { $0.size }) { sidebarSize = $0 }
            .onPreferenceChange(SidebarDropFrames.self) { dropFrames = $0 }
            .overlay(alignment: .topLeading) {
                if let drag {
                    dragPreview(drag)
                }
            }
        }
        .frame(width: max(224, typography.size(194)))
        .background(WorkspaceColors.sidebar)
        .alert(editingFolder == nil ? "New Folder" : "Rename Folder", isPresented: $namingFolder) {
            TextField("Folder name", text: $folderName)
            Button("Cancel", role: .cancel) {}
            Button(editingFolder == nil ? "Create" : "Rename", action: saveFolder)
                .disabled(folderName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .alert("Couldn’t Save Sidebar Changes", isPresented: Binding(
            get: { storageError != nil },
            set: { if !$0 { storageError = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(storageError ?? "")
        }
    }

    private func folderRow(_ folder: RequestFolder) -> some View {
        FolderRow(folder: folder, targeted: activeDropTarget == .folder(folder.id)) {
            folder.collapsed.toggle()
            persist()
        } addRequest: {
            newRequest(folder.id)
        } rename: {
            promptForFolder(folder)
        } remove: {
            removeFolder(folder)
        }
        .sidebarDropFrame(.folder(folder.id))
    }

    private func requestRow(_ item: SavedRequest) -> some View {
        let value = (try? JSONDecoder().decode(Draft.self, from: item.data)) ?? Draft()
        return RequestRow(value: value, active: selected == item.id,
                          viewingHistory: viewingHistory, height: rowHeight,
                          insertionEdge: insertionEdge(for: item.id),
                          dragging: drag?.requestID == item.id,
                          drag: dragGesture(for: item, draft: value)) {
            selected = item.id
        } moveMenu: {
            if selected == item.id && !folders.isEmpty {
                Menu {
                    moveOptions(for: item)
                } label: {
                    Image(systemName: "folder")
                        .foregroundStyle(viewingHistory ? .white : WorkspaceColors.accentForeground)
                }
                .menuStyle(.borderlessButton)
                .tint(viewingHistory ? .white : WorkspaceColors.accentForeground)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("Move to Folder")
                .accessibilityLabel("Move to Folder")
            }
        }
        .sidebarDropFrame(.request(item.id))
        .contextMenu {
            let siblings = orderedRequests(in: item.folderID)
            if let index = siblings.firstIndex(where: { $0.id == item.id }) {
                Button("Move Up") {
                    move(item, into: item.folderID, beside: siblings[index - 1].id)
                }
                .disabled(index == 0)
                Button("Move Down") {
                    move(item, into: item.folderID, beside: siblings[index + 1].id, after: true)
                }
                .disabled(index + 1 == siblings.count)
            }
            if !folders.isEmpty {
                Menu("Move to Folder") { moveOptions(for: item) }
            }
        }
    }

    @ViewBuilder
    private func moveOptions(for item: SavedRequest) -> some View {
        Button("Ungrouped") { move(item, into: nil) }.disabled(item.folderID == nil)
        ForEach(folders) { folder in
            Button(folder.name) { move(item, into: folder.id) }
                .disabled(item.folderID == folder.id)
        }
    }

    private func orderedRequests(in folderID: UUID?) -> [SavedRequest] {
        requests.filter { $0.folderID == folderID }.sorted {
            let first = $0.position ?? Int.max
            let second = $1.position ?? Int.max
            if first != second { return first < second }
            if $0.created != $1.created { return $0.created < $1.created }
            return $0.id.uuidString < $1.id.uuidString
        }
    }

    private var activeDropTarget: SidebarDropTarget? {
        guard let drag else { return nil }
        return dropTarget(at: drag.location, for: drag.requestID)
    }

    private func dragPreview(_ drag: SidebarDrag) -> some View {
        let width = min(164, max(0, sidebarSize.width - 16))
        let x = min(max(drag.location.x, width / 2 + 8), sidebarSize.width - width / 2 - 8)
        let offset: CGFloat = drag.location.y + 50 > sidebarSize.height ? -32 : 32
        let y = min(max(drag.location.y + offset, 20), max(20, sidebarSize.height - 20))
        return HStack(spacing: 8) {
            TintedBadge(drag.draft.method, color: methodColor(drag.draft.method))
            Text(drag.draft.name)
                .font(typography.font(13, weight: .medium))
                .lineLimit(1)
        }
        .padding(.horizontal, 8)
        .frame(width: width, height: 32, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
        .overlay {
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(.primary.opacity(0.14))
        }
        .shadow(color: .black.opacity(0.20), radius: 6, y: 3)
        .position(x: x, y: y)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func insertionEdge(for id: UUID) -> VerticalAlignment? {
        guard let drag, activeDropTarget == .request(id), let frame = dropFrames[.request(id)] else { return nil }
        return insertionEdge(at: drag.location, in: frame)
    }

    private func insertionEdge(at location: CGPoint, in frame: CGRect) -> VerticalAlignment {
        location.y >= frame.midY ? .bottom : .top
    }

    private func dropTarget(at location: CGPoint, for requestID: UUID) -> SidebarDropTarget? {
        guard CGRect(origin: .zero, size: sidebarSize).contains(location) else { return nil }
        return dropFrames.first { target, frame in
            target != .request(requestID) && frame.contains(location)
        }?.key
    }

    private func dragGesture(for item: SavedRequest, draft: Draft) -> some Gesture {
        DragGesture(coordinateSpace: .named(sidebarCoordinateSpace))
            .updating($drag) { value, state, _ in
                state = SidebarDrag(requestID: item.id, draft: draft, location: value.location)
            }
            .onEnded { value in
                switch dropTarget(at: value.location, for: item.id) {
                case .folder(let id):
                    move(item, into: id)
                case .ungrouped:
                    move(item, into: nil)
                case .request(let id):
                    guard let anchor = requests.first(where: { $0.id == id }),
                          let frame = dropFrames[.request(id)] else { return }
                    move(item, into: anchor.folderID, beside: id,
                         after: insertionEdge(at: value.location, in: frame) == .bottom)
                case nil:
                    break
                }
            }
    }

    @discardableResult
    private func move(_ item: SavedRequest, into folderID: UUID?, beside anchor: UUID? = nil, after: Bool = false) -> Bool {
        var destination = orderedRequests(in: folderID).filter { $0.id != item.id }
        if let anchor {
            guard let index = destination.firstIndex(where: { $0.id == anchor }) else { return false }
            destination.insert(item, at: index + (after ? 1 : 0))
        } else {
            destination.append(item)
        }
        item.folderID = folderID
        for (index, request) in destination.enumerated() where request.position != index {
            request.position = index
        }
        return persist()
    }

    private func promptForFolder(_ folder: RequestFolder? = nil) {
        editingFolder = folder
        folderName = folder?.name ?? ""
        namingFolder = true
    }

    private func saveFolder() {
        let name = folderName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        if let editingFolder {
            editingFolder.name = name
        } else {
            context.insert(RequestFolder(name: name))
        }
        persist()
    }

    private func removeFolder(_ folder: RequestFolder) {
        let ungrouped = orderedRequests(in: nil) + orderedRequests(in: folder.id)
        for (index, request) in ungrouped.enumerated() {
            request.folderID = nil
            request.position = index
        }
        context.delete(folder)
        persist()
    }

    @discardableResult
    private func persist() -> Bool {
        do {
            try context.save()
            return true
        } catch {
            context.rollback()
            storageError = error.localizedDescription
            return false
        }
    }
}

private struct DropHighlight: ViewModifier {
    let active: Bool

    func body(content: Content) -> some View {
        content
            .background(active ? WorkspaceColors.accent.opacity(0.19) : .clear,
                        in: RoundedRectangle(cornerRadius: 8))
            .overlay {
                if active {
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(WorkspaceColors.accentForeground, lineWidth: 2)
                        .allowsHitTesting(false)
                }
            }
    }
}

private struct FolderRow: View {
    @Environment(\.appTypography) private var typography
    let folder: RequestFolder
    let targeted: Bool
    let toggle: () -> Void
    let addRequest: () -> Void
    let rename: () -> Void
    let remove: () -> Void

    var body: some View {
        Button(action: toggle) {
            HStack(spacing: 8) {
                Image(systemName: folder.collapsed ? "chevron.right" : "chevron.down")
                    .font(typography.font(.caption))
                    .frame(width: 10)
                    .accessibilityHidden(true)
                Image(systemName: "folder")
                    .accessibilityHidden(true)
                Text(folder.name).font(typography.font(15, weight: .medium)).lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(8)
            .modifier(DropHighlight(active: targeted))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(folder.collapsed ? "Collapsed" : "Expanded")
        .contextMenu {
            Button("New Request in Folder", action: addRequest)
            Button("Rename Folder", action: rename)
            Button("Remove Folder and Ungroup Requests", action: remove)
        }
    }
}

private struct RequestRow<Drag: Gesture, MoveMenu: View>: View {
    @Environment(\.appTypography) private var typography
    let value: Draft
    let active: Bool
    let viewingHistory: Bool
    let height: CGFloat
    let insertionEdge: VerticalAlignment?
    let dragging: Bool
    let drag: Drag
    let select: () -> Void
    @ViewBuilder let moveMenu: () -> MoveMenu

    var body: some View {
        HStack(spacing: 4) {
            Button(action: select) {
                HStack(spacing: 12) {
                    TintedBadge(value.method, color: methodColor(value.method),
                                fill: viewingHistory && active ? WorkspaceColors.selectedBadgeFill : nil)
                    Text(value.name).font(typography.font(15)).lineLimit(1)
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(active ? .isSelected : [])
            .highPriorityGesture(drag)
            moveMenu()
        }
        .padding(.horizontal, 8)
        .frame(height: height)
        .foregroundStyle(viewingHistory && active ? .white : .primary)
        .background(active ? WorkspaceColors.accent.opacity(viewingHistory ? 1 : 0.19) : .clear,
                    in: RoundedRectangle(cornerRadius: 8))
        .opacity(dragging ? 0.45 : 1)
        .overlay(alignment: Alignment(horizontal: .center, vertical: insertionEdge ?? .top)) {
            if insertionEdge != nil {
                Capsule()
                    .fill(WorkspaceColors.accentForeground)
                    .frame(height: 3)
                    .allowsHitTesting(false)
            }
        }
        .contentShape(Rectangle())
    }
}
