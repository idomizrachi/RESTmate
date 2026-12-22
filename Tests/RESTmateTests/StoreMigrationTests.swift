import Foundation
import SwiftData
import XCTest

@testable import RESTmate

final class StoreMigrationTests: XCTestCase {
  @MainActor
  func testSavedRequestStoresAllHeaderValues() throws {
    let schema = Schema(versionedSchema: StoreV2.self)
    let container = try ModelContainer(
      for: schema,
      configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    let context = container.mainContext
    let session = RequestSession()
    let headers = [
      Header(name: "Authorization", value: "Bearer example"),
      Header(enabled: false, name: "Cookie", value: "session=example"),
      Header(name: "X-API-Key", value: "example-key"),
    ]
    session.draft.headers = headers

    XCTAssertNotNil(session.save(nil, in: context))
    let request = try XCTUnwrap(context.fetch(FetchDescriptor<SavedRequest>()).first)
    let stored = try JSONDecoder().decode(Draft.self, from: request.data)
    XCTAssertEqual(stored.headers.map(\.value), headers.map(\.value))
    XCTAssertEqual(stored.headers.map(\.enabled), headers.map(\.enabled))
    XCTAssertTrue(stored.headers.allSatisfy { $0.secretID == nil })

    session.newRequest()
    XCTAssertTrue(session.load(request))
    XCTAssertEqual(session.draft.headers.map(\.value), headers.map(\.value))
  }

  @MainActor
  func testDeletingRequestRemovesOnlyItsHistory() throws {
    let container = try ModelContainer(
      for: Schema(versionedSchema: StoreV2.self),
      configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    let context = container.mainContext
    let session = RequestSession()
    let request = SavedRequest(data: Data())
    let other = SavedRequest(data: Data())
    let otherID = other.id
    context.insert(request)
    context.insert(other)
    let completed = Run(requestID: request.id, snapshot: "Completed")
    completed.pending = false
    context.insert(completed)
    context.insert(Run(requestID: request.id, snapshot: "Pending"))
    context.insert(Run(requestID: otherID, snapshot: "Other request"))
    try context.save()

    try session.delete(request, in: context)

    XCTAssertEqual(try context.fetch(FetchDescriptor<SavedRequest>()).map(\.id), [otherID])
    XCTAssertEqual(try context.fetch(FetchDescriptor<Run>()).map(\.requestID), [otherID])
  }

  @MainActor
  func testDeletingRequestBeforeSendStartsDoesNotCreateHistory() async throws {
    let container = try ModelContainer(
      for: Schema(versionedSchema: StoreV2.self),
      configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    let context = container.mainContext
    for deleteFromAnotherSession in [false, true] {
      let session = RequestSession()
      session.draft.origin = "http://127.0.0.1:1"
      session.send(nil, in: context)
      XCTAssertTrue(session.isSending)
      let request = try XCTUnwrap(context.fetch(FetchDescriptor<SavedRequest>()).first)

      let deletingSession = deleteFromAnotherSession ? RequestSession() : session
      try deletingSession.delete(request, in: context)
      let deadline = ContinuousClock.now + .seconds(3)
      while session.isSending, ContinuousClock.now < deadline {
        try await Task.sleep(for: .milliseconds(10))
      }

      XCTAssertFalse(session.isSending)
      XCTAssertTrue(try context.fetch(FetchDescriptor<SavedRequest>()).isEmpty)
      XCTAssertTrue(try context.fetch(FetchDescriptor<Run>()).isEmpty)
    }
  }

  @MainActor
  func testMigrationPreservesRequestsHistoryAndSidebarOrder() throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = directory.appending(path: "test.store")

    let newerID = UUID()
    let olderID = UUID()
    do {
      let schema = Schema(versionedSchema: StoreV1.self)
      let container = try ModelContainer(for: schema, configurations: ModelConfiguration(url: url))
      let older = StoreV1.SavedRequest(id: olderID, data: Data([1]))
      let newer = StoreV1.SavedRequest(id: newerID, data: Data([2]))
      older.updated = Date(timeIntervalSince1970: 100)
      newer.updated = Date(timeIntervalSince1970: 200)
      container.mainContext.insert(older)
      container.mainContext.insert(newer)
      container.mainContext.insert(StoreV1.Run(requestID: olderID, snapshot: "Saved run"))
      try container.mainContext.save()
    }
    do {
      let schema = Schema(versionedSchema: StoreV2.self)
      let container = try ModelContainer(
        for: schema, migrationPlan: Migration.self,
        configurations: ModelConfiguration(url: url))
      let context = container.mainContext
      let requests = try context.fetch(FetchDescriptor<SavedRequest>()).sorted {
        ($0.position ?? Int.max) < ($1.position ?? Int.max)
      }
      XCTAssertEqual(requests.map(\.id), [newerID, olderID])
      XCTAssertEqual(requests.map(\.position), [0, 1])
      XCTAssertEqual(requests.map(\.data), [Data([2]), Data([1])])
      XCTAssertTrue(requests.allSatisfy { $0.folderID == nil })
      let runs = try context.fetch(FetchDescriptor<Run>())
      XCTAssertEqual(runs.map(\.requestID), [olderID])
      XCTAssertEqual(runs.map(\.snapshot), ["Saved run"])

      let folder = RequestFolder(name: "Examples")
      context.insert(folder)
      requests[0].folderID = folder.id
      try context.save()
    }
    let container = try ModelContainer(
      for: Schema(versionedSchema: StoreV2.self), migrationPlan: Migration.self,
      configurations: ModelConfiguration(url: url))
    let context = container.mainContext
    let folder = try XCTUnwrap(context.fetch(FetchDescriptor<RequestFolder>()).first)
    XCTAssertEqual(folder.name, "Examples")
    let requests = try context.fetch(FetchDescriptor<SavedRequest>())
    XCTAssertEqual(requests.first(where: { $0.id == newerID })?.folderID, folder.id)
  }
}
