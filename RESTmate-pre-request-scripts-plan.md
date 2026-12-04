# RESTmate pre-request scripting plan

Add an optional JavaScript script to each saved request. RESTmate runs it on Send so users can calculate a fresh timestamp, build a JSON payload, or inject a value into multiple headers and body fields. Script output applies to that send only. RESTmate saves the script and request template together.

## Script API

Use Apple’s JavaScriptCore framework with a small synchronous API.

| API | Behavior |
| --- | --- |
| `variables.set(name, value)` | Set a string for the current send. Reference it as `{{name}}` in enabled header values and text or JSON body templates. |
| `request.setHeader(name, value)` | Replace existing rows with a matching header name, case-insensitively, with one enabled outgoing header. Add the header if it is absent. |
| `request.setTextBody(value)` | Replace the outgoing body with UTF-8 text. |
| `request.setJsonBody(value)` | Serialize a JavaScript JSON value and replace the outgoing body. Report serialization failures as script errors. |

```javascript
const timestamp = new Date().toISOString();

variables.set("timestamp", timestamp);
request.setHeader("X-Request-Timestamp", timestamp);
request.setJsonBody({
  createdAt: timestamp,
  expiresAt: new Date(Date.parse(timestamp) + 60_000).toISOString()
});
```

With the same script variable, a saved header value can be `{{timestamp}}`. To populate a saved JSON template, omit the direct body setter and use a quoted placeholder such as `{"createdAt":"{{timestamp}}"}`. In JSON mode, allow placeholders only inside string values and JSON-escape the replacement string. Use the direct JSON setter for computed numbers, booleans, arrays, and objects.

Resolve placeholders once. Show a preparation error for missing variables, with scripting enabled. Apply direct header and body overrides after choosing which saved template fields still need interpolation. Treat direct setter output literally. The last setter call wins for a given header or body. Block body setters for GET, HEAD, and File mode. File uploads still support calculated headers.

## Implementation

1. **Persist the script in `Draft.swift`.** Add optional source and an enable flag using backward-compatible decoding. Existing drafts open with scripting off. Keep the fields in the existing encoded draft payload and verify save, reload, and duplicate behavior.
2. **Add a script editor in `RequestEditor.swift`.** Reuse the native request code editor where practical. Add an enable toggle and a compact API example. Display preparation errors near the editor, with a line number for JavaScript errors when available. Keep script controls usable when the request has no body.
3. **Implement the script runner.** Use a fresh JavaScript context per send and run it off the main actor. Supply only the write APIs above. Keep Keychain values, raw request inputs, filesystem and network access, and native app objects outside the script context. Bound script size and collected output. Verify an enforceable execution deadline and cancellation on supported macOS versions using public APIs before integrating the runner. If an in-process context cannot be stopped reliably, validate a terminable helper under the app sandbox, using bounded input and output across the process boundary. Release the feature only after an infinite loop can be stopped and a subsequent send succeeds.
4. **Integrate before request preparation in `RequestSession.swift`.** Save the editor draft as Send does today, capture its value and request ID, and register the task before suspending. Evaluate the script, apply its output to the captured draft, and pass that draft to `Builder.prepare`. Reuse the builder’s header and JSON validation, Content-Type handling, and file access. Create the run and call `Runner.send` only after successful preparation. Keep cancellation active during preparation and associate completion or errors with the originating request when the user switches selection.
5. **Handle errors and history.** Script exceptions, timeouts, missing variables, validation failures, and cancellation before dispatch must prevent the HTTP call. Build history snapshots from the actual outgoing request with existing sensitive-header redaction. Use a body type and byte count for script-generated bodies and omit script-provided values from persisted header previews. Keep exception reporting concise and exclude request values, script source, and raw exception objects from logs and history.

## Acceptance checks

- An existing saved request loads and sends with the same HTTP method, URL, headers, and body. A scripted request survives relaunch and duplication with its source and enable state intact.
- A controlled HTTP fixture receives a script-generated header and JSON body. Run a deterministic per-send script twice and verify that the values differ as expected while the saved template remains unchanged. Verify case-insensitive header replacement, text substitution, JSON escaping, and the precedence of direct setters.
- Invalid JavaScript, a missing variable, an invalid header, an incompatible body setter, an infinite loop, and cancellation during preparation each produce zero HTTP calls. A subsequent valid send succeeds.
- Script-provided authorization values reach the fixture and stay out of history. Script-generated bodies show the correct byte count in history. Switching requests during preparation preserves each request’s own status and run association.
- Run the app and compare the updated editor with the existing mockups. Check layout, spacing, typography, and colors, then exercise the disabled, editing, preparing, error, and cancellation states.
