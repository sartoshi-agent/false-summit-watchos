import SwiftUI
import WatchKit

/// Workout controls, like the Workout app's left page: Water Lock, End, Pause/Resume,
/// plus a button to change the incline or stepper level without stopping.
struct ControlsView: View {
    @Environment(WorkoutManager.self) private var workoutManager
    @State private var isAdjustingSetting = false

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                control(title: "Water Lock", systemImage: "drop.fill", tint: .cyan) {
                    WKInterfaceDevice.current().enableWaterLock()
                }
                control(title: "End", systemImage: "xmark", tint: .red) {
                    workoutManager.end()
                }
            }
            HStack(spacing: 12) {
                control(
                    title: workoutManager.isRunning ? "Pause" : "Resume",
                    systemImage: workoutManager.isRunning ? "pause.fill" : "arrow.clockwise",
                    tint: .yellow
                ) {
                    workoutManager.togglePause()
                }
                if let kind = workoutManager.kind {
                    control(title: kind.settingName, systemImage: kind.symbolName, tint: kind.tint) {
                        isAdjustingSetting = true
                    }
                }
            }
        }
        .scenePadding(.horizontal)
        .padding(.top, 8)
        .sheet(isPresented: $isAdjustingSetting) {
            AdjustSettingView()
        }
    }

    private func control(title: String, systemImage: String, tint: Color, action: @escaping () -> Void) -> some View {
        VStack(spacing: 4) {
            Button(action: action) {
                Image(systemName: systemImage)
                    .font(.title2.bold())
                    .frame(maxWidth: .infinity, minHeight: 34)
            }
            .buttonStyle(.glass)
            .tint(tint)
            .foregroundStyle(tint)
            .accessibilityLabel(title)
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .accessibilityHidden(true)
        }
    }
}
