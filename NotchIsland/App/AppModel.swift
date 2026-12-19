import SwiftUI
import Observation

/// The single source of truth. The island, the menu bar item and Settings all
/// read this one instance, so they can't drift out of sync.
@MainActor
@Observable
final class AppModel {
    // MARK: Providers
    let timer = TimerProvider()
    let power = PowerProvider()
    let claude: ClaudeUsageProvider
    let claudeSetup: ClaudeCodeSetup
    let weather = WeatherProvider()
    let nowPlaying: any NowPlayingProviding = NowPlayingProviders.make()

    // MARK: Island state
    var mode: IslandMode = .compact
    /// The activity picked in the expanded switcher or by clicking a circle.
    var selectedActivity: ActivityKind?
    /// True while the pointer is in the menu bar outside the notch: the
    /// island shrinks to the bare notch so app menus and status icons, which
    /// macOS ranks above everything else in the menu bar, are never covered.
    private(set) var isSteppingAside = false
    var geometry = NotchGeometry.fallback

    // MARK: Settings (persisted)
    var openOnHover: Bool {
        didSet { UserDefaults.standard.set(openOnHover, forKey: Keys.openOnHover) }
    }
    /// Hide the island while a full-screen app (a video, a game, a
    /// full-screen window) fills its display. On by default.
    var hideInFullScreen: Bool {
        didSet {
            UserDefaults.standard.set(hideInFullScreen, forKey: Keys.hideInFullScreen)
            onHideInFullScreenChange?()
        }
    }
    /// Set by IslandWindowController to re-check visibility when the setting changes.
    @ObservationIgnored var onHideInFullScreenChange: (() -> Void)?
    var compactStyle: CompactStyle {
        didSet { UserDefaults.standard.set(compactStyle.rawValue, forKey: Keys.compactStyle) }
    }
    var musicEnabled: Bool {
        didSet {
            UserDefaults.standard.set(musicEnabled, forKey: Keys.musicEnabled)
            // Only run the now-playing source while music is switched on.
            if musicEnabled { nowPlaying.start() } else { nowPlaying.stop() }
        }
    }

    @ObservationIgnored private var hoverTask: Task<Void, Never>?
    @ObservationIgnored private var stepAsideTask: Task<Void, Never>?
    @ObservationIgnored private var stepAsideTarget = false

    init() {
        let claude = ClaudeUsageProvider()
        self.claude = claude
        claudeSetup = ClaudeCodeSetup(provider: claude)
        openOnHover = UserDefaults.standard.bool(forKey: Keys.openOnHover)
        hideInFullScreen = UserDefaults.standard.object(forKey: Keys.hideInFullScreen) as? Bool ?? true
        compactStyle = UserDefaults.standard.string(forKey: Keys.compactStyle).flatMap(CompactStyle.init) ?? .wings
        musicEnabled = UserDefaults.standard.bool(forKey: Keys.musicEnabled)
    }

    func start() {
        claude.startWatching()
        // After launch settles: offer once to connect Claude Code.
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            self?.claudeSetup.launchCheck()
        }
        if musicEnabled { nowPlaying.start() }
        weather.start()
    }

    /// Called when the app quits, so no helper process is left running.
    func stop() {
        nowPlaying.stop()
    }

    // MARK: Activity arbitration (Apple's relevanceScore idea)

    /// The activity that owns the island right now, or nil when idle.
    var leadingActivity: ActivityKind? {
        activeActivities.max { priority(of: $0) < priority(of: $1) }
    }

    /// What the island shows: in the expanded island, the user's pick while
    /// it's still running; otherwise the highest-priority activity.
    var displayedActivity: ActivityKind? {
        if mode == .expanded, let selectedActivity, switchableActivities.contains(selectedActivity) {
            return selectedActivity
        }
        return leadingActivity
    }

    /// Activities that can fill the expanded island, highest priority first.
    /// Charging is a 3-second banner with no expanded view, so it's left out.
    var switchableActivities: [ActivityKind] {
        activeActivities.filter { $0 != .charging }.sorted { priority(of: $0) > priority(of: $1) }
    }

    var showsSwitcher: Bool { switchableActivities.count > 1 }

    /// Circles beside the compact island: every running activity except the
    /// one the island shows, highest priority first, at most three.
    var detachedActivities: [ActivityKind] {
        isSteppingAside ? [] : restingDetachedActivities
    }

    /// The circles that show when the island isn't stepping aside.
    private var restingDetachedActivities: [ActivityKind] {
        guard mode != .expanded, let leading = leadingActivity else { return [] }
        // "Circles only" has no wings, so the leading activity gets a circle too.
        let shown: ActivityKind? = compactStyle == .notchOnly ? nil : leading
        return Array(activeActivities
            .filter { $0 != shown }
            .sorted { priority(of: $0) > priority(of: $1) }
            .prefix(Tokens.Island.maxBubbles))
    }

    var activeActivities: [ActivityKind] {
        var result: [ActivityKind] = []
        if power.showChargingBanner { result.append(.charging) }
        if timer.isRunning { result.append(.timer) }
        if claude.isRelevant { result.append(.claudeUsage) }
        if musicEnabled, nowPlaying.info != nil { result.append(.music) }
        return result
    }

    private func priority(of kind: ActivityKind) -> Int {
        switch kind {
        case .claudeUsage where claude.isNearLimit: return 50
        // Music that is actually playing outranks routine Claude usage;
        // paused music stays at the bottom.
        case .music where nowPlaying.info?.isPlaying == true: return 25
        default: return kind.basePriority
        }
    }

    // MARK: Island size

    var islandSize: CGSize { size(steppingAside: isSteppingAside) }

    /// The island's size, optionally ignoring the step-aside, so the pointer
    /// check can find where the circles sit when the island is at rest.
    private func size(steppingAside: Bool) -> CGSize {
        let notch = geometry.notchSize
        guard let activity = displayedActivity else {
            return mode == .expanded ? Self.belowNotch(Tokens.Island.emptyExpanded, notch: notch) : notch
        }
        let compact = CGSize(width: notch.width + 2 * Tokens.Island.wing(for: activity), height: notch.height)
        switch mode {
        case .compact, .peek:
            if steppingAside { return notch }
            let base: CGSize
            switch compactStyle {
            case .wings: base = compact
            case .belowNotch: base = CGSize(width: notch.width, height: notch.height + Tokens.Island.belowNotchStrip)
            case .notchOnly: return notch
            }
            guard mode == .peek else { return base }
            return CGSize(width: base.width + Tokens.Island.peekGrowth.width,
                          height: base.height + Tokens.Island.peekGrowth.height)
        case .expanded:
            guard activity != .charging else { return compact }
            var size = Tokens.Island.expandedSize(for: activity)
            if showsSwitcher { size.height += Tokens.Island.switcherHeight }
            return Self.belowNotch(size, notch: notch)
        }
    }

    /// Expanded sizes in Tokens are the visible area under the notch. The
    /// island starts at the top edge of the screen, so its top `notch.height`
    /// points sit behind the camera housing and can't show anything.
    private static func belowNotch(_ size: CGSize, notch: CGSize) -> CGSize {
        CGSize(width: size.width, height: size.height + notch.height)
    }

    var islandCornerRadius: CGFloat {
        switch mode {
        case .compact: return Tokens.Island.compactRadius
        case .peek: return Tokens.Island.peekRadius
        case .expanded:
            guard let activity = displayedActivity else { return Tokens.Island.emptyExpandedRadius }
            return activity == .charging ? Tokens.Island.compactRadius : Tokens.Island.expandedRadius(for: activity)
        }
    }

    // MARK: Intents

    func toggleExpanded() {
        if mode == .expanded {
            collapse()
        } else {
            selectedActivity = leadingActivity
            mode = .expanded
        }
    }

    /// Opens the island on one activity, e.g. from its circle.
    func expand(to activity: ActivityKind) {
        selectedActivity = activity
        mode = .expanded
    }

    func collapse() {
        if mode != .compact { mode = .compact }
        selectedActivity = nil
    }

    /// Called for every mouse move (no permission needed for mouse events).
    /// `screen` is the frame of the display the island is on.
    func pointerMoved(to point: CGPoint, screen: CGRect) {
        let notch = geometry.notchSize
        let inMenuBar = point.y >= screen.maxY - notch.height - 1
            && point.x >= screen.minX && point.x <= screen.maxX
        let overNotch = abs(point.x - screen.midX) <= notch.width / 2

        // The circles are part of the island: pointing at one must not hide
        // it. Their zone is where they sit at rest (see IslandRootView).
        let circleCount = CGFloat(restingDetachedActivities.count)
        let circlesStart = screen.midX + size(steppingAside: false).width / 2
            + Tokens.Island.shoulder + Tokens.Island.bubbleGap
        let circlesEnd = circlesStart + circleCount * (Tokens.Island.bubbleSize + Tokens.Island.bubbleGap)
        let overCircles = circleCount > 0 && point.x >= circlesStart - 4 && point.x <= circlesEnd + 4

        // While the island is open, the person is using it: don't shrink it.
        let target = mode != .expanded && inMenuBar && !overNotch && !overCircles
        guard target != stepAsideTarget else { return }
        stepAsideTarget = target

        stepAsideTask?.cancel()
        stepAsideTask = Task { [weak self] in
            // Quick to get out of the way; slower to come back, so passing
            // the pointer across the menu bar doesn't make it flicker.
            try? await Task.sleep(for: target ? .milliseconds(60) : .milliseconds(350))
            guard let self, !Task.isCancelled else { return }
            self.isSteppingAside = target
        }
    }

    func hoverChanged(_ isHovering: Bool) {
        hoverTask?.cancel()
        guard openOnHover else { return }
        hoverTask = Task { [weak self] in
            // Hover intent delay on enter, grace period on leave.
            try? await Task.sleep(for: isHovering ? .milliseconds(150) : .milliseconds(300))
            guard let self, !Task.isCancelled else { return }
            if isHovering, self.mode == .compact {
                self.mode = .peek
            } else if !isHovering, self.mode != .compact {
                self.mode = .compact
            }
        }
    }

    private enum Keys {
        static let openOnHover = "openOnHover"
        static let hideInFullScreen = "hideInFullScreen"
        static let musicEnabled = "musicEnabled"
        static let compactStyle = "compactStyle"
    }
}
