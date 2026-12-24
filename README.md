<p align="center">
  <img src="./assets/roshi-logo.png" alt="Roshi logo" width="128" />
</p>

<h1 align="center">Roshi</h1>

<p align="center">
  <strong>A local-first macOS API client and model evaluation workbench for LLM developers.</strong>
</p>

<p align="center">
  Send LLM requests, inspect responses, compare models, and evaluate output—all from your Mac.
</p>

<p align="center">
  <a href="https://github.com/andrewmmc/roshi/actions/workflows/ci.yml">
    <img alt="CI" src="https://github.com/andrewmmc/roshi/actions/workflows/ci.yml/badge.svg" />
  </a>
  <a href="https://github.com/andrewmmc/roshi/releases/latest">
    <img alt="Latest release" src="https://img.shields.io/github/v/release/andrewmmc/roshi?display_name=release" />
  </a>
  <a href="./LICENSE">
    <img alt="License: MIT" src="https://img.shields.io/github/license/andrewmmc/roshi" />
  </a>
</p>

<p align="center">
  <a href="https://apps.apple.com/us/app/roshi-llm-api-workbench/id6761768847"><strong>Mac App Store</strong></a>
  &nbsp;&nbsp;·&nbsp;&nbsp;
  <a href="https://github.com/andrewmmc/roshi/releases/latest"><strong>Free download</strong></a>
  &nbsp;&nbsp;·&nbsp;&nbsp;
  <a href="https://roshi.mmc.dev"><strong>Website</strong></a>
</p>

## Overview

Roshi is a Postman-like desktop client built specifically for LLM APIs. It understands multi-turn messages, streaming, model parameters, token usage, provider-specific payloads, and model comparisons.

Use Roshi with OpenAI, Anthropic, Google Gemini, OpenRouter, or any OpenAI-compatible endpoint. Build a request once, inspect exactly what was sent and returned, then compare the same prompt across models by quality, latency, token usage, and cost.

| Area              | Details                                                                                      |
| ----------------- | -------------------------------------------------------------------------------------------- |
| Providers         | OpenAI, Anthropic, Google Gemini, OpenRouter, and OpenAI-compatible APIs                     |
| Core workflow     | Compose → send → inspect → compare → evaluate                                                |
| Data storage      | Local JSON files and the Keychain; no Roshi backend, account, telemetry, or hosted storage   |
| Desktop platforms | macOS on Apple Silicon and Intel                                                             |
| Model evaluation  | Side-by-side runs, manual ratings, LLM-as-judge scoring, response diffs, and CSV/JSON export |

## Workflow

1. **Add a provider.** Choose a built-in template or configure a compatible endpoint.
2. **Compose a request.** Add messages, images, model parameters, and custom headers.
3. **Inspect the result.** Review streamed text, raw payloads, timing, and token usage.
4. **Compare and evaluate.** Run the request across models, apply your rubric, and save or export the results.

## Screenshots

These views are from the native macOS app.

<p align="center">
  <img src="./assets/screenshot-1.png" alt="Roshi native composer with history, parameters, and the response pane" width="92%" />
</p>
<p align="center">
  <strong>Compose, send, and inspect in one workspace</strong><br />
  Build multi-turn requests, tune parameters and headers, stream the answer, and inspect the complete request or response body.
</p>

<table>
  <tr>
    <td width="50%" valign="top">
      <img src="./assets/screenshot-2.png" alt="Roshi provider settings listing OpenAI, Anthropic, Google Gemini, and OpenRouter" />
      <p>
        <strong>Bring your existing providers</strong><br />
        Start with templates for OpenAI, Anthropic, Google Gemini, and OpenRouter, then choose the models you want available.
      </p>
    </td>
    <td width="50%" valign="top">
      <img src="./assets/screenshot-3.png" alt="Roshi provider editor showing protocol, authentication, endpoints, and custom headers" />
      <p>
        <strong>Configure compatible endpoints</strong><br />
        Control the base URL, protocol, authentication, custom headers, and model list. Credentials stay in the Keychain.
      </p>
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <img src="./assets/screenshot-4.png" alt="Roshi Eval workspace with runner controls, judge toggle, and comparison pane" />
      <p>
        <strong>Run one prompt across several models</strong><br />
        Add runners, compare latency, time to first token, throughput, token counts, estimated cost, ratings, and judge scores.
      </p>
    </td>
    <td width="50%" valign="top">
      <img src="./assets/screenshot-5.png" alt="Roshi command palette listing send, tab, search, and theme commands" />
      <p>
        <strong>Run commands from the keyboard</strong><br />
        Open the command palette to send, manage tabs, search history, or toggle the theme.
      </p>
    </td>
  </tr>
</table>

<p align="center">
  <img src="./assets/screenshot-6.png" alt="Roshi history filters for provider, model, status code, date, folder, and saved request" width="92%" />
</p>
<p align="center">
  <strong>Find a previous request</strong><br />
  Filter history by provider, model, status, date, folder, or saved request, then restore or compare it.
</p>

## Install

Roshi supports macOS on Apple Silicon (M1+) and Intel.

| Option                                                                                  | Best for                                     |
| --------------------------------------------------------------------------------------- | -------------------------------------------- |
| **[Mac App Store](https://apps.apple.com/us/app/roshi-llm-api-workbench/id6761768847)** | Automatic updates and supporting development |
| **[GitHub release](https://github.com/andrewmmc/roshi/releases/latest)**                | Free manual installation                     |

To install a GitHub release:

1. Download the `.dmg` for your Mac from the [latest release](https://github.com/andrewmmc/roshi/releases/latest).
2. Open it and drag **Roshi** to **Applications**.
3. If macOS blocks the first launch, open **System Settings → Privacy & Security** and select **Open Anyway**.
4. Add a provider API key and start testing.

## Features

### Build and debug requests

- Multi-turn conversations with system prompts, image attachments, sampling parameters, and custom headers
- Real-time SSE streaming with raw request and response inspection
- Token usage, latency, time-to-first-token, throughput, and estimated cost metrics
- Python, Node.js, and cURL snippets for the active request

### Organize your work

- Model catalog powered by [models.dev](https://models.dev)
- Up to eight independent request tabs
- Searchable local history with filtering and response diffs
- Reusable collections and saved requests
- Named environments with `{{var}}` substitution
- `⌘K` command palette and light/dark themes

### Compare models

- Side-by-side runs across multiple providers and models
- Manual ratings and custom LLM-as-judge rubrics
- Word-level response diffs and direct metric comparisons
- Saved eval runs with CSV and JSON export

## Privacy and security

Roshi is open source under the [MIT License](LICENSE). It has no backend, account system, telemetry, or hosted dependency. The desktop app calls provider APIs directly, and [CI](https://github.com/andrewmmc/roshi/actions/workflows/ci.yml) checks formatting, linting, tests, and production builds.

API keys are stored in the macOS Keychain and sent directly to the selected provider. Roshi has no server that sees those keys.

The first launch of this native app imports the previous Roshi library when no native data exists yet. That includes providers and API keys, history, collections, environments, eval runs, request tabs, and the saved theme. Later launches leave the native library unchanged.

## Development

> Looking to use Roshi? [Install the desktop app](#install). This section is for contributors.

### Prerequisites

- macOS 14 or later
- Xcode 16 or later
- [XcodeGen](https://github.com/yonaskolb/XcodeGen)

### Quick start

```bash
xcodegen generate
open Roshi.xcodeproj
```

Run the **Roshi** scheme.

### Commands

```bash
swift format lint --strict --recursive App RoshiKit/Sources RoshiKit/Tests RoshiKit/Package.swift
cd RoshiKit && swift test
xcodebuild -project Roshi.xcodeproj -scheme Roshi -configuration Release CODE_SIGNING_ALLOWED=NO build
```

### Tech stack

Swift 6 · SwiftUI · RoshiKit · URLSession

See [AGENTS.md](./AGENTS.md) for architecture, conventions, and contributor documentation.

## Contributing

Issues and pull requests are welcome. To suggest a feature or report a bug, [open an issue](https://github.com/andrewmmc/roshi/issues) with enough detail to reproduce the behavior.

## Author

Created by **Andrew Mok** ([@andrewmmc](https://github.com/andrewmmc))

## Disclaimer

Roshi is not affiliated with, endorsed by, or sponsored by Postman, Inc. “Postman” is a trademark of Postman, Inc. References to Postman are descriptive only.

## License

[MIT License](LICENSE).
