import AppKit
import Foundation
import Observation
import OSLog

/// Where Notch Island stands with Claude Code's status line.
enum ClaudeCodeConnection: Equatable, Sendable {
    /// No ~/.claude folder: Claude Code has never run on this Mac.
    case notInstalled
    case notConnected
    case connected
    /// Another status line is set; only one can run, so we never replace it silently.
    case otherStatusLine(command: String)
    /// settings.json exists but isn't valid JSON; we leave it untouched.
    case unreadableSettings
}

/// Pure edits to Claude Code's settings.json, kept separate so they can be
/// tested without touching the real file. Every other key is preserved.
enum ClaudeSettingsEditor {
    enum EditError: Error { case notAJSONObject }

    static func connection(of data: Data?, command: String) -> ClaudeCodeConnection {
        guard let data, !data.isEmpty else { return .notConnected }
        guard let root = try? object(from: data) else { return .unreadableSettings }
        guard let statusLine = root["statusLine"] as? [String: Any] else { return .notConnected }
        let existing = statusLine["command"] as? String ?? ""
        return existing == command ? .connected : .otherStatusLine(command: existing)
    }

    static func connecting(_ data: Data?, command: String) throws -> Data {
        var root = try data.flatMap { $0.isEmpty ? nil : try object(from: $0) } ?? [:]
        root["statusLine"] = ["type": "command", "command": command]
        return try serialize(root)
    }

    /// Removes the status line only if it is ours.
    static func disconnecting(_ data: Data, command: String) throws -> Data {
        var root = try object(from: data)
        if (root["statusLine"] as? [String: Any])?["command"] as? String == command {
            root.removeValue(forKey: "statusLine")
        }
        return try serialize(root)
    }

    private static func object(from data: Data) throws -> [String: Any] {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw EditError.notAJSONObject
        }
        return root
    }

    private static func serialize(_ root: [String: Any]) throws -> Data {
        // Sorted keys keep the file stable between edits.
        try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
    }
}

/// Connects Claude Code to Notch Island after the user allows it: installs
/// the status line script and points ~/.claude/settings.json at it.
/// See https://code.claude.com/docs/en/statusline
@MainActor
@Observable
final class ClaudeCodeSetup {
    private(set) var connection: ClaudeCodeConnection = .notInstalled
    private(set) var lastError: String?

    @ObservationIgnored private let provider: ClaudeUsageProvider
    private static let log = Logger(subsystem: "com.mohitkalshan.NotchIsland", category: "claude")

    init(provider: ClaudeUsageProvider) {
        self.provider = provider
    }

    static var claudeDirectory: URL {
        FileManager.default.homeDirectoryForCurrentUser.appending(path: ".claude", directoryHint: .isDirectory)
    }
    static var settingsFile: URL { claudeDirectory.appending(path: "settings.json") }
    static var backupFile: URL { claudeDirectory.appending(path: "settings.json.notch-island-backup") }

    /// The script path has spaces ("Application Support"), so it is quoted.
    static var command: String {
        "\"\(ClaudeUsageProvider.scriptFile.path(percentEncoded: false))\""
    }

    func refresh() {
        guard FileManager.default.fileExists(atPath: Self.claudeDirectory.path(percentEncoded: false)) else {
            connection = .notInstalled
            return
        }
        connection = ClaudeSettingsEditor.connection(of: try? Data(contentsOf: Self.settingsFile), command: Self.command)
    }

    /// At launch: keep an installed script up to date, or ask once to connect.
    func launchCheck() {
        refresh()
        switch connection {
        case .connected:
            try? provider.installStatusLineScript() // Picks up script changes after an app update.
        case .notConnected where !UserDefaults.standard.bool(forKey: Keys.offered):
            UserDefaults.standard.set(true, forKey: Keys.offered)
            askToConnect()
        default:
            break
        }
    }

    func connect() {
        do {
            try provider.installStatusLineScript()
            let current = try? Data(contentsOf: Self.settingsFile)
            if let current {
                // One backup of the user's file before every change we make.
                try current.write(to: Self.backupFile, options: .atomic)
            }
            let updated = try ClaudeSettingsEditor.connecting(current, command: Self.command)
            try updated.write(to: Self.settingsFile, options: .atomic)
            lastError = nil
        } catch {
            Self.log.error("Connecting Claude Code failed: \(String(describing: error), privacy: .public)")
            lastError = "Couldn't update Claude Code's settings. Nothing was changed."
        }
        refresh()
    }

    func disconnect() {
        do {
            let current = try Data(contentsOf: Self.settingsFile)
            try current.write(to: Self.backupFile, options: .atomic)
            try ClaudeSettingsEditor.disconnecting(current, command: Self.command).write(to: Self.settingsFile, options: .atomic)
            lastError = nil
        } catch {
            Self.log.error("Disconnecting Claude Code failed: \(String(describing: error), privacy: .public)")
            lastError = "Couldn't update Claude Code's settings."
        }
        refresh()
    }

    /// Replacing someone's own status line always needs a second, explicit yes.
    func confirmReplace(existing: String) {
        let alert = NSAlert()
        alert.messageText = "Replace your Claude Code status line?"
        alert.informativeText = "Claude Code runs one status line at a time. Yours (\(existing)) will be replaced by Notch Island's. A backup of your settings is saved as settings.json.notch-island-backup in ~/.claude."
        alert.addButton(withTitle: "Replace")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate()
        if alert.runModal() == .alertFirstButtonReturn { connect() }
    }

    private func askToConnect() {
        let alert = NSAlert()
        alert.messageText = "Show your Claude usage in the notch?"
        alert.informativeText = """
        Notch Island found Claude Code on this Mac. If you allow it, Notch Island adds a status line script to Claude Code's settings. The script saves only your plan's usage percentages and reset times.

        Notch Island never reads your Claude login. You can turn this off in Settings.
        """
        alert.addButton(withTitle: "Allow")
        alert.addButton(withTitle: "Not Now")
        NSApp.activate()
        if alert.runModal() == .alertFirstButtonReturn { connect() }
    }

    private enum Keys {
        static let offered = "claude.connectOffered"
    }
}
