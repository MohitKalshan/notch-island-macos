import SwiftUI

/// Every size, radius, colour and animation used by views. See docs/DESIGN.md.
enum Tokens {
    enum Island {
        /// Width added on each side of the notch in the compact state. Kept
        /// as small as the content allows: anything wider covers the app's
        /// menu titles, which sit right next to the notch.
        static func wing(for activity: ActivityKind) -> CGFloat {
            switch activity {
            case .music: return 32        // 20 pt artwork / waveform
            case .charging: return 44     // "100%"
            case .claudeUsage: return 44  // "83%"
            case .timer: return 52        // "12:45"
            }
        }
        /// Height of the strip under the camera in the "Below the notch" style.
        static let belowNotchStrip: CGFloat = 26
        /// Inset between a wing's content and the island's outer edge.
        static let wingInset: CGFloat = 8
        static let shoulder: CGFloat = 10
        static let compactRadius: CGFloat = 10
        static let peekRadius: CGFloat = 13
        static let peekGrowth = CGSize(width: 24, height: 6)
        static let emptyExpanded = CGSize(width: 320, height: 84)
        static let emptyExpandedRadius: CGFloat = 26
        static let contentPadding = EdgeInsets(top: 16, leading: 22, bottom: 16, trailing: 22)
        /// Music artwork. Corners are concentric with the island:
        /// expanded 34 radius − 16 top padding = 18.
        static let artworkSize: CGFloat = 76
        static let artworkRadius: CGFloat = 18
        static let compactArtworkSize: CGFloat = 20
        static let compactArtworkRadius: CGFloat = 5
        /// Circles beside the compact island for extra activities (Apple's
        /// pattern for several Live Activities), centred on the notch height.
        static let bubbleSize: CGFloat = 28
        static let bubbleGap: CGFloat = 6
        static let maxBubbles = 3
        /// Extra height for the activity switcher row in the expanded island.
        static let switcherHeight: CGFloat = 28
        /// Fixed transparent canvas that hosts the island; must fit the largest state.
        static let canvas = CGSize(width: 640, height: 300)

        static func expandedSize(for activity: ActivityKind) -> CGSize {
            switch activity {
            case .music: return CGSize(width: 470, height: 186)
            case .timer: return CGSize(width: 384, height: 112)
            case .claudeUsage: return CGSize(width: 420, height: 156)
            case .charging: return emptyExpanded
            }
        }

        static func expandedRadius(for activity: ActivityKind) -> CGFloat {
            switch activity {
            case .music: return 34
            case .timer: return 30
            case .claudeUsage: return 32
            case .charging: return compactRadius
            }
        }
    }

    enum Palette {
        static let island = Color.black
        static let secondaryText = Color(red: 0xA1 / 255, green: 0xA1 / 255, blue: 0xA8 / 255)
        static let track = Color(red: 0x3A / 255, green: 0x3A / 255, blue: 0x40 / 255)
        static let music = Color(red: 1, green: 0x6B / 255, blue: 0x9A / 255)
        static let timer = Color.orange
        static let charging = Color.green
        static let claude = Color(red: 0xE3 / 255, green: 0x8A / 255, blue: 0x68 / 255)
        /// Claude near its limit. Yellow, as claude.ai shows it, and so it
        /// can't be mistaken for the timer, which is orange (Apple's Timer colour).
        static let warning = Color(red: 1, green: 0.84, blue: 0.04)

        /// Claude's colour, for shapes and text alike: coral normally,
        /// yellow near the limit. Never dimmed for age: between updates,
        /// usage can only go up, so old numbers are a lower bound and the
        /// "as of" time beside the title says how old they are.
        static func claude(usedPercentage: Double) -> Color {
            usedPercentage >= ClaudeUsageProvider.nearLimitThreshold ? warning : claude
        }

        static func accent(for activity: ActivityKind) -> Color {
            switch activity {
            case .music: return music
            case .timer: return timer
            case .charging: return charging
            case .claudeUsage: return claude
            }
        }
    }

    enum Motion {
        static let island = Animation.spring(duration: 0.5, bounce: 0.25)
        static let reducedMotion = Animation.easeInOut(duration: 0.18)
        static let menu = Animation.snappy(duration: 0.25)
    }
}
