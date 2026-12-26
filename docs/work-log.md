# Engineering work log

## Scope and decisions

- Read the shared Bluetooth conversation and turned its app-only proposal into the two experiments in [the implementation plan](../PLAN.md).
- Ran parallel work on Apple and Bluetooth platform evidence, factory head-unit documentation and open-source libraries, and the iOS prototype. The findings are in the [platform notes](platform.md) and [source audit](ecosystem.md).
- Chose a dependency-free SwiftUI/AVFoundation app to test the routing assumptions before adding calling infrastructure. The signal repeats a brief left cue, a brief right cue and a silent interval. Its source format is 48 kHz stereo PCM. The app reads the current iOS session separately.
- Added the [parked test protocol](car-test.md) and a results sheet covering cellular calls, FaceTime Audio and other calling apps on each car. The call destination and what reaches the car speakers are separate observations.

## Engineering review loop (2026-12-25)

Ran three parallel audits (Swift/AVAudioSession/concurrency, Xcode/CI, and docs/product) and implemented the resulting fixes:

- **Audio diagnostics (`DualSound/AudioLab.swift`, `DualSound/Diagnostics.swift`)**:
  - Decoded `AVAudioSession.RouteChangeReason` into readable names and added `previousRoute` input/output ports on route-change events.
  - Decoded `AVAudioSession.InterruptionReason` on `.began` and `InterruptionOptions.shouldResume` on `.ended`.
  - Added `AVAudioSession.silenceSecondaryAudioHintNotification` observation and captured `category`, `mode`, `outputVolume`, `secondaryAudioShouldBeSilencedHint`, and `isOtherAudioPlaying` in `RouteSnapshot`. Made `microphoneFramesObserved` optional (`Bool?`) so it is `nil` during external-call playback.
  - Added passive `CXCallObserver` (CallKit) call-state event logging (`dialing`, `incoming`, `connected`, `onHold`, `ended` with direction only — no app identity or audio).
  - Fixed `MicrophoneProbe` so `DispatchSourceUserDataOr` is canceled only after `inputFramesArrived` accepts the event, and passed the validated `format` explicitly to `installTap`.
  - Increased `waitForBuiltInMicrophone` retry window from 750 ms to 1.5 s and included reported `availableInputs` / current inputs in failure messages.
  - Handled `CancellationError` cleanly during start, bumped JSON `schemaVersion` to `2`, added non-PII `RunMetadata`, memoized JSON/Markdown exports, and added `clearLog()`.
- **UI & exports (`DualSound/AudioLabView.swift`)**:
  - Added collapsible **Run tags (non-PII)** metadata pickers, live `Output volume` / `Silence hint` / `Other audio` rows, **Share Markdown summary** (`dualsound-summary.md`), `.json` extension on `dualsound-diagnostics.json`, **Clear log** confirmation dialog, dropped-entry notice, and active-session consistency via `activeExperiment`.
- **Calibration tone (`DualSound/CalibrationTone.swift`)**:
  - Cached the synthesized WAV as `CalibrationTone.cachedWAV` and guarded `sin` import with `#if canImport(Darwin) / Glibc`.
- **Xcode, CI & hygiene (`project.pbxproj`, `Info.plist`, `.gitignore`, `.github/workflows/ios-build.yml`)**:
  - Added `ALWAYS_SEARCH_USER_PATHS = NO`, `ONLY_ACTIVE_ARCH = YES` (Debug), and `SWIFT_STRICT_CONCURRENCY = targeted`.
  - Added `ITSAppUsesNonExemptEncryption = false` and `LSRequiresIPhoneOS = true` to `Info.plist`.
  - Expanded `.gitignore` for Xcode/Swift build artifacts.
  - Hardened `.github/workflows/ios-build.yml` with `concurrency:`, PR `paths:` filter, `Release` simulator build verification, and order-independent `UIBackgroundModes` JSON check.
- **Docs (`README.md`, `docs/car-test.md`, `docs/platform.md`)**:
  - Aligned `docs/car-test.md` with exact UI labels, Case D blank-route note, external-only lock/unlock note, and calibration tone spec (997 Hz, −18.4 dBFS peak, L/R separation caveat).
  - Consolidated `docs/platform.md` manual citations onto official `assets.sia.toyota.com` PDFs.
  - Added Personal Team / Developer Mode sideloading notes to `README.md`.

## Verification

- **Available on Windows**:
  - Static validation script (Python) checking XML validity of `Info.plist` and `DualSound.xcscheme`, `project.pbxproj` syntax/references, YAML workflow sanity, and Swift structural/brace/type-reference checks.
  - `Tests/CalibrationTone/main.swift` logic verified statically and mirrored in Python (exact 48 kHz stereo PCM WAV output, headers, peak levels, zero-crossings, and channel isolation).
- **GitHub Actions on macOS**:
  - At `49101c8`, the calibration test, Debug and Release iOS Simulator builds, and app bundle checks passed. [Verified build](https://github.com/sirisuw/DualSound-Audio-Lab/actions/runs/51819842834)
  - The tag-attribution follow-up stores the tags on each event, uses JSON schema 3 and prints the saved tags in each Markdown row. The workflow now runs a regression covering tag edits across checkpoints and Markdown escaping. [Report test](../Tests/DiagnosticReport/main.swift) · [Build workflow](../.github/workflows/ios-build.yml)
  - The CarPlay review confirmed the external-call experiment uses the system-selected route. The parked protocol now gives setup steps for Classic Bluetooth and wired or wireless CarPlay. [Car test protocol](car-test.md)
- **Requires physical hardware**:
  - A real iPhone (iOS 16+) and the 2018 Toyota Corolla and 2018 Lexus IS 350 factory head units are still needed to verify Bluetooth routing and audible stereo quality.

## Known follow-ups

- Add an `XCTest` / Swift Testing target to `DualSound.xcodeproj` so `xcodebuild test` executes the calibration tone checks directly.
- Optional: add live RMS/peak dBFS meter inside `MicrophoneProbe` (still discarding audio samples) if distinguishing live cabin audio from zeroed frames becomes useful during Case E.

## Product decision after vehicle testing

If external-call stereo works reliably, the useful app could be a small route-aware player or compatibility guide for the verified car and call combinations. If only the built-in microphone experiment works, the next software milestone is an app-owned two-endpoint call with a repeatable test for echo, voice latency and stereo output. If both paths fail with a clean no-call baseline, the existing head units and iOS route behavior leave no demonstrated app-only route to the original outcome.
