# Feature matrix

**Status:** ✅ Completed · 🟡 In progress · ⛔ Blocked · ⬜ Not started

**Evidence:** what actually checks it. *Measured* means test signals went through the real code and the output was compared with numbers. *Integration* runs the app's own services on a simulator. *Interface* drives the running app. *Compiles* means no automated check exercises it.

**Note:** ✅ means the code is complete. [BUILD_STATUS.md](BUILD_STATUS.md) has the current test results.

**Device:** nothing has been tried on a physical iPhone yet. Rows marked 📱 can only be confirmed there; see the list in [BUILD_STATUS.md](BUILD_STATUS.md).

## Library

| Feature | Status | Evidence | Device |
|---|---|---|---|
| Songs, albums, singles, artists | ✅ | Integration, Interface | |
| Playlists, projects, collections | ✅ | Integration, Interface | |
| Nested folders, moving whole folders, no cycles | ✅ | Integration | |
| Smart collections on one reusable rule system | ✅ | Integration | |
| Favorites, recently added, recently played, history | ✅ | Integration, Interface (favorites) | |
| Search, sort, filter | ✅ | Integration, Interface (search) | |
| Multi-select and bulk actions | ✅ | Interface (adding songs) | |
| Rearranging lists | ✅ | Integration (order is stored) | |
| Metadata editor; originals never rewritten | ✅ | Integration | |
| Embedded and custom artwork, cached thumbnails | ✅ | Integration (embedded) | |
| Duplicates: same file or same song, with comparison | ✅ | Integration | |
| Trash, kept 30 days | ✅ | Integration | |
| Migrations, daily backup, restore and rebuild after damage | ✅ | Integration | |

## Import

| Feature | Status | Evidence | Device |
|---|---|---|---|
| MP3, AAC, M4A, Apple Lossless, WAV, AIFF, FLAC, CAF | ✅ | Integration, real files | |
| Files and folders, batch, progress, cancel | ✅ | Integration | 📱 iCloud and third-party providers |
| AirDrop and "Open in" | ✅ | Compiles | 📱 |
| Share Extension | ⛔ | Needs an App Group, which needs a signing team. "Open in" covers the same path | |
| Clear per-file errors for damaged or unsupported files | ✅ | Integration | |

## Player

| Feature | Status | Evidence | Device |
|---|---|---|---|
| Play, pause, seek, previous, next, queue, shuffle, repeat | ✅ | Measured, Integration, Interface | 📱 real output |
| Gapless between songs of one format | ✅ | Measured, sample-exact | |
| Loop region and hold-to-loop | ✅ | Measured, sample-exact | |
| Speed without pitch, pitch without speed | ✅ | Measured | |
| Per-song volume | ✅ | Measured | |
| Real waveforms, cached, with zoom and selection | ✅ | Measured (peaks) | |
| Sleep timer with fade | ✅ | Compiles | |
| Background audio, Lock Screen, Control Center, headset buttons | ✅ | Compiles | 📱 |
| Calls, alarms, unplugged headphones, Bluetooth, AirPlay | ✅ | Compiles | 📱 |
| Session restored at launch | ✅ | Integration | |

## Sound

| Feature | Status | Evidence | Device |
|---|---|---|---|
| Parametric equalizer: low shelf, bell, high shelf on one graph, exact numbers, switch and reset per section | ✅ | Measured against the drawn curve; interface | 📱 listening, feel while dragging |
| Live spectrum behind the curve | ✅ | Measured (analyser) | 📱 frame rate |
| 8-band and simple mode | ✅ | Measured against the drawn curve | 📱 listening |
| Requested boost is kept: no hidden cut, peaks left to the limiter | ✅ | Measured with the default settings | 📱 listening |
| Small changes near 0 dB behave; no zipper noise | ✅ | Measured | |
| Bass character: Kick, Sub, Warm | ✅ | Measured | 📱 listening |
| A/B, undo, bypass, reset, presets, per song or global | ✅ | Integration | |
| Headroom and clipping monitor | ✅ | Measured | |
| Compressor, saturation, distortion, filter, chorus, width, delay (tempo sync), reverb, limiter | ✅ | Measured | 📱 listening, CPU |

## Workshop

| Feature | Status | Evidence | Device |
|---|---|---|---|
| Stem separation on the device (Core ML) | ✅ | Measured against the reference network | 📱 speed, Neural Engine, quality |
| Stem volume, mute, solo, waveforms, export; mix kept per song | ✅ | Integration | |
| Recording, 24-bit, pause, levels, crash recovery | ✅ | Integration (recovery) | 📱 microphone |
| Trim, cut, fades, gain, undo; saved as a version | ✅ | Measured (renderer) | |
| Export: WAV, AIFF, FLAC, Apple Lossless, AAC, CAF | ✅ | Measured, every rate and depth offered | |
| Versions, notes, comparison in sync at matched loudness | ✅ | Integration | |
| Listening statistics with custom dates | ✅ | Integration | |
| Ten visualizers driven by the real signal | ✅ | Measured (analyser) | 📱 frame rate |

## Themes

| Feature | Status | Evidence | Device |
|---|---|---|---|
| Three styles for the whole app: Studio (default), Vivid, Pulse | ✅ | Contrast and structure tests; interface: every page, with pictures | 📱 look, frame rate |
| Vivid in eight colours, applied everywhere and kept | ✅ | Unit, interface | |
| 24 worlds as data | ✅ | Contrast and structure tests | |
| Own scenery, navigation, layout, type, icons, controls, player, waveform, equalizer, transitions | ✅ | Interface: every world opened, with pictures | 📱 frame rate, battery |
| Switching never interrupts music | ✅ | Interface | |
| Calm mode and Reduce Motion | ✅ | Compiles | |

## Left out on purpose

- **MP3 export.** iOS has no MP3 encoder. AAC is offered instead.
- **Cloud, sharing links, accounts.** The app has no network code.
- **Claims about other apps' equalizers.** No reference recordings were available, so this equalizer is calibrated by measurement, not by comparison.
