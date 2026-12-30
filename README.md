# Kettlebell Interval

An iPhone interval timer for kettlebell and circuit training.

## Product objective

Build and release a packaged iOS app that provides fast, reliable work/rest
timers, warm-up and cool-down periods, visual pulsing, and clear audio cues.
The initial release will be free, fully usable offline, and deliberately simple.

## Target experience

- Black and metallic visual design with strong, plain typography.
- Setup is for close, deliberate interaction; the active workout screen is for
  quick glances during movement.
- The running timer must remain uncluttered, high-contrast, and readable from a
  distance on the smallest supported iPhones, including mini-sized screens.
- A round is a work ("Fire") phase followed by a rest ("Calm") phase.
- Any number of rounds can be configured.
- Optional warm-up and cool-down timers can be configured.
- Each timed phase accepts up to 23:59:59; round count accepts up to 999,999.
  Values beyond those finite limits are clamped safely.
- Beep mode:
  - With no warm-up: a 3-second countdown before round 1.
  - When warm-up is set: begin it immediately, without a duplicate count-in.
  - Work-phase starts: three rapid, high beeps.
  - Work-phase end: one longer, lower beep.
  - Cues mix with music. Other audio is briefly ducked while a cue plays, and
    spoken-audio apps may pause and resume around a cue.
- Voice mode:
  - "Ready", "Set", "Go"
  - "Go"
  - "Rest"
  - "Done"
  - "Congratulations"
- Voice output uses an original, lower-pitched device-native voice; it does not
  imitate a specific game announcer.
- Visual flash/pulse is synchronized with countdown and phase changes.
- Optional display dimming lowers screen brightness during an active foreground
  workout. It is off by default, restores brightness when the workout ends or
  leaves the foreground, and does not keep the timer running after the phone is
  locked.
- Optional lock-screen cues use local notification alerts with generated beep
  sounds only; voice announcements are not scheduled outside the app.
- Lock-screen cues are off by default and request alert/sound permission only
  when enabled. iOS may delay or silence them because of notification settings,
  Focus, or other system behavior.
- A complete workout must fit within 60 scheduled cues. Longer workouts are not
  partially queued; keep the app open for those sessions.
- Pause, skip, and reset cancel pending workout alerts. Resuming or changing
  phase rebuilds the remaining schedule; relaunch clears old alerts because
  active-session recovery is not implemented.

## Training formats informing the defaults

The setup screen starts with Tabata-style values (20 seconds work, 10 seconds
rest, 8 rounds), but there is no preset selector. Users can change each interval
and round count for any work/rest circuit.

Tabata is a 20-second work and 10-second rest interval repeated eight times.
Research measuring kettlebell swings in this format found significantly higher
oxygen use and heart-rate response than a moderate resistance protocol.
Source: https://pmc.ncbi.nlm.nih.gov/articles/PMC4831858/

## Development plan

### 0. Prepare the Apple development machine — complete

1. Confirm macOS 27.3, Apple Silicon, and sufficient free disk space.
2. Install full Xcode through the Mac App Store.
3. Open Xcode once, accept licenses, and install iOS Platform Components.
4. Run `sudo xcodebuild -runFirstLaunch`.
5. Set the active developer directory:
   `sudo xcode-select --switch /Applications/Xcode.app/Contents/Developer`
6. Verify:
   - `xcodebuild -version`
   - `xcrun simctl list runtimes`
   - `swift --version`

Acceptance: Xcode and at least one iOS Simulator runtime are available.

**Development prerequisites:** macOS with Xcode and an installed iOS Simulator
runtime. A physical iPhone can also be used for on-device testing.

### Run the prototype

1. Open `KettlebellInterval.xcodeproj` in Xcode.
2. Select the `KettlebellInterval` scheme and an iPhone Simulator.
3. Press Run.

The project also includes a `KettlebellIntervalTests` unit-test target.

### Current prototype

The first native SwiftUI app increment is in place: an interval setup screen,
configurable work/rest/round/warm-up/cool-down values (defaulting to Tabata
timings), direct numeric entry, a glanceable active timer,
pause/resume/reset/skip controls, synthesized voice cues, generated tones, and
a work-phase pulse. It targets iOS 17 and later.

The timer uses a monotonic clock and catches up across delayed updates without
iterating over every missed round. User timer settings and cue preferences are
stored locally; an active session is not restored after process termination.
The display stays awake during an active foreground session. Optional dimming
reduces brightness only while the app is active; it does not turn off the
display or enable background execution.

When the user opts in, the app schedules local notification alerts for the
whole session, with generated high start and lower end beep sounds. This is a
best-effort alert schedule, not a background timer or precise alarm: iOS may
delay or suppress alerts, notification permission and sound settings are
required, and sessions needing more than 60 alerts are left unscheduled rather
than partially queued. There is no background-audio keep-alive. The regular
foreground timer remains available if permission is denied or lock-screen cues
cannot be scheduled.

Audio uses iOS mixing and short-lived ducking only while a cue plays; it does
not hold an audio session open just to keep the timer alive.

This follows Apple's guidance for occasional spoken cues in exercise apps:
[mix with other audio](https://developer.apple.com/documentation/avfaudio/avaudiosession/categoryoptions-swift.struct/mixwithothers),
[duck other audio briefly](https://developer.apple.com/documentation/avfaudio/avaudiosession/categoryoptions-swift.struct/duckothers),
and [notify other apps when the session deactivates](https://developer.apple.com/documentation/avfaudio/avaudiosession/setactive%28_%3Aoptions%3A%29).
Lock-screen alerts use Apple's
[local notification API](https://developer.apple.com/documentation/usernotifications/unusernotificationcenter);
their delivery is controlled by iOS and user settings.

The app includes a `PrivacyInfo.xcprivacy` manifest declaring its app-only
`UserDefaults` use (`CA92.1`) and no collected data or tracking. Timer settings
are stored on-device. App Store Connect privacy answers and a published privacy
policy URL must still be completed and reviewed before submission.
The original 1024×1024 metallic kettlebell/stopwatch icon is project-authored
Core Graphics artwork; its stopwatch face sits in the bell and its controls are
integrated into the handle. It uses no third-party image or font asset.
Generated notification tones are PCM WAV files written to the app's
`Library/Sounds` directory.
See Apple's guidance for
[privacy manifests](https://developer.apple.com/documentation/bundleresources/adding-a-privacy-manifest-to-your-app-or-third-party-sdk)
and [notification sounds](https://developer.apple.com/documentation/usernotifications/unnotificationsound).

### 1. Create the native Xcode project — initial scaffold complete

1. Create a Swift and SwiftUI iPhone app.
2. Set the deployment target conservatively for the current supported iOS
   generation.
3. Disable unnecessary capabilities and third-party dependencies.
4. Add a unit-test target; add UI tests as the interaction flow stabilizes.
5. Configure the bundle identifier and signing placeholders.

**Progress:** The SwiftUI app and unit-test target are created. The app has been
built and launched in an iPhone Simulator; test on your own supported iPhone
before relying on device-specific behavior.

### 2. Build the timer domain

1. Model warm-up, work, rest, cool-down, and session completion.
2. Use a monotonic clock and preserve accurate timing across UI updates.
3. Keep timer state independent from SwiftUI rendering.
4. Add pause, resume, reset, skip, and background transitions.
5. Persist the user's last timer configuration locally.

Acceptance: timer transitions pass deterministic unit tests.
**Progress:** The foreground timer, phase transitions, optional warm-up and
cool-down, pause/resume/reset/skip controls, and local configuration persistence
are implemented and covered by unit tests. Active-session recovery is not
implemented.

### 3. Add audio and announcements

1. Generate or bundle short high-contrast beep assets.
2. Use `AVFoundation` with an audio session for playback.
3. Switch cleanly between beep mode and native voice mode.
4. Add a user volume preference and optional haptics.
5. Handle interruptions, silent mode, calls, alarms, and app backgrounding.
6. Offer opt-in, bounded local-notification cues for lock-screen sessions,
   without using background audio to keep the timer alive.

**Progress:** Foreground beep and spoken cues are implemented. Opt-in local
notification cues use generated beep sounds, require alert/sound permission,
and are capped at 60 requests per complete session. They are best-effort and
never replace the foreground timer.

### 4. Build the interface

1. Implement setup, active session, pause, and completion screens.
2. Add large round, work, rest, warm-up, and cool-down controls.
3. Design restrained metallic accents, high contrast, and glanceable states.
4. Reuse accessible large SF Symbols and Dynamic Type.
5. Support VoiceOver, Reduced Motion, and orientation changes.
6. Validate active-session legibility and control reach on the smallest
   supported iPhone Simulator.

### 5. Test reliability

1. Test exact transitions, repeated rounds, skipping, pausing, and reset.
2. Run in the iOS Simulator.
3. Test on a real iPhone with screen locked and the app in the background,
   including notification permission granted and denied, Focus, and silent mode.
4. Test voice and beep interruption behavior.
5. Verify battery, clock, and notification behavior.

### 6. Prepare App Store release

1. Enroll in the Apple Developer Program.
2. Configure signing, App Store Connect, and build number automation.
3. Publish a privacy policy and complete the App Store privacy details and
   listing.
4. Add screenshots for supported iPhone sizes.
5. Add icon, launch screen, and required export compliance settings.
6. Archive and upload through Xcode or Transporter.
7. Run TestFlight internal and external testing.
8. Submit for App Review and publish.

**Progress:** A 1024×1024 app icon and required-reason privacy manifest are
included in the Xcode app target. Signing, a hosted privacy policy, final store
assets, physical-device notification/audio validation, and the release archive
remain release gates.
