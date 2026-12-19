import Foundation
import Observation

/// A countdown timer. The end date is the truth, so it stays accurate across
/// sleep and wake; the ticker only refreshes the displayed value.
@MainActor
@Observable
final class TimerProvider {
    private(set) var endDate: Date?
    private(set) var duration: TimeInterval = 300
    private(set) var remaining: TimeInterval = 0

    @ObservationIgnored private var ticker: Timer?

    var isRunning: Bool { endDate != nil }
    var progress: Double { duration > 0 ? remaining / duration : 0 }

    var remainingText: String {
        let total = Int(remaining.rounded(.up))
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    func start(minutes: Double = 5) {
        duration = minutes * 60
        endDate = Date().addingTimeInterval(duration)
        remaining = duration
        ticker?.invalidate()
        ticker = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
    }

    func cancel() {
        ticker?.invalidate()
        ticker = nil
        endDate = nil
        remaining = 0
    }

    private func tick() {
        guard let endDate else { return }
        remaining = max(0, endDate.timeIntervalSinceNow)
        if remaining == 0 { cancel() }
    }
}
