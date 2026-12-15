import SwiftUI
import WidgetKit

/// The complication never changes, so a single entry is enough.
struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> SimpleEntry {
        SimpleEntry(date: .now)
    }

    func getSnapshot(in context: Context, completion: @escaping (SimpleEntry) -> Void) {
        completion(SimpleEntry(date: .now))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SimpleEntry>) -> Void) {
        completion(Timeline(entries: [SimpleEntry(date: .now)], policy: .never))
    }
}

struct SimpleEntry: TimelineEntry {
    let date: Date
}

/// A launcher for False Summit: the treadmill hiker from the app icon.
/// Tapping it opens the app.
struct FalseSummitComplicationEntryView: View {
    var entry: SimpleEntry
    @Environment(\.widgetFamily) private var family

    /// Apple Workout lime, matching the app icon.
    private let lime = Color(red: 185 / 255, green: 1, blue: 0)

    var body: some View {
        switch family {
        case .accessoryCorner:
            Image(systemName: "figure.walk.treadmill")
                .font(.title2.weight(.semibold))
                .widgetAccentable()
                .foregroundStyle(lime)
                .widgetLabel("False Summit")
        case .accessoryInline:
            Label("False Summit", systemImage: "figure.walk.treadmill")
        default:
            // Small circular slot, e.g. on the Modular Ultra face.
            ZStack {
                AccessoryWidgetBackground()
                Image(systemName: "figure.walk.treadmill")
                    .font(.system(size: 22, weight: .semibold))
                    .widgetAccentable()
                    .foregroundStyle(lime)
            }
        }
    }
}

struct FalseSummitComplication: Widget {
    let kind: String = "FalseSummitComplication"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: Provider()) { entry in
            FalseSummitComplicationEntryView(entry: entry)
                .containerBackground(.clear, for: .widget)
                .accessibilityLabel("Open False Summit")
        }
        .configurationDisplayName("False Summit")
        .description("Opens False Summit to start a climb.")
        .supportedFamilies([.accessoryCircular, .accessoryCorner, .accessoryInline])
    }
}

#Preview(as: .accessoryCircular) {
    FalseSummitComplication()
} timeline: {
    SimpleEntry(date: .now)
}

#Preview(as: .accessoryCorner) {
    FalseSummitComplication()
} timeline: {
    SimpleEntry(date: .now)
}
