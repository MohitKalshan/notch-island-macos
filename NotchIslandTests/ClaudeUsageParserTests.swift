import Foundation
import Testing
@testable import NotchIsland

struct ClaudeUsageParserTests {
    @Test func parsesFullStatusLinePayload() throws {
        let json = #"{"model":{"display_name":"Opus"},"rate_limits":{"five_hour":{"used_percentage":23.5,"resets_at":1738425600},"seven_day":{"used_percentage":41.2,"resets_at":1738857600}}}"#
        let usage = try #require(ClaudeUsageParser.parse(Data(json.utf8), updatedAt: Date()))
        #expect(usage.fiveHour?.usedPercentage == 23.5)
        #expect(usage.sevenDay?.resetsAt == Date(timeIntervalSince1970: 1738857600))
    }

    @Test func parsesRateLimitsObjectOnly() throws {
        // What our status line script saves.
        let json = #"{"five_hour":{"used_percentage":62,"resets_at":1738425600}}"#
        let usage = try #require(ClaudeUsageParser.parse(Data(json.utf8), updatedAt: Date()))
        #expect(usage.fiveHour?.usedPercentage == 62)
        #expect(usage.sevenDay == nil)
    }

    @Test func returnsNilWithoutAnyWindow() {
        #expect(ClaudeUsageParser.parse(Data("{}".utf8), updatedAt: Date()) == nil)
        #expect(ClaudeUsageParser.parse(Data("not json".utf8), updatedAt: Date()) == nil)
    }

    @Test func dropsWindowsPastTheirReset() throws {
        let now = Date(timeIntervalSince1970: 2_000)
        let usage = ClaudeUsage(
            fiveHour: .init(usedPercentage: 90, resetsAt: Date(timeIntervalSince1970: 1_000)),
            sevenDay: .init(usedPercentage: 40, resetsAt: Date(timeIntervalSince1970: 3_000)),
            updatedAt: now
        )
        let result = try #require(ClaudeUsageParser.droppingExpiredWindows(usage, now: now))
        #expect(result.fiveHour == nil)
        #expect(result.sevenDay?.usedPercentage == 40)
    }

    @Test func windowsKnowTheirLength() throws {
        let json = #"{"five_hour":{"used_percentage":10,"resets_at":1800000000},"seven_day":{"used_percentage":20,"resets_at":1800000000}}"#
        let usage = try #require(ClaudeUsageParser.parse(Data(json.utf8), updatedAt: .now))
        #expect(usage.fiveHour?.length == ClaudeUsage.fiveHourLength)
        #expect(usage.sevenDay?.length == ClaudeUsage.sevenDayLength)
    }

    @Test func projectsRunOutOnlyBeforeReset() {
        let reset = Date(timeIntervalSince1970: 1_800_000_000)
        let week = ClaudeUsage.Window(usedPercentage: 52, resetsAt: reset, length: ClaudeUsage.sevenDayLength)
        // Day 3 of 7 (2 days in) at 52%: on pace to run out before the reset.
        let twoDaysIn = week.startsAt.addingTimeInterval(2 * 86400)
        #expect(week.projectedRunOut(at: twoDaysIn) != nil)
        // Same 52% on day 6: lasts until the reset.
        let fiveDaysIn = week.startsAt.addingTimeInterval(5 * 86400)
        #expect(week.projectedRunOut(at: fiveDaysIn) == nil)
    }

    @Test func noProjectionTooEarlyInTheWindow() {
        let session = ClaudeUsage.Window(usedPercentage: 30, resetsAt: Date(timeIntervalSince1970: 1_800_000_000))
        let fiveMinutesIn = session.startsAt.addingTimeInterval(5 * 60) // under 5% of 5 hours
        #expect(session.projectedRunOut(at: fiveMinutesIn) == nil)
    }
}
