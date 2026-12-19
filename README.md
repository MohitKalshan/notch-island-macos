# Notch Island

Turn your MacBook's notch into an Apple-style island for live activities — timer, charging, music and Claude usage — plus a weather menu in the menu bar.

> Status: early development (v0.1). Not ready for download yet.

## Features (v1)

- **Island** that grows out of the notch: compact, (optional) peek and expanded states.
- **Timer** with rolling digits.
- **Charging** banner when you plug in.
- **Claude usage**: 5-hour and 7-day limits from Claude Code (Pro, Max and Ultra plans).
- **Music** (optional, off by default; see the note below).
- **Weather menu** in the menu bar, powered by [Open-Meteo](https://open-meteo.com/).

## Requirements

- A Mac with macOS 26 or later (notched MacBooks get the full experience; other Macs get a software notch).
- To build: the latest Xcode and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

## Build and run

```bash
brew install xcodegen
xcodegen generate
open NotchIsland.xcodeproj
```

In Xcode, select the **NotchIsland** target → **Signing & Capabilities** → choose your team, then press Run.

## Claude usage setup

Claude Code passes your plan's rate-limit usage to custom status line scripts. Notch Island includes one:

1. Open Notch Island **Settings → Claude usage → Install script**.
2. Add the `statusLine` entry shown there to `~/.claude/settings.json`.
3. Start a Claude Code session. Usage appears after the first response.

Notch Island never reads your Claude login or calls undocumented endpoints. The script saves only the `rate_limits` part of the status line data.

## A note on music

macOS has no public API for system-wide "now playing" info. The music activity relies on a community workaround and can break with any macOS update. It's off by default.

## Privacy

No accounts, no analytics. Network requests go only to Open-Meteo (weather) and, later, the update feed.

## Contributing

See `CLAUDE.md` for conventions and `docs/` for the PRD, architecture, design spec and tech stack.

## Licence

MIT (to be added before the first release).
