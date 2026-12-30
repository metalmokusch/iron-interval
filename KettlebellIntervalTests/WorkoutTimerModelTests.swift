import XCTest
@testable import KettlebellInterval

@MainActor
final class WorkoutTimerModelTests: XCTestCase {
    func testDisplayDimmingIsOptInByDefault() {
        XCTAssertFalse(makeModel().dimsDisplayDuringSession)
    }

    func testLockScreenCuesAreOptInAndPersisted() {
        let userDefaults = makeUserDefaults()
        XCTAssertFalse(WorkoutTimerModel(userDefaults: userDefaults).lockScreenCuesEnabled)
        userDefaults.set(true, forKey: "lockScreenCuesEnabled")

        XCTAssertTrue(WorkoutTimerModel(userDefaults: userDefaults).lockScreenCuesEnabled)
    }

    func testLockedCuePlannerCreatesOrderedTabataSchedule() throws {
        let events = try LockedCuePlanner.fullSession(
            workSeconds: 20,
            restSeconds: 10,
            roundCount: 2,
            warmupSeconds: 0,
            cooldownSeconds: 0
        )

        XCTAssertEqual(events.map(\.offsetSeconds), [3, 23, 33, 53])
        XCTAssertEqual(events.map(\.message), ["ROUND 1 - GO", "REST", "ROUND 2 - GO", "DONE"])
        XCTAssertEqual(events.map(\.sound), [.start, .end, .start, .end])
    }

    func testLockedCuePlannerStartsWorkAfterWarmupWithoutExtraCountdown() throws {
        let events = try LockedCuePlanner.fullSession(
            workSeconds: 20,
            restSeconds: 10,
            roundCount: 1,
            warmupSeconds: 12,
            cooldownSeconds: 10
        )

        XCTAssertEqual(events.map(\.offsetSeconds), [12, 32, 42])
        XCTAssertEqual(events.map(\.message), ["ROUND 1 - GO", "COOL DOWN", "DONE"])
    }

    func testLockedCuePlannerHonorsSixtyNotificationLimit() throws {
        let maximumPlan = try LockedCuePlanner.fullSession(
            workSeconds: 1,
            restSeconds: 1,
            roundCount: 30,
            warmupSeconds: 0,
            cooldownSeconds: 0
        )
        XCTAssertEqual(maximumPlan.count, LockedCuePlanner.maximumEvents)

        XCTAssertThrowsError(
            try LockedCuePlanner.fullSession(
                workSeconds: 1,
                restSeconds: 1,
                roundCount: 31,
                warmupSeconds: 0,
                cooldownSeconds: 0
            )
        )
    }

    func testLockedCuePlannerResumesFromPausedRestWithoutStaleStartCue() throws {
        let events = try LockedCuePlanner.remainingSession(
            phase: .paused,
            pausedPhase: .rest,
            currentRound: 1,
            remainingSeconds: 5,
            workSeconds: 20,
            restSeconds: 10,
            roundCount: 2,
            cooldownSeconds: 0
        )

        XCTAssertEqual(events.map(\.offsetSeconds), [5, 25])
        XCTAssertEqual(events.map(\.message), ["ROUND 2 - GO", "DONE"])
    }

    func testLockedCuePlannerKeepsFinalWorkAndCooldownCuesWhenResuming() throws {
        let events = try LockedCuePlanner.remainingSession(
            phase: .work,
            pausedPhase: nil,
            currentRound: 2,
            remainingSeconds: 7,
            workSeconds: 20,
            restSeconds: 10,
            roundCount: 2,
            cooldownSeconds: 5
        )

        XCTAssertEqual(events.map(\.offsetSeconds), [7, 12])
        XCTAssertEqual(events.map(\.message), ["COOL DOWN", "DONE"])
    }

    func testTimerDisplayUsesHoursForLongIntervalsAndClampsNegativeValues() {
        XCTAssertEqual(TimerDisplayFormatter.string(for: 3_599), "59:59")
        XCTAssertEqual(TimerDisplayFormatter.string(for: 3_600), "1:00:00")
        XCTAssertEqual(TimerDisplayFormatter.string(for: 86_399), "23:59:59")
        XCTAssertEqual(TimerDisplayFormatter.string(for: -1), "00:00")
    }

    func testConfigurationPersistsAcrossModelInstances() {
        let userDefaults = makeUserDefaults()
        let model = WorkoutTimerModel(userDefaults: userDefaults)
        model.workSeconds = 45
        model.restSeconds = 15
        model.roundCount = 12
        model.warmupSeconds = 60
        model.cooldownSeconds = 30
        model.usesVoice = true
        model.dimsDisplayDuringSession = true

        let restored = WorkoutTimerModel(userDefaults: userDefaults)

        XCTAssertEqual(restored.workSeconds, 45)
        XCTAssertEqual(restored.restSeconds, 15)
        XCTAssertEqual(restored.roundCount, 12)
        XCTAssertEqual(restored.warmupSeconds, 60)
        XCTAssertEqual(restored.cooldownSeconds, 30)
        XCTAssertTrue(restored.usesVoice)
        XCTAssertTrue(restored.dimsDisplayDuringSession)
    }

    func testPersistedConfigurationIsClampedWhenLoaded() {
        let userDefaults = makeUserDefaults()
        userDefaults.set(Int.max, forKey: "workSeconds")
        userDefaults.set(Int.min, forKey: "restSeconds")
        userDefaults.set(Int.max, forKey: "roundCount")

        let model = WorkoutTimerModel(userDefaults: userDefaults)

        XCTAssertEqual(model.workSeconds, WorkoutTimerModel.maximumIntervalSeconds)
        XCTAssertEqual(model.restSeconds, 1)
        XCTAssertEqual(model.roundCount, WorkoutTimerModel.maximumRounds)
    }

    func testResetReturnsSessionToReadyState() {
        let model = makeModel()
        model.start()

        model.reset()

        XCTAssertEqual(model.phase, .ready)
        XCTAssertEqual(model.remainingSeconds, 0)
        XCTAssertEqual(model.currentRound, 0)
    }

    func testSessionMovesThroughWorkAndRestForEveryRound() {
        let clock = TestClock()
        let model = makeModel(now: { clock.time })
        model.workSeconds = 1
        model.restSeconds = 1
        model.roundCount = 2
        model.start()

        clock.time = 103
        model.updateClock()
        XCTAssertEqual(model.phase, .work)
        XCTAssertEqual(model.currentRound, 1)

        clock.time = 104
        model.updateClock()
        XCTAssertEqual(model.phase, .rest)

        clock.time = 105
        model.updateClock()
        XCTAssertEqual(model.phase, .work)
        XCTAssertEqual(model.currentRound, 2)

        clock.time = 106
        model.updateClock()
        XCTAssertEqual(model.phase, .complete)
    }

    func testPauseAndResumeKeepCountdownPhase() {
        let model = makeModel()
        model.start()

        model.pauseOrResume()
        XCTAssertEqual(model.phase, .paused)

        model.pauseOrResume()
        XCTAssertEqual(model.phase, .countdown)

        model.reset()
    }

    func testWarmupAndCooldownSurroundTheWorkInterval() {
        let clock = TestClock()
        let model = makeModel(now: { clock.time })
        model.workSeconds = 1
        model.roundCount = 1
        model.warmupSeconds = 2
        model.cooldownSeconds = 3
        model.start()

        XCTAssertEqual(model.phase, .warmup)
        XCTAssertEqual(model.remainingSeconds, 2)

        clock.time = 102
        model.updateClock()
        XCTAssertEqual(model.phase, .work)

        clock.time = 103
        model.updateClock()
        XCTAssertEqual(model.phase, .cooldown)

        clock.time = 106
        model.updateClock()
        XCTAssertEqual(model.phase, .complete)
    }

    func testNoWarmupStartsWithThreeSecondCountdown() {
        let clock = TestClock()
        let model = makeModel(now: { clock.time })
        model.start()

        XCTAssertEqual(model.phase, .countdown)
        XCTAssertEqual(model.remainingSeconds, 3)

        clock.time = 103
        model.updateClock()
        XCTAssertEqual(model.phase, .work)
    }

    func testDelayedClockUpdateCatchesUpWithoutExtendingWorkout() {
        let clock = TestClock()
        let model = makeModel(now: { clock.time })
        model.workSeconds = 1
        model.restSeconds = 1
        model.roundCount = 2
        model.start()

        clock.time = 107
        model.updateClock()

        XCTAssertEqual(model.phase, .complete)
        XCTAssertEqual(model.remainingSeconds, 0)
    }

    func testStartClampsInvalidProgrammaticConfiguration() {
        let model = makeModel()
        model.workSeconds = Int.max
        model.restSeconds = Int.min
        model.roundCount = Int.max
        model.warmupSeconds = Int.min
        model.cooldownSeconds = Int.max

        model.start()

        XCTAssertEqual(model.workSeconds, WorkoutTimerModel.maximumIntervalSeconds)
        XCTAssertEqual(model.restSeconds, 1)
        XCTAssertEqual(model.roundCount, WorkoutTimerModel.maximumRounds)
        XCTAssertEqual(model.warmupSeconds, 0)
        XCTAssertEqual(model.cooldownSeconds, WorkoutTimerModel.maximumIntervalSeconds)
        model.reset()
    }

    func testMaximumRoundSessionFastForwardsInConstantWork() {
        let clock = TestClock()
        let model = makeModel(now: { clock.time })
        model.workSeconds = WorkoutTimerModel.maximumIntervalSeconds
        model.restSeconds = WorkoutTimerModel.maximumIntervalSeconds
        model.roundCount = WorkoutTimerModel.maximumRounds
        model.start()

        let firstWorkStart: TimeInterval = 103
        let finalWorkStart = firstWorkStart
            + Double(WorkoutTimerModel.maximumRounds - 1)
            * Double(WorkoutTimerModel.maximumIntervalSeconds * 2)
        clock.time = finalWorkStart + 0.25
        model.updateClock()

        XCTAssertEqual(model.phase, .work)
        XCTAssertEqual(model.currentRound, WorkoutTimerModel.maximumRounds)
        XCTAssertEqual(model.remainingSeconds, WorkoutTimerModel.maximumIntervalSeconds)
    }

    private func makeModel(now: (() -> TimeInterval)? = nil) -> WorkoutTimerModel {
        WorkoutTimerModel(now: now, userDefaults: makeUserDefaults())
    }

    private func makeUserDefaults() -> UserDefaults {
        let suiteName = "WorkoutTimerModelTests.\(UUID().uuidString)"
        let userDefaults = UserDefaults(suiteName: suiteName)!
        addTeardownBlock {
            userDefaults.removePersistentDomain(forName: suiteName)
        }
        return userDefaults
    }
}

@MainActor
private final class TestClock {
    var time: TimeInterval = 100
}
