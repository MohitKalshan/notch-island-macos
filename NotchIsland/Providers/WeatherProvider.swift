import Foundation
import Observation
import OSLog

struct WeatherSnapshot: Equatable, Sendable {
    struct Hour: Equatable, Sendable, Identifiable {
        var time: Date
        var temperature: Double
        var code: Int
        var id: Date { time }
    }

    var temperature: Double
    var code: Int
    var high: Double?
    var low: Double?
    var hours: [Hour]
    var fetchedAt: Date
}

/// Weather from Open-Meteo (https://open-meteo.com/en/docs). No API key.
/// Uses the Mac's current location; the place typed in Settings is only the
/// fallback when location access is off or hasn't answered yet.
@MainActor
@Observable
final class WeatherProvider {
    var placeName: String { didSet { save() } }
    var latitude: Double { didSet { save() } }
    var longitude: Double { didSet { save() } }

    let location = LocationProvider()

    private(set) var snapshot: WeatherSnapshot?
    private(set) var lastError: String?
    private(set) var isLoading = false

    init() {
        let defaults = UserDefaults.standard
        placeName = defaults.string(forKey: Keys.place) ?? "New Delhi"
        latitude = defaults.object(forKey: Keys.latitude) as? Double ?? 28.6139
        longitude = defaults.object(forKey: Keys.longitude) as? Double ?? 77.2090
    }

    /// The place the weather is for: the current city, or the typed fallback.
    var displayPlaceName: String {
        guard location.location != nil else { return placeName }
        return location.cityName ?? "Current location"
    }

    @ObservationIgnored private var refreshLoop: Task<Void, Never>?

    /// Starts location updates and refreshes every 30 minutes, which also
    /// picks up a new city after travelling.
    func start() {
        location.onSignificantChange = { [weak self] _ in
            Task { await self?.refresh() }
        }
        guard refreshLoop == nil else { return }
        refreshLoop = Task { [weak self] in
            while !Task.isCancelled {
                self?.location.requestUpdate()
                await self?.refresh()
                try? await Task.sleep(for: .seconds(30 * 60))
            }
        }
    }

    var menuBarTitle: String {
        snapshot.map { "\(Int($0.temperature.rounded()))°" } ?? "—°"
    }

    var menuBarSymbol: String {
        snapshot.map { WeatherCode.symbol(for: $0.code) } ?? "cloud"
    }

    func refresh() async {
        isLoading = true
        defer { isLoading = false }
        do {
            let coordinate = location.location?.coordinate
            snapshot = try await OpenMeteoClient.fetch(latitude: coordinate?.latitude ?? latitude,
                                                       longitude: coordinate?.longitude ?? longitude)
            lastError = nil
        } catch {
            // Users see a short message; the real error goes to the log
            // (Xcode console, or Console.app filtered by "weather").
            Self.log.error("Weather refresh failed: \(String(describing: error), privacy: .public)")
            lastError = "Couldn't update weather"
        }
    }

    private func save() {
        let defaults = UserDefaults.standard
        defaults.set(placeName, forKey: Keys.place)
        defaults.set(latitude, forKey: Keys.latitude)
        defaults.set(longitude, forKey: Keys.longitude)
    }

    private static let log = Logger(subsystem: "com.mohitkalshan.NotchIsland", category: "weather")

    private enum Keys {
        static let place = "weather.place"
        static let latitude = "weather.latitude"
        static let longitude = "weather.longitude"
    }
}

enum OpenMeteoClient {
    /// Keys are spelled out. `.convertFromSnakeCase` would turn
    /// "temperature_2m" into "temperature2M" (it capitalizes "2m"), which
    /// matches no property, so every decode failed.
    struct Response: Decodable {
        struct Current: Decodable {
            let temperature2m: Double
            let weatherCode: Int

            enum CodingKeys: String, CodingKey {
                case temperature2m = "temperature_2m"
                case weatherCode = "weather_code"
            }
        }
        struct Hourly: Decodable {
            let time: [String]
            let temperature2m: [Double]
            let weatherCode: [Int]

            enum CodingKeys: String, CodingKey {
                case time
                case temperature2m = "temperature_2m"
                case weatherCode = "weather_code"
            }
        }
        struct Daily: Decodable {
            let temperature2mMax: [Double]
            let temperature2mMin: [Double]

            enum CodingKeys: String, CodingKey {
                case temperature2mMax = "temperature_2m_max"
                case temperature2mMin = "temperature_2m_min"
            }
        }
        let utcOffsetSeconds: Int
        let current: Current
        let hourly: Hourly
        let daily: Daily

        enum CodingKeys: String, CodingKey {
            case utcOffsetSeconds = "utc_offset_seconds"
            case current, hourly, daily
        }
    }

    static func url(latitude: Double, longitude: Double) -> URL? {
        var components = URLComponents(string: "https://api.open-meteo.com/v1/forecast")
        components?.queryItems = [
            URLQueryItem(name: "latitude", value: String(latitude)),
            URLQueryItem(name: "longitude", value: String(longitude)),
            URLQueryItem(name: "current", value: "temperature_2m,weather_code"),
            URLQueryItem(name: "hourly", value: "temperature_2m,weather_code"),
            URLQueryItem(name: "daily", value: "temperature_2m_max,temperature_2m_min"),
            URLQueryItem(name: "timezone", value: "auto"),
            URLQueryItem(name: "forecast_hours", value: "5"),
            URLQueryItem(name: "forecast_days", value: "1"),
        ]
        return components?.url
    }

    static func fetch(latitude: Double, longitude: Double) async throws -> WeatherSnapshot {
        guard let url = url(latitude: latitude, longitude: longitude) else { throw URLError(.badURL) }
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return try decode(data, fetchedAt: Date())
    }

    static func decode(_ data: Data, fetchedAt: Date) throws -> WeatherSnapshot {
        let response = try JSONDecoder().decode(Response.self, from: data)

        // Hourly times are local to the place ("2026-12-19T13:00"), no offset.
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm"
        formatter.timeZone = TimeZone(secondsFromGMT: response.utcOffsetSeconds)

        let count = min(response.hourly.time.count, response.hourly.temperature2m.count, response.hourly.weatherCode.count)
        let hours: [WeatherSnapshot.Hour] = (0..<count).compactMap { index in
            guard let time = formatter.date(from: response.hourly.time[index]) else { return nil }
            return WeatherSnapshot.Hour(time: time,
                                        temperature: response.hourly.temperature2m[index],
                                        code: response.hourly.weatherCode[index])
        }

        return WeatherSnapshot(
            temperature: response.current.temperature2m,
            code: response.current.weatherCode,
            high: response.daily.temperature2mMax.first,
            low: response.daily.temperature2mMin.first,
            hours: hours,
            fetchedAt: fetchedAt
        )
    }
}

/// WMO weather codes (as listed in Open-Meteo's docs) mapped to SF Symbols.
enum WeatherCode {
    static func symbol(for code: Int) -> String {
        switch code {
        case 0: return "sun.max.fill"
        case 1, 2: return "cloud.sun.fill"
        case 3: return "cloud.fill"
        case 45, 48: return "cloud.fog.fill"
        case 51...57: return "cloud.drizzle.fill"
        case 61...67, 80...82: return "cloud.rain.fill"
        case 71...77, 85, 86: return "cloud.snow.fill"
        case 95...99: return "cloud.bolt.rain.fill"
        default: return "cloud.fill"
        }
    }

    static func description(for code: Int) -> String {
        switch code {
        case 0: return "Clear"
        case 1: return "Mostly clear"
        case 2: return "Partly cloudy"
        case 3: return "Cloudy"
        case 45, 48: return "Fog"
        case 51...57: return "Drizzle"
        case 61...67, 80...82: return "Rain"
        case 71...77, 85, 86: return "Snow"
        case 95...99: return "Thunderstorm"
        default: return "—"
        }
    }
}
