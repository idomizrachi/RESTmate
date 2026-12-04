import Foundation
import SwiftData

enum StoreV1: VersionedSchema {
    static var versionIdentifier = Schema.Version(1, 0, 0)
    static var models: [any PersistentModel.Type] { [SavedRequest.self, Run.self] }
    @Model final class SavedRequest {
        @Attribute(.unique) var id: UUID
        var created: Date
        var updated: Date
        var data: Data
        init(id: UUID = UUID(), data: Data) { self.id = id; self.data = data; created = Date(); updated = Date() }
    }
    @Model final class Run {
        @Attribute(.unique) var id: UUID
        var requestID: UUID
        var started: Date
        var duration: Double = 0
        var status: Int?
        var error: String?
        var pending = true
        var snapshot: String
        var headers = ""
        var bytes: Int64 = 0
        var preview = Data()
        var truncated = false
        init(requestID: UUID, snapshot: String) { id = UUID(); self.requestID = requestID; self.snapshot = snapshot; started = Date() }
    }
}
enum StoreV2: VersionedSchema {
    static var versionIdentifier = Schema.Version(2, 0, 0)
    static var models: [any PersistentModel.Type] { [SavedRequest.self, RequestFolder.self, StoreV1.Run.self] }

    @Model final class SavedRequest {
        @Attribute(.unique) var id: UUID
        var created: Date
        var updated: Date
        var data: Data
        var folderID: UUID?
        var position: Int?

        init(id: UUID = UUID(), data: Data) {
            self.id = id
            self.data = data
            let timestamp = Date()
            created = timestamp
            updated = timestamp
        }
    }

    @Model final class RequestFolder {
        @Attribute(.unique) var id: UUID
        var name: String
        var created: Date
        var collapsed = false

        init(name: String) {
            id = UUID()
            self.name = name
            created = Date()
        }
    }
}

typealias SavedRequest = StoreV2.SavedRequest
typealias RequestFolder = StoreV2.RequestFolder
typealias Run = StoreV1.Run

enum Migration: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [StoreV1.self, StoreV2.self] }
    static var stages: [MigrationStage] {
        [.custom(fromVersion: StoreV1.self, toVersion: StoreV2.self, willMigrate: nil) { context in
            let requests = try context.fetch(FetchDescriptor<SavedRequest>(sortBy: [
                SortDescriptor(\.updated, order: .reverse)
            ]))
            for (index, request) in requests.enumerated() {
                request.position = index
            }
            try context.save()
        }]
    }
}
