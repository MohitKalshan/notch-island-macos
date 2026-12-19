# Notch Island — Design Spec

Source of truth for how things look and move. Derived from Apple's Human Interface Guidelines (Live Activities, Materials, Motion, Typography, The menu bar) and the Claude Design prototype "Mac notch island app". When this file and the HIG disagree, re-check the current HIG page (`https://developer.apple.com/design/human-interface-guidelines/<page>.md`) and update this file.

## Principles

1. **Black, not glass.** The island imitates the camera housing: opaque black, no blur. Glass is only for floating menus (the weather menu uses the system material).
2. **Grows out of the notch.** Concave shoulders where the island meets the top edge; compact height equals the notch height.
3. **Glanceable.** Compact shows one value per side, snug against the notch, balanced widths.
4. **Click to open, hover opt-in.** Hover-to-peek and hover-to-open are a setting, off by default.
5. **Calm motion.** One spring for width, height and radius together; content blur-fades in; numbers roll digit by digit.
6. **Respect accessibility.** Reduce Motion → cross-fades; Reduce Transparency → opaque menu; Increase Contrast → stronger separators; VoiceOver labels on every control.

## Island states

All sizes in points. `N` = notch size from `NotchGeometry` (≈188 × 32–37 on 14"/16" MacBook Pros).

| State | Size | Bottom radius | Notes |
|---|---|---|---|
| Idle (no activity) | N | 10 | Identical to the notch; invisible |
| Compact | (N.width + 2 × 56) × N.height | 10 | Leading + trailing views hug the notch |
| Peek (hover, opt-in) | compact + 24 × 6 | 13 | Hint only |
| Expanded — music | 470 × 186 | 34 | Artwork radius 18 (concentric: 34 − 16 padding) |
| Expanded — timer | 384 × 112 | 30 | Big rolling digits, pause + cancel |
| Expanded — Claude usage | 400 × 172 | 32 | Two bars: 5-hour session, 7-day limit |
| Expanded — empty | 320 × 84 | 26 | "No live activities" |
| Charging | compact only | 10 | Transient, ~3 s |

Shoulders: 10 pt concave curve each side. Keyline: in expanded states only, 1 pt, activity colour at 45%, along the bottom edge fading up the sides; none in compact.

## Colour

| Token | Value | Use |
|---|---|---|
| island | `#000000` | Island fill |
| primaryText | white | Titles, values |
| secondaryText | `#A1A1A8` | Labels, reset times |
| music | `#FF6B9A` | Waveform, keyline |
| timer | `#FF9F0A` (system orange) | Digits, ring |
| charging | `#30D158` (system green) | Bolt, percentage |
| claude | `#E38A68` | Ring, bars |
| warning | `#FF9F0A` | Claude ≥ 80% |
| Claude, any age | Coral `#E38A68`, yellow `#FFD60A` at ≥80% | Never dimmed for age; "as of 1:23 PM" beside the title (decision 2026-12-19: old usage is a lower bound) |

One bold colour per activity; everything else white or grey.

## Typography

System font (SF Pro) only. Minimum 12 pt in the island; avoid Light/Thin weights.

| Role | Size / weight |
|---|---|
| Compact value | 14 semibold, monospaced digits |
| Expanded title | 15 semibold |
| Secondary | 13 regular, `secondaryText` |
| Timer digits (expanded) | 40 medium, monospaced digits |
| Caption | 12 regular |

## Motion

| Token | Value | Use |
|---|---|---|
| `island` | `.spring(duration: 0.5, bounce: 0.25)` | Island size/radius changes |
| `content` | `.blurReplace` transition | Swapping activity content |
| `digits` | `.contentTransition(.numericText(countsDown: true))` | Timer and percentages |
| `menu` | `.snappy(duration: 0.25)` | Menu highlights |

Rules: every animation is interruptible; update animations stay under 2 s; Reduce Motion → no size spring, 0.18 s opacity cross-fade.

## Weather menu

- Menu bar label: SF Symbol for the condition + temperature (e.g. `cloud.fill 78°`).
- Window-style `MenuBarExtra` (content is richer than a plain menu, which the HIG allows): header (symbol, temperature, condition · place, high/low), five-hour row, separator, rows Refresh ⌘R, Settings… ⌘,, Quit ⌘Q, then "Weather data by Open-Meteo.com".
- Row height 28–30 pt; highlight with the accent colour on hover.

## Icons (SF Symbols)

| Role | Symbol |
|---|---|
| Weather item | `cloud.fill` (varies with condition) |
| Conditions | `cloud.sun.fill`, `sun.max.fill`, `cloud.rain.fill`, … |
| Now playing | `waveform` with `.symbolEffect(.variableColor.iterative)` |
| Play / pause / previous / next | `play.fill`, `pause.fill`, `backward.fill`, `forward.fill` |
| Timer | `timer` |
| Cancel | `xmark` |
| Charging | `bolt.fill` |
| Progress ring | none — `Circle().trim()` |
| Settings | `gearshape` |

Confirm every name in Apple's SF Symbols app. Figma reference: "Notch Island icons".

## Accessibility checklist

- Every icon-only control has an accessibility label.
- Progress values exposed with `accessibilityValue` (e.g. "62 percent of the 5-hour limit used").
- 4.5:1 text contrast on black (all tokens above pass).
- Works with Reduce Motion, Reduce Transparency, Increase Contrast and larger text where the system offers it.
