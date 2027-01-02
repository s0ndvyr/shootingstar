# Changelog

## 1.0.2 (3)

### Fixed
- **Choosing a song in Files did nothing.** The app now asks Files for a copy instead of permission to open the original in place, which iOS refuses without a word to an app that was signed again under another identifier. An import can no longer end without a result or a reason. See [BUILD_STATUS.md](BUILD_STATUS.md).
- Folders have their own entry, *Import Folder*, because Files cannot hand over a folder as a copy. It is in the menu on Home, and appears when you hold the import button in the Library.
- When iOS refuses to hand over a chosen folder, the Files picker stays open with a spinner and tells the app nothing. The app now notices, closes it and says what to do.
- A song opened from another app while Shooting Star is still starting waits for the library instead of racing it.
- A copy that arrives incomplete is refused, and a first import that was interrupted is recovered at the next start.
- Storage counts again whenever the library changes.

### Faster, looking the same
- Shadows are painted once and reused instead of being blurred live.
- Textures, gloss, covers and frames are filled into their shape instead of being cut out with a mask.
- The playing position redraws only the clock and the progress line, not the whole player.
- Changing the world no longer throws away and rebuilds every page visited so far. Lists also stay where they were instead of jumping back to the top.
- The old world dissolves into the new one as a picture, and pages out of sight follow one by one once nobody is touching the screen.
- Generated covers are painted once and reused.
- Home builds its shelves as they scroll into view.
- ProMotion iPhones are allowed more than 60 frames per second.

### Added
- *Settings › About › Smoothness test* measures frame rates on the iPhone itself.
- CI imports through the real Files picker, and measures the old and the new build side by side.

## 1.0.1 (2)

### Fixed
- **Crash on opening, on every iPhone.** The first screen needed about 2.4 MB of stack, more than twice what an iPhone gives its main thread. It now needs about 0.2 MB. See [BUILD_STATUS.md](BUILD_STATUS.md).
- The effect unit refuses a buffer larger than its own storage instead of writing past it.

### Added
- A startup log in the Files app and under *Settings › About*, to find out why a launch failed.
- CI opens a release build with an iPhone-sized stack and checks the iPhone binary before the IPA is built.

## 1.0.0 (1)

First version.

### Added
- **Library:** songs, albums, singles, artists, playlists, projects, collections, nested folders, smart collections, favorites, history, search, sorting, filters, bulk actions, metadata and artwork editing, duplicate comparison, Trash, backups and recovery.
- **Import:** MP3, AAC, M4A, Apple Lossless, WAV, AIFF, FLAC and CAF; files, folders, AirDrop and "Open in".
- **Player:** gapless playback, queue, shuffle, repeat, loop, speed, pitch, per-song volume, sleep timer, waveform scrubbing, visualizers, Lock Screen and Control Center, session restore.
- **Sound:** parametric equalizer with simple and advanced modes, nine effects, presets, A/B, undo, per-song or global sounds, headroom and clipping monitor.
- **Workshop:** on-device stem separation, recording, non-destructive editing, versions, notes, synchronised comparison, export in six formats.
- **Worlds:** twenty-four Theme Worlds, each with its own scenery, layout, navigation and controls.
- **CI:** core, app and interface tests, pictures of every world, and an unsigned IPA on each push.
