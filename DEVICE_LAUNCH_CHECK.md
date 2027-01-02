# Checking a launch on a real iPhone

A simulator result is not a pass here. Only steps done on a phone count. Note the phone, its iOS version and the build number shown under *Settings › About*.

Sign the IPA, install it, then:

| # | Do this | Passes when |
|---|---|---|
| 1 | Delete any older Shooting Star first. Install the new one and open it | The first screen appears |
| 2 | Leave it open for 60 seconds | It stays open |
| 3 | Open Home, Library, Studio, Record and Worlds, then choose two or three different worlds | Each opens, nothing closes |
| 4 | Import a song and play it | Sound comes out, the app stays open |
| 5 | Open the player, then Effects, Adjust, Stems, Edit and Export in Studio | Each opens |
| 6 | Close the app from the app switcher and open it again, three times | It opens with the song and world you left |
| 7 | Install the same IPA again over the app, without deleting it | It opens with your library intact |
| 8 | Lock the phone for a minute while music plays, then unlock | Music went on, the app is still open |

Step 1 tests a fresh start, steps 6 and 7 existing data.

## If it closes

Every launch writes its steps to a file as they happen, so the last lines show where it stopped.

1. Open the **Files** app › *On My iPhone* › *Shooting Star* › **Startup Log.txt**. If the app opens, it is also under *Settings › About › Share Startup Log*.
2. Send that file. It names the phone model, iOS version and build, and holds no song names.
3. If the folder is missing, the app never got as far as its own code. That points to signing or installation. In that case look in the iPhone's *Settings › Privacy & Security › Analytics & Improvements › Analytics Data* for an entry that starts with `ShootingStar`, and send that.

Reading the log:

| Last line | Where it stopped |
|---|---|
| `fonts` … `settings` | Setting up, in the step named |
| `first screen` | Drawing the first screen |
| `reading the library` … `last session` | Loading what was saved |
| `running`, then `main stack peak …` | The launch itself worked |
| `EXCEPTION …` | A system framework refused something; the reason follows |
| `CRASHED with signal …` | The signal, how much stack was in use, and where. `app+0x…` values are offsets in the app's binary: `xcrun atos -o ShootingStar -arch arm64 -l 0x100000000 <0x100000000 + offset>` |

## What CI covers instead

`Tools/ci/launch_check.sh` runs on every push. It uses a Release build without demo data, whose main thread has as little stack as an iPhone's, and covers a fresh install, 60 seconds open, every destination, three forced restarts, a library with songs, and playing one. `Tools/ci/check_binary.py` reads the finished iPhone binary for functions that need too much stack and for libraries iOS does not have. Neither can show signing problems, real audio hardware, memory limits or heat.
