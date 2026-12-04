import Foundation

struct ScriptInjection {
    let draft: Draft
    let generatedHeaders: Set<UUID>
    let generatedBody: Bool

    private static let placeholder = #/\{\{([A-Za-z_][A-Za-z0-9_.-]*)\}\}/#
    private static let jsonString = #/"([^"\\]|\\.)*"/#

    static func apply(_ output: ScriptOutput, to template: Draft) throws -> ScriptInjection {
        var draft = template
        var generatedHeaders: Set<UUID> = []
        var generatedBody = false

        let overrides = Dictionary(output.headers.map { ($0.name.lowercased(), $0) },
                                   uniquingKeysWith: { _, last in last })
        var applied: Set<String> = []
        draft.headers = try draft.headers.compactMap { row in
            var row = row
            let key = row.name.lowercased()
            if let override = overrides[key] {
                guard applied.insert(key).inserted else { return nil }
                row.name = override.name
                row.value = override.value
                row.enabled = true
                generatedHeaders.insert(row.id)
            } else if row.enabled {
                let resolved = try interpolate(row.value, variables: output.variables)
                if resolved != row.value { generatedHeaders.insert(row.id) }
                row.value = resolved
            }
            return row
        }
        for override in output.headers {
            let key = override.name.lowercased()
            guard applied.insert(key).inserted, let last = overrides[key] else { continue }
            let row = Header(name: last.name, value: last.value)
            draft.headers.append(row)
            generatedHeaders.insert(row.id)
        }

        let allowsBody = !["GET", "HEAD"].contains(draft.method)
        if let body = output.body {
            guard allowsBody, draft.mode != "File" else {
                throw Failure("The pre-request script cannot replace the body in this request mode.")
            }
            draft.mode = body.mode
            draft.text = body.text
            generatedBody = true
        } else if allowsBody, draft.mode == "Text" || draft.mode == "JSON" {
            draft.text = try draft.mode == "JSON"
                ? interpolateJSON(draft.text, variables: output.variables)
                : interpolate(draft.text, variables: output.variables)
            generatedBody = draft.text != template.text
        }
        return ScriptInjection(draft: draft, generatedHeaders: generatedHeaders, generatedBody: generatedBody)
    }

    private static func interpolate(_ text: String, variables: [String: String], json: Bool = false) throws -> String {
        var result = ""
        var cursor = text.startIndex
        for match in text.matches(of: placeholder) {
            let name = String(match.output.1)
            guard let value = variables[name] else { throw Failure("Missing pre-request variable \(name).") }
            result += text[cursor..<match.range.lowerBound]
            if json {
                let encoded = try JSONEncoder().encode(value)
                result += String(decoding: encoded.dropFirst().dropLast(), as: UTF8.self)
            } else {
                result += value
            }
            cursor = match.range.upperBound
        }
        return result + text[cursor...]
    }

    private static func interpolateJSON(_ text: String, variables: [String: String]) throws -> String {
        guard text.contains("{{") else { return text }
        guard (try? JSONSerialization.jsonObject(with: Data(text.utf8), options: [.fragmentsAllowed])) != nil else {
            throw Failure("Use JSON placeholders inside quoted string values.")
        }

        var result = ""
        var cursor = text.startIndex
        for match in text.matches(of: jsonString) {
            result += text[cursor..<match.range.lowerBound]
            let token = String(text[match.range])
            let after = text[match.range.upperBound...].drop(while: { $0.isWhitespace })
            if after.first == ":" && token.contains(placeholder) {
                throw Failure("Use JSON placeholders in string values only.")
            }
            result += try interpolate(token, variables: variables, json: true)
            cursor = match.range.upperBound
        }
        return result + text[cursor...]
    }
}
