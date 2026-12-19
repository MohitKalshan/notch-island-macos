import CoreLocation
import MapKit
import Observation
import OSLog

/// The Mac's current location, the way the Weather app gets it: Wi-Fi based,
/// city-level accuracy. macOS asks the user once; if they say no, weather
/// falls back to the place typed in Settings.
@MainActor
@Observable
final class LocationProvider: NSObject, CLLocationManagerDelegate {
    private(set) var authorization: CLAuthorizationStatus
    private(set) var location: CLLocation?
    /// City name for the current location, e.g. "New Delhi".
    private(set) var cityName: String?

    /// Called when the location first arrives or moves more than a kilometre.
    @ObservationIgnored var onSignificantChange: ((CLLocation) -> Void)?

    @ObservationIgnored private let manager = CLLocationManager()
    @ObservationIgnored private var geocodeTask: Task<Void, Never>?
    /// nonisolated: the delegate callbacks below aren't on the main actor,
    /// and Logger is Sendable, so any thread may use it.
    nonisolated private static let log = Logger(subsystem: "com.mohitkalshan.NotchIsland", category: "location")

    /// Weather only needs the city, and a kilometre of accuracy is cheaper
    /// and less revealing than a precise position.
    private static let movedEnough: CLLocationDistance = 1_000

    override init() {
        authorization = manager.authorizationStatus
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
    }

    /// macOS reports a granted request as .authorizedAlways; there is no
    /// separate "when in use" state on the Mac.
    var isAuthorized: Bool {
        authorization == .authorizedAlways
    }

    var isDenied: Bool {
        authorization == .denied || authorization == .restricted
    }

    /// Asks for permission the first time, then requests one location fix.
    func requestUpdate() {
        switch authorization {
        case .notDetermined:
            manager.requestWhenInUseAuthorization() // The answer arrives in the delegate.
        case _ where isAuthorized:
            manager.requestLocation()
        default:
            break
        }
    }

    // MARK: CLLocationManagerDelegate
    // The manager was created on the main thread, so it calls back there.

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        MainActor.assumeIsolated {
            authorization = status
            if isAuthorized { self.manager.requestLocation() }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let newest = locations.last else { return }
        MainActor.assumeIsolated { handle(newest) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: any Error) {
        Self.log.error("Location failed: \(String(describing: error), privacy: .public)")
    }

    private func handle(_ newLocation: CLLocation) {
        if let location, location.distance(from: newLocation) < Self.movedEnough { return }
        location = newLocation
        lookUpCityName(for: newLocation)
        onSignificantChange?(newLocation)
    }

    /// MapKit's reverse geocoder (macOS 26; replaces CLGeocoder).
    private func lookUpCityName(for location: CLLocation) {
        geocodeTask?.cancel()
        geocodeTask = Task { [weak self] in
            guard let request = MKReverseGeocodingRequest(location: location) else { return }
            let items = try? await request.mapItems
            guard let self, !Task.isCancelled else { return }
            self.cityName = items?.first?.addressRepresentations?.cityName
        }
    }
}
