import XCTest
@testable import RESTmate

final class ScriptTests: XCTestCase {
    private var executable: URL {
        Bundle(for: Self.self).bundleURL.deletingLastPathComponent().appendingPathComponent("RESTmate")
    }

    func testWorkerTimeoutThenNextSendPreparation() async throws {
        do {
            _ = try await ScriptWorker.evaluate("while (true) {}", executable: executable)
            XCTFail("Expected a timeout")
        } catch {
            XCTAssertEqual(error.localizedDescription, "Pre-request script timed out.")
        }

        let output = try await ScriptWorker.evaluate("""
            variables.set("stamp", "today");
            request.setHeader("authorization", "generated-token");
            request.setJsonBody({ createdAt: "today", count: 2 });
            """, executable: executable)
        var template = Draft()
        template.method = "POST"
        template.headers = [
            Header(name: "Authorization", value: "{{missing}}"),
            Header(name: "X-Date", value: "{{stamp}}")
        ]

        let injection = try ScriptInjection.apply(output, to: template)
        let prepared = try Builder.prepare(injection.draft, generatedHeaders: injection.generatedHeaders,
                                           generatedBody: injection.generatedBody)
        XCTAssertEqual(prepared.request.value(forHTTPHeaderField: "Authorization"), "generated-token")
        XCTAssertEqual(prepared.request.value(forHTTPHeaderField: "X-Date"), "today")
        let body = try XCTUnwrap(prepared.request.httpBody)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
        XCTAssertEqual(object["createdAt"] as? String, "today")
        XCTAssertEqual(object["count"] as? Int, 2)
        XCTAssertFalse(prepared.snapshot.contains("generated-token"))
        XCTAssertFalse(prepared.snapshot.contains("today"))
        XCTAssertEqual(template.headers[0].value, "{{missing}}")
        XCTAssertEqual(template.mode, "None")
    }

    func testCancellationStopsWorker() async throws {
        let task = Task { try await ScriptWorker.evaluate("while (true) {}", executable: executable) }
        try await Task.sleep(for: .milliseconds(100))
        task.cancel()
        do {
            _ = try await task.value
            XCTFail("Expected cancellation")
        } catch is CancellationError {
            // The helper was stopped before the two-second timeout.
        }
    }

    func testInterpolationEscapesJSONAndPreservesLiteralScriptOverrides() throws {
        var template = Draft()
        template.method = "POST"
        template.mode = "JSON"
        template.text = #"{"value":"prefix {{value}}"}"#
        let value = "quote \" and newline\n{{other}}"
        var output = ScriptOutput(variables: ["value": value])
        output.headers = [.init(name: "X-Value", value: "{{literal}}")]
        let injection = try ScriptInjection.apply(output, to: template)
        let body = try JSONDecoder().decode([String: String].self, from: Data(injection.draft.text.utf8))
        XCTAssertEqual(body["value"], "prefix " + value)
        XCTAssertEqual(injection.draft.headers.first?.value, "{{literal}}")

        XCTAssertThrowsError(try ScriptInjection.apply(ScriptOutput(), to: template))
        template.method = "GET"
        output.body = .init(mode: "Text", text: "invalid for GET")
        XCTAssertThrowsError(try ScriptInjection.apply(output, to: template))
    }

    func testLegacyDraftWithoutScriptFieldsDecodes() throws {
        let data = Data(#"{"name":"Old request","origin":"https://example.com","path":"/","method":"GET","headers":[],"mode":"None","text":""}"#.utf8)
        let draft = try JSONDecoder().decode(Draft.self, from: data)
        XCTAssertNil(draft.script)
        XCTAssertNil(draft.scriptEnabled)
    }
}
