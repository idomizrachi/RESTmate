import Darwin
import Foundation
import JavaScriptCore

struct ScriptOutput: Codable {
    struct HeaderValue: Codable {
        let name: String
        let value: String
    }

    struct Body: Codable {
        let mode: String
        let text: String
    }

    var variables: [String: String] = [:]
    var headers: [HeaderValue] = []
    var body: Body?
    var error: String?
}

enum ScriptWorker {
    private static let sourceLimit = 64 * 1024
    private static let outputLimit = 256 * 1024

    static func evaluate(_ source: String, executable: URL? = Bundle.main.executableURL) async throws -> ScriptOutput {
        let input = Data(source.utf8)
        guard input.count <= sourceLimit else { throw Failure("Pre-request script exceeds 64 KiB.") }
        guard let executable else { throw Failure("Could not locate the pre-request script runner.") }

        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false,
                                                attributes: [.posixPermissions: 0o700])
        defer { try? FileManager.default.removeItem(at: directory) }
        let inputURL = directory.appendingPathComponent("input")
        let outputURL = directory.appendingPathComponent("output")
        try input.write(to: inputURL)
        try Data().write(to: outputURL)
        let inputFile = try FileHandle(forReadingFrom: inputURL)
        defer { try? inputFile.close() }
        let outputFile = try FileHandle(forUpdating: outputURL)
        defer { try? outputFile.close() }
        // Keep request values in open descriptors so a crash cannot leave them on disk.
        try FileManager.default.removeItem(at: inputURL)
        try FileManager.default.removeItem(at: outputURL)

        let process = Process()
        process.executableURL = executable
        process.arguments = ["--pre-request-script"]
        process.standardInput = inputFile
        process.standardOutput = outputFile
        process.standardError = FileHandle.nullDevice
        try Task.checkCancellation()
        try process.run()
        defer {
            if process.isRunning {
                kill(process.processIdentifier, SIGKILL)
                process.waitUntilExit()
            }
        }

        let deadline = ContinuousClock.now + .seconds(2)
        while process.isRunning {
            if ContinuousClock.now >= deadline { throw Failure("Pre-request script timed out.") }
            try await Task.sleep(for: .milliseconds(10))
        }
        try Task.checkCancellation()
        guard process.terminationStatus == 0 else {
            throw Failure("The pre-request script runner stopped unexpectedly.")
        }

        try outputFile.seek(toOffset: 0)
        let data = try outputFile.readToEnd() ?? Data()
        let result = try JSONDecoder().decode(ScriptOutput.self, from: data)
        if let error = result.error { throw Failure(error) }
        return result
    }

    static func run() {
        // The parent enforces wall time. A CPU limit also covers a lost parent.
        var cpu = rlimit(rlim_cur: 3, rlim_max: 3)
        guard setrlimit(RLIMIT_CPU, &cpu) == 0 else { exit(1) }
        do {
            let data = try FileHandle.standardInput.read(upToCount: sourceLimit + 1) ?? Data()
            guard data.count <= sourceLimit, let source = String(data: data, encoding: .utf8) else { exit(1) }
            try FileHandle.standardOutput.write(contentsOf: JSONEncoder().encode(execute(source)))
        } catch {
            exit(1)
        }
    }

    private static func execute(_ source: String) -> ScriptOutput {
        guard let context = JSContext() else { return ScriptOutput(error: "Could not start JavaScript.") }
        var output = ScriptOutput()
        var remaining = outputLimit
        let record: @convention(block) (String, String, String) -> Bool = { kind, name, value in
            remaining -= kind.utf8.count + name.utf8.count + value.utf8.count
            guard remaining >= 0 else {
                output.error = "Pre-request script output exceeds 256 KiB."
                return false
            }
            switch kind {
            case "variable":
                output.variables[name] = value
            case "header":
                output.headers.append(.init(name: name, value: value))
            case "JSON", "Text":
                output.body = .init(mode: kind, text: value)
            default:
                return false
            }
            return true
        }
        context.setObject(record, forKeyedSubscript: "recordScriptOutput" as NSString)
        context.exceptionHandler = { _, exception in
            // Exception messages can contain generated header and body values.
            guard output.error == nil else { return }
            let line = exception?.forProperty("line")
            if let line, line.isNumber, line.toInt32() > 0 {
                output.error = "Pre-request script failed on line \(line.toInt32())."
            } else {
                output.error = "Pre-request script failed."
            }
        }
        context.evaluateScript("""
            (function (record, stringify) {
                delete globalThis.recordScriptOutput;
                function write(kind, name, value) {
                    if (typeof name !== "string" || typeof value !== "string")
                        throw new TypeError("Expected a string");
                    if (!record(kind, name, value))
                        throw new RangeError("Script output limit exceeded");
                }
                globalThis.variables = Object.freeze({
                    set(name, value) { write("variable", name, value); }
                });
                globalThis.request = Object.freeze({
                    setHeader(name, value) { write("header", name, value); },
                    setTextBody(value) { write("Text", "", value); },
                    setJsonBody(value) { write("JSON", "", stringify(value)); }
                });
            })(recordScriptOutput, JSON.stringify);
            """)
        if output.error == nil { context.evaluateScript(source) }
        if let error = output.error { return ScriptOutput(error: error) }
        return output
    }
}
