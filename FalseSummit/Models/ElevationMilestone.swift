import Foundation

/// Real-world climbs the user "summits" as simulated elevation gain adds up.
struct ElevationMilestone: Equatable {
    let name: String
    let heightFeet: Double

    var heightMeters: Double { heightFeet / 3.28084 }

    /// Roughly 500 ft, 1,000 ft and 3,000 ft, in the order they're reached.
    static let all: [ElevationMilestone] = [
        ElevationMilestone(name: "Washington Monument", heightFeet: 555),
        ElevationMilestone(name: "Eiffel Tower", heightFeet: 1_083),
        ElevationMilestone(name: "Burj Khalifa", heightFeet: 2_717),
    ]

    /// How many milestones `meters` of elevation gain has reached.
    static func reachedCount(meters: Double) -> Int {
        all.filter { meters >= $0.heightMeters }.count
    }
}
