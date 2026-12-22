import Foundation
import Security
import SwiftData

enum Secrets {
  static func migrateLegacyHeaders(in context: ModelContext) throws {
    var migratedIDs = Set<String>()
    var remainingIDs = Set<String>()
    var allRequestsDecoded = true

    for request in try context.fetch(FetchDescriptor<SavedRequest>()) {
      guard
        var draft = try? JSONDecoder().decode(
          Draft.self,
          from: request.data
        )
      else {
        allRequestsDecoded = false
        continue
      }
      let restored = restoreLegacyHeaders(in: &draft)
      remainingIDs.formUnion(draft.headers.compactMap(\.secretID))
      guard !restored.isEmpty else { continue }
      request.data = try JSONEncoder().encode(draft)
      migratedIDs.formUnion(restored)
    }

    guard !migratedIDs.isEmpty else { return }
    try context.save()
    guard allRequestsDecoded else { return }
    for id in migratedIDs.subtracting(remainingIDs) {
      SecItemDelete(query(for: id) as CFDictionary)
    }
  }

  @discardableResult
  static func restoreLegacyHeaders(in draft: inout Draft) -> Set<String> {
    var restored = Set<String>()
    for index in draft.headers.indices {
      guard let id = draft.headers[index].secretID, let value = get(id)
      else { continue }
      draft.headers[index].value = value
      draft.headers[index].secretID = nil
      restored.insert(id)
    }
    return restored
  }

  private static func query(for id: String) -> [String: Any] {
    [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: "RESTmate",
      kSecAttrAccount as String: id,
    ]
  }

  private static func get(_ id: String) -> String? {
    var lookup = query(for: id)
    lookup[kSecReturnData as String] = true
    var result: CFTypeRef?
    guard
      SecItemCopyMatching(lookup as CFDictionary, &result)
        == errSecSuccess,
      let data = result as? Data
    else { return nil }
    return String(data: data, encoding: .utf8)
  }
}
