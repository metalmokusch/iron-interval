# Improvement & Enhancement Audit

**Iron Interval (local prototype)**  
**Repository:** Local workspace; no Git remote configured  
**Author:** Not configured | **License:** Not configured | **Date:** 2026-12-30  
**4 Findings | 2 Categories | Robustness, Testing**

## Table of Contents

- [Executive Summary](#executive-summary)
- [Findings Summary](#findings-summary)
- [Detailed Findings](#detailed-findings)
  - [Robustness](#robustness)
  - [Testing](#testing)
  - Security: no findings observed
  - Maintainability: no findings observed
  - Performance: no findings observed
  - New Features: no findings observed
  - Architecture: no findings observed
- [Priority Matrix](#priority-matrix)
- [Architecture Strengths](#architecture-strengths)

## Executive Summary

The review covered the Swift source/test files, Xcode project settings, privacy manifest, app icon, README, and App Store metadata. It found four remaining reliability/validation gaps: iOS may suspend the foreground timer and delay or suppress optional local-notification cues, active sessions are not restored after process termination, audio/display/notification lifecycle coverage is incomplete, and minimum-OS/device behavior has not been validated. The app already has bounded inputs, monotonic deadline-based catch-up, locally persisted setup, a 60-alert schedule cap, and a required-reason privacy manifest. No security or performance defects were observed in the reviewed scope. This is a focused product/code audit, not a penetration test or physical-device certification.

## Findings Summary

| ID | Severity | Category | Title |
|---|---|---|---|
| ROB-01 | **High** | Robustness | Local alerts do not guarantee precise background timing |
| ROB-02 | Medium | Robustness | Active workout state is not restored after termination |
| TEST-01 | Medium | Testing | Audio, display, and notification lifecycle behavior lacks integration coverage |
| TEST-02 | Medium | Testing | Minimum supported iOS and physical-device behavior are not validated |

## Detailed Findings

### Robustness

#### ROB-01: Local alerts do not guarantee precise background timing

| Property | Value |
|---|---|
| **Severity** | High |
| **Category** | Robustness |
| **File(s)** | `KettlebellInterval/WorkoutTimerModel.swift:45-270, 323-455, 665-764`, `KettlebellInterval/WorkoutTimerView.swift:59-85, 180-196`, `README.md:43-52, 109-125` |

The repeating Foundation timer runs while the app is active, and the view reconciles elapsed time after the scene becomes active. The app now offers optional, beep-only local notifications, but iOS controls delivery and can delay or suppress them due to permission, sound settings, Focus, or other system behavior. The notifications are not a background timer, do not provide voice cues, and are limited to complete schedules of at most 60 requests. The foreground audio session remains intentionally short-lived; there is no unsupported background-audio keep-alive.

**Recommendation:** Keep the opt-in and its best-effort limitations explicit in the UI and store copy. Validate permission denial, Focus/silent behavior, sound delivery, and schedule cancellation/rescheduling on physical iPhones; do not claim precise locked-screen timing.

**Impact:** Users can opt into supported alerts without relying on an inaccurate promise that the timer continues to run in the background.

#### ROB-02: Active workout state is not restored after termination

| Property | Value |
|---|---|
| **Severity** | Medium |
| **Category** | Robustness |
| **File(s)** | `KettlebellInterval/WorkoutTimerModel.swift:274-319, 753-762`, `KettlebellInterval/KettlebellIntervalApp.swift:5-8`, `README.md:102-117` |

Work/rest/round/warm-up/cool-down and cue preferences persist in `UserDefaults`, but phase, round, and deadline remain in-memory. A force-quit, crash, or OS process termination discards the active session; on next launch, pending and delivered workout notifications are cleared rather than presented as if the session had resumed.

**Recommendation:** Keep this limitation explicit until session recovery is deliberately designed. If recovery is added, save a compact versioned state and absolute end time, validate them on launch, and avoid silently resuming expired or invalid work.

**Impact:** Users retain their setup, while interrupted work is not resumed with stale or misleading timing.

### Testing

#### TEST-01: Audio, display, and notification behavior lacks integration coverage

| Property | Value |
|---|---|
| **Severity** | Medium |
| **Category** | Testing |
| **File(s)** | `KettlebellIntervalTests/WorkoutTimerModelTests.swift:1-299`, `KettlebellInterval/WorkoutTimerModel.swift:194-270, 665-1012`, `KettlebellInterval/WorkoutTimerView.swift:59-85, 185-550` |

The 18 unit tests cover deterministic timer phases, edge limits, fast-forwarding, persisted settings, and pure lock-screen schedule planning/caps. They do not verify notification authorization/delivery/cancellation, audio-session coexistence/duck release, speech completion, audio interruptions, Bluetooth routing, brightness restoration, or a user changing brightness mid-session. These behaviors depend on UserNotifications, AVFoundation, and UIKit lifecycle events and are not proven by model tests.

**Recommendation:** Add focused integration checks where simulator support allows, and perform a real-device checklist for notification permission and delivery, Focus/silent settings, Music playback, spoken-audio resumption, brightness restoration, lock/unlock, and output routes. Keep hardware-only checks distinct from deterministic unit tests.

**Impact:** Regressions in system-facing notification, audio, or display behavior are less likely to reach users unnoticed.

#### TEST-02: Minimum supported iOS and physical-device behavior are not validated

| Property | Value |
|---|---|
| **Severity** | Medium |
| **Category** | Testing |
| **File(s)** | `KettlebellInterval.xcodeproj/project.pbxproj:268, 285`, `README.md:83` |

The deployment target is iOS 17, but the available test runtime used here was iOS 27.3. Simulator tests and a generic `iphoneos` build passed; the latter verifies compilation and linking, not runtime behavior on iOS 17 or a physical iPhone. UIKit brightness behavior and audio-session interaction are particularly important to validate on-device.

**Recommendation:** Add an iOS 17 simulator/device run to the release matrix when that runtime is available, plus at least one current physical iPhone test for audio coexistence and display handling.

**Impact:** Compatibility claims will be supported by runtime evidence instead of build settings alone.

## Priority Matrix

| Timeline | Findings |
|---|---|
| **Immediate / before release claims** | ROB-01 (locked-screen alert behavior and user-facing limitation) |
| **Next release cycle** | ROB-02 (session recovery), TEST-01 (notification/audio/display tests), TEST-02 (minimum OS and hardware validation) |

## Architecture Strengths

- `WorkoutTimerModel` uses `ContinuousClock` and absolute phase deadlines, so delayed UI callbacks do not accumulate drift.
- Repeated rounds are caught up arithmetically rather than iterating through every missed round, including the configured maximum (`WorkoutTimerModel.swift:207-269`).
- Programmatic inputs are clamped in the model as well as constrained by UI ranges (`WorkoutTimerModel.swift:31-32, 64-70`).
- Audio uses a serial queue and deactivates the session after queued cues, notifying other apps so their audio can resume (`WorkoutTimerModel.swift:362-501`).
- Display dimming is an explicit opt-in defaulting to off, and the prior brightness is saved for restoration (`WorkoutTimerModel.swift:40`, `WorkoutTimerView.swift:59-65, 425-478`).
- `LockedCuePlanner` keeps notification schedules deterministic and refuses a whole plan above 60 requests; scheduler revisions reject stale async schedules instead of leaving alerts behind after rapid controls.
- The app bundles a privacy manifest for its app-only `UserDefaults` reason and a project-authored 1024×1024 icon in the Xcode target.
- The project uses native frameworks and has no external package/runtime dependency.
