# Notch Island — Tech Stack

| Area | Choice | Why | Docs |
|---|---|---|---|
| Language | Swift (Swift 5 language mode in v1, Swift 6 later) | Native, required for AppKit/SwiftUI | https://www.swift.org/documentation/ |
| UI | SwiftUI | Declarative views, springs, `contentTransition`, `symbolEffect` | https://developer.apple.com/documentation/swiftui |
| Windows & platform | AppKit (`NSPanel`, `NSScreen`, `NSEvent` monitors) | SwiftUI can't place a window over the menu bar/notch | https://developer.apple.com/documentation/appkit |
| State | Observation (`@Observable`) | One shared model for island, menu bar and Settings | https://developer.apple.com/documentation/observation |
| Menu bar | `MenuBarExtra` (window style) | Apple's API for menu bar extras | https://developer.apple.com/documentation/swiftui/menubarextra |
| Battery | IOKit power sources (`IOPSCopyPowerSourcesInfo`, `IOPSNotificationCreateRunLoopSource`) | Public API, change notifications | https://developer.apple.com/documentation/iokit |
| Launch at login | ServiceManagement `SMAppService.mainApp` | Current Apple API | https://developer.apple.com/documentation/servicemanagement/smappservice |
| Weather | Open-Meteo forecast API | Free, no key; WeatherKit not available to Developer ID apps | https://open-meteo.com/en/docs |
| Claude usage | Claude Code status line `rate_limits` → JSON file | Official data path; no tokens or undocumented endpoints | https://code.claude.com/docs/en/statusline |
| Now playing (opt-in) | mediaremote-adapter (MediaRemote via `/usr/bin/perl`) | Only working route since macOS 15.4; private API | https://github.com/ungive/mediaremote-adapter |
| Project generation | XcodeGen (`project.yml`) | Reviewable project file, no merge conflicts in `.xcodeproj` | https://github.com/yonaskolb/XcodeGen |
| Tests | Swift Testing | Modern test macros, ships with Xcode | https://developer.apple.com/documentation/testing |
| Distribution | Developer ID + notarization, DMG on GitHub Releases | Outside the App Store; no Gatekeeper warning | https://developer.apple.com/support/developer-id |
| Updates | Sparkle | De-facto standard for non-App Store Mac apps | https://sparkle-project.org/documentation/ |
| Install channel | Homebrew cask | Easy install for developers | https://docs.brew.sh/Cask-Cookbook |

## Requirements

- macOS 26 or later (deployment target 26.0), notched MacBook for development.
- Latest stable Xcode from the Mac App Store.
- Homebrew, then `brew install xcodegen`.
- Apple Developer Program membership (only for public, notarized releases; not needed to run locally).

## Deliberately not used

| Option | Why not |
|---|---|
| Electron / Tauri / web views | Can't place a window over the notch with native feel; heavy |
| WeatherKit | Not available to Developer ID apps |
| Reading Claude OAuth tokens from the Keychain | Fragile, undocumented, unsafe for a public app |
| Copying Atoll / boring.notch code | GPL-3.0 would force the whole app to GPL; read them, don't copy |
| Third-party animation or state libraries | SwiftUI covers it; fewer dependencies to maintain |

## Licences to check before release

- Open-Meteo terms for free/non-commercial use and attribution (https://open-meteo.com/en/licence).
- mediaremote-adapter: BSD 3-Clause, checked; notice in THIRD_PARTY_NOTICES.md.
- Sparkle licence (MIT-style) notice in About.
