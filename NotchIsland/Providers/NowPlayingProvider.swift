import AppKit
import Foundation
import ImageIO
import Observation

struct NowPlayingInfo: Equatable, Sendable {
    var title: String
    var artist: String
    var isPlaying: Bool
    /// The app that is playing, e.g. com.apple.Music or com.google.Chrome.
    var sourceBundleID: String?
    /// Position in seconds at `positionDate`. Sources report it only when
    /// something changes (play, pause, seek), not every second.
    var elapsed: TimeInterval?
    var positionDate: Date?
    /// Nil or 0 for live streams, which then show no progress bar.
    var duration: TimeInterval?
    var playbackRate: Double = 1

    /// Where playback is at `date`: the last reported position plus the time
    /// played since, so the view can tick without asking the player again.
    func position(at date: Date) -> TimeInterval? {
        guard let elapsed, let duration, duration > 0 else { return nil }
        var position = elapsed
        if isPlaying, let positionDate {
            position += date.timeIntervalSince(positionDate) * (playbackRate > 0 ? playbackRate : 1)
        }
        return min(max(position, 0), duration)
    }
}

/// Now-playing source. macOS has no public API for system-wide now playing,
/// so each workaround is one implementation behind this protocol. Views only
/// ever see `info`, `artwork` and the three commands.
@MainActor
protocol NowPlayingProviding: AnyObject {
    var info: NowPlayingInfo? { get }
    /// Album art or video thumbnail, already decoded and downscaled.
    var artwork: CGImage? { get }
    func start()
    func stop()
    func togglePlayPause()
    func next()
    func previous()
}

enum NowPlayingProviders {
    /// The adapter sees every player, browser tabs included, but only the one
    /// app macOS picked as "Now Playing", and macOS can keep a paused browser
    /// tab there while Music plays. So Music and Spotify are also asked
    /// directly. Without the adapter (scripts/build-mediaremote-adapter.sh
    /// not run), AppleScript is the only source.
    @MainActor
    static func make() -> any NowPlayingProviding {
        let players = AppleScriptNowPlayingProvider()
        guard let adapter = MediaRemoteAdapterProvider() else { return players }
        return CombinedNowPlayingProvider(adapter: adapter, players: players)
    }
}

// MARK: - Combined

/// Smart detection across YouTube (any browser or web app), Music and Spotify.
///
/// - One source playing: show it.
/// - Two playing at once: show the one you started most recently.
/// - Nothing playing: keep showing the one that played last, so pausing
///   Music doesn't make the island jump back to an old YouTube video.
/// - The adapter and AppleScript both report Music when Music is macOS's
///   "Now Playing" app: prefer the adapter's copy, which has artwork for free.
@MainActor
@Observable
final class CombinedNowPlayingProvider: NowPlayingProviding {
    private let adapter: MediaRemoteAdapterProvider
    private let players: AppleScriptNowPlayingProvider

    /// When each source last went from not playing to playing.
    private var adapterStartedAt: Date?
    private var playersStartedAt: Date?
    @ObservationIgnored private var adapterWasPlaying = false
    @ObservationIgnored private var playersWasPlaying = false
    @ObservationIgnored private var isObserving = false

    init(adapter: MediaRemoteAdapterProvider, players: AppleScriptNowPlayingProvider) {
        self.adapter = adapter
        self.players = players
    }

    private var current: (any NowPlayingProviding)? {
        let adapterPlaying = adapter.info?.isPlaying == true
        let playersPlaying = players.info?.isPlaying == true

        if adapterPlaying, playersPlaying {
            if adapter.info?.sourceBundleID == players.info?.sourceBundleID { return adapter }
            return isNewer(playersStartedAt, than: adapterStartedAt) ? players : adapter
        }
        if adapterPlaying { return adapter }
        if playersPlaying { return players }

        // Nothing playing: the most recently played source that still has a track.
        let byRecency: [any NowPlayingProviding] = isNewer(playersStartedAt, than: adapterStartedAt)
            ? [players, adapter] : [adapter, players]
        return byRecency.first { $0.info != nil }
    }

    private func isNewer(_ lhs: Date?, than rhs: Date?) -> Bool {
        (lhs ?? .distantPast) > (rhs ?? .distantPast)
    }

    var info: NowPlayingInfo? { current?.info }
    var artwork: CGImage? { current?.artwork }

    func start() {
        adapter.start()
        players.start()
        if !isObserving {
            isObserving = true
            observePlayback()
        }
    }

    func stop() {
        adapter.stop()
        players.stop()
    }

    func togglePlayPause() { current?.togglePlayPause() }
    func next() { current?.next() }
    func previous() { current?.previous() }

    /// Records the moment each source starts playing. withObservationTracking
    /// fires once per change, so it re-arms itself after every change.
    private func observePlayback() {
        withObservationTracking {
            _ = adapter.info?.isPlaying
            _ = players.info?.isPlaying
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                self?.recordStarts()
                self?.observePlayback()
            }
        }
    }

    private func recordStarts() {
        let adapterPlaying = adapter.info?.isPlaying == true
        let playersPlaying = players.info?.isPlaying == true
        if adapterPlaying, !adapterWasPlaying { adapterStartedAt = .now }
        if playersPlaying, !playersWasPlaying { playersStartedAt = .now }
        adapterWasPlaying = adapterPlaying
        playersWasPlaying = playersPlaying
    }
}

// MARK: - mediaremote-adapter

/// Turns mediaremote-adapter `stream` lines into `NowPlayingInfo`.
///
/// Each line is `{"type":"data","diff":Bool,"payload":{…}}`. A full payload
/// replaces the state; a diff payload is merged into it, and a key sent as
/// `null` is removed. An empty payload means nothing is playing.
struct NowPlayingStreamParser {
    private var state: [String: Any] = [:]

    /// Goes up whenever the artwork may have changed, so the provider decodes
    /// it only then, not on every play/pause or position update.
    private(set) var artworkGeneration = 0

    /// Base64 image data, as the adapter sends it.
    var artworkBase64: String? { state["artworkData"] as? String }

    /// Returns false for lines that aren't adapter data (the state is unchanged).
    mutating func apply(line: String) -> Bool {
        guard let data = line.data(using: .utf8),
              let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              object["type"] as? String == "data"
        else { return false }

        let payload = object["payload"] as? [String: Any] ?? [:]
        if object["diff"] as? Bool == true {
            // A diff only carries artworkData when the artwork changed.
            if payload.keys.contains("artworkData") { artworkGeneration += 1 }
            for (key, value) in payload {
                if value is NSNull { state.removeValue(forKey: key) } else { state[key] = value }
            }
        } else {
            // A full payload means a new item: new artwork, or none.
            if state["artworkData"] != nil || payload["artworkData"] is String { artworkGeneration += 1 }
            state = payload.filter { !($0.value is NSNull) }
        }
        return true
    }

    var info: NowPlayingInfo? {
        guard let title = state["title"] as? String, !title.isEmpty else { return nil }
        return NowPlayingInfo(
            title: title,
            artist: state["artist"] as? String ?? "",
            isPlaying: state["playing"] as? Bool ?? false,
            sourceBundleID: state["bundleIdentifier"] as? String,
            elapsed: (state["elapsedTime"] as? NSNumber)?.doubleValue,
            positionDate: (state["timestamp"] as? String).flatMap(Self.parseDate),
            duration: (state["duration"] as? NSNumber)?.doubleValue,
            playbackRate: (state["playbackRate"] as? NSNumber)?.doubleValue ?? 1
        )
    }

    /// The adapter's timestamp is ISO 8601, e.g. "2026-12-19T07:19:36Z".
    static func parseDate(_ text: String) -> Date? {
        (try? Date(text, strategy: .iso8601))
            ?? (try? Date(text, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)))
    }
}

/// Turns artwork bytes into a small image. Pure and thread-safe, so it runs
/// off the main thread.
enum ArtworkDecoder {
    /// 256 px covers the 76 pt expanded artwork on a 2x display (152 px)
    /// with room to spare, while keeping memory small.
    static func decode(base64: String, maxPixelSize: Int = 256) -> CGImage? {
        guard let data = Data(base64Encoded: base64) else { return nil }
        return decode(data: data, maxPixelSize: maxPixelSize)
    }

    static func decode(data: Data, maxPixelSize: Int = 256) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}

/// Remembers the stream process ID on disk, so the next launch can stop it
/// when the app was killed without quitting (Xcode's Stop button, a crash,
/// Force Quit) and left the Perl process running.
///
/// It only stops a process that is still *our* adapter stream: process IDs
/// are reused, and other apps may bundle the same adapter.
enum AdapterStreamPIDFile {
    static var url: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appending(path: "NotchIsland/adapter-stream.pid")
    }

    static func save(_ pid: Int32) {
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? String(pid).write(to: url, atomically: true, encoding: .utf8)
    }

    static func clear() {
        try? FileManager.default.removeItem(at: url)
    }

    static func stopLeftover(script: URL) {
        guard let text = try? String(contentsOf: url, encoding: .utf8),
              let pid = Int32(text.trimmingCharacters(in: .whitespacesAndNewlines)), pid > 0
        else { return }
        defer { clear() }
        guard let command = commandLine(of: pid),
              command.contains(script.path(percentEncoded: false)),
              command.hasSuffix(" stream")
        else { return }
        kill(pid, SIGTERM)
    }

    private static func commandLine(of pid: Int32) -> String? {
        let ps = Process()
        ps.executableURL = URL(filePath: "/bin/ps")
        ps.arguments = ["-ww", "-o", "command=", "-p", String(pid)] // -ww: never cut the line
        let pipe = Pipe()
        ps.standardOutput = pipe
        ps.standardError = FileHandle.nullDevice
        do { try ps.run() } catch { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        ps.waitUntilExit()
        guard ps.terminationStatus == 0 else { return nil }
        return String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// Runs mediaremote-adapter (BSD 3-Clause, github.com/ungive/mediaremote-adapter)
/// with /usr/bin/perl, which macOS still lets use MediaRemote since 15.4.
/// The framework is embedded but not linked: the Perl script loads it.
@MainActor
@Observable
final class MediaRemoteAdapterProvider: NowPlayingProviding {
    private(set) var info: NowPlayingInfo?
    private(set) var artwork: CGImage?

    @ObservationIgnored private let script: URL
    @ObservationIgnored private let framework: URL
    @ObservationIgnored private var process: Process?
    @ObservationIgnored private var readTask: Task<Void, Never>?
    @ObservationIgnored private var parser = NowPlayingStreamParser()
    @ObservationIgnored private var wantsRunning = false
    @ObservationIgnored private var restarts = 0
    @ObservationIgnored private var handledArtworkGeneration = 0
    @ObservationIgnored private var artworkTask: Task<Void, Never>?

    /// MRCommand IDs from the adapter's src/private/MediaRemote.h.
    private enum Command: Int {
        case togglePlayPause = 2
        case nextTrack = 4
        case previousTrack = 5
    }

    /// Nil when the script or the framework is missing from the app bundle.
    init?(bundle: Bundle = .main) {
        guard let script = bundle.url(forResource: "mediaremote-adapter", withExtension: "pl"),
              let framework = bundle.privateFrameworksURL?.appending(path: "MediaRemoteAdapter.framework"),
              FileManager.default.fileExists(atPath: framework.path(percentEncoded: false))
        else { return nil }
        self.script = script
        self.framework = framework
    }

    func start() {
        wantsRunning = true
        AdapterStreamPIDFile.stopLeftover(script: script)
        launchStream()
    }

    func stop() {
        wantsRunning = false
        readTask?.cancel()
        readTask = nil
        process?.terminate()
        process = nil
        AdapterStreamPIDFile.clear()
        resetState()
    }

    private func resetState() {
        artworkTask?.cancel()
        artworkTask = nil
        parser = NowPlayingStreamParser()
        handledArtworkGeneration = 0
        info = nil
        artwork = nil
    }

    func togglePlayPause() {
        send(.togglePlayPause)
        info?.isPlaying.toggle() // Optimistic; the stream corrects it.
    }

    func next() { send(.nextTrack) }
    func previous() { send(.previousTrack) }

    private func launchStream() {
        guard process == nil else { return }
        let process = makeProcess(arguments: ["stream"])
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            return
        }
        self.process = process
        AdapterStreamPIDFile.save(process.processIdentifier)

        // Inherits the main actor: reading waits off the main thread, but
        // each line is handled on it.
        readTask = Task { [weak self] in
            do {
                for try await line in pipe.fileHandleForReading.bytes.lines {
                    guard let self else { return }
                    guard self.parser.apply(line: line) else { continue }
                    self.restarts = 0
                    let newInfo = self.parser.info
                    if newInfo != self.info { self.info = newInfo }
                    if self.parser.artworkGeneration != self.handledArtworkGeneration {
                        self.updateArtwork()
                    }
                }
            } catch {
                // The pipe closed; handled below.
            }
            self?.streamEnded()
        }
    }

    /// The Perl process exited. Retry a few times, then give up quietly:
    /// the island simply shows no music from the adapter.
    private func streamEnded() {
        process = nil
        AdapterStreamPIDFile.clear()
        resetState()
        guard wantsRunning, restarts < 3 else { return }
        restarts += 1
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(5))
            guard let self, self.wantsRunning else { return }
            self.launchStream()
        }
    }

    /// Decodes the latest artwork off the main thread. A newer update cancels
    /// an older decode, so a slow image can never overwrite a newer one.
    private func updateArtwork() {
        let generation = parser.artworkGeneration
        handledArtworkGeneration = generation
        artworkTask?.cancel()
        guard let base64 = parser.artworkBase64 else {
            artwork = nil
            return
        }
        artworkTask = Task { [weak self] in
            let image = await Task.detached(priority: .utility) {
                ArtworkDecoder.decode(base64: base64)
            }.value
            guard let self, !Task.isCancelled, self.handledArtworkGeneration == generation else { return }
            self.artwork = image
        }
    }

    private func send(_ command: Command) {
        let process = makeProcess(arguments: ["send", String(command.rawValue)])
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try? process.run()
    }

    private func makeProcess(arguments: [String]) -> Process {
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/perl")
        process.arguments = [script.path(percentEncoded: false), framework.path(percentEncoded: false)] + arguments
        return process
    }
}

// MARK: - Music and Spotify (AppleScript)

/// Polls Music and Spotify with AppleScript every 2 seconds. Public API, but
/// limited to apps with a scripting dictionary, and macOS asks the user once
/// per app ("Notch Island wants to control Music").
@MainActor
@Observable
final class AppleScriptNowPlayingProvider: NowPlayingProviding {
    private(set) var info: NowPlayingInfo?
    private(set) var artwork: CGImage?

    @ObservationIgnored private var pollTask: Task<Void, Never>?
    @ObservationIgnored private var activeBundleID: String?
    @ObservationIgnored private var artworkKey: String?
    @ObservationIgnored private var artworkTask: Task<Void, Never>?

    static let music = "com.apple.Music"
    static let spotify = "com.spotify.client"
    /// Both apps share the `player state` / `current track` terminology.
    static let players = [music, spotify]

    func start() {
        guard pollTask == nil else { return }
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                self?.poll()
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    func stop() {
        pollTask?.cancel()
        pollTask = nil
        update(nil)
    }

    func togglePlayPause() {
        run("playpause")
        info?.isPlaying.toggle()
    }

    func next() { run("next track") }
    func previous() { run("previous track") }

    private func poll() {
        // Only ask players that are already open: `tell application` would
        // launch a closed one.
        let running = Self.players.filter {
            !NSRunningApplication.runningApplications(withBundleIdentifier: $0).isEmpty
        }
        var paused: NowPlayingInfo?
        for bundleID in running {
            guard let track = read(bundleID) else { continue }
            if track.isPlaying {
                update(track)
                return
            }
            if paused == nil { paused = track }
        }
        update(paused)
    }

    private func update(_ track: NowPlayingInfo?) {
        activeBundleID = track?.sourceBundleID
        if track != info { info = track }
        loadArtworkIfTrackChanged(track)
    }

    private func read(_ bundleID: String) -> NowPlayingInfo? {
        let source = """
        tell application id "\(bundleID)"
            if player state is stopped then return ""
            return (name of current track) & tab & (artist of current track) & tab & (player state as text) & tab & (player position as text) & tab & (duration of current track as text)
        end tell
        """
        guard let text = execute(source)?.stringValue, !text.isEmpty else { return nil }
        let parts = text.components(separatedBy: "\t")
        guard parts.count == 5, !parts[0].isEmpty else { return nil }
        // AppleScript writes numbers with the user's decimal separator.
        func number(_ text: String) -> Double? { Double(text.replacingOccurrences(of: ",", with: ".")) }
        var duration = number(parts[4])
        if bundleID == Self.spotify { duration = duration.map { $0 / 1000 } } // Spotify reports milliseconds.
        return NowPlayingInfo(title: parts[0], artist: parts[1], isPlaying: parts[2] == "playing",
                              sourceBundleID: bundleID, elapsed: number(parts[3]),
                              positionDate: .now, duration: duration)
    }

    /// Fetches artwork once per track, not on every poll. Music hands over
    /// the image bytes; Spotify only gives an https URL to download.
    private func loadArtworkIfTrackChanged(_ track: NowPlayingInfo?) {
        let key = track.map { "\($0.sourceBundleID ?? "")\t\($0.title)\t\($0.artist)" }
        guard key != artworkKey else { return }
        artworkKey = key
        artworkTask?.cancel()
        artworkTask = nil
        artwork = nil
        guard let key, let bundleID = track?.sourceBundleID else { return }

        switch bundleID {
        case Self.music:
            guard let data = execute("tell application id \"\(Self.music)\" to get raw data of artwork 1 of current track")?.data,
                  !data.isEmpty
            else { return }
            artworkTask = Task { [weak self] in
                let image = await Task.detached(priority: .utility) { ArtworkDecoder.decode(data: data) }.value
                self?.setArtwork(image, for: key)
            }
        case Self.spotify:
            guard let text = execute("tell application id \"\(Self.spotify)\" to get artwork url of current track")?.stringValue,
                  let url = URL(string: text), url.scheme == "https"
            else { return }
            artworkTask = Task { [weak self] in
                guard let (data, _) = try? await URLSession.shared.data(from: url) else { return }
                let image = await Task.detached(priority: .utility) { ArtworkDecoder.decode(data: data) }.value
                self?.setArtwork(image, for: key)
            }
        default:
            return
        }
    }

    private func setArtwork(_ image: CGImage?, for key: String) {
        guard !Task.isCancelled, artworkKey == key else { return }
        artwork = image
    }

    private func run(_ command: String) {
        guard let bundleID = activeBundleID else { return }
        _ = execute("tell application id \"\(bundleID)\" to \(command)")
    }

    private func execute(_ source: String) -> NSAppleEventDescriptor? {
        var error: NSDictionary?
        return NSAppleScript(source: source)?.executeAndReturnError(&error)
    }
}
