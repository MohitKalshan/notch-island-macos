# Notch Island

A native macOS app (Swift, SwiftUI + AppKit) that turns the MacBook notch into an Apple-style island for live activities (timer, charging, music, Claude usage) and adds a weather menu to the menu bar. Free and open source, distributed outside the App Store.

Read before changing anything:
- `docs/PRD.md` — what v1 is and isn't
- `docs/ARCHITECTURE.md` — layers, data flow, decisions
- `docs/DESIGN.md` — sizes, colours, motion, icons (Apple HIG first)
- `docs/TECH_STACK.md` — libraries and why

## Commands

```bash
brew install xcodegen          # once
xcodegen generate              # after any change to project.yml or adding/removing files
open NotchIsland.xcodeproj
xcodebuild -project NotchIsland.xcodeproj -scheme NotchIsland -destination 'platform=macOS' build
xcodebuild -project NotchIsland.xcodeproj -scheme NotchIsland -destination 'platform=macOS' test
```

`NotchIsland.xcodeproj` is generated and git-ignored. Never edit it by hand; edit `project.yml`.

## Rules

1. **Apple HIG wins.** For any UI decision, fetch the current HIG page as Markdown (`https://developer.apple.com/design/human-interface-guidelines/<page>.md`) and follow it; update `docs/DESIGN.md` if it changed. The island is opaque black, never glass. Click opens; hover is opt-in. Every animation is interruptible and honours Reduce Motion.
2. **Official docs only** for APIs, install commands and configuration (Apple, Swift, XcodeGen, Sparkle, Open-Meteo, Claude Code). No blog-post snippets without checking the docs.
3. **One source of truth:** `AppModel`. Views never talk to providers directly to change state; they call model methods.
4. **No magic numbers in views.** Sizes, radii, colours and animations live in `NotchIsland/Design/Tokens.swift`.
5. **Main actor for UI state.** Providers and the model are `@MainActor`. Hop from C callbacks with `MainActor.assumeIsolated` only when the callback is guaranteed to run on the main run loop.
6. **Privacy:** never read Claude login tokens, call undocumented endpoints, or collect analytics. The Claude usage file stores only `rate_limits`.
7. **Licences:** don't copy code from GPL projects (Atoll, boring.notch). Read them for ideas only.
8. **Tests:** add Swift Testing tests for any parsing or decision logic you touch.

## Git

- Commits are authored as `Mohit Kalshan <mohitkalshan14.mk@gmail.com>`.
- **Never add AI attribution** to commits or PRs: no `Co-Authored-By: Claude` trailer, no `Claude-Session:` line, no "Generated with Claude Code" footer.
- Small commits with imperative subjects (`Add timer activity compact view`).

## Subagents (`.claude/agents/`)

| Agent | Use for |
|---|---|
| `swift-architect` | Planning a feature, changing boundaries, updating ARCHITECTURE.md |
| `appkit-platform-engineer` | Notch window, screen geometry, menu bar, IOKit, login item, event monitors |
| `swiftui-engineer` | Island, menu and Settings views, animation, accessibility |
| `integrations-engineer` | Providers: Open-Meteo, Claude usage file, now playing adapter |
| `hig-design-reviewer` | Reviewing UI against the HIG and DESIGN.md (read-only) |
| `code-reviewer` | Reviewing Swift for correctness, concurrency, memory, tests (read-only) |
| `release-engineer` | Signing, notarization, DMG, Sparkle, Homebrew |
