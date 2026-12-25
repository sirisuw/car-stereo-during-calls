# DualSound Audio Lab

An iPhone diagnostic for a universal automotive audio-routing problem: keeping stereo playback audible through **any car head unit** (Classic Bluetooth A2DP/HFP, CarPlay, etc.) during a phone or VoIP call. The 2018 Toyota Corolla and 2018 Lexus IS 350 are simply the initial test vehicles; the app and test protocol work with any car.

> **Status:** Calibration test and Debug/Release iOS Simulator builds pass on GitHub Actions (`macos-15`). Physical iPhone + real car testing is still pending. Before running the app, try a 2-minute baseline check in any car: play a stereo L/R test track during a live call and note whether it stays stereo, collapses to mono, muffles, or mutes.

## Experiments

| Experiment | What the app does | What to verify in the car |
| --- | --- | --- |
| External call | Plays an alternating left/right calibration signal from a mixing playback session. You start the call in Phone, FaceTime Audio or another calling app. | Whether the car still plays audible, distinct left and right cues while the other person and the selected call route remain connected. |
| Built-in microphone | In a separate session, allows A2DP output and requests the iPhone microphone. | Whether the app reports A2DP output and the iPhone microphone together, and whether the car plays distinct left and right cues. |

Both experiments run locally with a generated test signal. Use the lab while parked. Apple’s public audio APIs configure the lab’s own session. An external calling app and iOS retain control of the call route. [Apple audio-session activation](https://developer.apple.com/documentation/avfaudio/avaudiosession/setactive%28_%3Aoptions%3A%29).

## Run it

Open [`DualSound.xcodeproj`](DualSound.xcodeproj) on a Mac, select the **DualSound** scheme, and build to a physical iPhone running iOS 16 or later. For a device build, choose your development team under **Signing & Capabilities** (a free Personal Team works with a 7-day signing expiry) and update the bundle identifier (`com.dualsound.AudioLab`) if Xcode reports a conflict. On iOS 16 or later, enable **Developer Mode** under **Settings → Privacy & Security** before launching a locally signed build. Use the [car test protocol](docs/car-test.md) for setup, the run order and the results sheet.

| Evidence | Status |
| --- | --- |
| Public iOS APIs and source review | [Platform evidence](docs/platform.md) |
| Factory head units and open-source projects | [Source audit](docs/ecosystem.md) |
| Build and implementation review | [Work log](docs/work-log.md) |
| iPhone, Corolla and Lexus outcomes | Pending physical tests |

The decisive result for the original use case is repeatable stereo playback through the car during an external call. A result from the lab-owned microphone session could justify a separate internet-calling prototype. The lab’s route, channel and sample-rate readouts describe what iOS exposes to this app. Confirm audibility and stereo separation at the vehicle speakers.
