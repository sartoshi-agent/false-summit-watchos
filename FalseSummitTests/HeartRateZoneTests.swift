import Testing
@testable import FalseSummit

struct HeartRateZoneTests {
    @Test func noZoneWithoutReading() {
        #expect(HeartRateZone(bpm: 0) == nil)
    }

    @Test(arguments: [
        (60.0, HeartRateZone.zone1), (117, .zone1),
        (118, .zone2), (133, .zone2),
        (134, .zone3), (170, .zone3),
        (171, .zone4), (195, .zone4),
    ])
    func zoneBoundaries(bpm: Double, expected: HeartRateZone) {
        #expect(HeartRateZone(bpm: bpm) == expected)
    }

    @Test func onlyZoneTwoHasFireEmoji() {
        #expect(HeartRateZone.zone2.title == "Zone 2 🔥")
        #expect(HeartRateZone.zone3.title == "Zone 3")
    }
}

struct ElevationMilestoneTests {
    @Test func reachedCountFollowsHeights() {
        #expect(ElevationMilestone.reachedCount(meters: 0) == 0)
        #expect(ElevationMilestone.reachedCount(meters: 555 / 3.28084) == 1)
        #expect(ElevationMilestone.reachedCount(meters: 1_100 / 3.28084) == 2)
        #expect(ElevationMilestone.reachedCount(meters: 3_000 / 3.28084) == 3)
    }
}
