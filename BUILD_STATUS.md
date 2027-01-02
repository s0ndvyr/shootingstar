# Build status

**1.0.1 (2) fixes the crash at launch that every iPhone would have had. Confirmed on a simulator limited to an iPhone's stack, not yet on a real iPhone.** To confirm it there, follow [DEVICE_LAUNCH_CHECK.md](DEVICE_LAUNCH_CHECK.md).

| Check | State |
|---|---|
| Launch check: release build, main thread with an iPhone's 1,008 KB | Passes at `35109db`: fresh install, 60 seconds open, every destination, three forced restarts, a library with songs, playing one |
| Unsigned IPA 1.0.1 (2), Release, arm64 | Built and validated at `35109db`, SHA-256 `58aaf75ab0ce0b4084a1f6511e179b9599d5561ad818300c0bebb875c48254b0` ([CI run](https://github.com/s0ndvyr/shootingstar/actions/runs/53232968582), kept until 2 April 2027) |
| StarCore tests (audio, library, themes) | Pass at `35109db` (63 of 64; the other only writes preview pictures and is skipped) |
| App unit tests | All 34 pass at `35109db` |
| Interface tests | All pass at `35109db`, also with an iPhone-sized stack: every flow and all 24 worlds |
| Visual review | All 24 worlds reviewed in CI pictures on a simulator |
| Physical iPhone | Not tested |

## The launch crash in 1.0.0 (1)

**Cause.** The main thread ran out of stack while drawing the first screen. A `World`, the description of a theme, was a 3.3 KB structure, and every view held a full copy. SwiftUI passes views by value through many nested calls, so 202 functions reserved 16 KB or more each, up to 205 KB. An iPhone's main thread has about 1 MB of stack; a simulator's has 8 MB, and CI had never opened a release build, only packaged it.

**Proof.** The same unfixed release build, changing only the stack (run [53223618272](https://github.com/s0ndvyr/shootingstar/actions/runs/53223618272)):

| | iPhone's 1,008 KB | Simulator's 8,192 KB |
|---|---|---|
| 1.0.0 (1) | Crashed on all three launches, at the first screen, with the stack full | Opened; 2,448 KB for the first screen, up to 3,056 KB later |
| 1.0.1 (2) | Opens and stays open; 208 KB for the first screen, up to 240 KB later | |

**Fix.** `World` is now a shared, immutable class, so a view holds a reference. No world, screen or feature changed.

**Kept from coming back by** the launch check, which the IPA now depends on; the iPhone-sized stack in every simulator test; `Tools/ci/check_binary.py`, which rejects an iPhone binary with a function that needs more than 16 KB of stack (the largest now needs under 10); and a unit test on the size of `World`.

**Not the cause.** The audio path (`EffectUnit`, `DSPChain`, `EqualizerStage`, `StereoSVF`) does not run before something plays, and neither allocates nor locks while rendering. Those names came from samples of the app playing normally. The IPA's contents, permissions and libraries were in order too.

The earlier crash at launch on overloaded simulators was a different fault: audio hardware set up during launch. It was fixed in `3ff0d79`.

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

- **Ignored first tap, unexplained.** Now and then in simulator runs the first tap on the mini player does nothing and a second one works (Y2K Cyber, Frutiger Aero, Solarpunk, Bliss so far). In the last case the log shows the tap reaching the app, so the app may be at fault. It did not happen in the run above. Watch for it on a device.
- **First play on a stalled system.** If the audio service stops answering just as the first song starts, the system could still end the app. The app checks the service first and shows a message when that check fails. Not seen in testing.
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
