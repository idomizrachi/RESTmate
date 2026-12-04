# RESTmate

RESTmate is a local-first REST client for macOS 14 and later. It uses SwiftUI and SwiftData and has no third-party dependencies.

## Build and run

Open `RESTmate.xcodeproj` in Xcode 16 or later, select the **RESTmate** scheme and **My Mac**, then press ⌘R.

To build a standalone app from the terminal with Xcode installed, run:

```sh
zsh scripts/build-app.sh
open dist/RESTmate.app
```

The script builds a release app bundle with identifier `local.RESTmate` and signs it ad hoc by default. Set `SIGNING_IDENTITY` to your Apple Development signing identity to use that identity. The script defaults to Xcode in `/Applications/Xcode.app`. Set `DEVELOPER_DIR` if Xcode is installed elsewhere.

## Work with requests

- Press ⌘N for a new draft, ⌘S to save, ⌘D to duplicate, and ⌘Return to send. Sending saves the draft first. Use **Cancel** to stop an active send.
- Create folders in the sidebar to group saved requests. Drag requests to reorder them or move them between folders. Removing a folder moves its requests to **Ungrouped**.
- Use text, JSON, or a file for the request body. GET and HEAD retain the body draft and send no body. File uploads use security-scoped bookmarks.
- Mark sensitive headers to store their values in Keychain and redact them from request snapshots.
- Open **History** in the response pane to inspect previous runs, delete individual runs, or clear the selected request’s history. Each run stores up to 1 MiB of the response body and counts the full streamed response. Pending runs are marked interrupted on the next launch.
- Use ⌘+, ⌘−, and ⌘0 to increase, decrease, or reset the app’s font size.

## Pre-request scripts

Expand **Pre-request Script** in the request editor and enable **Run before sending**. RESTmate saves the script with the request and evaluates it before each send. Script output applies to that send only.

```javascript
variables.set("timestamp", new Date().toISOString());
```

With this script enabled, set a header value to `{{timestamp}}` or use a JSON body such as `{"createdAt":"{{timestamp}}"}`.

| JavaScript API | Effect |
| --- | --- |
| `variables.set(name, value)` | Set a string for substitution in enabled header values and text or JSON bodies. In JSON, placeholders go inside quoted string values and replacements are escaped automatically. |
| `request.setHeader(name, value)` | Add or replace an outgoing header by case-insensitive name. |
| `request.setTextBody(value)` | Replace the outgoing body with UTF-8 text. |
| `request.setJsonBody(value)` | Serialize a JavaScript value as the outgoing JSON body. |

Direct setters override the corresponding template fields, and their output is used literally. Body setters are available for requests that allow a body and use a mode other than **File**. Script errors, timeouts, and missing variables stop the send before HTTP dispatch. Request snapshots redact script-generated header values and record script-generated bodies by type and byte count.

## Tests

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test
```

The suite covers request construction and validation, snapshot redaction, SwiftData migration, and script interpolation, timeouts, and cancellation. Manual end-to-end scenarios are documented in the [project plan](RESTmate-plan.md) and [pre-request scripting plan](RESTmate-pre-request-scripts-plan.md).
