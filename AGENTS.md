# Roshi — agent guide

Single source of truth for AI coding assistants.

## What this project is

**Roshi** is a native macOS app (SwiftUI, AppKit where needed) for calling LLM provider APIs. There is no backend. Request history, collections, environments, and settings live as JSON under Application Support/`Roshi`. API keys live in the Keychain (`com.roshi.desktop.api-keys`). Theme preference is in `UserDefaults` (`llm-tester-theme`). The first launch imports the previous WebKit IndexedDB library when that JSON store does not exist yet.

Non-visual logic lives in the `RoshiKit` Swift package. The app target is `App/Roshi`, generated from `project.yml` into the committed `Roshi.xcodeproj`.

| Folder in `App/Roshi` | Contents |
| --- | --- |
| `App` | Entry point, menu commands, global keys |
| `Model` | `AppModel` and its extensions by area, view state |
| `DesignSystem` | Color and text tokens, and every shared control |
| `Workspace`, `Sidebar`, `Composer`, `Response`, `Eval`, `Settings`, `Palette`, `Dialogs` | One folder per part of the window |
| `Resources` | Assets, the Lucide icons, and their license |

## Commands

| Action | Command |
| --- | --- |
| Generate the Xcode project | `xcodegen generate` |
| Check the committed project | `./scripts/check-xcodeproj.sh` |
| Format | `swift format --in-place --recursive App RoshiKit/Sources RoshiKit/Tests` |
| Lint | `swift format lint --strict --recursive App RoshiKit/Sources RoshiKit/Tests RoshiKit/Package.swift` |
| Unit tests | `cd RoshiKit && swift test` |
| Build | `xcodebuild -project Roshi.xcodeproj -scheme Roshi -configuration Debug CODE_SIGNING_ALLOWED=NO build` |

Minimum macOS is 14. Version numbers live in `Config/Version.xcconfig`.

## Architecture

1. The composer holds messages, parameters, and custom headers.
2. `SendSession` interpolates `{{var}}` placeholders, builds a `NormalizedRequest`, and filters it by model capabilities.
3. `adapter(for:model:)` picks OpenAI Chat Completions, OpenAI Responses, Anthropic Messages, or Gemini `generateContent`.
4. `LLMClient` sends the request with `URLSession`, parses SSE, and returns a normalized response plus raw payloads.
5. History is written to the JSON database. API keys and auth headers are redacted before persistence.

Provider adapters and model-family routing are shared by the live client and code generation so snippets match the request that was sent.

## Conventions

- Swift 6, 4-space indent, 120-column lines (`.swift-format`).
- Encode and decode saved or exported data with `RoshiJSON`. Foundation's `JSONEncoder` and `JSONDecoder` lose the order of object keys.
- Named types in RoshiKit are public. App views stay in `App/Roshi`.
- User-facing strings use `L10n.string` and the catalog in `RoshiKit/Sources/RoshiKit/Resources/Localizable.xcstrings` (English and Traditional Chinese).
- Views take colors from `Palette`, text from `TextStyle`, and controls from `DesignSystem`. `TextStyle` holds the size and line height of the original web styles, so stacked text keeps the same spacing.
- `LineText` draws a one-line label at its exact width. Use it in rows of tabs, chips, or buttons, where SwiftUI's rounding adds up.
- Use `BareButtonStyle` for a custom button that can be disabled. `.plain` dims its label a second time.
- After changing `project.yml` or files under `App/Roshi`, run `xcodegen generate` and commit `Roshi.xcodeproj`.

## Notes for agents

In a Debug build, set `ROSHI_LIBRARY_DIR` to a folder of JSON files to run the app with test data. It then leaves the real library and the Keychain alone. A sandboxed build can only read a folder inside its container.

Validate with `swift format lint --strict`, `cd RoshiKit && swift test`, and a Release `xcodebuild` with `CODE_SIGNING_ALLOWED=NO`.

Git workflow: commit and push finished work on the current branch. Use `git tag -m "vX.Y.Z" vX.Y.Z` for tags.
