# Clever Cloud macOS Client

A native macOS app for managing Clever Cloud applications, add-ons, and deployments. Ported from the [iOS Clever Cloud Admin App](archive/cleveriosclient/) to macOS Tahoe with full async/await migration and a Liquid Glass-friendly visual refresh.

![Swift](https://img.shields.io/badge/Swift-6.0-orange.svg)
![macOS](https://img.shields.io/badge/macOS-26.0%2B-blue.svg)
![Architecture](https://img.shields.io/badge/SwiftUI-%40Observable-purple.svg)
![License](https://img.shields.io/badge/License-MIT-green.svg)

## What it does

- **OAuth 1.0a sign-in** through the official `clever-tools` CLI token flow (browser → polling → keychain).
- **Three-pane shell** (`NavigationSplitView`): organisations sidebar → apps + add-ons list → seven-tab detail.
- **Live application logs** streamed via `URLSession.bytes(for:).lines` over the v4 SSE endpoint, with auto-reconnect on transient errors and laptop sleep/wake.
- **Status polling**: per-app instances every 15 s, full lists every 10 s, all owned by `AppState`'s task handles.
- **Add-on lifecycle**: browse, change plan, delete, plus a sheet for creating new add-ons (provider/region/plan cascade).
- **Metrics**: CPU / memory / network in & out via the v4 `/stats` API, plotted with the native `Charts` framework.
- **Animated sign-in**: brand-coloured Liquid background with three sine-wave layers, ported from the iOS LoginView.

## Project layout

```
Clever macOS  Client/                       (intentional double space)
├── Clever macOS  Client.xcodeproj/
└── Clever macOS  Client/
    ├── Clever_macOS__ClientApp.swift       app entry, owns coordinator + state
    ├── ContentView.swift                   NavigationSplitView shell + rows
    ├── AppState/
    │   ├── AppCoordinator.swift            @Observable auth lifecycle
    │   └── AppState.swift                  @Observable shared data + polling
    ├── CleverCloudSDK/
    │   ├── CleverCloudSDK.swift            facade (httpClient + services)
    │   ├── Core/                           CCError, CCConfiguration,
    │   │                                   CCKeychainManager, CCHTTPClient,
    │   │                                   CCOAuthSigner, CCColors
    │   ├── Models/                         CCApplication, CCAddon, …
    │   └── Services/                       11 nonisolated final services,
    │                                       all `async throws`
    ├── Features/
    │   ├── Auth/                           LoginView + LiquidBackgroundView
    │   ├── Shell/                          SettingsView (Cmd-,)
    │   ├── Applications/Detail/            7-tab carved detail view
    │   └── Addons/                         AddonDetailView + CreateAddonView
    ├── Logger/                             debugLog (no-op in Release)
    └── Platform/                           Pasteboard, AsyncTimer, view-modifier shims
```

## Requirements

- macOS 26.0 (Tahoe) or later
- Xcode 26 with Swift 6 toolchain
- A Clever Cloud account

## Build & run

Open in Xcode:
```bash
open "Clever macOS  Client/Clever macOS  Client.xcodeproj"
```

Or from the command line:
```bash
cd "Clever macOS  Client"
xcodebuild -project "Clever macOS  Client.xcodeproj" \
  -scheme "Clever macOS  Client" \
  -configuration Debug \
  -destination "platform=macOS" \
  build
```

Run the unit-test target (Swift Testing, 25 cases — keychain, OAuth signer, scalability):
```bash
xcodebuild ... -only-testing:"Clever macOS  ClientTests" test
```

## Architecture at a glance

- **Auth and SDK ownership** sit on `AppCoordinator` (`@MainActor @Observable`). It hardcodes the public clever-tools consumer credentials, loads tokens from the Keychain on launch, and exposes the `CleverCloudSDK` facade.
- **Shared data** lives on `AppState` (`@MainActor @Observable`): organisations, applications, add-ons, per-app status map. It owns the polling loops as `Task<Void, Never>` handles cancelled by `stopPolling()`.
- **The SDK is async-only.** `CCHTTPClient` is a `nonisolated final class` over `URLSession.data(for:)` with OAuth 1.0a signing; every service surfaces `async throws -> T`. No Combine, no `@Published`, no `AnyCancellable`.
- **Live logs** are an `AsyncThrowingStream<CCLogEntry, Error>` consumed by the Logs tab. The HTTP client's `sseEvents(_:)` reconnects with exponential backoff (1 s → 30 s) on transient failures.
- **Sandboxed.** Outgoing network connections only — no incoming, no file access. Keychain uses `login.keychain` rather than the data-protection keychain, because the latter requires `keychain-access-groups` and gains us nothing for a single-user macOS app.

## OAuth flow

This app does **not** use a callback URL. It mirrors `clever-tools`:

1. Generate a random `cli_token`.
2. Open `https://console.clever-cloud.com/cli-oauth?cli_token=…` in the user's default browser via `NSWorkspace.shared.open(_:)`.
3. Poll `GET /v2/self/cli_tokens?cli_token=…` every 2 s — 404 means "not ready yet", 200 returns `{ token, secret }`.
4. Save credentials to the Keychain and update `CCConfiguration` so subsequent SDK calls sign with them.

No `ASWebAuthenticationSession`, no `CFBundleURLTypes`. Works cleanly under App Sandbox.

## Conventions

- `nonisolated` on every SDK type so `Codable` conformances stay callable from `async throws -> T` methods. `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` would otherwise pin synthesised conformances to MainActor.
- `Pasteboard.copy(_:)` is the only macOS clipboard entry point; never call `NSPasteboard.general` directly.
- `debugLog(_:)` is the only logging entry point; calls compile to a no-op in Release thanks to `@autoclosure` + `#if DEBUG`. Ports as a 1:1 wrapper of `Swift.print`.
- `WindowGroup(id: "main")` is the only window scene, plus a `Settings { ... }` scene. `.tint(.cleverPrimary)` is applied at the scene root so the brand pink propagates to toolbars, progress views and selections without per-view overrides.
- Test files use Swift Testing (`@Test`, `#expect`), never XCTest.

## Status

The full port is in `main`. The `archive/cleveriosclient/` directory holds the iOS reference and is git-ignored — it does not ship with this app and should never be modified.

For deeper architectural notes, see [CLAUDE.md](CLAUDE.md).
