import Testing
import CoreGraphics
@testable import NotchIsland

struct NowPlayingStreamParserTests {
    @Test func fullPayloadBuildsInfo() {
        var parser = NowPlayingStreamParser()
        let line = #"{"type":"data","diff":false,"payload":{"title":"Song","artist":"Band","playing":true,"bundleIdentifier":"com.google.Chrome"}}"#
        #expect(parser.apply(line: line))
        #expect(parser.info == NowPlayingInfo(title: "Song", artist: "Band", isPlaying: true, sourceBundleID: "com.google.Chrome"))
    }

    @Test func diffMergesAndNullRemovesKeys() {
        var parser = NowPlayingStreamParser()
        _ = parser.apply(line: #"{"type":"data","diff":false,"payload":{"title":"Song","artist":"Band","playing":true,"bundleIdentifier":"com.apple.Music"}}"#)
        _ = parser.apply(line: #"{"type":"data","diff":true,"payload":{"playing":false,"artist":null}}"#)
        #expect(parser.info?.title == "Song")
        #expect(parser.info?.isPlaying == false)
        #expect(parser.info?.artist == "")
    }

    @Test func emptyPayloadMeansNothingPlaying() {
        var parser = NowPlayingStreamParser()
        _ = parser.apply(line: #"{"type":"data","diff":false,"payload":{"title":"Song","playing":true,"bundleIdentifier":"x"}}"#)
        #expect(parser.apply(line: #"{"type":"data","diff":false,"payload":{}}"#))
        #expect(parser.info == nil)
    }

    @Test func ignoresLinesThatAreNotAdapterData() {
        var parser = NowPlayingStreamParser()
        #expect(!parser.apply(line: "not json"))
        #expect(!parser.apply(line: #"{"type":"error"}"#))
        #expect(parser.info == nil)
    }

    @Test func artworkGenerationChangesOnlyWithArtwork() {
        var parser = NowPlayingStreamParser()
        _ = parser.apply(line: #"{"type":"data","diff":false,"payload":{"title":"A","playing":true,"bundleIdentifier":"x","artworkData":"AAAA"}}"#)
        let afterTrack = parser.artworkGeneration
        #expect(afterTrack > 0)
        #expect(parser.artworkBase64 == "AAAA")

        // Pausing doesn't touch the artwork, so no new decode.
        _ = parser.apply(line: #"{"type":"data","diff":true,"payload":{"playing":false}}"#)
        #expect(parser.artworkGeneration == afterTrack)

        // Artwork removed in a diff.
        _ = parser.apply(line: #"{"type":"data","diff":true,"payload":{"artworkData":null}}"#)
        #expect(parser.artworkGeneration == afterTrack + 1)
        #expect(parser.artworkBase64 == nil)
    }

    @Test func decoderRejectsInvalidData() {
        #expect(ArtworkDecoder.decode(base64: "not base64!") == nil)
    }

    @Test func decoderDownscalesImages() throws {
        // A 1x1 PNG decodes and stays within the size limit.
        let png = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg=="
        let image = try #require(ArtworkDecoder.decode(base64: png, maxPixelSize: 64))
        #expect(image.width <= 64 && image.height <= 64)
    }

    @Test func parsesPlaybackPosition() throws {
        var parser = NowPlayingStreamParser()
        _ = parser.apply(line: #"{"type":"data","diff":false,"payload":{"title":"A","playing":true,"bundleIdentifier":"x","elapsedTime":60,"duration":180,"timestamp":"2026-12-19T07:00:00Z","playbackRate":1}}"#)
        let info = try #require(parser.info)
        let start = try #require(NowPlayingStreamParser.parseDate("2026-12-19T07:00:00Z"))
        #expect(info.position(at: start) == 60)
        #expect(info.position(at: start.addingTimeInterval(30)) == 90)
        // Never runs past the end.
        #expect(info.position(at: start.addingTimeInterval(1_000)) == 180)
    }

    @Test func pausedPositionDoesNotMove() throws {
        let info = NowPlayingInfo(title: "A", artist: "", isPlaying: false, sourceBundleID: nil,
                                  elapsed: 42, positionDate: .now, duration: 100)
        #expect(info.position(at: Date.now.addingTimeInterval(60)) == 42)
    }

    @Test func liveStreamHasNoPosition() {
        let info = NowPlayingInfo(title: "Live", artist: "", isPlaying: true, sourceBundleID: nil,
                                  elapsed: 10, positionDate: .now, duration: 0)
        #expect(info.position(at: .now) == nil)
    }
}
