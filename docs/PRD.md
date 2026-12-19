# Notch Island — Product Requirements (v1)

Status: draft · Owner: Mohit Kalshan · Last updated: 2026-12-19

## 1. Problem

The MacBook notch is dead space in the menu bar. People who live in their Mac want glanceable, live status (a timer, charging, what's playing, how much Claude usage is left) without opening apps or crowding the menu bar. Existing notch apps tend to cram in every feature, open on accidental hovers, and ignore Apple's own guidance for Live Activities and menu bar extras.

## 2. Goal

A free, open-source macOS app that turns the notch into a calm, Apple-style "island" for live activities, plus a weather menu in the menu bar. It should feel like something Apple shipped: restrained, legible, interruptible, and respectful of accessibility settings.

## 3. Users

- **Primary:** developers and power users on notched MacBooks (macOS 26 or later) who use Claude Code and want live status at a glance.
- **Secondary:** anyone who wants a timer, charging and music indicator in the notch.

## 4. Scope for v1

| # | Feature | What the user gets | Done when |
|---|---|---|---|
| F1 | Notch island | A black island that grows out of the notch, with compact, peek and expanded states | Opens and closes on click; Esc/outside click closes; no focus stolen from the front app |
| F2 | Timer activity | Start, cancel, live countdown with rolling digits | Countdown stays accurate after sleep/wake |
| F3 | Charging activity | Brief compact banner with percentage when the charger connects | Shows for ~3 s on connect, never on launch |
| F4 | Music activity (opt-in) | Title, artist, play/pause/skip | Off by default; app fully usable with it off |
| F5 | Claude usage activity | 5-hour and 7-day limit usage from Claude Code's status line data | Matches Claude Code `/usage`; shows "as of <time>" for the last update |
| F6 | Weather menu | Menu bar item (symbol + temperature) opening current conditions, next 5 hours, Refresh, Settings | Correct local weather after restart; survives offline |
| F7 | Settings | Open on hover (off), music on/off, launch at login, weather place, Claude setup | Every setting persists across launches |
| F8 | Public release | Signed, notarized DMG; Sparkle updates; Homebrew cask | Installs on a fresh Mac with no Gatekeeper warning |

## 5. Non-goals (v1)

- Mac App Store distribution (music needs a private-API workaround; sandboxing blocks the notch window approach).
- Edge tab / quick menu, calendar, AirDrop (see "After v1" in the roadmap).
- iOS, iPadOS, Windows.
- Accounts, sync, analytics or any data collection.

## 6. Design principles (from Apple's HIG)

1. **Island is opaque black**, never glass — it extends the camera housing.
2. **Show what's needed at a glance**; one interactive control where possible.
3. **Click to open**; hover is opt-in (Apple: don't animate frequent interactions; menu bar extras open on click).
4. **Interruptible spring motion**; Reduce Motion swaps movement for cross-fades.
5. **Alert only for essential updates** (e.g. Claude 5-hour limit at 80%, once per window).
6. **Stale states are designed**, not hidden.

Full spec: [DESIGN.md](DESIGN.md).

## 7. Constraints

- macOS 26 or later, notched MacBooks first; Macs without a notch get a software notch.
- No private login tokens, no undocumented Anthropic endpoints.
- Weather from Open-Meteo (WeatherKit isn't available to Developer ID apps).
- Open source; licence MIT unless GPL code is copied in (don't).

## 8. Risks

| Risk | Impact | Mitigation |
|---|---|---|
| macOS update breaks the now-playing workaround | Music activity stops | Behind a switch; graceful empty state; documented in README |
| Transparent panel areas don't pass clicks through | Menu bar under the panel feels blocked | Toggle `ignoresMouseEvents` from hover tracking (see ARCHITECTURE.md) |
| Menu bar item hidden by macOS "Allow in the Menu Bar" | Users can't find weather | First-run hint; Settings link |
| Claude usage only updates while Claude Code runs | Real usage can be higher (claude.ai and desktop chat share the limits) | "as of <time>" label with a tooltip explaining it; drop windows past `resets_at` |

## 9. Links

- Roadmap (milestones and tasks): Claude Doc "Notch Island v1 roadmap"
- Design prototype: Claude Design canvas "Mac notch island app"
- Icons: Figma file "Notch Island icons"
