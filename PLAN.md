# DualSound Audio Lab implementation plan

The goal is an iPhone experiment for **any car head unit** (Bluetooth Classic A2DP/HFP, wired/wireless CarPlay, etc.). The problem is universal — not specific to one make or model — with Phone, FaceTime Audio and third-party calling apps tested as separate cases. (The 2018 Toyota Corolla and 2018 Lexus IS 350 are the initial baseline test vehicles, not a product restriction.)

0. Run a quick zero-code baseline check in a parked car: play a stereo L/R test track during a live call and observe stereo separation, muffling, or muting (and test switching the call destination to iPhone Speaker).
1. Check public Apple documentation, Bluetooth standards, sample vehicle manuals, open-source repositories and music-service documentation. Record what each source supports and what still needs measurement.
2. Build a small native diagnostic with two experiments. Use a mixing playback session to observe a call hosted by another app. Separately request A2DP output and the built-in microphone in the lab’s own session while no external call is active. Use a left/right calibration signal, visible route snapshots, non-PII run tags (free-text vehicle/head unit + connection type), and exportable local diagnostics.
3. Inspect the implementation for session recovery, microphone permission, background playback, route interpretation and privacy. Validate statically on Windows and compile on GitHub Actions (`macos-15`). Keep vehicle outcomes pending until physical iPhone tests are recorded while parked.
4. Record the changes, checks and open questions in a private GitHub repository for review.

The decision gates are independent. External-call playback needs repeatable audible stereo from the head unit while the selected call route is in use. An app-owned voice prototype needs separate confirmation of A2DP output, built-in microphone input and acceptable voice quality. Full calling and streaming integrations depend on those findings.
