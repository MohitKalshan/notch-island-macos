import Foundation
import IOKit.ps
import Observation

/// C callback for IOKit power source changes. Declared at file scope so it
/// carries no actor isolation; it hops to the main actor itself.
private let powerSourceChanged: IOPowerSourceCallbackType = { context in
    guard let context else { return }
    let provider = Unmanaged<PowerProvider>.fromOpaque(context).takeUnretainedValue()
    // IOKit delivers this on the run loop we added the source to: the main one.
    MainActor.assumeIsolated { provider.refresh() }
}

/// Battery level and charging state from IOKit power sources. Shows a brief
/// charging banner when the charger connects (never at launch).
@MainActor
@Observable
final class PowerProvider {
    private(set) var percent: Int?
    private(set) var isCharging = false
    private(set) var isOnACPower = false
    private(set) var showChargingBanner = false

    @ObservationIgnored private var runLoopSource: CFRunLoopSource?
    @ObservationIgnored private var bannerTask: Task<Void, Never>?
    @ObservationIgnored private var hasLoaded = false

    var percentText: String { percent.map { "\($0)%" } ?? "—" }

    init() {
        refresh()
        startObserving()
    }

    func refresh() {
        let wasOnACPower = isOnACPower
        guard let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(snapshot)?.takeRetainedValue() as? [CFTypeRef] else {
            return
        }
        for source in sources {
            guard let description = IOPSGetPowerSourceDescription(snapshot, source)?
                .takeUnretainedValue() as? [String: Any] else { continue }
            if let current = description[kIOPSCurrentCapacityKey] as? Int,
               let max = description[kIOPSMaxCapacityKey] as? Int, max > 0 {
                percent = current * 100 / max
            }
            isCharging = description[kIOPSIsChargingKey] as? Bool ?? false
            isOnACPower = (description[kIOPSPowerSourceStateKey] as? String) == kIOPSACPowerValue
        }
        if hasLoaded, isOnACPower, !wasOnACPower {
            flashChargingBanner()
        }
        hasLoaded = true
    }

    private func startObserving() {
        // The provider lives as long as the app (owned by AppModel), so an unretained pointer is safe.
        let context = Unmanaged.passUnretained(self).toOpaque()
        guard let source = IOPSNotificationCreateRunLoopSource(powerSourceChanged, context)?.takeRetainedValue() else { return }
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .defaultMode)
        runLoopSource = source
    }

    private func flashChargingBanner() {
        bannerTask?.cancel()
        showChargingBanner = true
        bannerTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            self?.showChargingBanner = false
        }
    }
}
