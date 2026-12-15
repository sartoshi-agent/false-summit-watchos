import SwiftUI

/// Personalized heart rate zones: Zone 1 = under 118, Zone 2 = 118–134, Zone 3 = 134–170,
/// Zone 4 = over 170 bpm. A heart rate on a shared boundary (118 or 134) counts toward
/// the higher zone; 170 itself is still Zone 3.
enum HeartRateZone: Int, CaseIterable {
    case zone1 = 1
    case zone2
    case zone3
    case zone4

    /// The zone for `bpm`, or nil when there's no reading yet.
    init?(bpm: Double) {
        switch bpm {
        case ...0: return nil
        case ..<118: self = .zone1
        case ..<134: self = .zone2
        case ...170: self = .zone3
        default: self = .zone4
        }
    }

    var color: Color {
        switch self {
        case .zone1, .zone4: .red
        case .zone2: .green
        case .zone3: .yellow
        }
    }

    /// e.g. "Zone 2 🔥". Zone 2 gets a fire emoji.
    var title: String {
        self == .zone2 ? "Zone \(rawValue) 🔥" : "Zone \(rawValue)"
    }
}
