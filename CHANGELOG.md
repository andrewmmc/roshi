# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Changed

- Replaced the Tauri and React desktop app with a native macOS SwiftUI client. Request history, collections, environments, and settings are stored as local JSON, and API keys stay in the Keychain.
- The first native launch imports providers, history, collections, environments, eval runs, and settings from the previous app's WebKit library when the native library is still empty.

### Fixed

- Eval runner pickers, rating controls, and environment fields stay readable, and the Eval workspace no longer overflows the minimum window size
- Eval runs interpolate environment variables, send sampling settings without thinking or effort, and refuse to start with missing variables or an empty prompt
- Saving an open collection request updates that request instead of creating a duplicate
- Send stays disabled until a provider, model, and API key are selected, including the keyboard shortcut, and code snippets use the same interpolated, capability-filtered request that is sent
- Command-Return runs the eval workspace, Command-W closes the request tab, and New Request, Close Tab, history, or a saved request asks before discarding unsaved work
- Request tabs keep their own responses, and Eval keeps a separate prompt from the request composer
- Compare prompt across models copies the request into Eval and adds the current model as a runner
- Custom providers can edit model IDs, request and eval parameters can be reset, and the raw inspector copies a redacted cURL command
- Clearing history asks for confirmation, and eval results show word counts and localized status
- Deleting folders, saved requests, eval runs, environments, and custom providers asks for confirmation, and proxy settings are checked before they are saved
- Clearing or deleting a message with content asks for confirmation, a request keeps at least one message, and attachments can be added from a URL
- A successful or partial reply continues the conversation, history restore adds a missing model back to its provider, new messages alternate roles, and file attachments are limited to the supported types and 5 MB
- Restoring history or switching tabs no longer crashes when the composer message list shrinks
- The chat pane shows the request that was sent, interrupted streams stay visible as a warning with the partial reply, and the eight-tab limit reports the tab cap
- Environment variables can be removed, eval prompts stay locked while a run is in progress, and the model market lists custom providers, provider filters, and context badges
- Request headers show the selected provider's authentication headers with secrets masked
- Built-in providers keep their name, type, protocol, and authentication locked, custom providers stop at the limit, and API keys can be revealed
- Temperature presets, the model output limit, and the thinking-budget minimum match the web composer
- Failed replies show the raw error body, code snippets can switch stream mode and be exported, and a saved request can be stored as a new request
- History previews use the latest user message, judge cards show each score, and a finished eval run can be exported from the results pane
- A stalled stream times out even when no more bytes arrive, and timeout and network failures use the same messages as the web client
- Environment settings keep an unsaved edit across settings tabs, ask before discarding it, and follow the web card, cancel, and save flow
- Provider settings keep a new provider unsaved until it is added, reload the form after a reset, and the request menus open add-provider, browse-models, and manage-environments
- Folder search matches folder names, deleting a saved request clears it from open tabs, eval ratings can be cleared, and a finished eval run can be named and filed before it is kept
- Request tabs are labeled from the first user prompt, history and saved requests show provider, model, and preview details, and the model market keeps added models that are no longer in the catalog
- Unsupported composer parameters stay visible with the reason they are disabled, and response chat follows a stream and can copy each message
- Eval mode shows only saved runs, eval requests omit thinking and effort, missing environment variables name the placeholders, and response headers, empty lists, and composer roles match the web app
- Request and eval saves stay disabled until there is something to keep, a finished eval run stays unsaved until it is named, opening Eval no longer copies the request prompt, and history compare clicks only select entries
- Eval runs can be saved before they start, generated snippets keep environment placeholders and redact query API keys, and HTTP errors show the provider message
- Node and Python snippets use the provider SDKs, reopening the app clears the last response, and eval controls unlock while the judge is scoring
- Composer token estimates use the same o200k chat encoding as the web app
- Eval, history, settings, and composer labels match the web app, and a failed local load no longer blocks the rest of the window
- About shows the git commit, search fields can be cleared, large JSON says highlighting is off, and the composer focuses the next user message after a reply
- Search keeps collection and eval folders open, saved folders show an empty message, assistant replies keep markdown blocks, and startup waits until the workspace is restored before saving tabs
- Eval, history, response, and settings labels match the remaining web hints, including markdown quotes, tables, and images
- Folder and save dialogs, star ratings, reset options, and header placeholders match the web app
- Composer and eval sections use the same tabs as the web app, and settings, rename menus, and provider placeholders match the remaining web labels
- Creating or renaming a folder or saved request now keeps the name entered in the dialog
- Switching request tabs restores the saved provider, model, and environment, and leaves a deleted or cleared choice empty instead of selecting another model
- Proxy URLs keep embedded credentials, HTTPS proxies without a port use 443, and saving a custom provider keeps each model's stored limits, capabilities, and pricing
- Sending drops a message that interpolates to blank, history keeps the substituted custom headers and the combined provider error, saved eval runs redact secrets, and Reset Application keeps the chosen language
- Saving proxy settings keeps the loaded model catalog, eval time to first token is rounded to whole milliseconds, and eval CSV writes whole numbers without a trailing `.0`
- Non-streaming requests and the wait for streaming response headers use the same 120-second wall-clock timeout as the web app
- Provider save requires a base URL, an eval with no prompt reports the missing prompt before an unresolved variable, and eval result cards show a dash for metrics that were not measured
- Compare prompt across models keeps judge scores from an unsaved run, streamed text stays in order, and a finished reply shows nested lists and images that share a line with other text
- Copying a generated snippet confirms the copy, and each response header copies its name or its displayed value
- Provider import reports an unreadable file or the custom-provider limit instead of a success message
- Gemini 3 requests now send the selected thinking level even when the Thinking checkbox is off, and Gemini 3 Pro only offers its supported `low`/`high` levels
- GPT-5 verbosity and reasoning mode are sent on the Responses API; Chat Completions omits those Responses-only parameters
- Responses-only OpenAI models (o1-pro, o3-pro, deep research, codex-mini, computer-use) are routed to `/responses` instead of failing on Chat Completions
- Reasoning effort levels match each OpenAI family: o-series (`low`–`high`, no verbosity), original GPT-5 (`minimal`–`high`), GPT-5 Pro (`high`), and GPT-5.1 (`none`–`high`)
- Model refusals from OpenAI Chat Completions and Responses are shown instead of an empty reply
- Attachments on assistant turns are omitted with a warning (providers reject them), and the attach actions are disabled for assistant messages
- The models.dev catalog no longer lists embedding, realtime, TTS, transcription, moderation, or Live API models that cannot be called from the composer

## [2.5.0] - 2026-09-18

### Fixed

- Redacted credentials from request exports and prevented interrupted streams from leaving requests stalled
- Preserved provider, model, environment, and composer state when switching request tabs
- Preserved the execution snapshot and partial-response warnings associated with saved eval runs
- Rejected malformed judge output instead of accepting invalid scores or incomplete evaluations
- Prevented failed IndexedDB writes from rolling newer collection and history state back to stale data

## [2.4.0] - 2026-09-01

### Added

- Traditional Chinese localization across requests, responses, history, collections, environments, providers, models, evaluations, and settings

### Fixed

- Improved locale detection, translated error handling, pluralization, and word counting
- Smoothed request, code, eval, and environment-preview empty-state transitions

## [2.0.3] - 2026-07-17

### Fixed

- The eval tab's runner and judge model pickers stay clickable when the selected provider has no models, opening the dropdown with a placeholder message instead of being disabled

## [2.0.2] - 2026-07-16

### Fixed

- The request model picker now refreshes and selects the first model when one is added to a provider with an empty model list

## [2.0.1] - 2026-07-14

### Changed

- Improved response rendering performance by throttling streaming chat updates, bounding raw JSON highlighting, and caching code views until their source changes

### Fixed

- Response panels now retain the content associated with each request snapshot

## [2.0.0] - 2026-07-07

### Added

- Mac App Store distribution: sandboxed, universal (Apple Silicon + Intel) build with App Store metadata (name, subtitle, description, keywords, support/marketing/privacy URLs)

### Changed

- Version bumped to 2.0.0 to mark the first Mac App Store release
- Aligned Content-Security-Policy between the web (`index.html`) and desktop (`tauri.conf.json`) builds so the desktop IPC/asset origins are never blocked by the stricter web policy

### Fixed

- File exports can now be saved to any user-selected location, not just Downloads/Desktop/Documents

## [1.0.6] - 2026-07-05

### Fixed

- Release/version sync across npm, Tauri bundle, and Cargo metadata
- CI release workflow deduplication and App Store pre-release guard

## [1.0.5] - 2026-06-20

### Changed

- Eval mode refinements and judge runner improvements

## [1.0.4] - 2026-06-01

### Changed

- Model market and provider catalog updates

## [1.0.3] - 2026-05-15

### Fixed

- Streaming and adapter edge cases across OpenAI, Anthropic, and Gemini

## [1.0.2] - 2026-04-20

### Changed

- Collections, environments, and tab UX improvements

## [1.0.1] - 2026-04-05

### Fixed

- Desktop (Tauri) packaging and provider health checks

## [1.0.0] - 2026-03-30

### ✨ Initial v1 Release

Roshi ships as a fully functional, client-side web app for testing LLM provider APIs with real-time streaming, local history, and multi-provider support.

### 🎯 Core Features

#### Multi-Provider Support

- **Built-in provider templates** — OpenAI, Anthropic (Messages API), Google Gemini, OpenRouter
- **Custom providers** — add any OpenAI-compatible endpoint
- **Provider management** — save multiple configurations; selection persisted in IndexedDB
- **Per-provider adapters** — normalized request/response handling with provider-specific wire format

#### Real-time API Testing

- **Live streaming** — SSE responses via `eventsource-parser`
- **Chat interface** — multi-turn conversations with role-based message composer
- **Request composer** — temperature, top-p, frequency penalty, presence penalty, max tokens, custom headers, system prompt, image attachments (for vision models)
- **Response viewer** — streaming buffer, raw JSON, error details
- **Code snippet generation** — auto-generated Node.js and Python snippets for the active request (cURL available in the Raw JSON inspector)

#### Local History & Persistence

- **Request history** — all interactions stored locally in IndexedDB (Dexie.js)
- **History search** — search by query or filter by status
- **History restore** — load past requests and responses
- **No backend required** — fully client-side; API keys stay in the browser

#### Developer Experience

- **Token count estimation** — see token usage before sending (via `gpt-tokenizer`)
- **Dark mode** — light/dark theme toggle; preference saved in localStorage
- **Error boundaries** — per-panel error handling for Sidebar, Composer, and Response panel
- **Confirmation dialogs** — prevent accidental loss of unsent composer work

#### Advanced Capabilities

- **Image attachment support** — send images to vision models (base64 encoded)
- **Endpoint override** — customize chat endpoint URL per provider
- **Advanced parameters** — OpenAI-specific params (frequency penalty, top-p, etc.)
- **Request timeout** — 120-second timeout with combined abort signals
- **Anthropic thinking** — support for extended thinking on Anthropic models
- **Top-k support** — available for Anthropic adapter

#### Desktop App (Tauri)

- **Native wrapper** — macOS, Windows, Linux builds via Tauri
- **Direct API calls** — desktop app bypasses dev proxy for direct provider requests
- **App icons** — configured with Tauri bundle settings

### 🛠️ Tech Stack

- **Frontend** — React 19, TypeScript, Vite 7
- **UI** — shadcn/ui v4 (Base UI) + Tailwind CSS v4
- **State** — Zustand (stores: provider, composer, response, history, theme)
- **Persistence** — Dexie.js (IndexedDB) + localStorage
- **Streaming** — `eventsource-parser` (SSE)
- **Testing** — Vitest + jsdom; 91.77% code coverage
- **CI** — GitHub Actions (lint, tests, build on push/PR)

### 📋 What's Included

✅ **900+ tests** (100% pass rate)
✅ **Clean lint & typecheck** (zero warnings)
✅ **98% test coverage** on scoped logic modules
✅ **Pre-commit hooks** via Lefthook
✅ **SEO meta tags** (description, OG tags for link previews)
✅ **MIT License**

### 🚀 Getting Started

```bash
npm install
npm run dev          # http://localhost:5173
```

Production build:

```bash
npm run build
npm run preview
```

Desktop (Tauri):

```bash
npm run tauri:dev    # dev build
npm run tauri:build  # platform-specific bundle
```

### 📝 Known Limitations

- **Main JS chunk** (~2 MB) — not code-split; `gpt-tokenizer` and `react-markdown` are bundled

### 📄 License

[MIT License](LICENSE).

---

## Future Roadmap (Post-v1)

- Code-splitting for `gpt-tokenizer` and `react-markdown`
- Collections/folders for organizing requests
- GitHub release workflow for Tauri builds
- Keyboard shortcuts (Cmd+Enter to send)
- Format check in CI pipeline
