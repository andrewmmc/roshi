# Roshi — agent guide

Single source of truth for AI coding assistants (Cursor, Claude Code, Codex, and similar).

## Cursor Cloud specific instructions

For **Cursor Cloud**, use the same guidance as the rest of this file: [What this project is](#what-this-project-is), [Commands](#commands), [Architecture](#architecture), [Conventions](#conventions), and [Notes for agents](#notes-for-agents). No separate Cursor-only setup, env files, or backend is required.

- **Node.js via nvm:** The project requires **Node.js 26+** (see `.nvmrc`). Source nvm before running npm commands: `export NVM_DIR="$HOME/.nvm" && [ -s "$NVM_DIR/nvm.sh" ] && . "$NVM_DIR/nvm.sh"`.
- **Dev server:** `npm run dev` starts Vite on port 5173 with `--host` (accessible on all interfaces). No external services are needed.
- **Testing without API keys:** Sending requests without provider API keys configured produces a 401 error — this is expected behavior and confirms the request pipeline is working.

## What this project is

**Roshi** is a client-only React + TypeScript + Vite SPA — a Postman-like UI for calling LLM provider APIs. There is no backend service, no server database, and no Docker. Data lives in the browser (IndexedDB via Dexie.js for providers/history/settings; **localStorage** for theme preference).

## Commands

| Action                   | Command                                                |
| ------------------------ | ------------------------------------------------------ |
| Install dependencies     | `npm install`                                          |
| Dev server               | `npm run dev` — Vite on port 5173 (`--host` enabled)   |
| Lint                     | `npm run lint`                                         |
| Typecheck only           | `npm run typecheck` — `tsc -b`                         |
| Format (write)           | `npm run format` — Prettier                            |
| Format (check)           | `npm run format:check`                                 |
| Production build         | `npm run build` — `tsc -b && vite build`               |
| Preview production build | `npm run preview`                                      |
| Tests (single run)       | `npm run test` — Vitest + jsdom                        |
| Tests (watch)            | `npm run test:watch`                                   |
| Test coverage            | `npm run test:coverage` — V8 provider + thresholds     |
| E2E tests                | `npm run test:e2e` — Playwright (Chromium; mocks LLM)  |
| Tauri (desktop) dev      | `npm run tauri:dev`                                    |
| Tauri (desktop) build    | `npm run tauri:build` — platform packages (e.g. macOS) |

**Pre-commit:** [Lefthook](https://github.com/evilmartians/lefthook) runs Prettier, ESLint, and typecheck sequentially (`lefthook.yml`). Prettier and ESLint auto-fix staged files and restage fixes. Run `npx lefthook install` after clone if hooks are not active.

Validate non-trivial changes with `npm run test`, `npm run build`, and `npm run lint`.

## Architecture

The app sends HTTP requests with `fetch`, streams SSE with `eventsource-parser`, and persists history and settings to IndexedDB.

### Data flow

1. User edits the **composer** (`composer-store`: messages, parameters, custom headers).
2. `useSendRequest` validates input and calls `llm-client.sendRequest()`.
3. The **adapter** (`src/adapters/`) maps `NormalizedRequest` to the provider’s wire format, runs `fetch`, and parses the response into `NormalizedResponse` / stream chunks.
4. **response-store** holds loading, streaming text, errors, and raw request/response payloads.
5. A **history** entry is written to IndexedDB; UI updates via Zustand selectors.

Import `composer-store` and `response-store` directly. (An older `request-store.ts` re-export shim has been removed.)

### Provider adapters

`ProviderAdapter` is defined in `src/adapters/types.ts`. `getAdapter()` in `src/adapters/index.ts` picks the implementation by the provider's resolved **protocol** (`resolveProviderProtocol()` in `src/types/provider.ts`), not directly by `ProviderConfig.type`:

- **`openai-chat-completions`** / **`openai-compatible-chat`** → `openaiChatAdapter` (Chat Completions–style JSON). This is the default fallback.
- **`openai-responses`** → `openaiResponsesAdapter` (OpenAI Responses API). Also selected automatically for OpenAI providers (protocol `openai-chat-completions` or `api.openai.com` base URL) on GPT-5 and GPT-6 (including GPT-6.1/6.3) models and Responses-only models (o-series `-pro`, deep research, `codex-*`, `computer-use-preview`). `usesOpenAIResponsesApi()` in `src/models/model-families.ts` is the single routing predicate shared by adapters, codegen, and capability resolution.
- **`anthropic-messages`** → `anthropicAdapter` (Anthropic Messages API).
- **`gemini-generate-content`** → `geminiAdapter` (Google Gemini `generateContent`).

Provider `type` is `openai-compatible | anthropic | google-gemini`; the optional `protocol` field refines it (see `getDefaultProtocolForProviderType()`).

### State (Zustand, no middleware)

- **provider-store** — providers, API keys, models, selection (providers in IndexedDB; selection in IndexedDB `settings`).
- **composer-store** — composer payload (messages, temperature, tokens, headers, etc.).
- **response-store** — last run: streaming buffer, parsed response, errors, raw JSON.
- **history-store** — history list from IndexedDB.
- **theme-store** — light/dark; preference persisted in **localStorage** (`llm-tester-theme`).
- **tab-store** — open request tabs (max 8) with per-tab composer snapshots.
- **collection-store** — request collections and saved requests (IndexedDB).
- **environment-store** — named variable environments for `{{var}}` substitution (IndexedDB).
- **eval-store** — eval-mode composer, runners, and compare selection.
- **eval-runs-store** — saved eval runs / results (IndexedDB `evalRuns`, `evalCollections`).
- **model-catalog-store** — cached models.dev catalog for the model market.
- **ui-store** — transient UI state (dialogs, active view, etc.).
- **toast-store** — toast notifications.

### Other subsystems

- **Eval mode** — `src/components/eval/` with `services/eval-runner.ts` (runs prompts across multiple provider/model runners) and `services/judge-runner.ts` (LLM-as-judge scoring).
- **Code generation** — `src/services/codegen/` produces Node / Python snippets per provider for the active request; cURL is available in the Raw JSON inspector.
- **Model market** — `src/components/models/` browses/adds models sourced from the models.dev catalog.

### Dev proxy

`src/dev/dev-proxy-plugin.ts` exposes `/api/proxy?url=...` so the Vite dev server can forward requests and ease CORS during development. The packaged Tauri app calls provider URLs directly. Treat `/api/proxy` as optional dev tooling, not a required part of v1 behavior.

### Models list

Built-in provider models are loaded from the external **models.dev** API, filtered by provider name.

### Built-in provider templates

Seeded from `src/providers/builtins.ts`: OpenAI, Anthropic, Google Gemini, OpenRouter (see that file for base URLs and auth). Users can add more providers in the UI.

## Conventions

- **Imports:** path alias `@/*` → `src/*` (see `vite.config.ts`, `tsconfig.app.json`). Prefer `@/…` over deep relative paths.
- **shadcn/ui v4:** built on `@base-ui/react`, not Radix. There is no `asChild` — use the `render` prop where needed.
- **Tailwind v4:** theme and plugins live in `src/index.css` (`@plugin`, `@theme`). Colors use `oklch()`.
- **TypeScript:** `erasableSyntaxOnly` is on — no parameter properties in constructors.
- **react-resizable-panels v4:** use `orientation`, not `direction`.
- **Files:** kebab-case filenames; PascalCase components/types; `UPPER_SNAKE_CASE` constants.
- **Dark mode:** `dark` class on `<html>`, driven by `theme-store`.
- **Exports:** named exports only (no default exports) unless an ecosystem tool requires otherwise.

## Notes for agents

- **Coverage thresholds:** Vitest tests live next to source (`src/**/*.test.ts` per `vitest.config.ts`). Coverage is intentionally scoped to non-visual logic in `vitest.config.ts`; thresholds are enforced when running `test:coverage` (95% lines/functions/statements/branches).
  - Plain `npm run test` does **not** enforce thresholds, but CI does — it runs `npm run test:coverage` and fails the build when any metric drops below 95%. Run `npm run test:coverage` locally before pushing whenever you changed files listed in `vitest.config.ts` `coverage.include` (currently selected adapters, services, db, named stores/hooks, `providers/`, composer parameter utils, and export/redact helpers — **not** every file under `stores/` or `hooks/`).
  - Common cause of CI coverage failures: new conditional branches (ternaries, optional params, `??`/`?.` fallbacks) that no test exercises — even "unreachable" defensive branches count as uncovered. Fix by adding a test that hits the branch, or by simplifying the code (e.g. make a parameter required if every caller already passes it) instead of leaving dead branches.
  - When coverage fails, inspect which branches are uncovered: run `npx vitest run --coverage --coverage.reporter=json`, then check `coverage/coverage-final.json` for entries with count `0`.
- Playwright e2e tests live in `e2e/` (`npm run test:e2e`). They start the Vite dev server, seed IndexedDB with a usable OpenAI provider/model, and mock `/api/proxy` / provider URLs so no real LLM calls are made. E2E code is typechecked via `tsconfig.e2e.json` (referenced from the root `tsconfig.json`).
- `npm run lint` is expected to stay clean. Remaining suppressions are intentional (inactive-tab codegen cache in `CodeView.tsx`). Do not add new `eslint-disable` comments without a short adjacent explanation.
- Users enter API keys in the UI; secrets are stored locally in IndexedDB. No `.env` or server-side secrets are required for the app to run.
- **Git workflow:** after finishing implementation work that changed files, always commit and push:
  1. Run validation (`npm run typecheck`, `npm run test`, `npm run lint`) for non-trivial changes.
  2. Review with `git status` and `git diff`; stage relevant files (never secrets like `.env`).
  3. Commit with a clear, conventional message focused on why, not just what.
  4. Push to the current branch (`git push` or `git push -u origin HEAD` if needed).
     Skip commit/push for read-only tasks, when there are no file changes, or when the user explicitly says not to.
- **Git tags:** always use non-interactive mode: `git tag -m "vX.Y.Z" vX.Y.Z`. Do not use annotated tags without `-m` as they open an interactive editor.
- **After non-trivial changes, always run all three validation commands before considering the task complete:**
  ```bash
  npm run typecheck
  npm run test
  npm run lint
  ```
  Additionally run `npm run test:coverage` (not just `npm run test`) before pushing when you changed files in the coverage scope — see the coverage thresholds note above.
