import CoreMotion
import Foundation
import HealthKit
import Observation
import WatchKit
import os

/// Runs a False Summit workout: owns the HealthKit workout session and live builder,
/// publishes live metrics, accumulates simulated elevation gain, and saves the workout.
@MainActor
@Observable
final class WorkoutManager: NSObject {
    static let shared = WorkoutManager()

    /// Which top-level screen the app is showing.
    enum Screen: Equatable {
        case home
        case countdown
        case session
        case summary
    }

    // MARK: Published state

    private(set) var screen: Screen = .home
    private(set) var kind: WorkoutKind?
    /// Current incline grade (%) or stepper level. Change it mid-workout with `updateSetting(_:)`.
    private(set) var setting: Double = 0 {
        didSet { persistActiveWorkout() }
    }
    private(set) var sessionState: HKWorkoutSessionState = .notStarted
    private(set) var startDate: Date?

    private(set) var heartRate: Double = 0
    private(set) var averageHeartRate: Double = 0
    private(set) var maxHeartRate: Double = 0
    private(set) var activeEnergy: Double = 0
    private(set) var distanceMeters: Double = 0
    private(set) var steps: Double = 0
    private(set) var elevationMeters: Double = 0
    private(set) var elapsedTime: TimeInterval = 0

    /// The milestone just reached, shown as a banner until the user dismisses it.
    private(set) var celebratedMilestone: ElevationMilestone?

    /// The saved workout, available on the summary screen once HealthKit finishes saving.
    private(set) var savedWorkout: HKWorkout?
    private(set) var isSaving = false
    private(set) var errorMessage: String?

    var isRunning: Bool { sessionState == .running }

    /// Active (unpaused) workout time at `date`, precise enough for a hundredths display.
    func elapsedTime(at date: Date) -> TimeInterval {
        builder?.elapsedTime(at: date) ?? elapsedTime
    }

    // MARK: Private state

    @ObservationIgnored let healthStore = HKHealthStore()
    @ObservationIgnored private var session: HKWorkoutSession?
    @ObservationIgnored private var builder: HKLiveWorkoutBuilder?
    @ObservationIgnored private var accumulator: ElevationAccumulator?
    @ObservationIgnored private var tickTask: Task<Void, Never>?
    /// Saves the workout if HealthKit never reports the session ended after End is tapped.
    @ObservationIgnored private var endFallbackTask: Task<Void, Never>?
    /// Set once saving starts, so the session-ended callback and the fallback can't both save.
    @ObservationIgnored private var isFinishing = false
    @ObservationIgnored private var lastPersistDate = Date.distantPast
    @ObservationIgnored private let pedometer = CMPedometer()
    @ObservationIgnored private var healthKitSteps: Double = 0
    @ObservationIgnored private var pedometerSteps: Double = 0
    /// How many entries of `ElevationMilestone.all` have already been announced.
    @ObservationIgnored private var milestonesReached = 0
    @ObservationIgnored private let logger = Logger(subsystem: "com.sartoshi.FalseSummit", category: "Workout")

    private static let activeWorkoutKey = "activeWorkout"

    /// What's persisted so an interrupted workout can be recovered after a relaunch.
    private struct ActiveWorkoutSnapshot: Codable {
        var kind: WorkoutKind
        var setting: Double
        var accumulator: ElevationAccumulator
    }

    // MARK: Authorization

    func requestAuthorization() async {
        let typesToShare: Set<HKSampleType> = [
            HKObjectType.workoutType(),
            HKQuantityType(.activeEnergyBurned),
            HKQuantityType(.distanceWalkingRunning),
            // The stair stepper saves its own calculated steps.
            HKQuantityType(.stepCount),
        ]
        let typesToRead: Set<HKObjectType> = [
            HKObjectType.workoutType(),
            HKQuantityType(.heartRate),
            HKQuantityType(.activeEnergyBurned),
            HKQuantityType(.distanceWalkingRunning),
            HKQuantityType(.stepCount),
            HKObjectType.activitySummaryType(),
        ]
        do {
            try await healthStore.requestAuthorization(toShare: typesToShare, read: typesToRead)
        } catch {
            logger.error("HealthKit authorization failed: \(error.localizedDescription)")
        }
        // A pedometer query triggers the Motion & Fitness prompt now, rather than mid-workout.
        if CMPedometer.isStepCountingAvailable(), CMPedometer.authorizationStatus() == .notDetermined {
            pedometer.queryPedometerData(from: .now.addingTimeInterval(-60), to: .now) { _, _ in }
        }
    }

    // MARK: Workout lifecycle

    /// Creates the session and warms up the sensors while the 3-2-1 countdown plays.
    func prepareWorkout(kind: WorkoutKind, setting: Double) {
        logger.info("Preparing \(kind.rawValue) at setting \(setting).")
        resetMetrics()
        self.kind = kind
        self.setting = kind.snappedSetting(setting)
        accumulator = ElevationAccumulator(kind: kind)

        let configuration = kind.workoutConfiguration
        do {
            let session = try HKWorkoutSession(healthStore: healthStore, configuration: configuration)
            let builder = session.associatedWorkoutBuilder()
            attach(session: session, builder: builder, configuration: configuration)
            session.prepare()
            screen = .countdown
        } catch {
            fail("Couldn't start the workout. \(error.localizedDescription)")
        }
    }

    /// Starts the prepared session once the countdown finishes.
    func beginWorkout() async {
        guard let session, let builder else {
            logger.error("beginWorkout() called with no prepared session.")
            return
        }
        logger.info("Beginning workout from session state \(session.state.rawValue).")
        let start = Date()
        startDate = start
        session.startActivity(with: start)
        do {
            try await builder.beginCollection(at: start)
        } catch {
            fail("Couldn't start collecting workout data. \(error.localizedDescription)")
            return
        }
        startPedometer(from: start)
        startTicking()
        screen = .session
        logger.info("Workout started; session state \(session.state.rawValue).")
    }

    /// Cancels a workout that was prepared but hasn't started (e.g. countdown dismissed).
    func cancelPreparedWorkout() {
        session?.end()
        teardown()
        screen = .home
    }

    func pause(source: String = #function) {
        logger.info("pause() requested by \(source) in state \(self.sessionState.rawValue).")
        session?.pause()
    }

    func resume(source: String = #function) {
        logger.info("resume() requested by \(source) in state \(self.sessionState.rawValue).")
        session?.resume()
    }

    func togglePause() {
        isRunning ? pause(source: "Pause/Resume button") : resume(source: "Pause/Resume button")
    }

    /// Changes the incline or stepper level while the workout keeps running.
    /// Elevation gained so far stays credited at the old setting; only what happens
    /// after the change uses the new one.
    func updateSetting(_ value: Double) {
        guard let kind else { return }
        let snapped = kind.snappedSetting(value)
        guard snapped != setting else { return }
        logger.info("Setting changed from \(self.setting) to \(snapped).")
        // Credit the time and distance since the last tick at the old setting first.
        tick()
        setting = snapped
    }

    func dismissMilestone() {
        celebratedMilestone = nil
    }

    func end() {
        screen = .summary
        guard let session else {
            // Nothing to end (e.g. the session was lost); show the summary rather than a spinner.
            logger.error("End tapped with no workout session.")
            tickTask?.cancel()
            pedometer.stopUpdates()
            isSaving = false
            errorMessage = "The workout couldn't be saved to Health."
            clearSnapshot()
            return
        }
        logger.info("Ending workout from session state \(session.state.rawValue).")
        isSaving = true
        session.end()
        // HealthKit normally reports .ended right away. If it never does, save anyway so the
        // app can't get stuck on "Saving Workout".
        endFallbackTask?.cancel()
        endFallbackTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(5))
            guard let self, !Task.isCancelled, !self.isFinishing else { return }
            self.logger.error("Session didn't report ended after 5s; finishing anyway.")
            self.tick()
            await self.finishWorkout(endDate: .now)
        }
    }

    /// Returns to the workout list after the summary.
    func dismissSummary() {
        teardown()
        resetMetrics()
        kind = nil
        screen = .home
    }

    // MARK: Recovery

    /// Reattaches to a workout that was running when the app was terminated.
    func recoverActiveWorkout() async {
        guard session == nil else { return }
        do {
            guard let session = try await recoverSession() else { return }
            let configuration = session.workoutConfiguration
            let snapshot = loadSnapshot()
            guard let kind = snapshot?.kind ?? WorkoutKind(activityType: configuration.activityType) else { return }

            self.kind = kind
            setting = snapshot?.setting ?? kind.defaultSetting
            accumulator = snapshot?.accumulator ?? ElevationAccumulator(kind: kind)
            elevationMeters = accumulator?.totalMeters ?? 0
            applyCalculatedStepperTotals()
            // Don't re-announce milestones reached before the app was relaunched.
            milestonesReached = ElevationMilestone.reachedCount(meters: elevationMeters)
            startDate = session.startDate

            attach(session: session, builder: session.associatedWorkoutBuilder(), configuration: configuration)
            sessionState = session.state
            if let startDate { startPedometer(from: startDate) }
            startTicking()
            screen = .session
        } catch {
            logger.error("Workout recovery failed: \(error.localizedDescription)")
        }
    }

    private func recoverSession() async throws -> HKWorkoutSession? {
        try await withCheckedThrowingContinuation { continuation in
            healthStore.recoverActiveWorkoutSession { session, error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: session)
                }
            }
        }
    }

    // MARK: Session plumbing

    private func attach(session: HKWorkoutSession, builder: HKLiveWorkoutBuilder, configuration: HKWorkoutConfiguration) {
        let dataSource = HKLiveWorkoutDataSource(healthStore: healthStore, workoutConfiguration: configuration)
        if usesCalculatedStepsAndDistance {
            // The stair stepper calculates steps and distance from its level instead.
            dataSource.disableCollection(for: HKQuantityType(.stepCount))
            dataSource.disableCollection(for: HKQuantityType(.distanceWalkingRunning))
        } else {
            // Steps aren't collected by default for these activity types.
            dataSource.enableCollection(for: HKQuantityType(.stepCount), predicate: nil)
        }
        builder.dataSource = dataSource
        session.delegate = self
        builder.delegate = self
        self.session = session
        self.builder = builder
    }

    /// Once a second: refresh elapsed time, credit elevation for the latest interval,
    /// and persist progress for crash recovery.
    /// How often elevation, calculated steps and milestones refresh. Gains are credited per
    /// interval, so a slower tick doesn't change totals; it just updates the display less often.
    private static let tickInterval: Duration = .seconds(2)
    /// How often in-progress workout data is saved for crash recovery.
    private static let persistInterval: TimeInterval = 10

    private func startTicking() {
        tickTask?.cancel()
        tickTask = Task { [weak self] in
            while !Task.isCancelled {
                self?.tick()
                try? await Task.sleep(for: Self.tickInterval)
            }
        }
    }

    private func tick() {
        guard let builder else { return }
        elapsedTime = builder.elapsedTime
        accumulator?.update(setting: setting, distanceMeters: distanceMeters, activeTime: elapsedTime, isActive: isRunning)
        elevationMeters = accumulator?.totalMeters ?? 0
        applyCalculatedStepperTotals()
        checkMilestones()
        // Save for crash recovery at most every 10 seconds; setting and state changes save at once.
        if Date.now.timeIntervalSince(lastPersistDate) >= Self.persistInterval {
            persistActiveWorkout()
        }
    }

    /// The stair stepper derives steps and distance from its level and time rather than
    /// from Apple Health or the pedometer, which can't measure climbing in place.
    private var usesCalculatedStepsAndDistance: Bool { kind == .stairStepper }

    private func applyCalculatedStepperTotals() {
        guard usesCalculatedStepsAndDistance, let accumulator else { return }
        steps = accumulator.totalSteps
        distanceMeters = accumulator.stepperDistanceMeters
    }

    /// Announces the highest newly reached milestone with a banner and a haptic.
    private func checkMilestones() {
        let reached = ElevationMilestone.reachedCount(meters: elevationMeters)
        guard reached > milestonesReached else { return }
        milestonesReached = reached
        celebratedMilestone = ElevationMilestone.all[reached - 1]
        WKInterfaceDevice.current().play(.success)
    }

    private func startPedometer(from date: Date) {
        guard !usesCalculatedStepsAndDistance, CMPedometer.isStepCountingAvailable() else { return }
        pedometer.startUpdates(from: date) { [weak self] data, _ in
            guard let steps = data?.numberOfSteps.doubleValue else { return }
            Task { @MainActor in
                self?.pedometerSteps = steps
                self?.refreshSteps()
            }
        }
    }

    /// Prefer HealthKit's step count; fall back to the pedometer if HealthKit isn't delivering.
    private func refreshSteps() {
        steps = healthKitSteps > 0 ? healthKitSteps : pedometerSteps
    }

    private func handleStateChange(to state: HKWorkoutSessionState, date: Date) {
        logger.info("Workout session state changed to \(state.rawValue).")
        // Credit the time since the last tick under the old state (e.g. right up to a pause)
        // before switching, since ticks are a couple of seconds apart.
        tick()
        sessionState = state
        persistActiveWorkout()
        guard state == .ended else { return }
        endFallbackTask?.cancel()
        Task { await finishWorkout(endDate: date) }
    }

    private func finishWorkout(endDate: Date) async {
        // Runs once, whether triggered by the session ending or by the fallback timer.
        guard !isFinishing else { return }
        isFinishing = true
        guard let builder, let kind else {
            logger.error("Can't save workout: missing builder or workout kind.")
            errorMessage = "The workout couldn't be saved to Health."
            isSaving = false
            clearSnapshot()
            return
        }
        tickTask?.cancel()
        pedometer.stopUpdates()
        isSaving = true
        do {
            if usesCalculatedStepsAndDistance, let startDate {
                try await addCalculatedSamples(to: builder, start: startDate, end: endDate)
            }
            try await builder.endCollection(at: endDate)
            var metadata: [String: Any] = [
                HKMetadataKeyIndoorWorkout: true,
                HKMetadataKeyElevationAscended: HKQuantity(unit: .meter(), doubleValue: elevationMeters),
            ]
            switch kind {
            case .inclineTreadmill: metadata["FalseSummitInclinePercent"] = setting
            case .stairStepper: metadata["FalseSummitStepperLevel"] = setting
            }
            try await builder.addMetadata(metadata)
            savedWorkout = try await builder.finishWorkout()
            logger.info("Workout saved.")
        } catch {
            logger.error("Saving workout failed: \(error.localizedDescription)")
            errorMessage = "The workout couldn't be saved to Health."
        }
        isSaving = false
        clearSnapshot()
    }

    /// Saves the stair stepper's calculated steps and distance with the workout.
    /// Types the user hasn't allowed False Summit to write are skipped, so the
    /// workout itself still saves.
    private func addCalculatedSamples(to builder: HKLiveWorkoutBuilder, start: Date, end: Date) async throws {
        func canWrite(_ identifier: HKQuantityTypeIdentifier) -> Bool {
            let allowed = healthStore.authorizationStatus(for: HKQuantityType(identifier)) == .sharingAuthorized
            if !allowed { logger.info("Not allowed to write \(identifier.rawValue) to Health; skipping.") }
            return allowed
        }
        var samples: [HKSample] = []
        if steps > 0, canWrite(.stepCount) {
            samples.append(HKQuantitySample(
                type: HKQuantityType(.stepCount),
                quantity: HKQuantity(unit: .count(), doubleValue: steps.rounded()),
                start: start, end: end
            ))
        }
        if distanceMeters > 0, canWrite(.distanceWalkingRunning) {
            samples.append(HKQuantitySample(
                type: HKQuantityType(.distanceWalkingRunning),
                quantity: HKQuantity(unit: .meter(), doubleValue: distanceMeters),
                start: start, end: end
            ))
        }
        guard !samples.isEmpty else { return }
        try await builder.addSamples(samples)
    }

    private func updateStatistics(_ update: StatisticsUpdate) {
        // The stair stepper's own steps and distance take precedence over Apple Health's.
        if usesCalculatedStepsAndDistance, update.type == .stepCount || update.type == .distanceWalkingRunning {
            return
        }
        switch update.type {
        case .heartRate:
            heartRate = update.mostRecent ?? heartRate
            averageHeartRate = update.average ?? averageHeartRate
            maxHeartRate = update.maximum ?? maxHeartRate
        case .activeEnergyBurned:
            activeEnergy = update.sum ?? activeEnergy
        case .distanceWalkingRunning:
            distanceMeters = update.sum ?? distanceMeters
        case .stepCount:
            healthKitSteps = update.sum ?? healthKitSteps
            refreshSteps()
        default:
            break
        }
    }

    private func fail(_ message: String) {
        logger.error("\(message)")
        errorMessage = message
        teardown()
        screen = .home
    }

    private func teardown() {
        tickTask?.cancel()
        tickTask = nil
        endFallbackTask?.cancel()
        endFallbackTask = nil
        pedometer.stopUpdates()
        session?.delegate = nil
        builder?.delegate = nil
        session = nil
        builder = nil
        clearSnapshot()
    }

    private func resetMetrics() {
        isFinishing = false
        sessionState = .notStarted
        startDate = nil
        heartRate = 0
        averageHeartRate = 0
        maxHeartRate = 0
        activeEnergy = 0
        distanceMeters = 0
        steps = 0
        healthKitSteps = 0
        pedometerSteps = 0
        elevationMeters = 0
        elapsedTime = 0
        celebratedMilestone = nil
        milestonesReached = 0
        savedWorkout = nil
        isSaving = false
        errorMessage = nil
        accumulator = nil
    }

    // MARK: Persistence for recovery

    private func persistActiveWorkout() {
        guard let kind, let accumulator, session != nil else { return }
        lastPersistDate = .now
        let snapshot = ActiveWorkoutSnapshot(kind: kind, setting: setting, accumulator: accumulator)
        if let data = try? JSONEncoder().encode(snapshot) {
            UserDefaults.standard.set(data, forKey: Self.activeWorkoutKey)
        }
    }

    private func loadSnapshot() -> ActiveWorkoutSnapshot? {
        guard let data = UserDefaults.standard.data(forKey: Self.activeWorkoutKey) else { return nil }
        return try? JSONDecoder().decode(ActiveWorkoutSnapshot.self, from: data)
    }

    private func clearSnapshot() {
        UserDefaults.standard.removeObject(forKey: Self.activeWorkoutKey)
    }
}

/// Plain values pulled out of `HKStatistics` so they can cross to the main actor.
private struct StatisticsUpdate: Sendable {
    let type: HKQuantityTypeIdentifier
    var mostRecent: Double?
    var average: Double?
    var maximum: Double?
    var sum: Double?

    init?(statistics: HKStatistics) {
        let identifier = HKQuantityTypeIdentifier(rawValue: statistics.quantityType.identifier)
        type = identifier
        switch identifier {
        case .heartRate:
            let bpm = HKUnit.count().unitDivided(by: .minute())
            mostRecent = statistics.mostRecentQuantity()?.doubleValue(for: bpm)
            average = statistics.averageQuantity()?.doubleValue(for: bpm)
            maximum = statistics.maximumQuantity()?.doubleValue(for: bpm)
        case .activeEnergyBurned:
            sum = statistics.sumQuantity()?.doubleValue(for: .kilocalorie())
        case .distanceWalkingRunning:
            sum = statistics.sumQuantity()?.doubleValue(for: .meter())
        case .stepCount:
            sum = statistics.sumQuantity()?.doubleValue(for: .count())
        default:
            return nil
        }
    }
}

// MARK: - HKWorkoutSessionDelegate

extension WorkoutManager: HKWorkoutSessionDelegate {
    nonisolated func workoutSession(
        _ workoutSession: HKWorkoutSession,
        didChangeTo toState: HKWorkoutSessionState,
        from fromState: HKWorkoutSessionState,
        date: Date
    ) {
        Task { @MainActor in
            self.handleStateChange(to: toState, date: date)
        }
    }

    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: Error) {
        let message = error.localizedDescription
        Task { @MainActor in
            self.logger.error("Workout session failed: \(message)")
        }
    }
}

// MARK: - HKLiveWorkoutBuilderDelegate

extension WorkoutManager: HKLiveWorkoutBuilderDelegate {
    nonisolated func workoutBuilderDidCollectEvent(_ workoutBuilder: HKLiveWorkoutBuilder) {}

    nonisolated func workoutBuilder(_ workoutBuilder: HKLiveWorkoutBuilder, didCollectDataOf collectedTypes: Set<HKSampleType>) {
        let updates = collectedTypes.compactMap { type -> StatisticsUpdate? in
            guard let quantityType = type as? HKQuantityType,
                  let statistics = workoutBuilder.statistics(for: quantityType) else { return nil }
            return StatisticsUpdate(statistics: statistics)
        }
        Task { @MainActor in
            updates.forEach(self.updateStatistics)
        }
    }
}
