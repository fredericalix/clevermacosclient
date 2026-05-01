# CLAUDE.md

Guidance for future Claude sessions on this repo. Read this *before* exploring code — most "where is X?" questions are answered here.

## Project Overview

Native macOS app for managing Clever Cloud infrastructure (applications, add-ons, organizations, deployments, environment variables, logs, metrics). Targets **macOS 26 (Tahoe)** with Swift 6 and SwiftUI's `@Observable` macros. Ported from the iOS reference under `archive/cleveriosclient/`, which is git-ignored and **read-only** — never edit anything in there.

## Build and Test Commands

The Xcode target name has an **intentional double space**: `Clever macOS  Client`. Quote it in every shell invocation.

```bash
# Build
cd "Clever macOS  Client"
xcodebuild -project "Clever macOS  Client.xcodeproj" \
  -scheme "Clever macOS  Client" \
  -configuration Debug \
  -destination "platform=macOS" \
  build

# Unit tests (Swift Testing, 25 cases)
xcodebuild ... -only-testing:"Clever macOS  ClientTests" test

# Open in Xcode
open "Clever macOS  Client/Clever macOS  Client.xcodeproj"
```

## Architecture

### App entry and ownership

`Clever_macOS__ClientApp` (`Clever_macOS__ClientApp.swift`) is the `@main` scene. It owns `AppCoordinator` and `AppState` as `@State` so both the `WindowGroup(id: "main")` and the `Settings { ... }` scene share the same instances. **Both must exist before the first body evaluation** — the window's toolbar reads `@Environment(AppState.self)` immediately on launch and a lazy `appState = nil + create in onAppear` pattern asserts in `AppKitWindowController.hostingView(_:didMoveTo:)`.

The brand pink (`#A51050`, `Color.cleverPrimary`) is applied via `.tint(...)` at the scene root.

### Auth (AppCoordinator)

`AppCoordinator` (`AppState/AppCoordinator.swift`) is `@MainActor @Observable`. It:

- Hardcodes the public `clever-tools` consumer credentials in `init`.
- Loads tokens from the Keychain on launch via `CCKeychainManager`.
- Decides what `rootView()` returns: `LoginView()` if not authenticated, `ContentView()` otherwise.
- Polls `oauthService.isAuthenticated` every 2 s with `AsyncTimer` to react to OAuth completion.
- Supports a `UI_TEST_DEMO_MODE` env-var injection path so fastlane-style snapshots can run unattended.

The OAuth flow is the **clever-tools CLI-token style**, not the standard 3-leg OAuth:

1. `CCOAuthService` generates a random `cli_token`.
2. Opens `https://console.clever-cloud.com/cli-oauth?cli_token=…` via `NSWorkspace.shared.open(_:)`.
3. Polls `GET /v2/self/cli_tokens?cli_token=…` every 2 s; 404 means "not ready", 200 returns the credentials.
4. Persists to Keychain and updates `CCConfiguration` so HTTP calls sign with the new token pair.

No callback URL, no `ASWebAuthenticationSession`, no `CFBundleURLTypes`.

### Shared state (AppState)

`AppState` (`AppState/AppState.swift`) is `@MainActor @Observable`. It holds `organizations`, `applications`, `addons`, `applicationStatuses` and owns the polling system as `Task<Void, Never>` handles. `startPolling(...)` accepts three `@MainActor () -> ...` closures from `ContentView` so the polling loop reads the *current* selected org / apps without `AppState` having to mirror them.

`refreshApplicationStatuses()` fans out via `withTaskGroup` — there is **no** stagger between fetches; the previous 200 ms × index sleep was removed because it made the launch UX feel sluggish.

`stopPolling()` cancels every Task handle and disconnects `cleverCloudSDK.events`. Discipline: never store a long-running `Task` without keeping the handle on `AppState`.

### SDK Layer (`CleverCloudSDK/`)

`CleverCloudSDK` is a `nonisolated final class Sendable` facade exposing one service per Clever Cloud API domain. **Every service is `async throws`**, no Combine.

**Core** (`Core/`):
- `CCHTTPClient` — `URLSession.data(for:)`-based, async throws, signs every request with OAuth 1.0a. Includes a trailing-slash URL fix that affects OAuth signature matching, plus an `sseEvents(_:apiVersion:) -> AsyncThrowingStream<String, Error>` for live tails (auto-reconnects with exponential backoff).
- `CCOAuthSigner` — HMAC-SHA512 signing, deterministic, regression-tested with `openssl`-derived vectors.
- `CCConfiguration` — holds OAuth tokens behind an `OSAllocatedUnfairLock` so HTTP signing reads them off-main without a hop.
- `CCKeychainManager` — `login.keychain` only (no `kSecUseDataProtectionKeychain` because that requires the `keychain-access-groups` entitlement).
- `CCError` — typed error enum, `Sendable`.
- `CCColors` — Clever Cloud brand colours and gradients (`Color.cleverPrimary`, `LinearGradient.cleverLinearRed`).

**Services** (`Services/`): `CCApplicationService`, `CCOrganizationService`, `CCAddonService`, `CCDeploymentService`, `CCEnvironmentService`, `CCNetworkGroupService`, `CCEventsService`, `CCApplicationMetricsService`, `CCWarp10Client`, `CCScalabilityService` (static helpers, no instance), `CCOAuthService`.

**Models** (`Models/`): all `Codable & Sendable & nonisolated` structs with the `CC` prefix. `nonisolated` is mandatory because `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` would otherwise pin synthesised `Codable` conformances to MainActor and break `async throws -> T` SDK methods.

### Views

Most views live under `Features/`:

- `Features/Auth/` — `LoginView` and `LiquidBackgroundView` (animated brand-coloured wave background).
- `Features/Shell/` — `SettingsView` (Cmd-, panel: General + Account tabs).
- `Features/Applications/Detail/` — 7-tab `TabView` carved from the iOS 3,194-line monolith. Helpers in `ApplicationDetailHelpers.swift` are **internal** (cross-file) — `private` would break visibility.
- `Features/Addons/` — `AddonDetailView`, `CreateAddonView`, plus 4 tabs.

`ContentView.swift` is the three-pane shell: organisations sidebar (with `.thinMaterial` background), apps + add-ons list with `StatusPill` capsules instead of dots, detail column rendering `ApplicationDetailView` or `AddonDetailView`.

#### Live logs

`CCApplicationService.streamApplicationLogs(...)` returns `AsyncThrowingStream<CCLogEntry, Error>` over `httpClient.sseEvents`. The Logs tab toggles a Live/Pause button that owns a `Task<Void, Never>?` — `.onDisappear` and `.task(id: application.id)` both cancel it to prevent leaks.

#### SSE parsing

`URLSession.bytes.lines` does **not** yield empty strings for blank-line event separators. Don't try to split SSE buffers on `\n\n` — instead iterate every line and decode any line starting with `data:` independently. See `parseSSELogEvents` and `parseLogJSON` in `CCApplicationService.swift`.

## Build settings worth knowing

| Setting | Value | Why |
|---|---|---|
| `MACOSX_DEPLOYMENT_TARGET` | 26.4 | Tahoe-specific APIs (Liquid Glass) |
| `SWIFT_VERSION` | 6.0 | Strict concurrency |
| `SWIFT_DEFAULT_ACTOR_ISOLATION` | `MainActor` | Views are MainActor without annotations; SDK types must be `nonisolated` |
| `ENABLE_APP_SANDBOX` | YES | Sandbox always on |
| `ENABLE_OUTGOING_NETWORK_CONNECTIONS` | YES | The only entitlement we need |
| `ENABLE_HARDENED_RUNTIME` | YES | Required by App Store |

## Conventions

- **`nonisolated` for SDK types** — `final class`, `struct`, `enum`. Without it, `Decodable` synthesised conformances are MainActor-isolated and `CCHTTPClient.get<T: Decodable & Sendable>(...) async throws -> T` rejects them.
- **`@MainActor` for SwiftUI views** — implicitly applied by the build setting. Don't add `nonisolated` to `struct ... : View`.
- **`Pasteboard.copy(_:)`** is the only clipboard entry point. Never `NSPasteboard.general` directly.
- **`debugLog(_:)`** is the only logging entry point. `print(...)` is forbidden everywhere except `Logger/DebugLog.swift`.
- **No Combine.** A `grep -r 'import Combine\|AnyPublisher\|Set<AnyCancellable>' "Clever macOS  Client/Clever macOS  Client/"` should return zero hits.
- **No UIKit.** Same audit applies. The macOS shim layer (`Platform/`) handles iOS-only API differences (e.g. `.navigationBarTitleDisplayMode` is a no-op).
- **List selection with custom types** — bind by **id string**, not by the model. `List(selection: $appState.selectedOrganization)` (a `Binding<CCOrganization?>`) doesn't reliably write back inside macOS `NavigationSplitView`. Use a custom `Binding<String?>` that resolves the model in its setter. See `ContentView.sidebar`.
- **Test framework** — Swift Testing (`@Test`, `#expect`), never XCTest. Keychain tests must be in a `.serialized` `@Suite` because they share the system keychain.

## Common gotchas

- The Xcode target folder name has an **intentional double space**: `Clever macOS  Client`. Bash, fastlane, and CI must quote it. Build settings propagate it to derived paths (`Info.plist`, `xcent`) so don't try to rename without a CI dry-run first.
- **First-launch crash** — if you wire up `@Environment(AppState.self)` in any view that's reachable on launch, AppState **must** exist in the environment before the first body evaluation. Lazy creation in `.onAppear` will assertion-fail in `AppKitWindowController` because the window toolbar reads it synchronously during window setup.
- **Duplicate fetches at launch** — `.task` and `.onChange(of: selectedOrganization?.id)` both want to refresh data. Guard `.onChange` with `oldValue != nil, oldValue != newValue` so the initial `nil → first-org` transition only fires once (covered by `.task`).
- **macOS Keychain under sandbox** — `kSecUseDataProtectionKeychain = true` requires the `keychain-access-groups` entitlement, which we deliberately don't ship. `login.keychain` is fine for a single-user app.
- **SSE event boundaries** — see "SSE parsing" above. Don't split on `\n\n`.

## What lives where (quick map)

| Need | File |
|---|---|
| Add a new SDK service | `CleverCloudSDK/Services/CC<Domain>Service.swift` then add to `CleverCloudSDK.swift`'s init |
| Add a new app-detail tab | `Features/Applications/Detail/Tabs/<Tab>.swift` and wire into `ApplicationDetailView`'s `TabView` |
| Add a new addon-detail tab | `Features/Addons/Tabs/<Tab>.swift` and wire into `AddonDetailView` (tab files prefixed `Addon` to avoid name collision with app tabs) |
| Add a brand colour | `CleverCloudSDK/Core/CCColors.swift` |
| Add a global menu command | `Clever_macOS__ClientApp.swift` `.commands { ... }` |
| Add a settings panel | `Features/Shell/SettingsView.swift` (already a `TabView`) |
| Adjust polling cadence | `AppState.swift` — `pollingInterval` (15 s) and `dataRefreshInterval` (10 s) |

## Reference iOS app

`archive/cleveriosclient/` is the source the macOS port carved from. It is **read-only** and **git-ignored** at the repo root via `.gitignore`. Read it for behavioural reference, never edit it. iOS uses Combine and UIKit — neither leak into the macOS port.

The iOS `archive/cleveriosclient/CLAUDE.md` is more verbose and covers the iOS-specific architecture; this file (`/CLAUDE.md`) is the source of truth for the macOS app.
