import SwiftUI
import WatchKit

/// The live workout, paged like the Workout app: Controls | Metrics | Now Playing.
struct SessionPagingView: View {
    @Environment(WorkoutManager.self) private var workoutManager
    @Environment(\.isLuminanceReduced) private var isLuminanceReduced
    @State private var selection: Tab = .metrics

    enum Tab {
        case controls, metrics, nowPlaying
    }

    var body: some View {
        NavigationStack {
            TabView(selection: $selection) {
                ControlsView().tag(Tab.controls)
                MetricsView(isVisible: selection == .metrics).tag(Tab.metrics)
                NowPlayingView().tag(Tab.nowPlaying)
            }
            .tabViewStyle(.page(indexDisplayMode: isLuminanceReduced ? .never : .automatic))
            // A leading toolbar item (rather than a navigation title) lines the workout
            // name up with the left edge of the metrics.
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Text(workoutManager.kind?.title ?? "")
                        .font(.system(.footnote, design: .rounded).weight(.semibold))
                        .foregroundStyle(workoutManager.kind?.tint ?? .green)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .accessibilityAddTraits(.isHeader)
                }
            }
        }
        // Like the Workout app, jump back to metrics after pausing or resuming.
        .onChange(of: workoutManager.isRunning) {
            withAnimation { selection = .metrics }
        }
        // Keep the metrics visible when the wrist drops into always-on.
        .onChange(of: isLuminanceReduced) {
            selection = .metrics
        }
        .overlay {
            if let milestone = workoutManager.celebratedMilestone {
                MilestoneBanner(milestone: milestone, tint: workoutManager.kind?.tint ?? .green) {
                    workoutManager.dismissMilestone()
                }
                .transition(.scale.combined(with: .opacity))
            }
        }
        .animation(.spring, value: workoutManager.celebratedMilestone)
        // Banners dismiss themselves after a few seconds.
        .task(id: workoutManager.celebratedMilestone?.name) {
            guard workoutManager.celebratedMilestone != nil else { return }
            try? await Task.sleep(for: .seconds(6))
            if !Task.isCancelled { workoutManager.dismissMilestone() }
        }
    }
}

/// Full-screen celebration shown when an elevation milestone is reached. Tap to dismiss.
private struct MilestoneBanner: View {
    let milestone: ElevationMilestone
    let tint: Color
    let onDismiss: () -> Void

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: "flag.checkered")
                .font(.title)
                .foregroundStyle(tint)
            Text("Summit Reached!")
                .font(.headline)
            Text(milestone.name)
                .font(.system(.title3, design: .rounded).weight(.bold))
                .foregroundStyle(tint)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.7)
            Text(MetricFormatting.elevationValue(meters: milestone.heightMeters) + " " + MetricFormatting.elevationUnit.lowercased())
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.black.opacity(0.85))
        .contentShape(.rect)
        .onTapGesture(perform: onDismiss)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("Tap to dismiss")
    }
}

