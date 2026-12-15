import Foundation

/// Display formatting shared by the live metrics and the summary.
enum MetricFormatting {
    /// Elapsed time like Apple Workouts: "12:34.56", or "1:02:03" after an hour.
    /// Hundredths are dropped when `showHundredths` is false (always-on display).
    static func elapsedTime(_ interval: TimeInterval, showHundredths: Bool = true) -> String {
        let totalSeconds = Int(max(0, interval))
        let hours = totalSeconds / 3600
        let minutes = (totalSeconds % 3600) / 60
        let seconds = totalSeconds % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, seconds)
        }
        guard showHundredths else {
            return String(format: "%02d:%02d", minutes, seconds)
        }
        let hundredths = Int((max(0, interval) * 100).truncatingRemainder(dividingBy: 100))
        return String(format: "%02d:%02d.%02d", minutes, seconds, hundredths)
    }

    /// Whether to show elevation in feet (US measurement system) or meters.
    static var usesFeet: Bool {
        Locale.current.measurementSystem == .us
    }

    static func elevationValue(meters: Double) -> String {
        let value = usesFeet ? meters * 3.28084 : meters
        return value.formatted(.number.precision(.fractionLength(0)))
    }

    static var elevationUnit: String {
        usesFeet ? "FT" : "M"
    }

    /// Distance in miles (US measurement system) or kilometers, e.g. "1.25".
    static func distanceValue(meters: Double) -> String {
        let value = usesFeet ? meters / 1_609.344 : meters / 1_000
        return value.formatted(.number.precision(.fractionLength(2)))
    }

    static var distanceUnit: String {
        usesFeet ? "MI" : "KM"
    }

    static func whole(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0)))
    }

    /// A fun real-world comparison for the summary, e.g. "≈ 1.2 Eiffel Towers".
    static func landmarkComparison(meters: Double) -> String? {
        let landmarks: [(name: String, plural: String, height: Double)] = [
            ("Mount Everest", "Mount Everests", 8_849),
            ("Eiffel Tower", "Eiffel Towers", 330),
            ("Statue of Liberty", "Statues of Liberty", 93),
            ("flight of stairs", "flights of stairs", 3),
        ]
        guard let landmark = landmarks.first(where: { meters >= $0.height }) else { return nil }
        let count = meters / landmark.height
        let countText = count.formatted(.number.precision(.fractionLength(count < 10 ? 1 : 0)))
        let name = countText == "1.0" ? landmark.name : landmark.plural
        return "≈ \(countText) \(name)"
    }
}
