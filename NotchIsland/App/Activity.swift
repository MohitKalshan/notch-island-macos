import Foundation

/// Live activities the island can show.
enum ActivityKind: String, CaseIterable, Identifiable, Sendable {
    case charging
    case timer
    case claudeUsage
    case music

    var id: String { rawValue }

    /// Shown in the expanded island's switcher and read by VoiceOver.
    var title: String {
        switch self {
        case .charging: return "Charging"
        case .timer: return "Timer"
        case .claudeUsage: return "Claude usage"
        case .music: return "Now playing"
        }
    }

    var symbol: String {
        switch self {
        case .charging: return "bolt.fill"
        case .timer: return "timer"
        case .claudeUsage: return "gauge.medium"
        case .music: return "music.note"
        }
    }

    /// Higher wins the island when several are active (like Apple's relevanceScore).
    var basePriority: Int {
        switch self {
        case .charging: return 40
        case .timer: return 30
        case .claudeUsage: return 20
        case .music: return 10
        }
    }
}

/// How the small island shows its activity. Apple gives app menus priority
/// over everything else in the menu bar, so people choose how much of the
/// menu bar the island may use.
enum CompactStyle: String, CaseIterable, Identifiable, Sendable {
    /// Content beside the notch, on the menu bar (like iPhone's compact view).
    case wings
    /// A small strip under the camera; never touches the menu bar.
    case belowNotch
    /// Only the notch itself; every activity shows as a circle.
    case notchOnly

    var id: String { rawValue }

    var title: String {
        switch self {
        case .wings: return "Beside the notch"
        case .belowNotch: return "Below the notch"
        case .notchOnly: return "Circles only"
        }
    }
}

enum IslandMode: Sendable {
    case compact
    case peek
    case expanded
}
