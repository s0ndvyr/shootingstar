# Architecture

```
 SwiftUI screens ── themed components ── World (data)            StarThemes
        │
     AppModel ─┬─ Library ── LibraryStore (actor, SQLite)         StarLibrary
               ├─ Importer / Recorder / Analysis / ArtworkStore
               ├─ Player ── PlaybackEngine ── EffectUnit ── DSPChain   StarDSP
               ├─ SoundDesk (equalizer and effects, undo, A/B)
               └─ StemService ── Core ML
```

`StarCore` has no UI and no Apple-only audio code, so its mathematics is tested on any platform. The app target holds everything that needs iOS.

## Principles

1. **The original file is sacred.** Import copies it, hashes it and never opens it for writing. Titles, artwork, gain, loops, speed, sounds and edits live in the database.
2. **The audio thread is left alone.** Rendering code does not allocate, lock, log or touch reference counts. Parameters arrive through a wait-free triple buffer (`ParameterExchange`); meters leave through atomics.
3. **One chain for listening and exporting.** `Renderer` runs the same `DSPChain` in `AVAudioEngine`'s offline mode. A test compares both.
4. **Worlds are data.** A `World` value describes colours, materials, shapes, type, scenery, navigation, layouts, controls and motion. Views interpret it. The audio side does not import `StarThemes`.
5. **Nothing heavy on the main thread.** Import, hashing, waveform analysis, sorting, duplicate search, thumbnails, rendering and separation run elsewhere.
6. **Files arrive as copies.** `FilePicker` asks for copies, because opening in place depends on the app's identifier matching its signature. Only folders, which cannot be copied, open in place. Every choice ends in a result or a reason.

## Playback

```
player(s) ─▶ bus mixer ─▶ time/pitch ─▶ EffectUnit (DSPChain) ─▶ main mixer ─▶ output
```

- A *source* is one file, or several that must run in lockstep: four stems, or up to four takes being compared. They share one start time; switching takes only changes volumes.
- Pausing stops the players and remembers the position; playing schedules again from there.
- The next song is scheduled on the same player when formats match, so albums run without gaps.
- Loops are scheduled as repeated segments, sample-exact, and topped up by `tick()`.
- Time/pitch is bypassed when neutral: untouched audio stays bit-transparent up to float precision.
- Mono files would come out of a mixer 3 dB low. The engine and the renderer both correct it.
- The audio hardware is connected on the first play, never at launch. A stalled system audio service would otherwise end the app before it opens.
- `StarGuard` is a small Objective-C target that starts a player node and turns the exception AVFoundation raises on a stopped engine into a result Swift can handle.
- Interruptions, lost outputs (headphones pulled) and audio-service resets come from `AudioSession` as events. `Player` decides what each means.

### The sound chain

`own gain → filter → equalizer → compressor → saturation → distortion → chorus → width → delay → reverb → output → limiter`

The equalizer uses double-precision state-variable filters. Coefficients glide per sample, so dragging a band does not click. `EqualizerResponse` evaluates the same filters, which is why the graph is the response and not an illustration. The limiter looks ahead and is the last stage. It holds its gain over the slowest bass wave and lets go slowly after a long loud passage, so it does not bend the waves it is there to protect. Nothing turns the song down before the equalizer unless the listener chooses *Headroom › Full*.

Three modes share the same filters: *Parametric* (`sections`: low shelf, bell, high shelf), *Simple* and *8 bands*. `EqualizerCurve` draws all of them from the coefficients the audio thread uses.

Simple mode maps three knobs onto the same eight bands. The knob curve is fine near the centre. *Bass character* decides where the bass goes: Kick, Sub or Warm.

## Library

SQLite in WAL mode behind the `LibraryStore` actor, with versioned migrations. The interface reads immutable `LibrarySnapshot`s; every change goes through the store and yields a new one. Only file names are stored, never absolute paths, because iOS moves app containers.

On launch `Library.recover()`:

- restores the latest backup if the database is damaged, or rebuilds it from the audio files if there is none;
- adopts audio files the database does not know;
- finishes recordings a crash left behind;
- removes Trash older than 30 days, and artwork nobody uses;
- backs up the database once a day.

| Location | Contents |
|---|---|
| `Application Support/ShootingStar/Media` | Original audio, in device backups |
| `…/Artwork`, `…/Library`, `…/Recordings` | Covers, database, takes in progress |
| `…/Stems` | Separated stems, excluded from backups |
| `Caches/ShootingStar` | Waveforms and thumbnails, can be purged |

## Stems

`StemPipeline` (StarDSP) does the STFT, windowed overlap, soft masks and resynthesis. `CoreMLStemEstimator` supplies magnitudes for vocals, drums, bass and other. Masks sum to one, so the four stems add back up to the song. The network sees up to 11 kHz; masks above that are extended from the top of its range, a known limit of this model family. See `Tools/stems` for the conversion and the reference check.

## Themes

`Packages/StarCore/Sources/StarThemes`:

- `World.swift`: the vocabulary (palette, paint, material, figure, frames, navigation, layouts, motion).
- `Worlds*.swift`: the 24 worlds.
- `Styles.swift`: the three appearance styles, Studio, Vivid and Pulse, and the eight accents of Vivid.
- `Scene*.swift`: scenery as display lists. Each scene has a base drawn once and live parts drawn per frame.

`App/ShootingStar/Design` interprets them: `SceneView`, `SurfaceView`, `PanelView`, `NavBar`, `ArtworkView`, `WaveView`, `VisualizerView`, `EQGraph`, `Transitions`. Tests check text contrast in every world and that no two worlds share a structure.

**Styles and worlds live side by side.** A style is a `World` like any other, so it reaches every page, sheet and control by the same route, and nothing had to be moved or removed. What sets it apart: `WorldID.isStyle`, `World.styles` instead of `World.all`, a scene that stands still, and its own home layout, rows and transport. The *Themes* page offers the three styles; the 24 worlds are one step further in (`WorldsScreen`).

Two worlds are equal when their `look` and palette are. Vivid in blue is therefore another world than Vivid in rose, and everything drawn for one is drawn again for the other. Use `look`, not `id`, as the key of anything that is kept.

What keeps them cheap to draw:

- `Shade` paints a shadow once as a picture and stretches it. `LookTests` compares it with a live blur in every world. Use it instead of `.blur` or `.shadow` on anything that scrolls.
- Fill a shape with a texture or gradient; do not clip a rectangle to it. A custom clip costs an extra pass in every frame.
- `player.clock` changes five times a second. Read it only in small views of its own, such as `PlayedLine`.
- `HeldWorld` keeps hidden pages in their old world until a change of world has played out.
- `Smoothness` walks through the app and measures it. CI compares two builds with it; *Settings › About* runs it on a phone.

`World` is an immutable class on purpose. Every view holds the current one, and as a structure it needed more stack than an iPhone has. Keep large values out of views for the same reason; `Tools/ci/check_binary.py` watches for it.

**To add a world:** add a case to `WorldID`, a `World`, and a scene. No view needs to change.

Calm mode and the system's Reduce Motion still the scenery and replace transitions with fades.

## Why no Share Extension

An extension can only hand files to the app through an App Group, which requires signing with a team's entitlement. The app registers as a handler for audio documents instead, so it appears in the share sheet as *Open in Shooting Star* and receives AirDrop files, and works however you sign it.
