# DualSound Audio Lab implementation plan

The goal is an iPhone experiment for the factory Bluetooth systems in a 2018 Toyota Corolla and 2018 Lexus IS 350. The shared conversation asks whether an app can keep stereo audio audible during a call without additional hardware. Phone, FaceTime Audio and at least one third-party calling app are separate cases.

1. Check the shared conversation’s sources against current Apple documentation, Bluetooth standards, original vehicle manuals, open-source repositories and music-service documentation. Record what each source supports and what still needs measurement.
2. Build a small native diagnostic with two experiments. Use a mixing playback session to observe a call hosted by another app. Separately request A2DP output and the built-in microphone in the lab’s own session while no external call is active. Use a left/right calibration signal, visible route snapshots and exportable local diagnostics.
3. Inspect the implementation for session recovery, microphone permission, background playback, route interpretation and privacy. Run the checks available on Windows, then use an iOS simulator build if a private macOS runner is available. Keep vehicle outcomes pending until a physical iPhone and the two factory head units are tested while parked.
4. Record the changes, checks and open questions. Stage a private GitHub review copy only after the review checks pass. Keep the project private for the user’s review.

The decision gates are independent. External-call playback needs repeatable audible stereo from the head unit while the selected call route is in use. An app-owned voice prototype needs separate confirmation of A2DP output, built-in microphone input and acceptable voice quality. Full calling and streaming integrations depend on those findings.
