# App Store Discovery Draft

This is a metadata draft for App Store Connect, not a claim that keyword search
volume has been measured. Apple does not provide a public live keyword-volume
report. Recheck the language in App Store Connect after launch using impressions
and product-page conversion data.

## Proposed primary-market listing

| Field | Draft | Limit |
|---|---|---:|
| App name | `Iron Interval Timer` | 19 / 30 characters |
| Subtitle | `HIIT & Kettlebell Circuits` | 27 / 30 characters |
| Promotional text | `Set your work. Set your rest. Then focus on the next rep.` | 57 / 170 characters |
| Primary category | Health & Fitness | — |

### Keywords

```text
tabata,kettlebell,circuit,workout,training,rounds,rest,vo2 max,fitness,exercise
```

79 ASCII bytes of Apple's 100-byte keyword allowance. Do not repeat terms
already covered by the app name (`iron`, `interval`, `timer`) or subtitle
(`hiit`, `kettlebell`, `circuits`). Apple's keyword metadata is a comma-separated
field, not user-facing tags.

## Description draft

**Train. The timer handles the intervals.**

Iron Interval is a focused work-and-rest timer for kettlebell sessions, HIIT,
Tabata, and circuit training.

- Set work, rest, rounds, warm-up, and cool-down.
- Keep the phone visible with a large, high-contrast running timer.
- Optionally dim the display during a workout; this setting is off by default.
- Optionally receive beep-only lock-screen alerts for supported session lengths.
- Choose sharp audio beeps or spoken phase cues.
- Let music keep playing; its volume dips briefly during cues.
- Pause, resume, skip a phase, or reset your session.
- No account required; timer setup works offline.

Built for training formats that use intervals, including Tabata and circuits.
The timer does not measure VO2 max, heart rate, calories, or provide medical or
training advice.

Keep the app open for the most reliable timing. Optional lock-screen alerts are
best-effort local notifications: iOS may delay or silence them, notification
alerts and sounds must be enabled, and sessions requiring more than 60 cues are
not queued. Lock-screen alerts use beeps only, not spoken cues. Display dimming
only lowers brightness while the app is active; it does not provide locked-screen
timing or keep the app running.
Other audio is ducked only while a cue plays. Spoken-audio apps may pause briefly
and resume afterward.

## Keyword selection notes

- Current interval-timer listings and category roundups repeatedly use
  **interval timer**, **HIIT**, **Tabata**, **workout timer**, and **circuit**.
  Treat these as relevant category language, not verified ranking or search
  volume data.
- **Kettlebell** is a narrower audience term and directly matches the product.
- **VO2 max** is included as a discovery phrase for people seeking interval
  workouts associated with VO2-max training. The description explicitly says
  the app does not measure VO2 max.
- Avoid **CrossFit** in metadata unless the necessary trademark authorization
  exists. Use accurate generic terms such as *circuit* or *functional fitness*.
- Do not add terms for unimplemented features. The app does not currently have
  dedicated EMOM/AMRAP modes, workout plans, health tracking, or Apple Watch
  support.
- Localize the name, subtitle, keywords, and description separately for each
  storefront; do not mechanically translate the English keyword list.

## Research sources

- [Apple: Creating Your Product Page](https://developer.apple.com/app-store/product-page/)
  — name and subtitle limits and the 100-character keyword field.
- [Apple: App Store Connect platform version information](https://developer.apple.com/help/app-store-connect/reference/app-information/platform-version-information)
  — keywords are limited to 100 bytes; do not duplicate app/company names or
  use names of other apps or companies.
- [Apple: App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/)
  — accurate metadata and restrictions on irrelevant or trademarked terms.
- [AppTierList: Interval Training Apps](https://apptierlist.com/best/interval-training/)
  — current category listing/title language; not a keyword-volume provider.
- [The Blog Timer: HIIT Timer Apps](https://theblogtimer.com/guides/best-hiit-timer-apps)
  — examples of common workout formats and timer terminology; editorial source,
  not a verified App Store search-volume dataset.
