# Build status

**In progress.** The app compiles and CI packages an unsigned IPA. Testing is not finished.

| Check | State |
|---|---|
| StarCore tests (audio, library, themes) | Pass on macOS and Linux |
| Unsigned IPA, Release, arm64 | Built and validated |
| App unit tests | 32 of 33 passed on `e2df38a`; the other was a wrong expectation in a new test, now corrected and waiting for a run |
| Interface tests | On `5b0a009`: all flows pass, including exporting a song, and 23 of 24 worlds pass every step. In Y2K Cyber the first tap on the mini player had no effect; the log shows the touch reached the app while the simulator's SpringBoard was stalled for over 5 seconds. The test now taps again in that case and reports it |
| Crash at launch, seen twice in CI | **Cause found in a crash report.** The app set up the audio hardware while launching; on an overloaded simulator the system's audio service did not answer, and the system ended the app. The hardware is now set up when something first plays. Not yet confirmed by repeated runs |
| Visual review | All 24 worlds reviewed in CI pictures on a simulator |
| Physical iPhone | Not tested |

## Needs a real iPhone

Nothing below has been tested. A simulator cannot answer these.

| Check | How |
|---|---|
| Background playback | Play, lock the phone, wait ten minutes, switch apps |
| Lock Screen, Control Center, headset and car controls | Play, pause, skip, scrub, favorite from each |
| Interruptions | Call, alarm and Siri during playback and during recording |
| Routes | Unplug headphones (must pause), Bluetooth on and off, AirPlay |
| Microphone | Permission, levels, pause and resume, Bluetooth input, a 30-minute take |
| Sound quality | Equalizer and every effect by ear on headphones and speaker; crackle at 2.5× speed with all effects on |
| Stem separation | Time and memory for a 4-minute song on the oldest supported iPhone; leaving the app midway; quality by ear |
| Smoothness and battery | Each world at 60/120 Hz while playing; one hour with the screen on |
| Import | iCloud Drive files not yet downloaded, other file providers, AirDrop, "Open in" from Mail and Messages |
| Large libraries | Several thousand real songs: launch, scroll, search |
| Storage full | Import, record and export with little space left |
| Accessibility | VoiceOver through every screen, largest text sizes |
| Updating | Install over an older build and keep the library |

## Known limits

- **Signing.** The IPA is unsigned and will not install until you sign it.
- **Share Extension.** Not included; it needs an App Group and a signing team. "Open in" and AirDrop work without one.
- **Stems above 11 kHz** follow the top of the model's range, so cymbals and breath may bleed between parts.
- **Separation in the background** stops when iOS ends the app's background time. It starts again from the beginning.
- **Equalizer character** is calibrated by measurement. No other app was available to compare with.
- **Mono and stereo only.** Surround files are refused with a message.

## Picking up from here

1. `cd Packages/StarCore && swift test` checks the core on macOS or Linux.
2. CI compiles the app, runs every test and publishes pictures of all worlds as `screens-*` artifacts.
3. New Swift files under `App/` are picked up by the project automatically.
4. Work through the table above on a device, and record results here.
