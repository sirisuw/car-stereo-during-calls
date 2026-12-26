# Parked iPhone and vehicle test protocol

Run this protocol separately for **each car / head unit** you test (for example, a 2018 Toyota Corolla, a 2018 Lexus IS 350, or a newer CarPlay-equipped vehicle). Use the car's Bluetooth or CarPlay connection and a consenting call partner. Start with the car parked, cabin quiet and car volume low. Keep the iPhone accessible and use the same phone position and head-unit balance/fader for both profiles. Call audio can use a different volume setting from Bluetooth music.

## Set up a run

1. Record the iPhone model, iOS version, vehicle market and trim, head-unit name and software version if shown. Leave personal names, phone numbers, VINs and accessory identifiers out of notes and exports.
2. For Classic Bluetooth, pair the iPhone for calls and media and select **Bluetooth Audio** on the head unit. For CarPlay, connect over USB or wirelessly and confirm the CarPlay session is active. Keep unrelated audio devices disconnected and note any head-unit source switch during the call. [Apple CarPlay setup](https://support.apple.com/en-us/108415)
3. Open DualSound Audio Lab and select **Playback during another app’s call** with no call active. Optionally expand **Run tags (non-PII)** to enter the vehicle, head unit, connection, call app, direction and destination. Each event keeps the tags set when it was saved. Tap **Start test**. Each 2-second cycle plays a 997 Hz sine cue at −18.4 dBFS peak (10 ms fades): 0.5 s left, 0.25 s gap, 0.5 s right, then 0.75 s silence. The 997 Hz cue sits inside the voice band (300–3400 Hz), so listen for left/right separation. Confirm you can hear distinct cues through the car, set **Call phase** to `Before call` and **Heard in the car** to `Distinct left and right`, then tap **Save checkpoint** (the observation picker resets to `Not checked` after each save).
4. If the baseline is silent, on the phone speaker or indistinguishable left/right, resolve the car source or pairing and repeat. Mark trials with an invalid baseline as **Inconclusive**.

## Run matrix

Repeat each external-call trial three times on each car with the call route fixed during the observation. Try Phone (cellular), FaceTime Audio and one app you use, such as Discord, WhatsApp or LINE. Log apps and versions separately. Add other apps you care about using the same cases.

| Case | Procedure | Evidence |
| --- | --- | --- |
| A. Baseline and transition into call | Start the lab’s playback and verify left/right. Start or accept a call with the car selected for call audio. Return to the lab and listen before touching Start again. Capture a checkpoint during the call. | Did playback continue, stop, move to the phone, or become mono or muffled? Can your partner still hear you? Did the car switch sources? |
| B. Start during a call | While the same kind of call is already connected to the car, open the lab. Stop any running test and start a fresh playback test during the call. Capture a checkpoint and listen for at least two cue cycles. | Does the app start, report an error, or show a route with no audible output? Where did both cues sound? |
| C. Change only the call destination | During a fresh run, select the iPhone’s Speaker as the call destination in the calling app if offered. Run the playback test again and note whether car stereo, the phone call, and mic intelligibility coexist. | Can stereo reach the car while the call lives on the phone? Does the resulting audio arrangement meet your needs? |
| D. Recover after hang-up | End the call. Tap **Save checkpoint** before restarting playback to record whether you can hear a cue (note: if the test was interrupted or stopped, route fields will be blank until you tap **Start test** again). If the lab stopped, start it explicitly and save a second checkpoint after rechecking the baseline. | Did the original media route return? Did you need to restart the lab or restore the selected connection? |
| E. App-owned session | End all calls. Select **Stereo output with the iPhone mic** (note: **Call phase** is hidden in this mode) and grant mic permission when prompted. Check the reported input, output, and **Microphone frames** (`Received` / `Waiting`), and listen for both cues. Repeat after disconnecting and reconnecting the car if the first result differs from the baseline. | For Classic Bluetooth, check for **iPhone mic**, **Bluetooth A2DP** and **Microphone frames: Received** together. For CarPlay, record the actual input and output as a separate routing observation. Listen for distinct cues through the head unit in either case. |

For incoming as well as outgoing calls, start with case A and note the direction. For the **external-call** cases (A, B, C), include one lock/unlock or foreground/background round trip while the playback test is running to distinguish interruption behavior from route switching (do **not** do this during Case E, because the microphone probe stops automatically when the app enters the background). The screen shows the latest **12** events; exports contain up to **200** entries. When the run is complete, stop the experiment and optionally use **Share diagnostics** (`dualsound-diagnostics.json`) or **Share Markdown summary** (`dualsound-summary.md`), then **Clear log** before switching vehicles.

## Score each trial

- **Car stereo during car call** means the expected left and right cues are audible separately through the car while call audio remains on the car, you can hear the partner and the partner can hear you. Keep a log entry for the during-call checkpoint. Treat conflicting route telemetry as a reason to repeat and investigate.
- **Car stereo with call on phone** meets the same audio check with the call destination on the iPhone. Record it separately because the microphone and incoming call audio may be in the phone cabin path. Ask the partner whether they hear the test signal or distracting echo.
- **Fallback** covers mono, speech-band playback, silence, unexpected output, activation refusal, a disconnected or unintelligible call, or failed recovery. Record the observed behavior and exact app error if present.
- **Inconclusive** covers an invalid baseline, an unverified call destination, missing observations, or conflicting evidence. An A2DP label, two output channels, a nominal sample rate or a playing indicator describes the lab or its session. The lab shows route metrics while its session is active. Verify acoustic output by listening and record interruptions or activation failures as their own observations.

Keep results per car, connection, call app, call direction and destination. Three positive trials support advancing that configuration. Three consistent failures with a good baseline support deprioritizing it. If only the app-owned test succeeds, run a bidirectional voice test before building a full calling product. Check the far end for audibility, latency and echo with the phone in its intended position. The lab’s cues test routing and channel separation. Judging music fidelity and microphone quality requires separate measurements.

| Car and head unit | Connection | iPhone and iOS | Call app and version | In/out | Case and trial | Call destination | Reported input / output | What was audible and where | Partner report | Outcome |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| | | | | | | | | | | |
