# Codebase Intelligence Brief: Iron Interval

> Refreshed: 2026-12-30 | Assistant: Copilot | Local workspace has no Git metadata

## Project Identity

| Field | Value |
|---|---|
| **Purpose** | Native iPhone work/rest interval timer for kettlebell and circuit training. |
| **Tech Stack** | Swift 5, SwiftUI, Combine, AVFoundation, UIKit, UserNotifications; iOS 17 deployment target. |
| **Entry Point** | `KettlebellInterval/KettlebellIntervalApp.swift` |
| **Build/Run** | Open `KettlebellInterval.xcodeproj` in Xcode and run the `KettlebellInterval` scheme. |
| **Test Command** | `xcodebuild test -project KettlebellInterval.xcodeproj -scheme KettlebellInterval -destination 'platform=iOS Simulator,id=<device-id>' -parallel-testing-enabled NO` |

## Architecture Map

```text
KettlebellInterval/                 SwiftUI app, timer state machine, and audio/display helpers
KettlebellIntervalTests/            Deterministic timer-model unit tests
KettlebellInterval.xcodeproj/       iPhone app and unit-test target; no third-party packages
README.md                            Product behavior, development plan, and known gaps
APP_STORE_METADATA.md               Store listing/keyword draft and relevance caveats
```

## Critical Files Index

| File | Purpose | Why It Matters |
|---|---|---|
| `KettlebellInterval/WorkoutTimerModel.swift` | Timer phases, monotonic deadlines, bounds, catch-up, and audio cues. | Core behavior and timing correctness live here. |
| `KettlebellInterval/WorkoutTimerView.swift` | Setup/running UI, scene lifecycle, idle timer, and optional brightness dimming. | Changes to controls or display behavior belong here. |
| `KettlebellIntervalTests/WorkoutTimerModelTests.swift` | Injected-clock tests for transitions, bounds, and large round counts. | Extend this for timer regressions; audio/UI lifecycle currently lacks coverage. |
| `KettlebellInterval.xcodeproj/project.pbxproj` | iOS 17 minimum, iPhone-only device family, app and test targets. | Compatibility and capabilities are configured here. |
| `APP_STORE_METADATA.md` | Proposed discovery copy and metadata limits. | Keep search claims aligned with shipped features. |

## Request / Execution Lifecycle

1. `KettlebellIntervalApp` clears pending/delivered workout alerts on launch, then creates `WorkoutTimerView`; the view owns a `WorkoutTimerModel` with `@StateObject`.
2. Setup controls bind work/rest/round/warm-up/cool-down and cue preferences to the model.
3. `start()` clamps inputs, starts warm-up or count-in, then schedules a one-second UI timer. Phase deadlines use an injected `ContinuousClock`-based time source.
4. `updateClock()` advances phases from absolute deadlines. Repeated rounds are reconciled arithmetically to avoid iterating over missed rounds.
5. When lock-screen cues are opted into, `LockedCuePlanner` creates the full remaining cue schedule and refuses plans over 60 alerts. `LockedCueNotificationScheduler` checks permission, writes generated PCM WAV cues to `Library/Sounds`, replaces pending requests, and uses revisions to reject stale async schedules after pause/reset/skip.
6. `AudioCuePlayer` serializes foreground tone and speech playback, activates an iOS audio session for cues, and deactivates it after playback so other audio resumes.
7. `WorkoutTimerView` reconciles on foreground return, holds the display awake only in an active foreground session, dims brightness only when explicitly enabled, and provides an in-context notification permission toggle.

## Dependency Graph

```text
KettlebellIntervalApp → WorkoutTimerView → WorkoutTimerModel → AudioCuePlayer
                                     └──→ ScreenBrightnessController (UIKit)
WorkoutTimerModel → LockedCuePlanner → LockedCueNotificationScheduler (UserNotifications)
WorkoutTimerModelTests → WorkoutTimerModel / LockedCuePlanner
```

## Patterns & Conventions

| Aspect | Pattern |
|---|---|
| State | `WorkoutTimerModel` is `@MainActor` and publishes state through `ObservableObject`. |
| Time | One-second UI refresh; phase transitions use absolute monotonic deadlines, not tick counting. |
| Testability | Model accepts an injectable time closure; planner is pure and deterministic for bounded scheduling tests. |
| Bounds | Model is the source of truth for 86,399-second phase and 999,999-round maxima; UI ranges mirror it. |
| Audio | A private serial queue owns cue scheduling and AV player/synthesizer lifecycle. Errors are logged with `NSLog`. |
| Lock-screen cues | Local notifications are opt-in, beep-only, limited to 60 cues per complete plan, and best-effort under iOS delivery rules. |
| Privacy | `PrivacyInfo.xcprivacy` declares `UserDefaults` reason `CA92.1`, no tracking, and no collected data. Settings are device-local. |
| App icon | A 1024×1024 project-authored metallic kettlebell/stopwatch PNG, with controls integrated into the handle, is configured in `Assets.xcassets`. |
| Dependencies | Native frameworks only; no external packages or services. |

## Known Landmines

- iOS suspends this app when it is backgrounded or the phone is locked. Opt-in local notifications can provide best-effort beep alerts, but iOS may delay/suppress them; do not claim precise background timing (`README.md`; `WorkoutTimerModel.swift`).
- Configuration persists via `UserDefaults`; active-session state does not. App launch clears old pending alerts instead of pretending to resume an interrupted workout.
- `UIScreen` brightness is device-wide. The optional dim mode is off by default, stores a restore value, responds to user brightness changes, and must remain opt-in.
- Audio ducking is intentionally temporary; do not activate an audio session continuously as a workaround for iOS background suspension.
- The project targets iOS 17, while the verified simulator test runtime is iOS 27.3. A generic iPhone build verifies compilation, not execution on older iOS hardware.

## Active Decisions

| Decision | Choice | Rationale |
|---|---|---|
| Engine/framework | Native SwiftUI/UIKit | Small iPhone-only utility; avoids third-party runtime cost. |
| Timing | Monotonic absolute deadlines | Avoids drift from delayed UI timer callbacks. |
| Maximum inputs | Finite upper limits with model clamping | Prevents overflow and unbounded work for extreme settings. |
| Audio coexistence | Mix with other audio and duck only during short cues | Lets music continue and restores other audio after each cue. |
| Energy setting | Optional foreground brightness reduction, off by default | Uses supported display control without pretending to enable background execution. |

## What's Missing / Incomplete

- No active-session recovery after process termination.
- No UI tests or hardware/audio/notification integration tests for Music coexistence, ducking, brightness restoration, permission denial, Focus/silent settings, interruption, or Bluetooth routes.
- No execution test on the minimum supported iOS 17 runtime or physical iPhone in this validation pass.
- App Store signing, screenshots, published privacy policy, App Store Connect privacy answers, final listing, and release archive remain future release work.

## Quick Start for Developer

1. Open `KettlebellInterval.xcodeproj` and run the `KettlebellInterval` scheme.
2. Read `WorkoutTimerModel.swift` before changing timing; keep bounds and O(1) catch-up behavior intact.
3. Read `WorkoutTimerView.swift` before changing lifecycle or brightness behavior.
4. Run the deterministic unit tests after timer changes.
5. Treat notification timing as best-effort and active-session recovery as unimplemented; never use silent background audio as a keep-alive.
