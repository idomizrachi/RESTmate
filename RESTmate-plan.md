# RESTmate implementation plan

Build a local-first macOS REST client around one workflow: save a request, send it, change one thing, and compare the result with an earlier run. Borrow Postman’s separation of request and response, but use a native Mac sidebar and keyboard commands. Target macOS 14 or later for the first release so SwiftUI and SwiftData can handle the interface and local storage without extra dependencies.

## Request workspace

Use a saved-request sidebar and a detail pane split vertically between the request editor and the response viewer. The sidebar shows each request’s name and method. New Request opens a draft; Save (⌘S) gives it a persistent identity. Send (⌘Return) saves the current configuration before dispatch, so the result always belongs to a saved request. Invalid drafts can still be saved; validation blocks sending, not editing.

| Editor control | Behavior |
| --- | --- |
| Endpoint | Separate origin and path fields. For example, combine `https://api.example.com:8443` and `/v1/items?tag=a%2Fb`. Show the resolved URL before Send. Accept HTTP and HTTPS, preserve encoded path and query values, and reject a path that tries to replace the host. |
| Method | Offer GET, HEAD, POST, PUT, PATCH, DELETE and OPTIONS. For GET and HEAD, disable the body editor without erasing its draft; send no body. |
| Headers | Editable name/value rows with enable switches. Omit disabled rows. Validate field names and reject line breaks before sending. An enabled user-supplied Content-Type takes precedence over a body-mode default, regardless of capitalization. |
| Body | Choose None, Text, JSON or File. Send text as UTF-8. Validate JSON and show the parse error inline; send the original text rather than reformatting it. File mode selects a local file and uploads its raw bytes, not its path or a multipart wrapper. |

Duplicate (⌘D) creates a saved request named “Copy of …” with a new ID and independent copies of the current editor values, including headers and body configuration. File copies reference the same external file; replacing the reference in one request does not change the other. Select the copy immediately and start it with empty history.

## Local storage and response history

- **Saved request:** Store a stable UUID, name, timestamps, origin, path, method, ordered header rows, body mode, body text and optional file bookmark. For sandboxed file access, use a security-scoped bookmark from the file picker, resolve it at send time, and release access when the upload ends. Prompt to locate the file again if access is lost; never silently send an empty body.
- **Run record:** Relate each run to its saved request by ID. Capture an immutable snapshot at dispatch: method, resolved URL, enabled headers and body description. For files, record the filename and size, not a second copy of the upload. Record start time, duration, HTTP status or transport error, response headers, received byte count and response body preview. Keep sensitive header values such as Authorization and Cookie out of snapshots; use Keychain references for saved secret header values.
- **Response viewer:** Show the newest run by default with status, elapsed time and size. Offer raw text and formatted JSON when parsable; show metadata rather than decoding binary as text. Stream downloads and persist only a bounded preview (proposed default: 1 MiB per run); mark truncation explicitly. Never label a partial preview as the full response.
- **History controls:** List runs newest first for the selected request only. Selecting an older run shows what was sent and returned without overwriting the editor. Clear History names the request and number of runs before deleting them. Keep the saved request and every other request’s history. Disable clearing while that request is sending so a late completion cannot restore a cleared row.

## Implementation sequence and acceptance checks

1. **Persist and duplicate requests.** Create a SwiftUI macOS target, a versioned SwiftData schema, and the sidebar/editor. Keep draft values separate from stored models until save. Verify that two requests survive a relaunch and that changing a cloned header leaves the source unchanged.
2. **Build and send requests.** Separate URLRequest construction from an async URLSession runner. Enable outbound networking and user-selected read access in the sandbox. Use a controlled HTTP fixture to check the actual method, encoded URL, headers, UTF-8 body and binary upload bytes. Verify invalid JSON and inaccessible files fail before dispatch. Don’t retry mutating methods automatically.
3. **Persist and inspect runs.** Save a pending run before dispatch, then finalize the same run ID on success, cancellation or transport failure. Treat HTTP 4xx/5xx as responses with inspectable bodies. Mark unfinished runs interrupted on next launch rather than resending. Test switching sidebar selection during a slow response: completion must attach to the originating request.
4. **Verify the complete workflow.** Send the same request twice with different payloads, quit and reopen, and inspect both results. Duplicate the request and send the copy once. Clear the original’s history, relaunch, and verify the original still opens with its configuration intact and the copy still has its one run. Check large, empty and non-JSON responses as well as ordinary JSON.

## Suggested features after the first release

| Priority | Feature | Why add it |
| --- | --- | --- |
| First | Environments and variables | Switch a saved request between localhost, staging and production without maintaining three copies. Show the resolved host before sending. |
| First | Import and copy as cURL | Turn a command from API documentation into an editable request, or share a reproducible example with secrets omitted. |
| Next | Compare two runs | Highlight changed status, headers and JSON fields without making the user scan two raw responses. |
| Next | Collections, search and tags | Keep related endpoints together as the sidebar grows. |
| Later | Per-request history retention | Let users keep the last N runs or prune by age without clearing an entire history. |
