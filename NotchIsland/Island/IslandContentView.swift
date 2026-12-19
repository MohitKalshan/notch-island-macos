import AppKit
import SwiftUI

/// Chooses the compact or expanded content for the leading activity.
struct IslandContentView: View {
    @Environment(AppModel.self) private var model
    let activity: ActivityKind?
    let mode: IslandMode

    var body: some View {
        switch (activity, mode) {
        case (nil, .expanded):
            EmptyExpandedView()
        case (nil, _):
            Color.clear
        case (let activity?, .expanded) where activity != .charging:
            VStack(spacing: 8) {
                expanded(for: activity)
                    .frame(maxHeight: .infinity)
                if model.showsSwitcher {
                    ActivitySwitcher()
                }
            }
            .padding(Tokens.Island.contentPadding)
            .padding(.top, model.geometry.notchSize.height) // Keep content out from under the notch.
        case (_?, _) where model.isSteppingAside || model.compactStyle == .notchOnly:
            Color.clear
        case (let activity?, _):
            CompactView(activity: activity, notchSize: model.geometry.notchSize,
                        belowNotch: model.compactStyle == .belowNotch)
        }
    }

    @ViewBuilder
    private func expanded(for activity: ActivityKind) -> some View {
        switch activity {
        case .timer: TimerExpandedView()
        case .claudeUsage: ClaudeUsageExpandedView()
        case .music: MusicExpandedView()
        case .charging: EmptyView()
        }
    }
}

// MARK: - Switcher

/// One button per running activity at the bottom of the expanded island.
/// The chosen one stays shown until the island closes.
struct ActivitySwitcher: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 6) {
            ForEach(model.switchableActivities) { activity in
                let isSelected = activity == model.displayedActivity
                let accent = Tokens.Palette.accent(for: activity)
                Button {
                    model.selectedActivity = activity
                } label: {
                    Image(systemName: activity.symbol)
                        .font(.system(size: 11, weight: .semibold))
                        .frame(width: 36, height: 20)
                        .foregroundStyle(isSelected ? accent : Tokens.Palette.secondaryText)
                        .background(Capsule().fill(isSelected ? accent.opacity(0.22) : Tokens.Palette.track.opacity(0.6)))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(activity.title)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Compact

/// Leading and trailing views snug against the notch, balanced in width.
struct CompactView: View {
    @Environment(AppModel.self) private var model
    let activity: ActivityKind
    let notchSize: CGSize
    /// "Below the notch" style: the same two views in a strip under the camera.
    var belowNotch = false

    var body: some View {
        Group {
            if belowNotch {
                VStack(spacing: 0) {
                    Color.clear.frame(height: notchSize.height) // Behind the camera.
                    HStack(spacing: 8) {
                        leading
                        Spacer(minLength: 0)
                        trailing
                    }
                    .padding(.horizontal, 12)
                    .frame(maxHeight: .infinity)
                }
            } else {
                let contentWidth = Tokens.Island.wing(for: activity) - Tokens.Island.wingInset - 2
                HStack(spacing: 0) {
                    leading.frame(width: contentWidth, alignment: .leading)
                    Spacer(minLength: notchSize.width)
                    trailing.frame(width: contentWidth, alignment: .trailing)
                }
                .padding(.horizontal, Tokens.Island.wingInset)
            }
        }
        .foregroundStyle(Tokens.Palette.accent(for: activity))
    }

    @ViewBuilder private var leading: some View {
        switch activity {
        case .timer:
            ProgressRing(progress: model.timer.progress, color: Tokens.Palette.timer)
        case .claudeUsage:
            ProgressRing(progress: (model.claude.headlinePercentage ?? 0) / 100,
                         color: claudeColor)
        case .charging:
            Image(systemName: "bolt.fill")
        case .music:
            if let artwork = model.nowPlaying.artwork {
                ArtworkView(image: artwork,
                            size: Tokens.Island.compactArtworkSize,
                            radius: Tokens.Island.compactArtworkRadius)
            } else {
                Image(systemName: "music.note")
            }
        }
    }

    @ViewBuilder private var trailing: some View {
        switch activity {
        case .timer:
            Text(model.timer.remainingText)
                .font(.system(size: 14, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8) // Fits the narrow wing; never truncates.
                .monospacedDigit()
                .contentTransition(.numericText(countsDown: true))
        case .claudeUsage:
            Text(model.claude.fiveHourText)
                .font(.system(size: 14, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8) // Fits the narrow wing; never truncates.
                .monospacedDigit()
                .foregroundStyle(claudeColor)
                .contentTransition(.numericText())
        case .charging:
            Text(model.power.percentText)
                .font(.system(size: 14, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8) // Fits the narrow wing; never truncates.
                .monospacedDigit()
        case .music:
            Image(systemName: "waveform")
                .symbolEffect(.variableColor.iterative, isActive: model.nowPlaying.info?.isPlaying == true)
        }
    }

    private var claudeColor: Color {
        Tokens.Palette.claude(usedPercentage: model.claude.headlinePercentage ?? 0)
    }
}

// MARK: - Expanded

struct EmptyExpandedView: View {
    var body: some View {
        VStack(spacing: 3) {
            Text("No live activities").font(.system(size: 13, weight: .semibold))
            Text("Start a timer from the menu bar").font(.system(size: 12))
                .foregroundStyle(Tokens.Palette.secondaryText)
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .padding(.bottom, 14)
    }
}

struct TimerExpandedView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("Timer").font(.system(size: 12)).foregroundStyle(Tokens.Palette.secondaryText)
                Text(model.timer.remainingText)
                    .font(.system(size: 40, weight: .medium))
                    .monospacedDigit()
                    .contentTransition(.numericText(countsDown: true))
                    .foregroundStyle(Tokens.Palette.timer)
            }
            Spacer()
            Button {
                model.timer.cancel()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .semibold))
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(Tokens.Palette.track))
            }
            .buttonStyle(.plain)
            .foregroundStyle(.white)
            .accessibilityLabel("Cancel timer")
        }
    }
}

/// Claude usage, expanded. One focal point (the session ring, the limit you
/// hit first), the week as a compact row, and one warning line only when the
/// pace says you'll run out. Colour has one meaning: coral is normal, orange
/// is a warning, and the text always says so too.
struct ClaudeUsageExpandedView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        // Ticks once a minute so countdowns, "now" markers and pace stay current.
        TimelineView(.periodic(from: .now, by: 60)) { context in
            let now = context.date
            let usage = model.claude.usage
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .center, spacing: 18) {
                    if let session = usage?.fiveHour {
                        SessionRing(window: session, now: now, color: color(for: session),
                                    textColor: textColor(for: session))
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .firstTextBaseline) {
                            Text("Claude").font(.system(size: 13, weight: .semibold))
                            Spacer()
                            Text(model.claude.asOfText)
                                .font(.system(size: 11))
                                .foregroundStyle(Tokens.Palette.secondaryText)
                                .help("Updated after each Claude Code response. Using claude.ai or the Claude desktop chat also counts toward these limits, so your real usage may be higher.")
                        }
                        if let session = usage?.fiveHour {
                            Label("Session resets in \(Self.countdown(to: session.resetsAt, from: now))", systemImage: "clock")
                                .font(.system(size: 12))
                                .foregroundStyle(Tokens.Palette.secondaryText)
                                .monospacedDigit()
                        }
                        if let week = usage?.sevenDay {
                            WeekRow(window: week, now: now, color: color(for: week),
                                    textColor: textColor(for: week))
                        }
                    }
                }
                // Old numbers can only understate usage, so an old warning is
                // never a false alarm: it's shown whatever the data's age.
                if let usage, let pace = ClaudeUsagePace.message(for: usage, now: now) {
                    Label(pace, systemImage: "exclamationmark.triangle.fill")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Tokens.Palette.warning)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
            }
            .frame(maxHeight: .infinity)
            .foregroundStyle(.white)
        }
    }

    private func color(for window: ClaudeUsage.Window) -> Color {
        Tokens.Palette.claude(usedPercentage: window.usedPercentage)
    }

    private func textColor(for window: ClaudeUsage.Window) -> Color {
        Tokens.Palette.claude(usedPercentage: window.usedPercentage)
    }

    /// "1h 8m", "42m", "3d 4h": short enough to read at a glance.
    static func countdown(to date: Date, from now: Date) -> String {
        let seconds = max(0, date.timeIntervalSince(now))
        let units: Set<Duration.UnitsFormatStyle.Unit> = seconds >= 86400 ? [.days, .hours] : [.hours, .minutes]
        return Duration.seconds(seconds).formatted(.units(allowed: units, width: .narrow, maximumUnitCount: 2))
    }
}

/// The 5-hour session as a ring. The white dot marks how much of the five
/// hours has passed: fill ahead of the dot means usage is outpacing time.
struct SessionRing: View {
    let window: ClaudeUsage.Window
    let now: Date
    let color: Color
    let textColor: Color

    private static let size: CGFloat = 92
    private static let lineWidth: CGFloat = 9

    var body: some View {
        let used = min(window.usedPercentage, 100) / 100
        let elapsed = window.elapsedFraction(at: now)
        let isNear = window.usedPercentage >= ClaudeUsageProvider.nearLimitThreshold
        ZStack {
            Circle().stroke(Tokens.Palette.track, lineWidth: Self.lineWidth)
            Circle()
                .trim(from: 0, to: used)
                .stroke(color, style: StrokeStyle(lineWidth: Self.lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            // "Now" marker, at the same angle as the elapsed share of 5 hours.
            Circle()
                .fill(.white)
                .frame(width: 5, height: 5)
                .offset(y: -(Self.size - Self.lineWidth) / 2)
                .rotationEffect(.degrees(360 * elapsed))
            VStack(spacing: 0) {
                Text("\(Int(window.usedPercentage.rounded()))%")
                    .font(.system(size: 22, weight: .semibold))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                Text(isNear ? "near limit" : "session")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(isNear ? textColor : Tokens.Palette.secondaryText)
            }
        }
        .frame(width: Self.size, height: Self.size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Current session")
        .accessibilityValue("\(Int(window.usedPercentage.rounded())) percent used\(isNear ? ", near the limit" : "")")
    }
}

/// The 7-day window: label and percentage, a slim bar with a "now" tick,
/// and the reset day.
struct WeekRow: View {
    let window: ClaudeUsage.Window
    let now: Date
    let color: Color
    let textColor: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("This week").font(.system(size: 12, weight: .medium))
                Spacer()
                Text("\(Int(window.usedPercentage.rounded()))%")
                    .font(.system(size: 12, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(textColor)
            }
            GeometryReader { proxy in
                let width = proxy.size.width
                ZStack(alignment: .leading) {
                    Capsule().fill(Tokens.Palette.track)
                    Capsule().fill(color)
                        .frame(width: width * min(window.usedPercentage, 100) / 100)
                    RoundedRectangle(cornerRadius: 1)
                        .fill(.white)
                        .frame(width: 2, height: 9)
                        .offset(x: max(0, width * window.elapsedFraction(at: now) - 1))
                }
            }
            .frame(height: 6)
            Text("Resets \(window.resetsAt.formatted(.dateTime.weekday(.abbreviated).hour().minute()))")
                .font(.system(size: 11))
                .foregroundStyle(Tokens.Palette.secondaryText)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("This week")
        .accessibilityValue("\(Int(window.usedPercentage.rounded())) percent used, resets \(window.resetsAt.formatted(.dateTime.weekday(.wide).hour().minute()))")
    }
}

struct MusicExpandedView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let info = model.nowPlaying.info {
            VStack(spacing: 8) {
                // Leading: artwork and titles. Trailing: source app and waveform.
                HStack(alignment: .top, spacing: 14) {
                    ArtworkView(image: model.nowPlaying.artwork,
                                size: Tokens.Island.artworkSize,
                                radius: Tokens.Island.artworkRadius)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(info.title)
                            .font(.system(size: 15, weight: .semibold))
                            .lineLimit(2)
                        Text(info.artist)
                            .font(.system(size: 13))
                            .foregroundStyle(Tokens.Palette.secondaryText)
                            .lineLimit(1)
                    }
                    .frame(height: Tokens.Island.artworkSize)
                    Spacer(minLength: 0)
                    HStack(spacing: 8) {
                        SourceAppIcon(bundleID: info.sourceBundleID)
                        Image(systemName: "waveform")
                            .font(.system(size: 18, weight: .medium))
                            .foregroundStyle(Tokens.Palette.music)
                            .symbolEffect(.variableColor.iterative, isActive: info.isPlaying)
                            .accessibilityHidden(true)
                    }
                    .padding(.top, 4)
                }
                // Bottom: progress, then controls.
                PlaybackProgressView(info: info)
                HStack(spacing: 18) {
                    controlButton("backward.fill", label: "Previous track") { model.nowPlaying.previous() }
                    controlButton(info.isPlaying ? "pause.fill" : "play.fill",
                                  label: info.isPlaying ? "Pause" : "Play") { model.nowPlaying.togglePlayPause() }
                    controlButton("forward.fill", label: "Next track") { model.nowPlaying.next() }
                }
                .frame(maxWidth: .infinity)
            }
            .foregroundStyle(.white)
        } else {
            EmptyExpandedView()
        }
    }

    private func controlButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 18)).frame(width: 44, height: 44)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// Elapsed time, a thin bar and remaining time. Ticks once a second from the
/// last reported position, and stops ticking while paused. Hidden for live
/// streams and sources that don't report a duration.
struct PlaybackProgressView: View {
    let info: NowPlayingInfo

    var body: some View {
        if info.position(at: .now) != nil {
            TimelineView(.animation(minimumInterval: 1, paused: !info.isPlaying)) { context in
                let duration = info.duration ?? 0
                let position = info.position(at: context.date) ?? 0
                HStack(spacing: 8) {
                    Text(Self.format(position))
                        .frame(minWidth: 34, alignment: .leading)
                    GeometryReader { proxy in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Tokens.Palette.track)
                            Capsule().fill(.white)
                                .frame(width: proxy.size.width * position / duration)
                        }
                    }
                    .frame(height: 4)
                    Text("-" + Self.format(duration - position))
                        .frame(minWidth: 34, alignment: .trailing)
                }
                .font(.system(size: 11, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(Tokens.Palette.secondaryText)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Playback position")
                .accessibilityValue("\(Self.format(position)) of \(Self.format(duration))")
            }
        }
    }

    static func format(_ seconds: TimeInterval) -> String {
        let duration = Duration.seconds(max(seconds, 0).rounded(.down))
        return duration.formatted(.time(pattern: seconds >= 3600 ? .hourMinuteSecond : .minuteSecond))
    }
}

/// The icon of the app that is playing, from macOS, so the island shows
/// whether the sound is YouTube, Music or Spotify. Web apps (like YouTube
/// installed from Chrome) have their own bundle ID and icon.
struct SourceAppIcon: View {
    let bundleID: String?

    var body: some View {
        if let bundleID, let app = AppIconCache.app(for: bundleID) {
            Image(nsImage: app.icon)
                .resizable()
                .frame(width: 18, height: 18)
                .accessibilityLabel("Playing in \(app.name)")
        }
    }
}

/// Looking up an app's icon touches the disk, so each one is fetched once.
@MainActor
enum AppIconCache {
    private static var cache: [String: (name: String, icon: NSImage)?] = [:]

    static func app(for bundleID: String) -> (name: String, icon: NSImage)? {
        if let cached = cache[bundleID] { return cached }
        var result: (name: String, icon: NSImage)?
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            let path = url.path(percentEncoded: false)
            result = (FileManager.default.displayName(atPath: path).replacingOccurrences(of: ".app", with: ""),
                      NSWorkspace.shared.icon(forFile: path))
        }
        cache[bundleID] = result
        return result
    }
}

/// Square artwork with continuous corners. Video thumbnails (16:9) are
/// cropped to fill the square. Without artwork it shows a music note on the
/// track colour, so the layout never jumps when art arrives.
struct ArtworkView: View {
    let image: CGImage?
    let size: CGFloat
    let radius: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        ZStack {
            shape.fill(Tokens.Palette.track)
            if let image {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .id(ObjectIdentifier(image))
                    .transition(.opacity)
            } else {
                Image(systemName: "music.note")
                    .font(.system(size: size * 0.4, weight: .medium))
                    .foregroundStyle(Tokens.Palette.secondaryText)
            }
        }
        .frame(width: size, height: size)
        .clipShape(shape)
        // A cross-fade is fine with Reduce Motion: nothing moves.
        .animation(.easeOut(duration: 0.2), value: image.map(ObjectIdentifier.init))
        .accessibilityHidden(true)
    }
}

// MARK: - Shared

/// Draws progress with Circle().trim(); there is no SF Symbol for this.
struct ProgressRing: View {
    let progress: Double
    let color: Color
    var size: CGFloat = 16
    /// Optional number inside the ring (minutes left, percent used), so two
    /// rings never look alike even when colours are hard to tell apart.
    var label: String?
    /// Text keeps full contrast even when the ring is dimmed.
    var labelColor: Color?

    var body: some View {
        let lineWidth = size >= 20 ? 2.2 : 2.4
        ZStack {
            Circle().stroke(color.opacity(0.28), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0, min(progress, 1)))
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            if let label {
                Text(label)
                    .font(.system(size: 9, weight: .bold))
                    .monospacedDigit()
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
                    .padding(3)
                    .foregroundStyle(labelColor ?? color)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
