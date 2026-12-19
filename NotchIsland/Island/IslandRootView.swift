import SwiftUI

/// The island, drawn at the top centre of the transparent canvas.
struct IslandRootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let size = model.islandSize
        let shoulder = Tokens.Island.shoulder
        let shape = IslandShape(bottomRadius: model.islandCornerRadius, shoulderRadius: shoulder)

        ZStack(alignment: .top) {
            shape.fill(Tokens.Palette.island)

            IslandContentView(activity: model.displayedActivity, mode: model.mode)
                .frame(width: size.width, height: size.height)
                .transition(.blurReplace)
                .id(ContentID(activity: model.displayedActivity, expanded: model.mode == .expanded))
        }
        .frame(width: size.width + 2 * shoulder, height: size.height)
        .clipShape(shape)
        .contentShape(shape)
        .onHover { model.hoverChanged($0) }
        .onTapGesture { model.toggleExpanded() }
        // Added after the island's hover and tap, so circles handle their own clicks.
        .overlay(alignment: .topLeading) {
            DetachedActivitiesView()
                .offset(x: size.width + 2 * shoulder + Tokens.Island.bubbleGap,
                        y: (model.geometry.notchSize.height - Tokens.Island.bubbleSize) / 2)
        }
        .animation(reduceMotion ? Tokens.Motion.reducedMotion : Tokens.Motion.island, value: model.detachedActivities)
        .animation(reduceMotion ? Tokens.Motion.reducedMotion : Tokens.Motion.island, value: size)
        .animation(reduceMotion ? Tokens.Motion.reducedMotion : Tokens.Motion.island, value: model.islandCornerRadius)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Notch Island")
    }

    /// Changing this identity triggers the blur transition between contents.
    private struct ContentID: Hashable {
        var activity: ActivityKind?
        var expanded: Bool
    }
}

/// Small black circles to the right of the compact island, one per extra
/// activity. Clicking one opens the island on that activity.
struct DetachedActivitiesView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: Tokens.Island.bubbleGap) {
            ForEach(model.detachedActivities) { activity in
                ActivityBubble(activity: activity)
                    .transition(.opacity.combined(with: .scale(scale: 0.6)))
            }
        }
        .fixedSize()
    }
}

struct ActivityBubble: View {
    @Environment(AppModel.self) private var model
    let activity: ActivityKind

    var body: some View {
        Button {
            model.expand(to: activity)
        } label: {
            ZStack {
                Circle().fill(Tokens.Palette.island)
                content.font(.system(size: 12, weight: .semibold))
            }
            .frame(width: Tokens.Island.bubbleSize, height: Tokens.Island.bubbleSize)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Show \(activity.title)")
    }

    @ViewBuilder private var content: some View {
        switch activity {
        case .timer:
            // Minutes left, rounded up: "1" until the last second.
            ProgressRing(progress: model.timer.progress, color: Tokens.Palette.timer, size: 22,
                         label: "\(Int((model.timer.remaining / 60).rounded(.up)))")
        case .claudeUsage:
            let used = model.claude.headlinePercentage ?? 0
            ProgressRing(progress: used / 100,
                         color: Tokens.Palette.claude(usedPercentage: used),
                         size: 22, label: "\(Int(used.rounded()))")
        case .music:
            if let artwork = model.nowPlaying.artwork {
                ArtworkView(image: artwork, size: 20, radius: 10)
            } else {
                Image(systemName: "waveform").foregroundStyle(Tokens.Palette.music)
            }
        case .charging:
            Image(systemName: "bolt.fill").foregroundStyle(Tokens.Palette.charging)
        }
    }
}
