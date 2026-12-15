import SwiftUI
import WatchKit

/// The 3-2-1 countdown ring shown while the workout session warms up the sensors.
/// Like the Workout app, tapping anywhere skips the rest of the countdown.
struct CountdownView: View {
    @Environment(WorkoutManager.self) private var workoutManager
    @State private var count = 3
    @State private var progress: Double = 1
    @State private var countdownTask: Task<Void, Never>?
    @State private var hasStarted = false

    private var tint: Color { workoutManager.kind?.tint ?? .green }

    var body: some View {
        ZStack {
            Circle()
                .stroke(tint.opacity(0.25), lineWidth: 10)
            Circle()
                .trim(from: 0, to: progress)
                .stroke(tint, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text("\(count)")
                .font(.system(size: 72, weight: .bold, design: .rounded))
                .foregroundStyle(tint)
                .contentTransition(.numericText(countsDown: true))
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(.rect)
        .onTapGesture(perform: skipCountdown)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Starting in \(count)")
        .accessibilityHint("Tap to start now")
        .accessibilityAddTraits(.isButton)
        .onAppear {
            countdownTask = Task { await runCountdown() }
        }
        .onDisappear {
            countdownTask?.cancel()
        }
    }

    private func runCountdown() async {
        for value in stride(from: 3, through: 1, by: -1) {
            withAnimation { count = value }
            progress = 1
            withAnimation(.linear(duration: 1)) { progress = 0 }
            WKInterfaceDevice.current().play(.click)
            try? await Task.sleep(for: .seconds(1))
            if Task.isCancelled { return }
        }
        await startWorkout()
    }

    private func skipCountdown() {
        countdownTask?.cancel()
        Task { await startWorkout() }
    }

    /// Starts the workout once, whether the countdown finished or was skipped.
    private func startWorkout() async {
        guard !hasStarted else { return }
        hasStarted = true
        WKInterfaceDevice.current().play(.start)
        await workoutManager.beginWorkout()
    }
}
