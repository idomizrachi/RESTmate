# RESTmate

Native local-first REST client for macOS 14+, built with SwiftUI and a versioned SwiftData store. No third-party dependencies.

## Build

To run or debug in Xcode 16 or later, open `RESTmate.xcodeproj`, select the **RESTmate** scheme and **My Mac**, then press ⌘R. This scheme launches a macOS app bundle with identifier `local.RESTmate`.

To build from the terminal, install Xcode, then run `zsh scripts/build-app.sh`. Open `dist/RESTmate.app`. Set `SIGNING_IDENTITY` to your Apple Development identity for a normally signed sandboxed build; the default is local ad-hoc signing. Run `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test` for unit checks.

Save with ⌘S, send with ⌘Return, duplicate with ⌘D, and create a draft with ⌘N. Sending saves first. GET and HEAD retain body drafts but do not send them. Uploads use security-scoped bookmarks. Secret header values are stored in Keychain, not the SwiftData payload or run snapshots. Response history stores at most 1 MiB per run, while counting the entire streamed response. Pending runs become interrupted at next launch.

## Verification status

Builder tests cover encoded URLs, UTF-8 JSON, invalid JSON and headers, GET body suppression, Content-Type precedence, and snapshot redaction. Full GUI relaunch, controlled HTTP fixture, upload, cancellation, and sandbox signing acceptance checks from the plan still require end-to-end verification. Post-release features in the plan (environments, cURL, diffs, collections, retention) are not included.
