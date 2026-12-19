import Foundation
import Observation

/// Claude plan usage as reported by Claude Code to status line scripts.
struct ClaudeUsage: Equatable, Sendable {
    struct Window: Equatable, Sendable {
        var usedPercentage: Double
        var resetsAt: Date
        /// 5 hours or 7 days. Claude Code only sends the reset time, so the
        /// start of the window is derived from it.
        var length: TimeInterval = ClaudeUsage.fiveHourLength

        var startsAt: Date { resetsAt.addingTimeInterval(-length) }

        /// How far through the window we are, 0...1.
        func elapsedFraction(at now: Date) -> Double {
            min(max(now.timeIntervalSince(startsAt) / length, 0), 1)
        }

        /// When usage reaches 100% if it keeps its average pace so far, or
        /// nil if that happens only after the reset. Needs 5% of the window
        /// to have passed, so one busy first minute doesn't cry wolf.
        func projectedRunOut(at now: Date) -> Date? {
            let elapsed = now.timeIntervalSince(startsAt)
            guard elapsed >= length * 0.05, usedPercentage > 0 else { return nil }
            guard usedPercentage < 100 else { return now }
            let runOut = startsAt.addingTimeInterval(elapsed * 100 / usedPercentage)
            return runOut < resetsAt ? runOut : nil
        }
    }

    static let fiveHourLength: TimeInterval = 5 * 3600
    static let sevenDayLength: TimeInterval = 7 * 24 * 3600

    var fiveHour: Window?
    var sevenDay: Window?
    var updatedAt: Date
}

/// Parses either the whole status line payload or just its `rate_limits`
/// object (what our script saves). Every field is optional.
enum ClaudeUsageParser {
    static func parse(_ data: Data, updatedAt: Date) -> ClaudeUsage? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        let limits = (root["rate_limits"] as? [String: Any]) ?? root

        func window(_ key: String, length: TimeInterval) -> ClaudeUsage.Window? {
            guard let object = limits[key] as? [String: Any],
                  let used = (object["used_percentage"] as? NSNumber)?.doubleValue,
                  let resets = (object["resets_at"] as? NSNumber)?.doubleValue else { return nil }
            return ClaudeUsage.Window(usedPercentage: used, resetsAt: Date(timeIntervalSince1970: resets), length: length)
        }

        let usage = ClaudeUsage(fiveHour: window("five_hour", length: ClaudeUsage.fiveHourLength),
                                sevenDay: window("seven_day", length: ClaudeUsage.sevenDayLength),
                                updatedAt: updatedAt)
        return (usage.fiveHour == nil && usage.sevenDay == nil) ? nil : usage
    }

    /// Like Claude Code, drop a window once its reset time has passed.
    static func droppingExpiredWindows(_ usage: ClaudeUsage, now: Date) -> ClaudeUsage? {
        var result = usage
        if let window = result.fiveHour, window.resetsAt <= now { result.fiveHour = nil }
        if let window = result.sevenDay, window.resetsAt <= now { result.sevenDay = nil }
        return (result.fiveHour == nil && result.sevenDay == nil) ? nil : result
    }
}

/// Polls the file our status line script writes. Never reads Claude login
/// tokens and never calls Anthropic endpoints.
@MainActor
@Observable
final class ClaudeUsageProvider {
    static let nearLimitThreshold: Double = 80

    private(set) var usage: ClaudeUsage?

    @ObservationIgnored private var poller: Timer?
    @ObservationIgnored private var lastModified: Date?

    static var directory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appending(path: "NotchIsland", directoryHint: .isDirectory)
    }
    static var usageFile: URL { directory.appending(path: "claude-usage.json") }
    static var scriptFile: URL { directory.appending(path: "claude-statusline.sh") }

    /// The number the small island and circle show: the session if one is
    /// running, otherwise the week. After a session resets, Claude Code
    /// drops it, and "0" would look like a finished timer.
    var headlinePercentage: Double? {
        (usage?.fiveHour ?? usage?.sevenDay)?.usedPercentage
    }

    /// Near the limit in either window.
    var isNearLimit: Bool {
        [usage?.fiveHour, usage?.sevenDay].contains { ($0?.usedPercentage ?? 0) >= Self.nearLimitThreshold }
    }

    /// Worth a place on the island: a session is running, or the week is
    /// near its limit. Otherwise there's nothing to act on at a glance.
    var isRelevant: Bool {
        usage?.fiveHour != nil || (usage?.sevenDay?.usedPercentage ?? 0) >= Self.nearLimitThreshold
    }

    var fiveHourText: String {
        guard let used = headlinePercentage else { return "—" }
        return "\(Int(used.rounded()))%"
    }

    /// "as of 1:23 PM": when Claude Code last reported. The numbers only
    /// update after a Claude Code response, and claude.ai or the desktop
    /// chat also use the same limits, so real usage can be higher.
    var asOfText: String {
        guard let usage else { return "Waiting for Claude Code" }
        let time = usage.updatedAt.formatted(date: .omitted, time: .shortened)
        return Calendar.current.isDateInToday(usage.updatedAt)
            ? "as of \(time)"
            : "as of \(usage.updatedAt.formatted(.dateTime.weekday(.abbreviated))) \(time)"
    }

    func startWatching() {
        reload()
        poller?.invalidate()
        poller = Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.reload() }
        }
    }

    func reload() {
        let url = Self.usageFile
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path(percentEncoded: false)),
              let modified = attributes[.modificationDate] as? Date else {
            usage = nil
            return
        }
        if modified != lastModified, let data = try? Data(contentsOf: url) {
            lastModified = modified
            usage = ClaudeUsageParser.parse(data, updatedAt: modified)
        }
        if let current = usage {
            usage = ClaudeUsageParser.droppingExpiredWindows(current, now: Date())
        }
    }

    /// Copies the bundled status line script to Application Support and makes it executable.
    func installStatusLineScript() throws {
        guard let bundled = Bundle.main.url(forResource: "claude-statusline", withExtension: "sh") else {
            throw CocoaError(.fileNoSuchFile)
        }
        let fileManager = FileManager.default
        try fileManager.createDirectory(at: Self.directory, withIntermediateDirectories: true)
        if fileManager.fileExists(atPath: Self.scriptFile.path(percentEncoded: false)) {
            try fileManager.removeItem(at: Self.scriptFile)
        }
        try fileManager.copyItem(at: bundled, to: Self.scriptFile)
        try fileManager.setAttributes([.posixPermissions: 0o755], ofItemAtPath: Self.scriptFile.path(percentEncoded: false))
    }
}

/// Plain-English pace warning, like claude.ai's "At this pace you'll run out
/// Monday evening, before Thursday's reset." Computed locally from the two
/// windows; nothing extra is fetched.
enum ClaudeUsagePace {
    static func message(for usage: ClaudeUsage, now: Date, calendar: Calendar = .current) -> String? {
        if let week = usage.sevenDay, let runOut = week.projectedRunOut(at: now) {
            return "At this pace, you'll run out \(when(runOut, now: now, calendar: calendar))"
        }
        if let session = usage.fiveHour, let runOut = session.projectedRunOut(at: now) {
            let minutes = max(1, Int(runOut.timeIntervalSince(now) / 60))
            return "At this pace, the session runs out in about \(minutes) min"
        }
        return nil
    }

    /// "this evening", "tomorrow morning", "Monday evening".
    static func when(_ date: Date, now: Date, calendar: Calendar) -> String {
        let hour = calendar.component(.hour, from: date)
        let part = hour < 12 ? "morning" : hour < 17 ? "afternoon" : hour < 21 ? "evening" : "night"
        if calendar.isDate(date, inSameDayAs: now) {
            return part == "night" ? "tonight" : "this \(part)"
        }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now), calendar.isDate(date, inSameDayAs: tomorrow) {
            return "tomorrow \(part)"
        }
        return "\(date.formatted(.dateTime.weekday(.wide))) \(part)"
    }
}
