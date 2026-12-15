import SwiftUI

/// Live metrics: a big yellow timer, two columns of values (body on the left, climb on the
/// right), and the machine setting along the bottom. Turning the Digital Crown here adjusts
/// the incline or level to match the machine.
struct MetricsView: View {
    @Environment(WorkoutManager.self) private var workoutManager
    @Environment(\.isLuminanceReduced) private var isLuminanceReduced
    @State private var crownValue: Double = 0
    @State private var isAdjustingSetting = false
    /// Whether this page is the one on screen. Off-screen, the timer stops redrawing.
    var isVisible = true
    /// Tap the timer to switch between mm:ss and mm:ss.hh. Off by default to save battery;
    /// remembered between workouts.
    @AppStorage("showTimerHundredths") private var showHundredths = false

    var body: some View {
        TimelineView(MetricsTimelineSchedule(
            isPaused: !workoutManager.isRunning || !isVisible,
            refreshesHundredths: showHundredths
        )) { context in
            let elapsed = workoutManager.elapsedTime(at: context.date)
            MetricsLayout(
                elapsedText: MetricFormatting.elapsedTime(
                    elapsed,
                    showHundredths: showHundredths && !isLuminanceReduced && context.cadence == .live
                ),
                elapsedSeconds: elapsed,
                heartRate: workoutManager.heartRate,
                activeEnergy: workoutManager.activeEnergy,
                steps: workoutManager.steps,
                distanceMeters: workoutManager.distanceMeters,
                elevationMeters: workoutManager.elevationMeters,
                kind: workoutManager.kind,
                setting: workoutManager.setting,
                isPaused: workoutManager.sessionState == .paused,
                onToggleHundredths: { showHundredths.toggle() },
                onAdjustSetting: { isAdjustingSetting = true }
            )
            .opacity(workoutManager.isRunning ? 1 : 0.7)
        }
        .focusable()
        .digitalCrownRotation(
            $crownValue,
            from: workoutManager.kind?.settingRange.lowerBound ?? 0,
            through: workoutManager.kind?.settingRange.upperBound ?? 1,
            by: workoutManager.kind?.settingStep ?? 1,
            sensitivity: .low,
            isContinuous: false,
            isHapticFeedbackEnabled: true
        )
        .onAppear { crownValue = workoutManager.setting }
        .onChange(of: crownValue) { _, newValue in
            workoutManager.updateSetting(newValue)
        }
        // Keep the crown in sync with changes made from the adjust sheet.
        .onChange(of: workoutManager.setting) { _, newValue in
            if crownValue != newValue { crownValue = newValue }
        }
        .sheet(isPresented: $isAdjustingSetting) {
            AdjustSettingView()
        }
    }
}

/// The metrics page layout, driven by plain values so it can be previewed.
private struct MetricsLayout: View {
    let elapsedText: String
    let elapsedSeconds: TimeInterval
    let heartRate: Double
    let activeEnergy: Double
    let steps: Double
    let distanceMeters: Double
    let elevationMeters: Double
    let kind: WorkoutKind?
    let setting: Double
    let isPaused: Bool
    let onToggleHundredths: () -> Void
    let onAdjustSetting: () -> Void

    private var tint: Color { kind?.tint ?? .green }

    var body: some View {
        // Fixed spacing keeps the block compact; the frame below centers it vertically.
        VStack(alignment: .leading, spacing: 6) {
            Text(elapsedText)
                .font(.system(size: 40, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.yellow)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
                .onTapGesture(perform: onToggleHundredths)
                .accessibilityLabel("Elapsed time")
                .accessibilityValue(Duration.seconds(elapsedSeconds)
                    .formatted(.units(allowed: [.hours, .minutes, .seconds], width: .wide)))
                .accessibilityHint("Tap to show or hide hundredths of a second")
                .accessibilityAddTraits(.isButton)

            HStack(alignment: .top, spacing: 6) {
                // Body: heart rate, zone, calories.
                VStack(alignment: .leading, spacing: 4) {
                    MetricRow(
                        value: heartRate > 0 ? MetricFormatting.whole(heartRate) : "--",
                        unit: "BPM",
                        symbol: "heart.fill",
                        symbolColor: .red,
                        alignment: .leading,
                        label: "Heart rate"
                    )
                    heartRateZoneRow
                    MetricRow(
                        value: MetricFormatting.whole(activeEnergy),
                        unit: "CAL",
                        alignment: .leading,
                        label: "Active calories"
                    )
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                // Climb: steps, distance, elevation gain.
                VStack(alignment: .trailing, spacing: 4) {
                    MetricRow(
                        value: MetricFormatting.whole(steps),
                        unit: "STEPS",
                        alignment: .trailing,
                        label: "Steps"
                    )
                    MetricRow(
                        value: MetricFormatting.distanceValue(meters: distanceMeters),
                        unit: MetricFormatting.distanceUnit,
                        alignment: .trailing,
                        label: "Distance"
                    )
                    MetricRow(
                        value: MetricFormatting.elevationValue(meters: elevationMeters),
                        unit: MetricFormatting.elevationUnit,
                        symbol: "mountain.2.fill",
                        symbolColor: tint,
                        alignment: .trailing,
                        label: "Elevation gain"
                    )
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
            }

            settingRow
                .padding(.top, 2)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        .padding(.horizontal, 4)
    }

    /// The current personalized heart rate zone, color-coded, sized like the other rows.
    private var heartRateZoneRow: some View {
        let zone = HeartRateZone(bpm: heartRate)
        let text = zone?.title ?? "Zone --"
        return Text(text)
            .font(.system(.title3, design: .rounded).weight(.bold))
            .foregroundStyle(zone?.color ?? .secondary)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .accessibilityLabel("Heart rate zone")
            .accessibilityValue(zone.map { "Zone \($0.rawValue)" } ?? text)
    }

    @ViewBuilder
    private var settingRow: some View {
        if let kind {
            Button(action: onAdjustSetting) {
                HStack(spacing: 4) {
                    Image(systemName: kind.symbolName)
                    Text(kind.formattedSetting(setting))
                        .contentTransition(.numericText(value: setting))
                        .animation(.snappy, value: setting)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.caption2)
                    // Inline (not pinned to an edge) so it stays clear of the centered setting.
                    if isPaused {
                        Text("PAUSED")
                            .font(.system(.footnote, design: .rounded).weight(.bold))
                            .foregroundStyle(.yellow)
                            .padding(.leading, 4)
                    }
                }
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .font(.system(.headline, design: .rounded))
            .foregroundStyle(kind.tint)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(kind.settingName)
            .accessibilityHint("Tap or turn the Digital Crown to adjust")
            .accessibilityAddTraits(.isButton)
            .accessibilityValue(isPaused ? "\(kind.formattedSettingValue(setting)), paused" : kind.formattedSettingValue(setting))
            .frame(maxWidth: .infinity, alignment: .center)
        }
    }
}

/// One value with its unit and optional symbol, left- or right-aligned.
private struct MetricRow: View {
    let value: String
    let unit: String
    var symbol: String?
    var symbolColor: Color = .primary
    let alignment: HorizontalAlignment
    let label: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 2) {
            Text(value)
                .font(.system(.title3, design: .rounded).weight(.semibold))
                .monospacedDigit()
            Text(unit)
                .font(.system(.caption2, design: .rounded).weight(.semibold))
                .foregroundStyle(.secondary)
            if let symbol {
                Image(systemName: symbol)
                    .font(.caption2)
                    .foregroundStyle(symbolColor)
                    .accessibilityHidden(true)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .frame(maxWidth: .infinity, alignment: alignment == .leading ? .leading : .trailing)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue("\(value) \(unit.lowercased())")
    }
}

/// Refreshes 10 times a second only while hundredths are shown; otherwise (and in always-on
/// mode) once a second, which saves battery. Stops entirely while the workout is paused or
/// the metrics page is off screen.
private struct MetricsTimelineSchedule: TimelineSchedule {
    var isPaused: Bool
    var refreshesHundredths: Bool

    func entries(from startDate: Date, mode: TimelineScheduleMode) -> AnyIterator<Date> {
        let interval = (mode == .lowFrequency || !refreshesHundredths) ? 1.0 : 0.1
        var baseSchedule = PeriodicTimelineSchedule(
            from: startDate,
            by: interval
        )
        .entries(from: startDate, mode: mode)
        .makeIterator()
        let isPaused = isPaused
        return AnyIterator {
            guard !isPaused else { return nil }
            return baseSchedule.next()
        }
    }
}

#Preview("Incline Treadmill") {
    NavigationStack {
        MetricsLayout(
            elapsedText: "12:34.56", elapsedSeconds: 754, heartRate: 128, activeEnergy: 212,
            steps: 2_345, distanceMeters: 2_012, elevationMeters: 128, kind: .inclineTreadmill,
            setting: 6.5, isPaused: false, onToggleHundredths: {}, onAdjustSetting: {}
        )
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Text("Incline Treadmill").font(.system(.footnote, design: .rounded).weight(.semibold)).foregroundStyle(.green)
            }
        }
    }
}

#Preview("Stair Stepper, paused, long") {
    NavigationStack {
        MetricsLayout(
            elapsedText: "1:02:03", elapsedSeconds: 3_723, heartRate: 172, activeEnergy: 1_034,
            steps: 12_345, distanceMeters: 4_016, elevationMeters: 2_508, kind: .stairStepper,
            setting: 12, isPaused: true, onToggleHundredths: {}, onAdjustSetting: {}
        )
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Text("Stair Stepper").font(.system(.footnote, design: .rounded).weight(.semibold)).foregroundStyle(.orange)
            }
        }
    }
}
