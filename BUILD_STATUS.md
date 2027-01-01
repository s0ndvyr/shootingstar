# Build status

**Built and tested on the simulator. Not yet tested on a real iPhone.** What remains is the device table below.

| Check | State |
|---|---|
| StarCore tests (audio, library, themes) | Pass on macOS at `eea36c2` (62 of 63; the other only writes preview pictures and is skipped). Also pass on Linux |
| Unsigned IPA, Release, arm64 | Built and validated at `eea36c2`, SHA-256 `d9424c676b9476fc2f7e4923c35304c47d470a3fada67bad5a45286b1904dfc7` ([CI run](https://github.com/s0ndvyr/shootingstar/actions/runs/53203329509), kept until 1 April 2027) |
| App unit tests | All 34 pass at `eea36c2` |
| Interface tests | All pass at `eea36c2`: every flow, including exporting a song, and all 24 worlds |
| Crash at launch, seen in earlier CI runs | **Fixed in `3ff0d79`.** The app set up the audio hardware while launching; on an overloaded simulator the system's audio service did not answer, and the system ended the app. The hardware is now set up when something first plays. The group that crashed has passed five times in a row since |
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

- **Ignored first tap, unexplained.** In some earlier simulator runs the first tap on the mini player did nothing and a second one worked (Y2K Cyber, Frutiger Aero, Solarpunk). In the one case with a system log, the simulator's SpringBoard was stalled; the others have no log. It did not happen in the last run or its three repeats. CI saves the log if it returns. Watch for it on a device.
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
