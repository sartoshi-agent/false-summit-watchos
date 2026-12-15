import SwiftUI

/// Post-workout summary: time, heart rate, calories, steps and the summit you "climbed".
struct SummaryView: View {
    @Environment(WorkoutManager.self) private var workoutManager

    var body: some View {
        NavigationStack {
            if workoutManager.isSaving {
                ProgressView("Saving Workout")
                    .navigationBarBackButtonHidden()
            } else {
                summaryList
            }
        }
    }

    private var summaryList: some View {
        let kind = workoutManager.kind
        let tint = kind?.tint ?? .green
        let duration = workoutManager.savedWorkout?.duration ?? workoutManager.elapsedTime

        return ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                if let kind {
                    Label(kind.title, systemImage: kind.symbolName)
                        .font(.headline)
                        .foregroundStyle(tint)
                    Text(kind.formattedSetting(workoutManager.setting))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                SummaryMetric(
                    title: "Elevation Gain",
                    value: MetricFormatting.elevationValue(meters: workoutManager.elevationMeters) + " " + MetricFormatting.elevationUnit.lowercased(),
                    detail: MetricFormatting.landmarkComparison(meters: workoutManager.elevationMeters),
                    tint: tint
                )
                SummaryMetric(
                    title: "Total Time",
                    value: MetricFormatting.elapsedTime(duration, showHundredths: false),
                    tint: .yellow
                )
                SummaryMetric(
                    title: "Active Calories",
                    value: MetricFormatting.whole(workoutManager.activeEnergy) + " cal",
                    tint: .pink
                )
                SummaryMetric(
                    title: "Avg. Heart Rate",
                    value: workoutManager.averageHeartRate > 0 ? MetricFormatting.whole(workoutManager.averageHeartRate) + " bpm" : "--",
                    detail: workoutManager.maxHeartRate > 0 ? "Max " + MetricFormatting.whole(workoutManager.maxHeartRate) + " bpm" : nil,
                    tint: .red
                )
                SummaryMetric(
                    title: "Steps",
                    value: MetricFormatting.whole(workoutManager.steps),
                    tint: .cyan
                )

                if let errorMessage = workoutManager.errorMessage {
                    Text(errorMessage)
                        .font(.footnote)
                        .foregroundStyle(.red)
                }

                Button("Done") {
                    workoutManager.dismissSummary()
                }
                .buttonStyle(.glassProminent)
                .tint(tint)
                .padding(.top, 4)
            }
            .scenePadding(.horizontal)
        }
        .navigationTitle("Summary")
        .navigationBarBackButtonHidden()
    }
}

private struct SummaryMetric: View {
    let title: String
    let value: String
    var detail: String?
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.footnote)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(.title2, design: .rounded).weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(tint)
            if let detail {
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Divider()
                .padding(.top, 4)
        }
        .accessibilityElement(children: .combine)
    }
}
