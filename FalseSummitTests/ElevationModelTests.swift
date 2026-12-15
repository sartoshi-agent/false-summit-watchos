import Foundation
import Testing
@testable import FalseSummit

struct ElevationModelTests {
    @Test func flatTreadmillGainsNothing() {
        #expect(ElevationModel.treadmillGain(distanceMeters: 5_000, gradePercent: 0) == 0)
    }

    @Test func tenPercentGradeOverOneKilometer() {
        let gain = ElevationModel.treadmillGain(distanceMeters: 1_000, gradePercent: 10)
        #expect(abs(gain - 99.504) < 0.01)
    }

    @Test func stepperRatesAtLevelBounds() {
        #expect(ElevationModel.stepsPerMinute(level: 1) == 24)
        #expect(ElevationModel.stepsPerMinute(level: 25) == 162)
        // Out-of-range levels are clamped.
        #expect(ElevationModel.stepsPerMinute(level: 30) == 162)
    }

    @Test func stepperGainForOneMinuteAtLevelOne() {
        let gain = ElevationModel.stepperGain(level: 1, duration: 60)
        #expect(abs(gain - 24 * ElevationModel.stepHeightMeters) < 0.0001)
    }

    @Test func treadmillSettingChangeOnlyAffectsLaterDistance() {
        var accumulator = ElevationAccumulator(kind: .inclineTreadmill)
        accumulator.update(setting: 0, distanceMeters: 500, activeTime: 300)
        #expect(accumulator.totalMeters == 0)
        accumulator.update(setting: 10, distanceMeters: 1_500, activeTime: 900)
        let expected = ElevationModel.treadmillGain(distanceMeters: 1_000, gradePercent: 10)
        #expect(abs(accumulator.totalMeters - expected) < 0.0001)
    }

    @Test func stepperSettingChangeOnlyAffectsLaterTime() {
        var accumulator = ElevationAccumulator(kind: .stairStepper)
        accumulator.update(setting: 1, distanceMeters: 0, activeTime: 60)
        accumulator.update(setting: 25, distanceMeters: 0, activeTime: 120)
        let expected = ElevationModel.stepperGain(level: 1, duration: 60) + ElevationModel.stepperGain(level: 25, duration: 60)
        #expect(abs(accumulator.totalMeters - expected) < 0.0001)
    }

    @Test func pausedTimeAddsNothing() {
        var accumulator = ElevationAccumulator(kind: .stairStepper)
        accumulator.update(setting: 10, distanceMeters: 0, activeTime: 60)
        let beforePause = accumulator.totalMeters
        // While paused the active time doesn't advance.
        accumulator.update(setting: 10, distanceMeters: 0, activeTime: 60)
        #expect(accumulator.totalMeters == beforePause)
    }

    @Test func distanceReportedWhilePausedIsNotCredited() {
        var accumulator = ElevationAccumulator(kind: .inclineTreadmill)
        accumulator.update(setting: 10, distanceMeters: 100, activeTime: 60)
        let beforePause = accumulator.totalMeters
        accumulator.update(setting: 10, distanceMeters: 150, activeTime: 60, isActive: false)
        #expect(accumulator.totalMeters == beforePause)
        // After resuming, only distance walked since the pause counts.
        accumulator.update(setting: 10, distanceMeters: 250, activeTime: 120)
        let expected = beforePause + ElevationModel.treadmillGain(distanceMeters: 100, gradePercent: 10)
        #expect(abs(accumulator.totalMeters - expected) < 0.0001)
    }

    @Test(arguments: [(-1.0, 0.0), (6.3, 6.5), (6.2, 6.0), (99.0, 15.0)])
    func inclineSnapsToHalfPercent(raw: Double, expected: Double) {
        #expect(WorkoutKind.inclineTreadmill.snappedSetting(raw) == expected)
    }

    @Test(arguments: [(0.0, 1.0), (12.4, 12.0), (30.0, 25.0)])
    func levelSnapsToWholeNumbers(raw: Double, expected: Double) {
        #expect(WorkoutKind.stairStepper.snappedSetting(raw) == expected)
    }

    @Test func stepDistanceIsTheStairDiagonal() {
        // √(0.2032² + 0.254²)
        #expect(abs(ElevationModel.stepDistanceMeters - 0.32528) < 0.0001)
    }

    @Test func stepperStepsAndDistanceFollowLevelChanges() {
        var accumulator = ElevationAccumulator(kind: .stairStepper)
        accumulator.update(setting: 8, distanceMeters: 0, activeTime: 60)   // 64.25 steps
        accumulator.update(setting: 1, distanceMeters: 0, activeTime: 120)  // + 24 steps
        #expect(abs(accumulator.totalSteps - 88.25) < 0.0001)
        #expect(abs(accumulator.stepperDistanceMeters - 88.25 * ElevationModel.stepDistanceMeters) < 0.0001)
        #expect(abs(accumulator.totalMeters - 88.25 * ElevationModel.stepHeightMeters) < 0.0001)
    }

    @Test func treadmillDoesNotCalculateSteps() {
        var accumulator = ElevationAccumulator(kind: .inclineTreadmill)
        accumulator.update(setting: 10, distanceMeters: 1_000, activeTime: 600)
        #expect(accumulator.totalSteps == 0)
    }
}
