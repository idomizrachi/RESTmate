import Foundation

struct Failure: LocalizedError {
    let message: String

    init(_ message: String) {
        self.message = message
    }

    var errorDescription: String? { message }
}

struct Prepared {
    var request: URLRequest
    var file: URL?
    var snapshot: String
    func release() {
        file?.stopAccessingSecurityScopedResource()
    }
}

enum Builder {
    private static let headerPunctuation = Set("!#$%&'*+-.^_`|~".utf8)

    static func url(_ draft: Draft) throws -> URL {
        guard let base = URLComponents(string: draft.origin),
              ["http", "https"].contains(base.scheme?.lowercased() ?? ""),
              base.host != nil, base.user == nil, base.password == nil,
              base.query == nil, base.fragment == nil,
              base.path.isEmpty || base.path == "/",
              draft.path.hasPrefix("/"), !draft.path.hasPrefix("//"),
              !draft.path.contains("\\"), !draft.path.contains("#"),
              let url = URL(string: draft.origin.trimmingCharacters(in: CharacterSet(charactersIn: "/")) + draft.path),
              url.host == base.host else {
            throw Failure("Enter an HTTP(S) origin and an absolute path that does not replace the host.")
        }
        return url
    }
    static func prepare(_ draft: Draft, generatedHeaders: Set<UUID> = [], generatedBody: Bool = false) throws -> Prepared {
        let endpoint = try url(draft)
        var request = URLRequest(url: endpoint)
        request.httpMethod = draft.method
        var lines = ["\(draft.method) \(endpoint.absoluteString)"]

        for header in draft.headers where header.enabled {
            let validName = !header.name.isEmpty && header.name.utf8.allSatisfy { byte in
                switch byte {
                case 48...57, 65...90, 97...122: true
                default: headerPunctuation.contains(byte)
                }
            }
            guard validName, !header.value.contains("\r"), !header.value.contains("\n") else {
                throw Failure("Invalid header name or line break in header value")
            }
            request.setValue(header.value, forHTTPHeaderField: header.name)
            lines.append("\(header.name): \((header.sensitive || generatedHeaders.contains(header.id)) ? "[redacted]" : header.value)")
        }

        var bodyPreview = ""
        var file: URL?
        if !["GET", "HEAD"].contains(draft.method) {
            switch draft.mode {
            case "JSON", "Text":
                let data = Data(draft.text.utf8)
                if draft.mode == "JSON" {
                    _ = try JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
                }
                request.httpBody = data
                if !draft.headers.contains(where: { $0.enabled && $0.name.lowercased() == "content-type" }) {
                    let contentType = draft.mode == "JSON" ? "application/json" : "text/plain; charset=utf-8"
                    request.setValue(contentType, forHTTPHeaderField: "Content-Type")
                }
                let limit = 32_768
                if !generatedBody {
                    bodyPreview = String(decoding: data.prefix(limit), as: UTF8.self)
                    if data.count > limit { bodyPreview += "\n[Preview truncated]" }
                }
                lines.append("Body: \(draft.mode), \(data.count) bytes")
            case "File":
                guard let bookmark = draft.bookmark else { throw Failure("Choose an upload file") }
                var stale = false
                let url = try URL(resolvingBookmarkData: bookmark, options: [.withSecurityScope], bookmarkDataIsStale: &stale)
                guard !stale, url.startAccessingSecurityScopedResource() else { throw Failure("Locate the upload file again") }
                do {
                    let values = try url.resourceValues(forKeys: [.fileSizeKey, .isReadableKey])
                    guard values.isReadable == true else { throw Failure("Locate the upload file again") }
                    lines.append("File: \(url.lastPathComponent), \(values.fileSize ?? 0) bytes")
                    file = url
                } catch {
                    url.stopAccessingSecurityScopedResource()
                    throw error
                }
            default: break
            }
        }
        return Prepared(request: request, file: file, snapshot: lines.joined(separator: "\n") + (bodyPreview.isEmpty ? "" : "\n\n" + bodyPreview))
    }
}
