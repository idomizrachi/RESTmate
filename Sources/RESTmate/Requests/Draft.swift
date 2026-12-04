import Foundation

struct Header: Codable, Identifiable {
    var id = UUID()
    var enabled = true
    var name = ""
    var value = ""
    var secretID: String?
    var sensitive: Bool { ["authorization", "cookie", "proxy-authorization", "set-cookie"].contains(name.lowercased()) }
}
struct Draft: Codable {
    var name = "New Request"
    var origin = "https://example.com"
    var path = "/"
    var method = "GET"
    var headers: [Header] = []
    var mode = "None"
    var text = ""
    var bookmark: Data?
    var script: String?
    var scriptEnabled: Bool?
}
