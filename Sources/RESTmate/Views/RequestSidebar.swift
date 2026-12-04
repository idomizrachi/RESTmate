import SwiftUI
import SwiftData

struct RequestSidebar: View {
    @Environment(\.modelContext) private var context
    let requests: [SavedRequest]
    let folders: [RequestFolder]
    @Binding var selected: UUID?
    let viewingHistory: Bool
    let newRequest: () -> Void

    @State private var editingFolder: RequestFolder?
    @State private var folderName = ""
    @State private var namingFolder = false
    @State private var storageError: String?
    @State private var rootTargeted = false

    private let rowHeight: CGFloat = 38
    private let dragPrefix = "restmate-request:"

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if viewingHistory {
                HStack(spacing: 10) {
                    Image(systemName: "chevron.left.forwardslash.chevron.right")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 32, height: 32)
                        .background(WorkspaceColors.accent, in: RoundedRectangle(cornerRadius: 8))
                        .accessibilityHidden(true)
                    Text("RESTmate").font(.title3.bold())
                }
                .padding(.horizontal, 16)
                .frame(height: 48)
            }
            HStack(spacing: 12) {
                Text("Saved Requests").font(.system(size: 15, weight: .semibold))
                Spacer(minLength: 0)
                Button { promptForFolder() } label: {
                    Image(systemName: "folder.badge.plus")
                }
                .buttonStyle(.borderless)
                .help("New Folder")
                .accessibilityLabel("New Folder")
                Button(action: newRequest) {
                    Image(systemName: "plus")
                }
                .buttonStyle(.borderless)
                .help("New Request")
                .accessibilityLabel("New Request")
                .keyboardShortcut("n")
            }
            .padding(16)
            if !viewingHistory { Divider() }
            ScrollView {
                LazyVStack(spacing: 2) {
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
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(8)
                            .background(rootTargeted ? WorkspaceColors.accent.opacity(0.19) : .clear,
                                        in: RoundedRectangle(cornerRadius: 8))
                            .contentShape(Rectangle())
                            .dropDestination(for: String.self) { values, _ in
                                drop(values, in: nil)
                            } isTargeted: { rootTargeted = $0 }
                    }
                    ForEach(orderedRequests(in: nil)) { item in
                        requestRow(item)
                    }
                }
                .padding(8)
            }
        }
        .frame(width: 224)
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
        FolderRow(folder: folder) {
            folder.collapsed.toggle()
            persist()
        } rename: {
            promptForFolder(folder)
        } remove: {
            removeFolder(folder)
        } drop: { values in
            drop(values, in: folder.id)
        }
    }

    private func requestRow(_ item: SavedRequest) -> some View {
        let value = (try? JSONDecoder().decode(Draft.self, from: item.data)) ?? Draft()
        return RequestRow(value: value, active: selected == item.id,
                          viewingHistory: viewingHistory, height: rowHeight) {
            selected = item.id
        } drop: { values, location in
            drop(values, in: item.folderID, beside: item.id, after: location.y >= rowHeight / 2)
        }
        .draggable(dragPrefix + item.id.uuidString)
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
                Menu("Move to") {
                    Button("Ungrouped") { move(item, into: nil) }.disabled(item.folderID == nil)
                    ForEach(folders) { folder in
                        Button(folder.name) { move(item, into: folder.id) }
                            .disabled(item.folderID == folder.id)
                    }
                }
            }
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

    private func drop(_ values: [String], in folderID: UUID?, beside anchor: UUID? = nil, after: Bool = false) -> Bool {
        guard values.count == 1, let value = values.first, value.hasPrefix(dragPrefix),
              let id = UUID(uuidString: String(value.dropFirst(dragPrefix.count))),
              let item = requests.first(where: { $0.id == id }), id != anchor else { return false }
        return move(item, into: folderID, beside: anchor, after: after)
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

private struct FolderRow: View {
    let folder: RequestFolder
    let toggle: () -> Void
    let rename: () -> Void
    let remove: () -> Void
    let drop: ([String]) -> Bool

    @State private var targeted = false

    var body: some View {
        Button(action: toggle) {
            HStack(spacing: 8) {
                Image(systemName: folder.collapsed ? "chevron.right" : "chevron.down")
                    .font(.caption)
                    .frame(width: 10)
                    .accessibilityHidden(true)
                Image(systemName: "folder")
                    .accessibilityHidden(true)
                Text(folder.name).font(.system(size: 15, weight: .medium)).lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(8)
            .background(targeted ? WorkspaceColors.accent.opacity(0.19) : .clear,
                        in: RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(folder.collapsed ? "Collapsed" : "Expanded")
        .contextMenu {
            Button("Rename Folder", action: rename)
            Button("Remove Folder and Ungroup Requests", action: remove)
        }
        .dropDestination(for: String.self) { values, _ in
            drop(values)
        } isTargeted: { targeted = $0 }
    }
}

private struct RequestRow: View {
    let value: Draft
    let active: Bool
    let viewingHistory: Bool
    let height: CGFloat
    let select: () -> Void
    let drop: ([String], CGPoint) -> Bool

    @State private var targeted = false

    var body: some View {
        Button(action: select) {
            HStack(spacing: 12) {
                TintedBadge(value.method, color: methodColor(value.method),
                            fill: viewingHistory && active ? WorkspaceColors.selectedBadgeFill : nil)
                Text(value.name).font(.system(size: 15)).lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .frame(height: height)
            .foregroundStyle(viewingHistory && active ? .white : .primary)
            .background(active ? WorkspaceColors.accent.opacity(viewingHistory ? 1 : 0.19) : .clear,
                        in: RoundedRectangle(cornerRadius: 8))
            .overlay {
                if targeted {
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(WorkspaceColors.accent, lineWidth: 2)
                        .allowsHitTesting(false)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(active ? .isSelected : [])
        .dropDestination(for: String.self, action: drop) { targeted = $0 }
    }
}
