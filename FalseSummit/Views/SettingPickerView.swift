import SwiftUI

/// Picks the incline grade (0.5% steps) or stepper level (1–25) with the Digital Crown
/// or the − / + buttons, then starts the workout.
struct SettingPickerView: View {
    let kind: WorkoutKind
    @Binding var value: Double
    let onStart: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            SettingDial(kind: kind, value: $value)
            Button("Start", action: onStart)
                .buttonStyle(.glassProminent)
                .tint(kind.tint)
        }
        .navigationTitle(kind.settingName)
    }
}

/// Adjusts the incline or stepper level during a workout without pausing it.
/// Each change takes effect immediately.
struct AdjustSettingView: View {
    @Environment(WorkoutManager.self) private var workoutManager
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        if let kind = workoutManager.kind {
            VStack(spacing: 8) {
                SettingDial(
                    kind: kind,
                    value: Binding(
                        get: { workoutManager.setting },
                        set: { workoutManager.updateSetting($0) }
                    )
                )
                Button("Done") { dismiss() }
                    .buttonStyle(.glassProminent)
                    .tint(kind.tint)
            }
            .navigationTitle(kind.settingName)
        }
    }
}

/// The large crown-driven setting readout with − / + buttons. Also used mid-workout.
struct SettingDial: View {
    let kind: WorkoutKind
    @Binding var value: Double
    @State private var crownValue: Double = 0

    var body: some View {
        HStack {
            stepButton(systemName: "minus", delta: -kind.settingStep)
            VStack(spacing: 0) {
                Text(kind.formattedSettingValue(value))
                    .font(.system(size: 44, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(kind.tint)
                    .contentTransition(.numericText(value: value))
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                Text(kind == .inclineTreadmill ? "GRADE" : "SPEED")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            stepButton(systemName: "plus", delta: kind.settingStep)
        }
        .focusable()
        .digitalCrownRotation(
            $crownValue,
            from: kind.settingRange.lowerBound,
            through: kind.settingRange.upperBound,
            by: kind.settingStep,
            sensitivity: .low,
            isContinuous: false,
            isHapticFeedbackEnabled: true
        )
        .onAppear { crownValue = value }
        .onChange(of: crownValue) { _, newValue in
            let snapped = kind.snappedSetting(newValue)
            if snapped != value {
                withAnimation(.snappy) { value = snapped }
            }
        }
        .onChange(of: value) { _, newValue in
            if crownValue != newValue { crownValue = newValue }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(kind.settingName)
        .accessibilityValue(kind.formattedSettingValue(value))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: step(by: kind.settingStep)
            case .decrement: step(by: -kind.settingStep)
            @unknown default: break
            }
        }
    }

    private func stepButton(systemName: String, delta: Double) -> some View {
        Button {
            step(by: delta)
        } label: {
            Image(systemName: systemName)
                .font(.body.bold())
                .frame(width: 30, height: 30)
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .disabled(!kind.settingRange.contains(value + delta))
    }

    private func step(by delta: Double) {
        withAnimation(.snappy) {
            value = kind.snappedSetting(value + delta)
        }
    }
}

#Preview {
    @Previewable @State var incline = 6.5
    NavigationStack {
        SettingPickerView(kind: .inclineTreadmill, value: $incline) {}
    }
}
