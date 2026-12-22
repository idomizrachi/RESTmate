import AppKit
import Observation
import SwiftData

@MainActor
@Observable
final class RequestSession {
  var selected: UUID?
  var draft = Draft()
  var shown: UUID?
  private var saveError: String?
  private var sendErrors: [UUID: String] = [:]
  var error: String? { saveError ?? selected.flatMap { sendErrors[$0] } }
  private var tasks: [UUID: Task<Void, Never>] = [:]

  var isSending: Bool {
    guard let selected else { return false }
    return tasks[selected] != nil
  }

  func newRequest() {
    selected = nil
    saveError = nil
    draft = Draft()
    shown = nil
  }

  func load(_ item: SavedRequest?) -> Bool {
    shown = nil
    saveError = nil
    guard let item,
      var value = try? JSONDecoder().decode(Draft.self, from: item.data)
    else { return false }
    Secrets.restoreLegacyHeaders(in: &value)
    draft = value
    return true
  }

  @discardableResult
  func save(
    _ existing: SavedRequest?,
    in context: ModelContext,
    folderID: UUID? = nil
  ) -> UUID? {
    do {
      var stored = draft
      for index in stored.headers.indices
      where !stored.headers[index].value.isEmpty {
        stored.headers[index].secretID = nil
      }
      let data = try JSONEncoder().encode(stored)
      let item = existing ?? SavedRequest(data: data)
      if existing == nil {
        item.folderID = folderID
        context.insert(item)
      }
      item.data = data
      item.updated = Date()
      try context.save()
      draft = stored
      selected = item.id
      saveError = nil
      return item.id
    } catch {
      saveError = error.localizedDescription
      return nil
    }
  }

  func duplicate(in context: ModelContext, folderID: UUID?) {
    draft.name = "Copy of \(draft.name)"
    for index in draft.headers.indices {
      draft.headers[index].id = UUID()
      draft.headers[index].secretID = nil
    }
    selected = nil
    shown = nil
    save(nil, in: context, folderID: folderID)
  }

  func delete(_ request: SavedRequest, in context: ModelContext) throws {
    let id = request.id
    do {
      let runs = try context.fetch(
        FetchDescriptor<Run>(predicate: #Predicate { $0.requestID == id }))
      for run in runs { context.delete(run) }
      context.delete(request)
      try context.save()
    } catch {
      context.rollback()
      throw error
    }
    tasks[id]?.cancel()
    sendErrors[id] = nil
  }

  func chooseFile() {
    let panel = NSOpenPanel()
    panel.canChooseDirectories = false
    guard panel.runModal() == .OK, let url = panel.url else { return }
    do {
      draft.bookmark = try url.bookmarkData(
        options: [.withSecurityScope],
        includingResourceValuesForKeys: nil,
        relativeTo: nil
      )
    } catch {
      saveError = error.localizedDescription
    }
  }

  func send(
    _ existing: SavedRequest?,
    in context: ModelContext,
    folderID: UUID? = nil
  ) {
    guard !isSending,
      let id = save(existing, in: context, folderID: folderID)
    else { return }
    let template = draft
    sendErrors[id] = nil
    tasks[id] = Task {
      defer { tasks[id] = nil }
      do {
        let prepared: Prepared
        if template.scriptEnabled == true {
          let output = try await ScriptWorker.evaluate(
            template.script ?? ""
          )
          try Task.checkCancellation()
          let injection = try ScriptInjection.apply(
            output,
            to: template
          )
          prepared = try Builder.prepare(
            injection.draft,
            generatedHeaders: injection.generatedHeaders,
            generatedBody: injection.generatedBody
          )
        } else {
          try Task.checkCancellation()
          prepared = try Builder.prepare(template)
        }
        let run = Run(requestID: id, snapshot: prepared.snapshot)
        let runID = run.id
        do {
          guard
            try context.fetchCount(
              FetchDescriptor<SavedRequest>(predicate: #Predicate { $0.id == id })) > 0
          else {
            prepared.release()
            return
          }
          context.insert(run)
          try context.save()
        } catch {
          if run.modelContext != nil { context.delete(run) }
          prepared.release()
          throw error
        }
        if selected == id { shown = nil }
        let result: Result<ResultData, Error>
        do {
          result = .success(try await Runner.send(prepared))
        } catch {
          result = .failure(error)
        }
        guard
          let run = try context.fetch(
            FetchDescriptor<Run>(predicate: #Predicate { $0.id == runID })
          ).first
        else { return }
        switch result {
        case .success(let result):
          run.status = result.status
          run.headers = result.headers
          run.bytes = result.bytes
          run.preview = result.preview
          run.truncated = result.bytes > result.preview.count
        case .failure(let error):
          run.error = error.localizedDescription
        }
        run.duration = Date().timeIntervalSince(run.started)
        run.pending = false
        try context.save()
      } catch is CancellationError {
        return
      } catch {
        sendErrors[id] = error.localizedDescription
      }
    }
  }

  func cancel() {
    guard let selected else { return }
    tasks[selected]?.cancel()
  }

  func clear(_ runs: [Run], in context: ModelContext) {
    let removesShownRun = runs.contains { $0.id == shown }
    for run in runs { context.delete(run) }
    do {
      try context.save()
      if removesShownRun { shown = nil }
    } catch {
      saveError = error.localizedDescription
    }
  }
}
