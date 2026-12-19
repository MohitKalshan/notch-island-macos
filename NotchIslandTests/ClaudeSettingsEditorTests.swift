import Foundation
import Testing
@testable import NotchIsland

struct ClaudeSettingsEditorTests {
    let command = "\"/Users/me/Library/Application Support/NotchIsland/claude-statusline.sh\""

    private func json(_ data: Data) throws -> [String: Any] {
        try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    @Test func connectingCreatesSettingsWhenMissing() throws {
        let data = try ClaudeSettingsEditor.connecting(nil, command: command)
        let statusLine = try #require(try json(data)["statusLine"] as? [String: Any])
        #expect(statusLine["type"] as? String == "command")
        #expect(statusLine["command"] as? String == command)
        #expect(ClaudeSettingsEditor.connection(of: data, command: command) == .connected)
    }

    @Test func connectingKeepsOtherSettings() throws {
        let original = Data(#"{"model":"opus","permissions":{"allow":["Bash(git:*)"]}}"#.utf8)
        let root = try json(try ClaudeSettingsEditor.connecting(original, command: command))
        #expect(root["model"] as? String == "opus")
        #expect((root["permissions"] as? [String: Any])?["allow"] as? [String] == ["Bash(git:*)"])
    }

    @Test func detectsSomeoneElsesStatusLine() {
        let data = Data(#"{"statusLine":{"type":"command","command":"~/my-line.sh"}}"#.utf8)
        #expect(ClaudeSettingsEditor.connection(of: data, command: command) == .otherStatusLine(command: "~/my-line.sh"))
    }

    @Test func disconnectingRemovesOnlyOurStatusLine() throws {
        let ours = try ClaudeSettingsEditor.connecting(Data(#"{"model":"opus"}"#.utf8), command: command)
        let root = try json(try ClaudeSettingsEditor.disconnecting(ours, command: command))
        #expect(root["statusLine"] == nil)
        #expect(root["model"] as? String == "opus")

        let theirs = Data(#"{"statusLine":{"type":"command","command":"~/my-line.sh"}}"#.utf8)
        let kept = try json(try ClaudeSettingsEditor.disconnecting(theirs, command: command))
        #expect(kept["statusLine"] != nil)
    }

    @Test func invalidJSONIsReportedAndNeverOverwritten() {
        let broken = Data("{ not json".utf8)
        #expect(ClaudeSettingsEditor.connection(of: broken, command: command) == .unreadableSettings)
        #expect(throws: (any Error).self) { try ClaudeSettingsEditor.connecting(broken, command: command) }
    }
}
