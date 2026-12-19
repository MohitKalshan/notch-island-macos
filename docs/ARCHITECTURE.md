# Notch Island — Architecture

## Overview

One process, one source of truth. A SwiftUI `App` owns an `AppModel` (`@Observable`, `@MainActor`). Three surfaces read it:

```mermaid
flowchart LR
  subgraph Providers
    T[TimerProvider]
    P[PowerProvider<br/>IOKit]
    N[NowPlayingProviding<br/>opt-in]
    C[ClaudeUsageProvider<br/>file poll]
    W[WeatherProvider<br/>Open-Meteo]
  end
  T & P & N & C & W --> M[AppModel<br/>@Observable @MainActor]
  M --> I[Island<br/>NSPanel + NSHostingView]
  M --> B[MenuBarExtra<br/>weather menu]
  M --> S[Settings scene]
  CC[Claude Code status line script] -- writes JSON --> F[(App Support<br/>claude-usage.json)]
  F --> C
```

## Layers

| Layer | Folder | Responsibility | Rules |
|---|---|---|---|
| App | `NotchIsland/App` | `NotchIslandApp` (scenes), `AppDelegate` (creates the island window), `AppModel` | Only the model decides which activity leads and which mode the island is in |
| Island | `NotchIsland/Island` | `IslandPanel` (window), `IslandWindowController` (placement, monitors), `NotchGeometry`, `IslandShape`, views | AppKit only where SwiftUI can't: window level, Spaces, screen geometry |
| Providers | `NotchIsland/Providers` | One type per data source; publish plain values | No UI; no knowledge of other providers; main-actor isolated |
| Menu bar | `NotchIsland/MenuBar` | `MenuBarExtra` content (weather) | Reads `AppModel.weather` |
| Settings | `NotchIsland/Settings` | Settings scene, login item | Persists through `UserDefaults` in the model |
| Design | `NotchIsland/Design` | Tokens: sizes, radii, colours, motion | No magic numbers in views |

## Key decisions

1. **`AppModel` is the single source of truth.** The island window, the menu bar item and Settings all read the same instance (injected with `.environment(model)`), so they can't drift.
2. **Activity arbitration** mirrors Apple's `relevanceScore`: each `ActivityKind` has a base priority; an urgent state (Claude ≥ 80%, charger just connected) raises it. The highest wins the island; the next could show as a detached bubble (post-v1).
3. **The island is a borderless, non-activating `NSPanel`** at `.mainMenu + 3`, joining all Spaces and full-screen apps, never key or main. A fixed transparent canvas (640×260) hosts the SwiftUI island at its top centre.
4. **Notch geometry** comes from `NSScreen.auxiliaryTopLeftArea`/`auxiliaryTopRightArea` and `safeAreaInsets.top`. No notch → software notch (190 × menu bar height).
5. **Claude usage uses a file, not an API.** Claude Code passes `rate_limits` to status line scripts (Pro/Max/Ultra only). Our script saves only that object to `~/Library/Application Support/NotchIsland/claude-usage.json`; the app polls the file's modification date every 15 s.
6. **Weather is fetched directly from Open-Meteo** with `URLSession`; no key. Place is a setting in v1 (Core Location later).
7. **Music is behind a protocol** (`NowPlayingProviding`). `MediaRemoteAdapterProvider` runs mediaremote-adapter v0.9.1 (BSD 3-Clause) through `/usr/bin/perl` and sees every player, browser tabs included; `AppleScriptNowPlayingProvider` (Music and Spotify) is the fallback when the adapter is not bundled. Views never know which one runs.
8. **Not sandboxed, hardened runtime on.** Distributed with Developer ID + notarization.

## Concurrency

- Swift 5 language mode for v1; all UI-facing types are `@MainActor`.
- C callbacks (IOKit) and `Timer`/`NSEvent` handlers hop with `MainActor.assumeIsolated` because they are delivered on the main run loop.
- Network work uses `async` functions; results are assigned on the main actor.
- Plan: move to Swift 6 language mode once v1 is stable.

## Window behaviour details

- Clicks: transparent regions of a non-opaque borderless window are expected to pass through; **verify on device**. Fallback: set `panel.ignoresMouseEvents = true` except while the pointer is over the island (tracked via `NSEvent.addGlobalMonitorForEvents(matching: .mouseMoved)`).
- Outside click: a global mouse-down monitor collapses the island (no Accessibility permission needed for mouse monitors).
- Esc: the panel never becomes key, so Esc needs a key monitor; global key monitors require Accessibility permission, so v1 closes on outside click and on a second click instead.
- Screen changes: `NSApplication.didChangeScreenParametersNotification` re-runs placement.

## Persistence

`UserDefaults` keys: `openOnHover`, `musicEnabled`, `weather.place`, `weather.latitude`, `weather.longitude`. No other storage.

## Testing

- Swift Testing (`import Testing`) for pure logic: `ClaudeUsageParser`, `NotchGeometry.notchWidth`, priority arbitration, weather decoding.
- Manual test checklist per milestone (see the roadmap's "Done when" lines).
- UI behaviour checked on a notched MacBook and an external display.

## Risks and open questions

- Exact click-through behaviour of the panel (above).
- Menu bar visibility under macOS 26's "Allow in the Menu Bar".
- mediaremote-adapter long-term viability: it depends on `/usr/bin/perl` keeping MediaRemote access. Licence checked: BSD 3-Clause, see THIRD_PARTY_NOTICES.md.
