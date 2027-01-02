# Shooting Star

A private music library, player and sound workshop for iPhone. Native Swift and SwiftUI, no account, no ads, no analytics, no network requests: everything stays on the device unless you export or share it.

- **Your files, untouched.** Import MP3, AAC, Apple Lossless, WAV, AIFF, FLAC and CAF from Files, AirDrop or "Open in". Files are copied byte for byte and never rewritten.
- **A library that bends.** Albums, singles, artists, playlists, nested folders, projects, collections, smart collections, versions, notes, duplicates, history and listening statistics.
- **Sound you can shape.** A parametric equalizer (low shelf, bell, high shelf, or eight bands) whose graph is the exact response of the filters, with the live spectrum behind it, plus compressor, saturation, distortion, filter, chorus, width, delay, reverb and limiter. One sound for everything, or one per song.
- **A workshop.** Loops, hold-to-loop, speed and pitch, on-device stem separation, non-destructive edits saved as versions, 24-bit recording, and offline export in six formats.
- **Three styles.** Studio, Vivid and Pulse dress the whole app. Vivid comes in eight colours.
- **Twenty-four Theme Worlds** besides. Each has its own scenery, layout, navigation, type, controls, player, waveform, visualizer and transitions. Changing world never interrupts the music.

Current state, including what has **not** been tried on a real iPhone: [BUILD_STATUS.md](BUILD_STATUS.md). Feature by feature: [FEATURE_MATRIX.md](FEATURE_MATRIX.md). How it is built: [ARCHITECTURE.md](ARCHITECTURE.md).

## Build it

Needs Xcode 26 or later. Runs on iOS 17 and later, iPhone only.

```sh
open App/ShootingStar.xcodeproj      # scheme: ShootingStar
```

To run on your iPhone, select your team under *Signing & Capabilities* and, if needed, change the bundle identifier. There are no special entitlements and no package downloads.

```sh
# Engine, library and theme tests (macOS, or Linux with Swift 6.2)
cd Packages/StarCore && swift test

# App tests
xcodebuild test -project App/ShootingStar.xcodeproj -scheme ShootingStar \
  -destination 'platform=iOS Simulator,name=iPhone 17'
```

## The unsigned IPA

Every push builds one. Open the latest [CI run](../../actions/workflows/ci.yml) and download **ShootingStar-unsigned-ipa**. It contains the `.ipa` and a `REPORT.md` with version, commit, configuration and checksum.

It is not signed, so iOS will refuse it until you sign it with your own Apple Developer identity and provisioning profile. No credentials are stored in this repository or used by CI.

## Layout

| Path | What |
|---|---|
| `App/ShootingStar` | The app: audio engine, library services, themed components, screens |
| `App/Models` | The stem separation model (Core ML) |
| `Packages/StarCore` | Platform-independent core: `StarDSP`, `StarLibrary`, `StarThemes` |
| `Tools` | Model conversion, icon source, CI packaging |
| `Licenses` | Third-party licences |

## Credits

Stem separation uses the 4-stem model from [Spleeter](https://github.com/deezer/spleeter) (MIT, Deezer SA), converted to Core ML by `Tools/stems/convert.py`. Bundled typefaces are under the SIL Open Font License 1.1. Full texts are in [Licenses](Licenses) and inside the app under *Settings › About*.

World names describe styles and eras. All scenery and controls are original drawings made by the app; Shooting Star is not affiliated with any company they may bring to mind.
