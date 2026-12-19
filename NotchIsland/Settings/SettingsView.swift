import AppKit
import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var launchAtLogin = LoginItem.isEnabled

    var body: some View {
        @Bindable var model = model
        @Bindable var weather = model.weather

        Form {
            Section("Island") {
                Picker("Small island", selection: $model.compactStyle) {
                    ForEach(CompactStyle.allCases) { style in
                        Text(style.title).tag(style)
                    }
                }
                Text("Whatever you choose, the island shrinks to the notch while your pointer is in the menu bar, so it never covers app menus or menu bar icons.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Toggle("Open on hover", isOn: $model.openOnHover)
                Toggle("Hide in full screen", isOn: $model.hideInFullScreen)
                Toggle("Show music", isOn: $model.musicEnabled)
                Text("Music uses an unofficial macOS workaround and may stop working after a macOS update.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Startup") {
                Toggle("Launch at login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, enabled in
                        LoginItem.set(enabled)
                        launchAtLogin = LoginItem.isEnabled
                    }
            }

            Section("Weather") {
                LabeledContent("Location", value: locationStatus)
                if model.weather.location.isDenied {
                    Text("Location access is off, so weather uses the place below. You can turn it on in System Settings → Privacy & Security → Location Services.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Button("Open Location Services Settings") {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_LocationServices") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                }
                TextField("Fallback place name", text: $weather.placeName)
                TextField("Latitude", value: $weather.latitude, format: .number)
                TextField("Longitude", value: $weather.longitude, format: .number)
                Button("Refresh now") {
                    model.weather.location.requestUpdate()
                    Task { await model.weather.refresh() }
                }
            }

            Section("Claude usage") {
                LabeledContent("Claude Code", value: claudeStatus)
                switch model.claudeSetup.connection {
                case .notInstalled:
                    Text("Notch Island shows your plan's 5-hour and 7-day usage from Claude Code (Pro, Max and Ultra plans). Install Claude Code and run it once, then come back here.")
                        .font(.callout)
                case .notConnected:
                    Button("Connect") { model.claudeSetup.connect() }
                case .connected:
                    Text("Usage appears after Claude Code's next response.")
                        .font(.callout)
                    Button("Disconnect") { model.claudeSetup.disconnect() }
                case .otherStatusLine(let command):
                    Text("Claude Code already runs another status line (\(command)), and it can only run one.")
                        .font(.callout)
                    Button("Replace…") { model.claudeSetup.confirmReplace(existing: command) }
                case .unreadableSettings:
                    Text("~/.claude/settings.json isn't valid JSON, so Notch Island left it unchanged. Fix the file, then reopen Settings.")
                        .font(.callout)
                }
                if let error = model.claudeSetup.lastError {
                    Text(error).font(.caption).foregroundStyle(.red)
                }
                Text("Notch Island never reads your Claude login. It only stores the usage percentages and reset times that Claude Code shares with status lines.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 480)
        .onAppear { model.claudeSetup.refresh() }
    }

    private var claudeStatus: String {
        switch model.claudeSetup.connection {
        case .notInstalled: return "Not found"
        case .notConnected: return "Not connected"
        case .connected: return "Connected"
        case .otherStatusLine: return "Another status line is set"
        case .unreadableSettings: return "Settings file unreadable"
        }
    }

    private var locationStatus: String {
        let location = model.weather.location
        if location.isDenied { return "Off" }
        if !location.isAuthorized { return "Waiting for permission" }
        guard location.location != nil else { return "Finding your location…" }
        return location.cityName ?? "Current location"
    }
}
