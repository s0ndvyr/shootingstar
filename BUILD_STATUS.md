# Build status

**In progress.** The app compiles and CI packages an unsigned IPA. Testing is not finished.

| Check | State |
|---|---|
| StarCore tests (audio, library, themes) | Pass on macOS and Linux |
| Unsigned IPA, Release, arm64 | Built and validated |
| App unit tests | 27 of 31 pass. Open: the playhead runs about 64 ms ahead of the sound (3 tests), and the vocal stem differs from the reference network more than allowed (1 test) |
| Interface tests | First run: 19 of 24 worlds were reached; one job stopped at Deep Space when the simulator could not close the app. The other failures were mistakes in the tests (an element looked up by the wrong type, a check made before typing had finished). Corrected, not yet confirmed by a run |
| Visual review | 19 of 24 worlds seen in CI pictures (Deep Space only in part). Not seen yet: Solarpunk, Frostbite, Retro Tech, Celestia, Surrealism. Fixes for see-through navigation, wrapped titles, turning artwork and faint text are in, not yet reviewed |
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
