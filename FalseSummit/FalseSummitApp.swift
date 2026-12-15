import SwiftUI
import WatchKit

@main
struct FalseSummitApp: App {
    @WKApplicationDelegateAdaptor private var appDelegate: AppDelegate
    @State private var workoutManager = WorkoutManager.shared

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(workoutManager)
        }
    }
}

/// Restores a workout that was still running when the system terminated the app.
final class AppDelegate: NSObject, WKApplicationDelegate {
    func handleActiveWorkoutRecovery() {
        Task { @MainActor in
            await WorkoutManager.shared.recoverActiveWorkout()
        }
    }
}

/// Switches between the app's top-level screens as the workout progresses.
struct RootView: View {
    @Environment(WorkoutManager.self) private var workoutManager

    var body: some View {
        Group {
            switch workoutManager.screen {
            case .home:
                StartView()
            case .countdown:
                CountdownView()
            case .session:
                SessionPagingView()
            case .summary:
                SummaryView()
            }
        }
        .animation(.easeInOut(duration: 0.25), value: workoutManager.screen)
    }
}
