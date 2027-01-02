# Build status

**1.0.2 (3) fixes importing and makes the app faster without changing how the worlds look. Everything passes on simulators. On a real iPhone, 1.0.1 is known to open; 1.0.2 has not been tried there yet.** To check it, follow [DEVICE_LAUNCH_CHECK.md](DEVICE_LAUNCH_CHECK.md).

All results are from commit `f2c7acb`, [run 53323637737](https://github.com/s0ndvyr/shootingstar/actions/runs/53323637737). Some jobs were started again there; the reasons are below the table.

| Check | State |
|---|---|
| Unsigned IPA 1.0.2 (3), Release, arm64, iOS 17.0 or later | `ShootingStar-1.0.2-3-f2c7acb-unsigned.ipa`, 37,977,764 bytes, SHA-256 `a0222593a5abde981f88ec72ed2aa01fd780a4fb6217cf164fcd075cee7c485c`, kept until 2 April 2027 |
| StarCore tests (audio, library, themes) | 63 of 64 pass; the other only writes preview pictures and is skipped |
| App unit tests | All 42 pass |
| Interface tests | All 10 flows, the Studio pages four times over, and all 24 worlds |
| Import through the real Files picker | All 7 tests pass on iOS 18 and on iOS 26 |
| Launch check: release build, main thread with an iPhone's 1,008 KB | All 3 tests pass; at most 224 KB used |
| Looks | 96 pictures, four for each world, compared with 1.0.1; the 12 that differ most looked at |
| Speed | Measured at `0ecd678`, which has the same app code. See below |
| Physical iPhone | 1.0.1 opens. 1.0.2 not tested |

**Jobs started again in that run.** GitHub had no machine for some. The launch check failed once just after the test itself pressed Home and came back, with the app still running. The third group of worlds failed once because the simulator's audio service stopped answering, and the system then ended the app (see *First play on a stalled system*). Both passed when run again.

## Importing in 1.0.1 (2)

**What happened on the iPhone.** Choosing a song and pressing Open closed the picker, and nothing else happened.

**Most likely cause, not proven.** 1.0.1 asked Files to open the original in place. Files then hands the app a permission that is tied to the identity it was signed with. When an app is signed again under another identifier, that hand-over can fail, and the picker closes without telling the app. Other re-signed apps report the same ([FilePickerFixer](https://github.com/VoidyWay/FilePickerFixer), [iDroidmony](https://github.com/ZONGRUICHD-Rd/iDroidmony/commit/21fc1af15a4637cbf4325f7c2a19af840623d1e0), [LiveTake](https://github.com/KSLengYu/LiveTake)). The simulator does not check this, so it cannot show the fault: opening a folder in place works there.

**Found on the way.** Problems were reported in a sheet that was asked for while the picker was still closing, so they could be lost. Opening the picker could fail on a busy system, and an answer that came late was dropped.

**What changed.** Files now delivers a copy, which needs no such permission. Every answer is used, however late or in however many parts, and a picker that closes without one leads to a message. A song counts as added only when its file is stored whole and its record is saved. Audio is copied as it is, never converted.

**Folders** cannot be delivered as a copy, so *Import Folder* still opens them in place. If that fails on a re-signed app, it says so; choosing the songs themselves is the way around it. Signing with a provisioning profile for the app's own bundle identifier avoids the fault altogether.

When iOS refuses a folder, its picker keeps a spinner turning and tells the app nothing. The app now notices, closes it and says what to do. A simulator refuses folders now and then too, and in run [53298702097](https://github.com/s0ndvyr/shootingstar/actions/runs/53298702097) (iOS 18, first attempt) the message appeared as intended, twice in a row; the second try the message suggests was refused as well. In other runs on iOS 18 and 26 the folder came through.

## Speed in 1.0.2 (3)

1.0.1's interface against 1.0.2 on the same machine, one after the other, with the same measuring code: iPhone 17 simulator, iOS 26.5, 60 Hz, 410 songs, music playing, average of two walks each ([run 53285656245](https://github.com/s0ndvyr/shootingstar/actions/runs/53285656245), `0ecd678`). The machine was heavily overloaded and a simulator draws without an iPhone's graphics chip, so read the figures as a comparison, never as an iPhone's frame rate.

| Step | 1.0.1: frames/s, longest gap | 1.0.2: frames/s, longest gap |
|---|---|---|
| Changing world, all 24 | 5, 987 ms | 36, 399 ms |
| Changing to Liminal | 8, 564 ms | 46, 250 ms |
| Changing page, Spatial Glass / Liminal | 16, 276 ms / 40, 58 ms | 29, 138 ms / 48, 71 ms |
| Scrolling Home, Spatial Glass / Liminal | 15, 212 ms / 57, 58 ms | 44, 132 ms / 55, 52 ms |
| Scrolling 410 songs, Spatial Glass / Liminal | 17, 165 ms / 39, 142 ms | 34, 70 ms / 43, 60 ms |
| Opening the song list, Spatial Glass / Liminal | 13, 256 ms / 21, 220 ms | 12, 355 ms / 17, 153 ms |
| Opening the player, Spatial Glass / Liminal | 15, 394 ms / 53, 62 ms | 40, 221 ms / 41, 162 ms |
| Player open, Spatial Glass / Liminal | 18, 282 ms / 59, 34 ms | 59, 32 ms / 60, 28 ms |
| Highest memory use | 824 and 792 MB | 279 and 303 MB |
| Graphics processes, whole walk | 247 and 218 s of processor time | 126 and 111 s |
| Whole walk | 264 and 237 s | 145 and 137 s |

**Not better:** opening the song list, and opening the player in Liminal. After one round of all worlds 1.0.2 holds somewhat more memory (142 and 168 MB against 150 and 139), since painted covers and shadows are kept, within 32 and 24 MB.

**The worlds look the same.** All 96 pictures (24 worlds, four screens each) were compared with 1.0.1's and the ones that differ most were looked at. Only songs, greetings, the time and moving parts differ. Painted shadows, covers and surfaces are also compared with the live drawing in unit tests.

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

- **Ignored first tap, unexplained.** Now and then on an overloaded simulator a first tap does nothing and the second one works: on the mini player in earlier runs, on *Effects* in Studio lately. Presses held for 0.2 seconds work on every kind of button, so the app does not simply ignore slow taps. It did not happen in the run above. Watch for it on a device.
- **First play on a stalled system.** If the audio service stops answering as the first song starts, the system ends the app ("RPC timeout. Apparently deadlocked. Aborting now"). The app checks the service first, which catches most cases but not all. Seen once, on an overloaded simulator (`f2c7acb`, worlds 3, second attempt).
- **Folders on a re-signed app** may be refused by iOS. The app says so; importing the songs themselves does not need that permission.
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
