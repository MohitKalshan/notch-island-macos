import Foundation
import Testing
@testable import NotchIsland

struct NotchGeometryTests {
    @Test func notchIsScreenWidthMinusSideAreas() {
        #expect(NotchGeometry.notchWidth(screenWidth: 1512, leftWidth: 662, rightWidth: 662) == 188)
    }

    @Test func notchWidthNeverNegative() {
        #expect(NotchGeometry.notchWidth(screenWidth: 100, leftWidth: 80, rightWidth: 80) == 0)
    }
}

struct OpenMeteoDecodingTests {
    @Test func decodesCurrentHourlyAndDaily() throws {
        let json = #"""
        {"utc_offset_seconds":19800,
         "current":{"time":"2026-12-19T12:00","interval":900,"temperature_2m":24.6,"weather_code":2},
         "hourly":{"time":["2026-12-19T12:00","2026-12-19T13:00"],"temperature_2m":[24.6,25.1],"weather_code":[2,1]},
         "daily":{"time":["2026-12-19"],"temperature_2m_max":[26.0],"temperature_2m_min":[12.4]}}
        """#
        let snapshot = try OpenMeteoClient.decode(Data(json.utf8), fetchedAt: Date())
        #expect(snapshot.temperature == 24.6)
        #expect(snapshot.code == 2)
        #expect(snapshot.hours.count == 2)
        #expect(snapshot.high == 26.0)
        #expect(snapshot.low == 12.4)
    }

    @Test func mapsWeatherCodesToSymbols() {
        #expect(WeatherCode.symbol(for: 0) == "sun.max.fill")
        #expect(WeatherCode.symbol(for: 63) == "cloud.rain.fill")
        #expect(WeatherCode.symbol(for: 999) == "cloud.fill")
    }
}
