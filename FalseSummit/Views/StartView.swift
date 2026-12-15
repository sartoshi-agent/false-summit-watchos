import SwiftUI

/// The workout list, styled after the Workout app: one large card per workout,
/// tap the card to start, tap "Set Incline %" / "Set Speed" to change the machine setting.
struct StartView: View {
    @Environment(WorkoutManager.self) private var workoutManager
    @AppStorage(WorkoutKind.inclineTreadmill.settingStorageKey) private var incline = WorkoutKind.inclineTreadmill.defaultSetting
    @AppStorage(WorkoutKind.stairStepper.settingStorageKey) private var level = WorkoutKind.stairStepper.defaultSetting
    @State private var editingKind: WorkoutKind?

    var body: some View {
        NavigationStack {
            ScrollView {
                // Compact enough that both cards fit on screen without scrolling.
                VStack(spacing: 8) {
                    ForEach(WorkoutKind.allCases) { kind in
                        WorkoutCard(
                            kind: kind,
                            onStart: { workoutManager.prepareWorkout(kind: kind, setting: setting(for: kind).wrappedValue) },
                            onEditSetting: { editingKind = kind }
                        )
                    }
                }
                .padding(.horizontal, 4)
            }
            .navigationDestination(item: $editingKind) { kind in
                SettingPickerView(kind: kind, value: setting(for: kind)) {
                    editingKind = nil
                    workoutManager.prepareWorkout(kind: kind, setting: setting(for: kind).wrappedValue)
                }
            }
        }
        .task {
            await workoutManager.requestAuthorization()
        }
    }

    private func setting(for kind: WorkoutKind) -> Binding<Double> {
        switch kind {
        case .inclineTreadmill: $incline
        case .stairStepper: $level
        }
    }
}

/// A Workout-app style card: tinted icon, title, and a button to set the machine setting.
private struct WorkoutCard: View {
    let kind: WorkoutKind
    let onStart: () -> Void
    let onEditSetting: () -> Void

    /// Diameter of the workout icon. The setting button shares it so both line up.
    private let iconSize: CGFloat = 38
    private let cardPadding: CGFloat = 10

    var body: some View {
        Button(action: onStart) {
            VStack(alignment: .leading, spacing: 6) {
                Image(systemName: kind.symbolName)
                    .font(.title3)
                    .foregroundStyle(kind.tint)
                    .frame(width: iconSize, height: iconSize)
                    .background(kind.tint.opacity(0.25), in: .circle)
                Text(kind.title)
                    .font(.headline)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(cardPadding)
            .background(.white.opacity(0.12), in: .rect(cornerRadius: 22))
            .contentShape(.rect(cornerRadius: 22))
        }
        .buttonStyle(.plain)
        .overlay(alignment: .topTrailing) {
            Button(action: onEditSetting) {
                // Every card's button is sized to the longest label (hidden copies), so the
                // buttons share one width and, pinned to the same trailing edge, line up.
                ZStack {
                    ForEach(WorkoutKind.allCases) { other in
                        Text(other.setSettingTitle).hidden()
                    }
                    Text(kind.setSettingTitle)
                        .foregroundStyle(kind.tint)
                }
                .font(.caption2.bold())
                .lineLimit(1)
                .padding(.horizontal, 12)
                // Same height as the icon, so the capsule's rounded ends have the
                // icon's radius and the button sits level with it.
                .frame(height: iconSize)
                .background(kind.tint.opacity(0.25), in: .capsule)
                .contentShape(.capsule)
            }
            .buttonStyle(.plain)
            // Keep the tap target to the capsule so it doesn't swallow taps on the card.
            .fixedSize()
            .padding(cardPadding)
            .accessibilityLabel("\(kind.title), \(kind.setSettingTitle)")
        }
        .accessibilityElement(children: .contain)
        .accessibilityHint("Starts the workout")
    }
}

#Preview {
    StartView()
        .environment(WorkoutManager.shared)
}
