# RESTmate

RESTmate is a local-first REST client for macOS 14 and later. It uses SwiftUI and SwiftData and has no third-party dependencies.

## Screenshots

The screenshots use sample requests and responses.

### Request editor and response

![RESTmate request editor showing a saved POST request, its headers and JSON body, and a formatted 201 response](docs/screenshots/request-editor.jpg)

### Response history

![RESTmate response history showing previous runs, a request snapshot, and a formatted response body](docs/screenshots/response-history.jpg)

## Build and run

Open `RESTmate.xcodeproj` in Xcode 16 or later, select the **RESTmate** scheme and **My Mac**, then press ⌘R.

To build a standalone app from the terminal with Xcode installed, run:

```sh
zsh scripts/build-app.sh
open dist/RESTmate.app
```

The script builds a release app bundle with identifier `local.RESTmate` and signs it ad hoc by default. Set `SIGNING_IDENTITY` to your Apple Development signing identity to use that identity. The script defaults to Xcode in `/Applications/Xcode.app`. Set `DEVELOPER_DIR` if Xcode is installed elsewhere.

To build and install the latest local version in `/Applications`, run:

```sh
zsh scripts/install-app.sh
```

This builds and verifies the app before replacing `/Applications/RESTmate.app`. It quits RESTmate if it is running and accepts the same signing and Xcode overrides.

To package a universal release for Apple silicon and Intel Macs, run:

```sh
zsh scripts/build-release.sh
```

The script creates `dist/RESTmate-<version>.zip` using the version from `RESTmate.xcconfig`. It accepts the same `DEVELOPER_DIR` and `SIGNING_IDENTITY` overrides. For public distribution outside the Mac App Store, handle Developer ID signing and notarization separately.

## Work with requests

### Build and send

- Choose **GET**, **HEAD**, **POST**, **PUT**, **PATCH**, **DELETE**, or **OPTIONS**. Enter an HTTP or HTTPS origin in **Host** and a slash-prefixed path with an optional query in **Path**. Check the combined address in **Resolved URL**.
- Use **+** and **−** to add and remove headers. Toggle a header off to keep it in the draft and omit it from the send. RESTmate masks Authorization, Cookie, Proxy-Authorization, and Set-Cookie values in the editor and redacts them in request snapshots. Saved header values are stored in the local request database.
- Choose **None**, **Text**, **JSON**, or **File** for the body. The JSON editor shows syntax highlighting and validation. RESTmate adds the appropriate content type for text and JSON unless you supply an enabled **Content-Type** header. Use **Choose File…** or **Replace File…** to stream a file as the request body. RESTmate remembers the file using a security-scoped bookmark. GET and HEAD keep the body draft and send without a body.
- Use **Send** to save the draft and run the request. Use **Cancel** to stop an active send.

### Save and organize

- Name a request, then choose **Save** to keep it in **Saved Requests**. Use **Duplicate** to save a separate copy of the current draft.
- Create folders with the folder-plus button. Click a folder to expand or collapse it. Its context menu lets you create a request in the folder, rename it, or remove the folder and move its requests to **Ungrouped**.
- Drag requests to reorder them or move them between folders. The request context menu also offers **Move Up**, **Move Down**, and **Move to Folder**. Choose **Delete Request** to remove a request and its response history.

### Inspect responses and history

- The response pane shows the HTTP status or run outcome, elapsed time, and total response size. Switch between **Response** for formatted JSON or text, **Headers** for response headers, and **Raw** for the original text preview. Binary responses show a byte count.
- RESTmate streams the response and keeps up to the first 1 MiB of its body. The preview indicates when it was truncated.
- Open **History** to browse runs for the selected request. Each run shows its timestamp, outcome, duration, request snapshot, and response body. Expand, collapse, or copy the snapshot and response body, and open **Headers and request details** for more metadata.
- Right-click a run to delete it or choose **Clear History…** to clear runs for the selected request. Runs still pending when the app closes are marked interrupted on the next launch.

### Customize the workspace

- Toggle **Dark Mode** in RESTmate’s settings. Drag the dividers to resize the sidebar and response pane, or double-click a divider to restore its default size. A focused divider also responds to arrow keys.

| Shortcut | Action |
| --- | --- |
| ⌘N | New request |
| ⌘S | Save request |
| ⌘D | Duplicate request |
| ⌘Return | Send request |
| ⌘+ / ⌘− / ⌘0 | Increase, decrease, or reset the app’s font size |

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
