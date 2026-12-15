import Foundation

/// The math behind False Summit's simulated elevation gain.
enum ElevationModel {
    /// Rise of one stair stepper step (8 inches).
    static let stepHeightMeters = 0.2032

    /// Tread depth of one stair stepper step (10 inches).
    static let stepDepthMeters = 0.254

    /// Distance travelled per stair stepper step: the diagonal along the stairs,
    /// √(rise² + depth²) ≈ 0.325 m (12.8 inches).
    static let stepDistanceMeters = (stepHeightMeters * stepHeightMeters + stepDepthMeters * stepDepthMeters).squareRoot()

    /// Vertical rise for walking `distanceMeters` along the belt at `gradePercent`.
    /// Grade is rise over run, so the climb angle is atan(grade) and the rise
    /// along the walked (hypotenuse) distance is distance × sin(angle).
    static func treadmillGain(distanceMeters: Double, gradePercent: Double) -> Double {
        guard distanceMeters > 0, gradePercent > 0 else { return 0 }
        return distanceMeters * sin(atan(gradePercent / 100))
    }

    /// Step rate for a stepper level, mapped linearly from level 1 (24 steps/min)
    /// to level 25 (162 steps/min), similar to commercial stair climbers.
    static func stepsPerMinute(level: Double) -> Double {
        let clampedLevel = min(max(level, 1), 25)
        return 24 + (clampedLevel - 1) * 5.75
    }

    /// Steps climbed at `level` for `duration` seconds.
    static func stepperSteps(level: Double, duration: TimeInterval) -> Double {
        guard duration > 0 else { return 0 }
        return stepsPerMinute(level: level) / 60 * duration
    }

    /// Vertical rise for climbing at `level` for `duration` seconds.
    static func stepperGain(level: Double, duration: TimeInterval) -> Double {
        stepperSteps(level: level, duration: duration) * stepHeightMeters
    }
}

/// Adds up elevation gain during a workout.
///
/// Call `update` regularly with the current machine setting and the workout's running
/// totals. Each call only credits the distance or time since the previous call to the
/// current setting, so changing the incline or level mid-workout affects only what
/// happens after the change. Pass `isActive: false` while paused: the baselines still
/// advance, but any distance or time reported during the pause isn't credited.
struct ElevationAccumulator: Codable, Equatable {
    let kind: WorkoutKind
    private(set) var totalMeters: Double = 0
    /// Stair stepper only: steps climbed, derived from the level rather than measured.
    private(set) var totalSteps: Double = 0
    private var lastDistanceMeters: Double = 0
    private var lastActiveTime: TimeInterval = 0

    init(kind: WorkoutKind) {
        self.kind = kind
    }

    mutating func update(setting: Double, distanceMeters: Double, activeTime: TimeInterval, isActive: Bool = true) {
        defer {
            lastDistanceMeters = max(lastDistanceMeters, distanceMeters)
            lastActiveTime = max(lastActiveTime, activeTime)
        }
        guard isActive else { return }
        switch kind {
        case .inclineTreadmill:
            let distanceDelta = max(0, distanceMeters - lastDistanceMeters)
            totalMeters += ElevationModel.treadmillGain(distanceMeters: distanceDelta, gradePercent: setting)
        case .stairStepper:
            let timeDelta = max(0, activeTime - lastActiveTime)
            let steps = ElevationModel.stepperSteps(level: setting, duration: timeDelta)
            totalSteps += steps
            totalMeters += steps * ElevationModel.stepHeightMeters
        }
    }

    /// Stair stepper only: distance along the stairs for the steps climbed.
    var stepperDistanceMeters: Double {
        totalSteps * ElevationModel.stepDistanceMeters
    }
}
