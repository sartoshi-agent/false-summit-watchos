import HealthKit
import SwiftUI

/// The two workouts False Summit offers, plus everything that differs between them:
/// how they map to HealthKit, how they look, and which machine setting they use.
enum WorkoutKind: String, CaseIterable, Identifiable, Codable, Sendable {
    case inclineTreadmill
    case stairStepper

    var id: String { rawValue }

    var title: String {
        switch self {
        case .inclineTreadmill: "Incline Treadmill"
        case .stairStepper: "Stair Stepper"
        }
    }

    var symbolName: String {
        switch self {
        case .inclineTreadmill: "figure.walk.treadmill"
        case .stairStepper: "figure.stair.stepper"
        }
    }

    var tint: Color {
        switch self {
        case .inclineTreadmill: .green
        case .stairStepper: .orange
        }
    }

    // MARK: HealthKit

    var activityType: HKWorkoutActivityType {
        switch self {
        case .inclineTreadmill: .walking
        case .stairStepper: .stairClimbing
        }
    }

    var workoutConfiguration: HKWorkoutConfiguration {
        let configuration = HKWorkoutConfiguration()
        configuration.activityType = activityType
        configuration.locationType = .indoor
        return configuration
    }

    init?(activityType: HKWorkoutActivityType) {
        guard let kind = Self.allCases.first(where: { $0.activityType == activityType }) else { return nil }
        self = kind
    }

    // MARK: Machine setting

    /// Name of the machine setting: incline grade for the treadmill, speed level for the stepper.
    var settingName: String {
        switch self {
        case .inclineTreadmill: "Incline"
        case .stairStepper: "Level"
        }
    }

    /// Label for the workout card's button that opens the setting picker.
    var setSettingTitle: String {
        switch self {
        case .inclineTreadmill: "Set Incline %"
        case .stairStepper: "Set Speed"
        }
    }

    var settingRange: ClosedRange<Double> {
        switch self {
        case .inclineTreadmill: 0...15
        case .stairStepper: 1...25
        }
    }

    var settingStep: Double {
        switch self {
        case .inclineTreadmill: 0.5
        case .stairStepper: 1
        }
    }

    var defaultSetting: Double {
        switch self {
        case .inclineTreadmill: 6
        case .stairStepper: 8
        }
    }

    /// Key used to remember the last setting chosen for this workout.
    var settingStorageKey: String { "setting.\(rawValue)" }

    /// Snaps a raw value (e.g. from the Digital Crown) to a valid setting.
    func snappedSetting(_ value: Double) -> Double {
        let snapped = (value / settingStep).rounded() * settingStep
        return min(max(snapped, settingRange.lowerBound), settingRange.upperBound)
    }

    /// The bare setting value, e.g. "6.5%" or "12".
    func formattedSettingValue(_ value: Double) -> String {
        switch self {
        case .inclineTreadmill: value.formatted(.number.precision(.fractionLength(1))) + "%"
        case .stairStepper: value.formatted(.number.precision(.fractionLength(0)))
        }
    }

    /// The setting with its label, e.g. "Incline 6.5%" or "Level 12".
    func formattedSetting(_ value: Double) -> String {
        "\(settingName) \(formattedSettingValue(value))"
    }
}
