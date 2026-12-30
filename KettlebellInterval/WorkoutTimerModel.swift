import AVFoundation
import Combine
import Foundation
import UserNotifications

enum TimerPhase: Equatable {
    case ready
    case countdown
    case warmup
    case work
    case rest
    case cooldown
    case complete
    case paused

    var title: String {
        switch self {
        case .ready: "READY"
        case .countdown: "GET SET"
        case .warmup: "WARM UP"
        case .work: "FIRE"
        case .rest: "CALM"
        case .cooldown: "COOL DOWN"
        case .complete: "SESSION COMPLETE"
        case .paused: "PAUSED"
        }
    }
}

enum LockedCueSound: String, Equatable {
    case start = "IronIntervalStart.wav"
    case end = "IronIntervalEnd.wav"
}

struct LockedCueEvent: Equatable {
    let offsetSeconds: Int
    let message: String
    let sound: LockedCueSound
}

enum LockedCuePlanningError: Error {
    case tooManyEvents
}

enum LockedCuePlanner {
    static let maximumEvents = 60

    static func fullSession(
        workSeconds: Int,
        restSeconds: Int,
        roundCount: Int,
        warmupSeconds: Int,
        cooldownSeconds: Int
    ) throws -> [LockedCueEvent] {
        let firstWorkStart = warmupSeconds > 0 ? warmupSeconds : 3
        var events: [LockedCueEvent] = []
        try append("ROUND 1 - GO", sound: .start, at: firstWorkStart, to: &events)
        try appendFutureRounds(
            startingRound: 1,
            workStartOffset: firstWorkStart,
            workSeconds: workSeconds,
            restSeconds: restSeconds,
            roundCount: roundCount,
            cooldownSeconds: cooldownSeconds,
            to: &events
        )
        return events
    }

    static func remainingSession(
        phase: TimerPhase,
        pausedPhase: TimerPhase?,
        currentRound: Int,
        remainingSeconds: Int,
        workSeconds: Int,
        restSeconds: Int,
        roundCount: Int,
        cooldownSeconds: Int
    ) throws -> [LockedCueEvent] {
        let phase = phase == .paused ? (pausedPhase ?? .ready) : phase
        var events: [LockedCueEvent] = []
        let offset = max(0, remainingSeconds)
        let round = max(1, currentRound)

        switch phase {
        case .countdown, .warmup:
            try append("ROUND \(round) - GO", sound: .start, at: offset, to: &events)
            try appendFutureRounds(
                startingRound: round,
                workStartOffset: offset,
                workSeconds: workSeconds,
                restSeconds: restSeconds,
                roundCount: roundCount,
                cooldownSeconds: cooldownSeconds,
                to: &events
            )
        case .work:
            let workEnd = offset
            if round < roundCount {
                try append("REST", sound: .end, at: workEnd, to: &events)
                let nextWorkStart = workEnd + restSeconds
                try append("ROUND \(round + 1) - GO", sound: .start, at: nextWorkStart, to: &events)
                try appendFutureRounds(
                    startingRound: round + 1,
                    workStartOffset: nextWorkStart,
                    workSeconds: workSeconds,
                    restSeconds: restSeconds,
                    roundCount: roundCount,
                    cooldownSeconds: cooldownSeconds,
                    to: &events
                )
            } else {
                try appendCompletion(
                    workEnd: workEnd,
                    cooldownSeconds: cooldownSeconds,
                    to: &events
                )
            }
        case .rest:
            let nextWorkStart = offset
            try append("ROUND \(round + 1) - GO", sound: .start, at: nextWorkStart, to: &events)
            try appendFutureRounds(
                startingRound: round + 1,
                workStartOffset: nextWorkStart,
                workSeconds: workSeconds,
                restSeconds: restSeconds,
                roundCount: roundCount,
                cooldownSeconds: cooldownSeconds,
                to: &events
            )
        case .cooldown:
            try append("DONE", sound: .end, at: offset, to: &events)
        case .ready, .complete, .paused:
            break
        }

        return events
    }

    private static func appendFutureRounds(
        startingRound: Int,
        workStartOffset: Int,
        workSeconds: Int,
        restSeconds: Int,
        roundCount: Int,
        cooldownSeconds: Int,
        to events: inout [LockedCueEvent]
    ) throws {
        guard startingRound <= roundCount else { return }
        var offset = workStartOffset
        for round in startingRound...roundCount {
            offset += workSeconds
            if round < roundCount {
                try append("REST", sound: .end, at: offset, to: &events)
                offset += restSeconds
                try append("ROUND \(round + 1) - GO", sound: .start, at: offset, to: &events)
            } else {
                try appendCompletion(workEnd: offset, cooldownSeconds: cooldownSeconds, to: &events)
            }
        }
    }

    private static func appendCompletion(
        workEnd: Int,
        cooldownSeconds: Int,
        to events: inout [LockedCueEvent]
    ) throws {
        if cooldownSeconds > 0 {
            try append("COOL DOWN", sound: .end, at: workEnd, to: &events)
            try append("DONE", sound: .end, at: workEnd + cooldownSeconds, to: &events)
        } else {
            try append("DONE", sound: .end, at: workEnd, to: &events)
        }
    }

    private static func append(
        _ message: String,
        sound: LockedCueSound,
        at offsetSeconds: Int,
        to events: inout [LockedCueEvent]
    ) throws {
        events.append(LockedCueEvent(offsetSeconds: offsetSeconds, message: message, sound: sound))
        guard events.count <= maximumEvents else {
            throw LockedCuePlanningError.tooManyEvents
        }
    }
}

private enum LockedCueNotificationError: Error {
    case authorizationUnavailable
    case cueTimePassed
}

private actor LockedCueNotificationScheduler {
    static let shared = LockedCueNotificationScheduler()

    private let center = UNUserNotificationCenter.current()
    private var activeScheduleID: UUID?
    private var latestScheduleRevision = 0

    func requestAuthorization() async throws -> Bool {
        let currentSettings = await center.notificationSettings()
        if currentSettings.authorizationStatus == .notDetermined {
            _ = try await center.requestAuthorization(options: [.alert, .sound])
        }

        let settings = await center.notificationSettings()
        return settings.authorizationStatus == .authorized
            && settings.alertSetting == .enabled
            && settings.soundSetting == .enabled
    }

    func schedule(_ events: [LockedCueEvent], from startDate: Date, id: UUID, revision: Int) async throws {
        guard revision > latestScheduleRevision else { return }
        latestScheduleRevision = revision
        activeScheduleID = id
        center.removeAllPendingNotificationRequests()

        let identifiers = events.indices.map { "\(id.uuidString).\($0)" }
        do {
            try await MainActor.run {
                try AudioCuePlayer.installNotificationSounds()
            }
            let settings = await center.notificationSettings()
            guard settings.authorizationStatus == .authorized,
                  settings.alertSetting == .enabled,
                  settings.soundSetting == .enabled else {
                throw LockedCueNotificationError.authorizationUnavailable
            }

            for (index, event) in events.enumerated() {
                guard activeScheduleID == id, latestScheduleRevision == revision else {
                    center.removePendingNotificationRequests(withIdentifiers: identifiers)
                    return
                }

                let fireDate = startDate.addingTimeInterval(TimeInterval(event.offsetSeconds))
                guard fireDate > Date() else {
                    throw LockedCueNotificationError.cueTimePassed
                }

                let content = UNMutableNotificationContent()
                content.title = "IRON / INTERVAL"
                content.body = event.message
                content.sound = UNNotificationSound(named: UNNotificationSoundName(rawValue: event.sound.rawValue))

                let components = Calendar.current.dateComponents(
                    [.year, .month, .day, .hour, .minute, .second],
                    from: fireDate
                )
                let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
                let request = UNNotificationRequest(
                    identifier: identifiers[index],
                    content: content,
                    trigger: trigger
                )
                try await center.add(request)
            }
        } catch {
            center.removePendingNotificationRequests(withIdentifiers: identifiers)
            throw error
        }
    }

    func cancel(revision: Int) {
        guard revision > latestScheduleRevision else { return }
        latestScheduleRevision = revision
        activeScheduleID = nil
        center.removeAllPendingNotificationRequests()
        center.removeAllDeliveredNotifications()
    }
}

@MainActor
final class WorkoutTimerModel: ObservableObject {
    static let maximumIntervalSeconds = 86_399
    static let maximumRounds = 999_999

    @Published var workSeconds = 20 { didSet { persistConfigurationIfReady() } }
    @Published var restSeconds = 10 { didSet { persistConfigurationIfReady() } }
    @Published var roundCount = 8 { didSet { persistConfigurationIfReady() } }
    @Published var warmupSeconds = 0 { didSet { persistConfigurationIfReady() } }
    @Published var cooldownSeconds = 0 { didSet { persistConfigurationIfReady() } }
    @Published var usesVoice = false { didSet { persistConfigurationIfReady() } }
    @Published var dimsDisplayDuringSession = false { didSet { persistConfigurationIfReady() } }
    @Published private(set) var lockScreenCuesEnabled = false { didSet { persistConfigurationIfReady() } }
    @Published var lockScreenCueMessage: String?
    @Published var lockScreenCueMessageIsAlert = false
    @Published var lockScreenCueShouldOpenSettings = false
    @Published private(set) var phase: TimerPhase = .ready
    @Published private(set) var remainingSeconds = 0
    @Published private(set) var currentRound = 0

    private let cues = AudioCuePlayer()
    private let userDefaults: UserDefaults
    private let now: () -> TimeInterval
    private var isLoadingConfiguration = true
    private var timer: Timer?
    private var deadline: TimeInterval?
    private var pausedPhase: TimerPhase?
    private var lockScreenCueScheduleID = UUID()
    private var lockScreenCueScheduleRevision = 0
    private var lockScreenCuePreferenceGeneration = 0
    private var lockScreenCueSchedulingUnavailable = false

    init(now suppliedClock: (() -> TimeInterval)? = nil, userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults
        let clock = ContinuousClock()
        let origin = clock.now
        now = suppliedClock ?? {
            let elapsed = origin.duration(to: clock.now)
            return Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) / 1e18
        }
        workSeconds = Self.loadInteger("workSeconds", defaultValue: 20, range: 1...Self.maximumIntervalSeconds, from: userDefaults)
        restSeconds = Self.loadInteger("restSeconds", defaultValue: 10, range: 1...Self.maximumIntervalSeconds, from: userDefaults)
        roundCount = Self.loadInteger("roundCount", defaultValue: 8, range: 1...Self.maximumRounds, from: userDefaults)
        warmupSeconds = Self.loadInteger("warmupSeconds", defaultValue: 0, range: 0...Self.maximumIntervalSeconds, from: userDefaults)
        cooldownSeconds = Self.loadInteger("cooldownSeconds", defaultValue: 0, range: 0...Self.maximumIntervalSeconds, from: userDefaults)
        usesVoice = userDefaults.bool(forKey: "usesVoice")
        dimsDisplayDuringSession = userDefaults.bool(forKey: "dimsDisplayDuringSession")
        lockScreenCuesEnabled = userDefaults.bool(forKey: "lockScreenCuesEnabled")
        isLoadingConfiguration = false
    }

    var isSessionActive: Bool {
        phase != .ready && phase != .complete
    }

    func start() {
        guard phase == .ready || phase == .complete else { return }
        lockScreenCueSchedulingUnavailable = false
        lockScreenCueMessage = nil
        workSeconds = min(Self.maximumIntervalSeconds, max(1, workSeconds))
        restSeconds = min(Self.maximumIntervalSeconds, max(1, restSeconds))
        roundCount = min(Self.maximumRounds, max(1, roundCount))
        warmupSeconds = min(Self.maximumIntervalSeconds, max(0, warmupSeconds))
        cooldownSeconds = min(Self.maximumIntervalSeconds, max(0, cooldownSeconds))
        currentRound = 1
        if warmupSeconds > 0 {
            beginTimedPhase(.warmup, duration: warmupSeconds)
        } else {
            beginTimedPhase(.countdown, duration: 3)
            announceCountdown(3)
        }
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] firedTimer in
            guard self != nil else {
                firedTimer.invalidate()
                return
            }
            Task { @MainActor in
                self?.updateClock()
            }
        }
        timer?.tolerance = 0.1
        scheduleLockScreenCueAlerts()
    }

    func pauseOrResume() {
        if phase == .paused {
            guard let pausedPhase else { return }
            phase = pausedPhase
            deadline = now() + TimeInterval(remainingSeconds)
            self.pausedPhase = nil
            scheduleLockScreenCueAlerts()
        } else if isSessionActive {
            updateClock()
            guard let deadline, isSessionActive else { return }
            remainingSeconds = max(0, Int(ceil(deadline - now())))
            pausedPhase = phase
            phase = .paused
            self.deadline = nil
            cancelLockScreenCueAlerts()
        }
    }

    func reset() {
        timer?.invalidate()
        timer = nil
        deadline = nil
        pausedPhase = nil
        phase = .ready
        remainingSeconds = 0
        currentRound = 0
        lockScreenCueSchedulingUnavailable = false
        lockScreenCueMessage = nil
        lockScreenCueMessageIsAlert = false
        lockScreenCueShouldOpenSettings = false
        cancelLockScreenCueAlerts()
    }

    func skipPhase() {
        guard isSessionActive, phase != .paused else { return }
        updateClock()
        guard isSessionActive, phase != .paused else { return }
        advanceAfterCurrentPhase()
        if isSessionActive {
            scheduleLockScreenCueAlerts()
        } else {
            cancelLockScreenCueAlerts()
        }
    }

    func setLockScreenCuesEnabled(_ enabled: Bool) {
        lockScreenCuePreferenceGeneration += 1
        let preferenceGeneration = lockScreenCuePreferenceGeneration

        guard enabled else {
            lockScreenCuesEnabled = false
            lockScreenCueMessage = nil
            lockScreenCueMessageIsAlert = false
            lockScreenCueShouldOpenSettings = false
            lockScreenCueSchedulingUnavailable = false
            cancelLockScreenCueAlerts()
            return
        }

        Task {
            do {
                let isAuthorized = try await LockedCueNotificationScheduler.shared.requestAuthorization()
                guard preferenceGeneration == lockScreenCuePreferenceGeneration else { return }
                guard isAuthorized else {
                    lockScreenCueMessage = "Allow Iron Interval notifications, alerts, and sounds in Settings. The timer still works while the app is open."
                    lockScreenCueMessageIsAlert = true
                    lockScreenCueShouldOpenSettings = true
                    lockScreenCuesEnabled = false
                    return
                }
                lockScreenCuesEnabled = true
                lockScreenCueMessage = nil
                lockScreenCueMessageIsAlert = false
                lockScreenCueShouldOpenSettings = false
            } catch {
                guard preferenceGeneration == lockScreenCuePreferenceGeneration else { return }
                NSLog("Kettlebell Interval notification authorization failed: %@", String(describing: error))
                lockScreenCueMessage = "Notification access could not be checked. Try again in Settings; the timer still works while the app is open."
                lockScreenCueMessageIsAlert = true
                lockScreenCueShouldOpenSettings = true
                lockScreenCuesEnabled = false
            }
        }
    }

    private func beginTimedPhase(
        _ newPhase: TimerPhase,
        duration: Int,
        startAt: TimeInterval? = nil,
        cueDelay: TimeInterval = 0,
        announceWorkStart: Bool = true,
        shouldAnnounce: Bool = true
    ) {
        phase = newPhase
        remainingSeconds = duration
        deadline = (startAt ?? now()) + TimeInterval(duration)
        guard shouldAnnounce else { return }

        switch newPhase {
        case .warmup:
            announce("Warm-up", delay: cueDelay)
        case .work:
            if !usesVoice || announceWorkStart {
                announce("Go!", delay: cueDelay)
            }
        case .rest:
            announce("Rest!", delay: cueDelay)
        case .cooldown:
            announce("Cool down", delay: cueDelay)
        default:
            break
        }
    }

    func updateClock() {
        guard phase != .paused, let deadline else { return }
        let previousPhase = phase
        let previousRound = currentRound
        let currentTime = now()
        if currentTime >= deadline {
            let shouldAnnounce = currentTime - deadline < 1.5
            switch phase {
            case .countdown:
                if warmupSeconds > 0 {
                    beginTimedPhase(.warmup, duration: warmupSeconds, startAt: deadline, shouldAnnounce: shouldAnnounce)
                } else {
                    beginTimedPhase(
                        .work,
                        duration: workSeconds,
                        startAt: deadline,
                        announceWorkStart: !usesVoice,
                        shouldAnnounce: shouldAnnounce
                    )
                }
            case .warmup:
                beginTimedPhase(.work, duration: workSeconds, startAt: deadline, shouldAnnounce: shouldAnnounce)
            case .work:
                reconcileRepeatedRounds(
                    startingAt: deadline - TimeInterval(workSeconds),
                    startingRound: currentRound,
                    currentTime: currentTime
                )
            case .rest:
                reconcileRepeatedRounds(
                    startingAt: deadline,
                    startingRound: currentRound + 1,
                    currentTime: currentTime
                )
            case .cooldown:
                finishSession(shouldAnnounce: shouldAnnounce)
            case .paused, .ready, .complete:
                break
            }

            if let nextDeadline = self.deadline, currentTime >= nextDeadline, phase != .complete {
                updateClock()
                return
            }
        }

        if phase != previousPhase || currentRound != previousRound {
            if isSessionActive {
                scheduleLockScreenCueAlerts()
            } else {
                cancelLockScreenCueAlerts()
            }
        }

        guard let activeDeadline = self.deadline else { return }
        let displayedSeconds = Int(ceil(activeDeadline - currentTime))
        if displayedSeconds != remainingSeconds {
            remainingSeconds = displayedSeconds
            if phase == .countdown {
                announceCountdown(displayedSeconds)
            }
        }
    }

    private func reconcileRepeatedRounds(
        startingAt firstWorkStart: TimeInterval,
        startingRound firstRound: Int,
        currentTime: TimeInterval
    ) {
        guard firstRound <= roundCount else {
            finishSession(shouldAnnounce: false)
            return
        }

        let workDuration = TimeInterval(workSeconds)
        let restDuration = TimeInterval(restSeconds)
        let cycleDuration = workDuration + restDuration
        let finalWorkStart = firstWorkStart + Double(roundCount - firstRound) * cycleDuration
        let finalWorkEnd = finalWorkStart + workDuration

        if currentTime >= finalWorkEnd {
            let shouldAnnounce = currentTime - finalWorkEnd < 1.5
            if shouldAnnounce {
                markWorkEnd(shouldAnnounce: true)
            }
            if cooldownSeconds > 0 {
                beginTimedPhase(
                    .cooldown,
                    duration: cooldownSeconds,
                    startAt: finalWorkEnd,
                    cueDelay: shouldAnnounce ? 0.75 : 0,
                    shouldAnnounce: shouldAnnounce
                )
            } else {
                finishSession(shouldAnnounce: shouldAnnounce && usesVoice)
            }
            return
        }

        let elapsed = currentTime - firstWorkStart
        let roundOffset = floor(elapsed / cycleDuration)
        let roundStart = firstWorkStart + roundOffset * cycleDuration
        let round = firstRound + Int(roundOffset)
        let elapsedInRound = currentTime - roundStart

        currentRound = round
        if elapsedInRound < workDuration {
            beginTimedPhase(
                .work,
                duration: workSeconds,
                startAt: roundStart,
                shouldAnnounce: elapsedInRound < 1.5
            )
        } else {
            let restStart = roundStart + workDuration
            let recentWorkEnd = currentTime - restStart < 1.5
            if recentWorkEnd {
                markWorkEnd(shouldAnnounce: true)
            }
            beginTimedPhase(
                .rest,
                duration: restSeconds,
                startAt: restStart,
                cueDelay: recentWorkEnd ? 0.75 : 0,
                shouldAnnounce: currentTime - restStart < 1.5
            )
        }
    }

    private func advanceAfterCurrentPhase(startAt: TimeInterval? = nil, shouldAnnounce: Bool = true) {
        let nextStart = startAt ?? now()
        deadline = nil

        switch phase {
        case .countdown:
            if warmupSeconds > 0 {
                beginTimedPhase(.warmup, duration: warmupSeconds, startAt: nextStart, shouldAnnounce: shouldAnnounce)
            } else {
                beginTimedPhase(
                    .work,
                    duration: workSeconds,
                    startAt: nextStart,
                    announceWorkStart: !usesVoice,
                    shouldAnnounce: shouldAnnounce
                )
            }
        case .warmup:
            beginTimedPhase(.work, duration: workSeconds, startAt: nextStart, shouldAnnounce: shouldAnnounce)
        case .work:
            markWorkEnd(shouldAnnounce: shouldAnnounce)
            if currentRound < roundCount {
                beginTimedPhase(
                    .rest,
                    duration: restSeconds,
                    startAt: nextStart,
                    cueDelay: shouldAnnounce ? 0.75 : 0,
                    shouldAnnounce: shouldAnnounce
                )
            } else if cooldownSeconds > 0 {
                beginTimedPhase(
                    .cooldown,
                    duration: cooldownSeconds,
                    startAt: nextStart,
                    cueDelay: shouldAnnounce ? 0.75 : 0,
                    shouldAnnounce: shouldAnnounce
                )
            } else {
                finishSession(shouldAnnounce: shouldAnnounce)
            }
        case .rest:
            currentRound += 1
            beginTimedPhase(.work, duration: workSeconds, startAt: nextStart, shouldAnnounce: shouldAnnounce)
        case .cooldown:
            finishSession(shouldAnnounce: shouldAnnounce)
        case .paused, .ready, .complete:
            break
        }
    }

    private func finishSession(shouldAnnounce: Bool = true) {
        phase = .complete
        remainingSeconds = 0
        deadline = nil
        pausedPhase = nil
        timer?.invalidate()
        timer = nil
        cancelLockScreenCueAlerts()
        if usesVoice && shouldAnnounce {
            cues.speak("Done! Congratulations!")
        }
    }

    private func scheduleLockScreenCueAlerts() {
        guard lockScreenCuesEnabled, isSessionActive, !lockScreenCueSchedulingUnavailable else {
            if !lockScreenCuesEnabled || !isSessionActive {
                cancelLockScreenCueAlerts()
            }
            return
        }

        let events: [LockedCueEvent]
        do {
            events = try LockedCuePlanner.remainingSession(
                phase: phase,
                pausedPhase: pausedPhase,
                currentRound: currentRound,
                remainingSeconds: remainingSeconds,
                workSeconds: workSeconds,
                restSeconds: restSeconds,
                roundCount: roundCount,
                cooldownSeconds: cooldownSeconds
            )
        } catch LockedCuePlanningError.tooManyEvents {
            lockScreenCueSchedulingUnavailable = true
            lockScreenCueMessage = "This session needs more than 60 lock-screen alerts. Reduce the rounds or keep the app open; the foreground timer is unaffected."
            lockScreenCueMessageIsAlert = false
            lockScreenCueShouldOpenSettings = false
            cancelLockScreenCueAlerts()
            return
        } catch {
            lockScreenCueSchedulingUnavailable = true
            lockScreenCueMessage = "Lock-screen cues could not be planned. The foreground timer is unaffected."
            lockScreenCueMessageIsAlert = false
            lockScreenCueShouldOpenSettings = false
            NSLog("Kettlebell Interval lock-screen cue planning failed: %@", String(describing: error))
            cancelLockScreenCueAlerts()
            return
        }

        guard !events.isEmpty else {
            cancelLockScreenCueAlerts()
            return
        }

        let scheduleID = UUID()
        lockScreenCueScheduleID = scheduleID
        lockScreenCueScheduleRevision += 1
        let scheduleRevision = lockScreenCueScheduleRevision
        Task {
            do {
                try await LockedCueNotificationScheduler.shared.schedule(
                    events,
                    from: Date(),
                    id: scheduleID,
                    revision: scheduleRevision
                )
            } catch LockedCueNotificationError.authorizationUnavailable {
                guard scheduleID == lockScreenCueScheduleID else { return }
                lockScreenCueSchedulingUnavailable = true
                lockScreenCueMessage = "Notifications, alerts, and sounds must be enabled in Settings for lock-screen cues. The foreground timer is unaffected."
                lockScreenCueMessageIsAlert = false
                lockScreenCueShouldOpenSettings = false
                NSLog("Kettlebell Interval lock-screen cues are not authorized")
            } catch LockedCueNotificationError.cueTimePassed {
                guard scheduleID == lockScreenCueScheduleID else { return }
                lockScreenCueSchedulingUnavailable = true
                lockScreenCueMessage = "iOS could not queue the next lock-screen cue in time. Keep the app open; the foreground timer is unaffected."
                lockScreenCueMessageIsAlert = false
                lockScreenCueShouldOpenSettings = false
                NSLog("Kettlebell Interval lock-screen cue scheduling missed a cue deadline")
            } catch {
                guard scheduleID == lockScreenCueScheduleID else { return }
                lockScreenCueSchedulingUnavailable = true
                lockScreenCueMessage = "iOS could not schedule lock-screen cues. Keep the app open; the foreground timer is unaffected."
                lockScreenCueMessageIsAlert = false
                lockScreenCueShouldOpenSettings = false
                NSLog("Kettlebell Interval lock-screen cue scheduling failed: %@", String(describing: error))
            }
        }
    }

    private func cancelLockScreenCueAlerts() {
        lockScreenCueScheduleID = UUID()
        lockScreenCueScheduleRevision += 1
        let scheduleRevision = lockScreenCueScheduleRevision
        Task {
            await LockedCueNotificationScheduler.shared.cancel(revision: scheduleRevision)
        }
    }

    private func saveConfiguration() {
        userDefaults.set(workSeconds, forKey: "workSeconds")
        userDefaults.set(restSeconds, forKey: "restSeconds")
        userDefaults.set(roundCount, forKey: "roundCount")
        userDefaults.set(warmupSeconds, forKey: "warmupSeconds")
        userDefaults.set(cooldownSeconds, forKey: "cooldownSeconds")
        userDefaults.set(usesVoice, forKey: "usesVoice")
        userDefaults.set(dimsDisplayDuringSession, forKey: "dimsDisplayDuringSession")
        userDefaults.set(lockScreenCuesEnabled, forKey: "lockScreenCuesEnabled")
    }

    private func persistConfigurationIfReady() {
        guard !isLoadingConfiguration else { return }
        saveConfiguration()
    }

    private static func loadInteger(
        _ key: String,
        defaultValue: Int,
        range: ClosedRange<Int>,
        from userDefaults: UserDefaults
    ) -> Int {
        guard userDefaults.object(forKey: key) != nil else { return defaultValue }
        return min(range.upperBound, max(range.lowerBound, userDefaults.integer(forKey: key)))
    }

    private func announceCountdown(_ count: Int) {
        if usesVoice {
            switch count {
            case 3: cues.speak("Ready")
            case 2: cues.speak("Set")
            case 1: cues.speak("Go")
            default: break
            }
        } else {
            cues.playShortTone()
        }
    }

    private func announce(_ words: String, delay: TimeInterval = 0) {
        if usesVoice {
            cues.speak(words)
        } else {
            cues.playStartSignal(delay: delay)
        }
    }

    private func markWorkEnd(shouldAnnounce: Bool) {
        if !usesVoice && shouldAnnounce {
            cues.playLongTone()
        }
    }
}

private final class AudioCuePlayer: NSObject, AVAudioPlayerDelegate, AVSpeechSynthesizerDelegate {
    private static let audioQueue = DispatchQueue(label: "com.luhalyadam.KettlebellInterval.audio", qos: .userInitiated)
    private let speech = AVSpeechSynthesizer()
    private var players: [AVAudioPlayer] = []
    private var pendingSpeechCount = 0
    private var pendingToneCount = 0
    private var audioSessionIsActive = false
    private static let startTone = waveData(frequency: 1_050, duration: 0.075)
    private static let endTone = waveData(frequency: 420, duration: 0.65)
    private static let notificationStartTone = waveData(frequency: 1_050, duration: 0.075, pulseCount: 3)

    override init() {
        super.init()
        speech.delegate = self
    }

    func speak(_ text: String) {
        Self.audioQueue.async { [weak self] in
            guard let self else { return }
            pendingSpeechCount += 1
            activateAudioSession()
            let utterance = AVSpeechUtterance(string: text)
            utterance.voice = AVSpeechSynthesisVoice.speechVoices().first {
                $0.language == "en-US" && $0.gender == .male
            } ?? AVSpeechSynthesisVoice(language: "en-US")
            utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 0.72
            utterance.pitchMultiplier = 0.72
            utterance.volume = 1
            speech.speak(utterance)
        }
    }

    func playStartSignal(delay: TimeInterval = 0) {
        playToneSequence([Self.startTone, Self.startTone, Self.startTone], delay: delay, spacing: 0.12)
    }

    func playShortTone() {
        playToneSequence([Self.startTone])
    }

    func playLongTone() {
        playToneSequence([Self.endTone])
    }

    static func installNotificationSounds() throws {
        guard let libraryDirectory = FileManager.default.urls(
            for: .libraryDirectory,
            in: .userDomainMask
        ).first else {
            throw CocoaError(.fileNoSuchFile)
        }

        let soundsDirectory = libraryDirectory.appendingPathComponent("Sounds", isDirectory: true)
        try FileManager.default.createDirectory(at: soundsDirectory, withIntermediateDirectories: true)

        let soundFiles = [
            (LockedCueSound.start.rawValue, notificationStartTone),
            (LockedCueSound.end.rawValue, endTone)
        ]
        for (filename, soundData) in soundFiles {
            let fileURL = soundsDirectory.appendingPathComponent(filename)
            if !FileManager.default.fileExists(atPath: fileURL.path) {
                try soundData.write(to: fileURL, options: .atomic)
            }
        }
    }

    private func playToneSequence(_ tones: [Data], delay: TimeInterval = 0, spacing: TimeInterval = 0) {
        Self.audioQueue.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self else { return }
            pendingToneCount += tones.count
            activateAudioSession()
            for (index, tone) in tones.enumerated() {
                Self.audioQueue.asyncAfter(deadline: .now() + Double(index) * spacing) { [weak self] in
                    self?.playTone(data: tone)
                }
            }
        }
    }

    private func playTone(data: Data) {
        do {
            let player = try AVAudioPlayer(data: data)
            player.delegate = self
            player.volume = 1
            guard player.prepareToPlay() else {
                NSLog("Kettlebell Interval tone playback could not start")
                pendingToneCount = max(0, pendingToneCount - 1)
                deactivateAudioSessionIfIdle()
                return
            }
            players.append(player)
            if !player.play() {
                NSLog("Kettlebell Interval tone playback could not start")
                finishTone(player)
            }
        } catch {
            NSLog("Kettlebell Interval tone playback failed: %@", String(describing: error))
            pendingToneCount = max(0, pendingToneCount - 1)
            deactivateAudioSessionIfIdle()
        }
    }

    private func activateAudioSession() {
        guard !audioSessionIsActive else { return }
        do {
            try AVAudioSession.sharedInstance().setCategory(
                .playback,
                mode: .default,
                options: [.duckOthers, .interruptSpokenAudioAndMixWithOthers]
            )
            try AVAudioSession.sharedInstance().setActive(true)
            audioSessionIsActive = true
        } catch {
            NSLog("Kettlebell Interval audio setup failed: %@", String(describing: error))
        }
    }

    private func deactivateAudioSessionIfIdle() {
        guard pendingSpeechCount == 0, pendingToneCount == 0, audioSessionIsActive else { return }
        do {
            try AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            audioSessionIsActive = false
        } catch {
            NSLog("Kettlebell Interval audio shutdown failed: %@", String(describing: error))
        }
    }

    private func finishTone(_ player: AVAudioPlayer) {
        guard players.contains(where: { $0 === player }) else { return }
        players.removeAll { $0 === player }
        pendingToneCount = max(0, pendingToneCount - 1)
        deactivateAudioSessionIfIdle()
    }

    private func finishSpeech() {
        Self.audioQueue.async { [weak self] in
            guard let self else { return }
            pendingSpeechCount = max(0, pendingSpeechCount - 1)
            deactivateAudioSessionIfIdle()
        }
    }

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Self.audioQueue.async { [weak self] in
            self?.finishTone(player)
        }
    }

    func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
        if let error {
            NSLog("Kettlebell Interval tone decoding failed: %@", String(describing: error))
        }
        Self.audioQueue.async { [weak self] in
            self?.finishTone(player)
        }
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        finishSpeech()
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        finishSpeech()
    }

    private static func waveData(frequency: Double, duration: Double, pulseCount: Int = 1) -> Data {
        let sampleRate: UInt32 = 44_100
        let pulseGap = 0.045
        let pulsePeriod = duration + pulseGap
        let totalDuration = duration * Double(pulseCount) + pulseGap * Double(max(0, pulseCount - 1))
        let sampleCount = Int(Double(sampleRate) * totalDuration)
        let payloadSize = UInt32(sampleCount * MemoryLayout<Int16>.size)
        var data = Data()
        data.append(contentsOf: Array("RIFF".utf8))
        append(payloadSize + 36, to: &data)
        data.append(contentsOf: Array("WAVEfmt ".utf8))
        append(UInt32(16), to: &data)
        append(UInt16(1), to: &data)
        append(UInt16(1), to: &data)
        append(sampleRate, to: &data)
        append(sampleRate * 2, to: &data)
        append(UInt16(2), to: &data)
        append(UInt16(16), to: &data)
        data.append(contentsOf: Array("data".utf8))
        append(payloadSize, to: &data)

        for index in 0..<sampleCount {
            let time = Double(index) / Double(sampleRate)
            let positionInPulse = time.truncatingRemainder(dividingBy: pulsePeriod)
            let pulseIndex = Int(time / pulsePeriod)
            let isPulse = pulseIndex < pulseCount && positionInPulse < duration
            let edgeFade = min(1, positionInPulse / 0.004, (duration - positionInPulse) / 0.01)
            let sample = isPulse
                ? sin(2 * Double.pi * frequency * time) * 0.9 * max(0, edgeFade)
                : 0
            append(UInt16(bitPattern: Int16(sample * Double(Int16.max))), to: &data)
        }
        return data
    }

    private static func append<T: FixedWidthInteger>(_ value: T, to data: inout Data) {
        var littleEndian = value.littleEndian
        withUnsafeBytes(of: &littleEndian) { data.append(contentsOf: $0) }
    }
}
