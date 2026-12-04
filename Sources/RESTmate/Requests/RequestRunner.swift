import Foundation

struct ResultData {
    let status: Int
    let headers: String
    let bytes: Int64
    let preview: Data
}

enum Runner {
    static func send(_ prepared: Prepared) async throws -> ResultData {
        defer { prepared.release() }
        try Task.checkCancellation()
        var request = prepared.request
        if let file = prepared.file { request.httpBodyStream = InputStream(url: file) }
        let session = URLSession(configuration: .ephemeral)
        defer { session.invalidateAndCancel() }
        let (stream, response) = try await session.bytes(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw Failure("The server did not return an HTTP response")
        }
        var preview = Data()
        var count: Int64 = 0
        for try await byte in stream {
            count += 1
            if preview.count < 1_048_576 { preview.append(byte) }
        }
        return ResultData(status: http.statusCode, headers: http.allHeaderFields.map { "\($0.key): \($0.value)" }.sorted().joined(separator: "\n"), bytes: count, preview: preview)
    }
}
