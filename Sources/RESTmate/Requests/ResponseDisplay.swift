import Foundation

func display(_ run: Run, formatted: Bool) -> String {
  if formatted, !run.truncated,
    let object = try? JSONSerialization.jsonObject(
      with: run.preview,
      options: [.fragmentsAllowed]
    ),
    let data = try? JSONSerialization.data(
      withJSONObject: object,
      options: [.prettyPrinted, .sortedKeys, .fragmentsAllowed]
    ), let text = String(data: data, encoding: .utf8)
  {
    return text
  }
  guard let text = String(data: run.preview, encoding: .utf8),
    !text.unicodeScalars.contains(where: { $0.value == 0 })
  else { return "Binary response · \(run.bytes) bytes" }
  return text.isEmpty ? "Empty response" : text
}
