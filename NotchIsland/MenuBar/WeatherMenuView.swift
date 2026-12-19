import AppKit
import SwiftUI

/// Menu bar label: condition symbol + temperature.
struct WeatherMenuLabel: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Label(model.weather.menuBarTitle, systemImage: model.weather.menuBarSymbol)
            .labelStyle(.titleAndIcon)
            .monospacedDigit()
    }
}

/// Window-style menu: richer than a plain menu (current conditions and the
/// next hours), which Apple's menu bar guidance allows for complex content.
struct WeatherMenuView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            header
            if let hours = model.weather.snapshot?.hours, !hours.isEmpty {
                Divider()
                HourlyRow(hours: hours)
            }
            Divider()
            // One row of icon actions instead of four text rows. Each has a
            // tooltip with its name and shortcut, and a VoiceOver label.
            HStack(spacing: 2) {
                // Open-Meteo's free API asks for attribution (CC BY 4.0).
                Link("Open-Meteo.com", destination: URL(string: "https://open-meteo.com/")!)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .help("Weather data by Open-Meteo.com")
                Spacer()
                IconAction(symbol: "timer", title: "Start 5-minute timer", shortcut: "⌘T") {
                    model.timer.start(minutes: 5)
                }
                .keyboardShortcut("t")
                IconAction(symbol: "arrow.clockwise", title: "Refresh weather", shortcut: "⌘R",
                           isBusy: model.weather.isLoading) {
                    model.weather.location.requestUpdate()
                    Task { await model.weather.refresh() }
                }
                .keyboardShortcut("r")
                IconAction(symbol: "gearshape", title: "Settings", shortcut: "⌘,") {
                    NSApp.activate()
                    openSettings()
                }
                .keyboardShortcut(",")
                IconAction(symbol: "power", title: "Quit Notch Island", shortcut: "⌘Q") {
                    NSApp.terminate(nil)
                }
                .keyboardShortcut("q")
            }
            .padding(.leading, 10)
            .padding(.trailing, 2)
        }
        .padding(6)
        .frame(width: 292)
        .task {
            if model.weather.snapshot == nil { await model.weather.refresh() }
        }
    }

    @ViewBuilder private var header: some View {
        if let snapshot = model.weather.snapshot {
            HStack(spacing: 12) {
                Image(systemName: WeatherCode.symbol(for: snapshot.code))
                    .symbolRenderingMode(.multicolor)
                    .font(.system(size: 30))
                VStack(alignment: .leading, spacing: 1) {
                    Text("\(Int(snapshot.temperature.rounded()))°")
                        .font(.system(size: 26, weight: .semibold))
                        .monospacedDigit()
                    Text("\(WeatherCode.description(for: snapshot.code)) · \(model.weather.displayPlaceName)")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if let high = snapshot.high, let low = snapshot.low {
                    VStack(alignment: .trailing, spacing: 1) {
                        Text("H \(Int(high.rounded()))°")
                        Text("L \(Int(low.rounded()))°")
                    }
                    .font(.system(size: 12))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
        } else if let error = model.weather.lastError {
            Text(error).foregroundStyle(.secondary).padding(10)
        } else {
            ProgressView().controlSize(.small).padding(10)
        }
    }
}

private struct HourlyRow: View {
    let hours: [WeatherSnapshot.Hour]

    var body: some View {
        HStack(spacing: 4) {
            ForEach(Array(hours.prefix(5).enumerated()), id: \.element.id) { index, hour in
                VStack(spacing: 4) {
                    Text(index == 0 ? "Now" : hour.time.formatted(.dateTime.hour()))
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                    Image(systemName: WeatherCode.symbol(for: hour.code))
                        .symbolRenderingMode(.multicolor)
                    Text("\(Int(hour.temperature.rounded()))°")
                        .font(.system(size: 13, weight: .semibold))
                        .monospacedDigit()
                }
                .frame(maxWidth: .infinity)
            }
        }
        .padding(.vertical, 6)
    }
}

/// A full-width menu row with a hover highlight, like a native menu item.
/// A 28 pt icon button with a soft hover highlight, like Control Center's
/// small buttons. The tooltip spells out what it does and its shortcut.
private struct IconAction: View {
    let symbol: String
    let title: String
    let shortcut: String
    var isBusy = false
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .medium))
                .symbolEffect(.rotate, options: .repeat(.continuous), isActive: isBusy)
                .frame(width: 28, height: 28)
                .contentShape(RoundedRectangle(cornerRadius: 6))
                .background(RoundedRectangle(cornerRadius: 6).fill(isHovered ? Color.primary.opacity(0.1) : .clear))
        }
        .buttonStyle(.plain)
        .foregroundStyle(isHovered ? .primary : .secondary)
        .onHover { isHovered = $0 }
        .help("\(title)  \(shortcut)")
        .accessibilityLabel(title)
    }
}
