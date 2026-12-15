import AppIntents
import Foundation

// MARK: - Workout kind as a Siri / Shortcuts value

/// Lets Siri and Shortcuts name a workout. Raw values ("inclineTreadmill", "stairStepper")
/// are saved in users' shortcuts, so never rename or reorder the cases; only append.
extension WorkoutKind: AppEnum {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Workout"

    static let caseDisplayRepresentations: [WorkoutKind: DisplayRepresentation] = [
        .inclineTreadmill: DisplayRepresentation(
            title: "Incline Treadmill",
            image: .init(systemName: "figure.walk.treadmill"),
            synonyms: ["Treadmill", "Incline", "Incline Walk"]
        ),
        .stairStepper: DisplayRepresentation(
            title: "Stair Stepper",
            image: .init(systemName: "figure.stair.stepper"),
            synonyms: ["Stepper", "Stairs", "Stair Climber", "StairMaster"]
        ),
    ]
}

// MARK: - Start workout

/// Starts an Incline Treadmill or Stair Stepper workout from Siri, Shortcuts, or the
/// Action button, using the incline or level last chosen in the app.
struct StartFalseSummitWorkoutIntent: StartWorkoutIntent {
    static let title: LocalizedStringResource = "Start Workout"
    static let description = IntentDescription("Starts a False Summit workout with your last incline or speed setting.")

    // The workout UI has to be on screen, so bring the app forward before perform() runs.
    static var supportedModes: IntentModes { .foreground }

    @Parameter(title: "Workout")
    var workoutStyle: WorkoutKind

    /// Offered by the system (Shortcuts, Action button setup) as ready-made workouts.
    static var suggestedWorkouts: [StartFalseSummitWorkoutIntent] {
        WorkoutKind.allCases.map { StartFalseSummitWorkoutIntent(style: $0) }
    }

    var displayRepresentation: DisplayRepresentation {
        WorkoutKind.caseDisplayRepresentations[workoutStyle] ?? DisplayRepresentation(title: "Workout")
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        let manager = WorkoutManager.shared
        // Don't interrupt a workout that's already counting down, running, or summarizing.
        guard manager.screen == .home else { return .result() }

        let storedSetting = UserDefaults.standard.object(forKey: workoutStyle.settingStorageKey) as? Double
        manager.prepareWorkout(kind: workoutStyle, setting: storedSetting ?? workoutStyle.defaultSetting)
        return .result()
    }
}

// MARK: - Pause / resume

/// Pauses the workout in progress. Runs without bringing the app forward.
struct PauseFalseSummitWorkoutIntent: PauseWorkoutIntent {
    static let title: LocalizedStringResource = "Pause Workout"
    static let description = IntentDescription("Pauses the False Summit workout in progress.")
    static var supportedModes: IntentModes { .background }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let manager = WorkoutManager.shared
        guard manager.screen == .session else {
            return .result(dialog: "There's no False Summit workout in progress.")
        }
        guard manager.isRunning else {
            return .result(dialog: "Your workout is already paused.")
        }
        manager.pause(source: "Siri Pause intent")
        return .result(dialog: "Workout paused.")
    }
}

/// Resumes a paused workout. Runs without bringing the app forward.
struct ResumeFalseSummitWorkoutIntent: ResumeWorkoutIntent {
    static let title: LocalizedStringResource = "Resume Workout"
    static let description = IntentDescription("Resumes a paused False Summit workout.")
    static var supportedModes: IntentModes { .background }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let manager = WorkoutManager.shared
        guard manager.screen == .session else {
            return .result(dialog: "There's no False Summit workout in progress.")
        }
        guard manager.sessionState == .paused else {
            return .result(dialog: "Your workout is already running.")
        }
        manager.resume(source: "Siri Resume intent")
        return .result(dialog: "Workout resumed.")
    }
}

// MARK: - Siri phrases

/// Voice phrases that work with no setup, e.g. "Start a stair stepper workout in False Summit"
/// or "Pause False Summit".
struct FalseSummitShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: StartFalseSummitWorkoutIntent(),
            phrases: [
                "Start \(\.$workoutStyle) in \(.applicationName)",
                "Start a \(\.$workoutStyle) workout in \(.applicationName)",
                "Start \(\.$workoutStyle) with \(.applicationName)",
                "Start a workout in \(.applicationName)",
                "Start \(.applicationName)",
            ],
            shortTitle: "Start Workout",
            systemImageName: "mountain.2.fill"
        )
        AppShortcut(
            intent: PauseFalseSummitWorkoutIntent(),
            phrases: [
                "Pause \(.applicationName)",
                "Pause my \(.applicationName) workout",
                "Pause workout in \(.applicationName)",
            ],
            shortTitle: "Pause Workout",
            systemImageName: "pause.fill"
        )
        AppShortcut(
            intent: ResumeFalseSummitWorkoutIntent(),
            phrases: [
                "Resume \(.applicationName)",
                "Resume my \(.applicationName) workout",
                "Resume workout in \(.applicationName)",
            ],
            shortTitle: "Resume Workout",
            systemImageName: "play.fill"
        )
    }
}
