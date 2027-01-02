# Shooting Star 1.0.3: audit and plan

Read-only audit of the 1.0.2 code (`f2c7acb`). Nothing in the repository was changed for it. Levels were measured on audio rendered through the app's own processing code.

## 1. Why the bass is weak

**The filters are correct. The app turns the whole song down before they run.**

With any boost, *Headroom: Balanced* (the default) lowers the song by half of the largest boost. The graph does not show this.

| Level change at | 30 Hz | 60 Hz | 100 Hz | 1 kHz |
|---|---|---|---|---|
| +14 dB low shelf at 58 Hz, as you set it | +12.8 | +6.6 | +1.8 | 0 |
| The same setting in 1.0.2 today | +5.9 | **−0.3** | **−5.0** | **−6.9** |
| 1.0.2's own first band (45 Hz) at +12 dB, today | +4.0 | **−2.4** | **−5.0** | **−5.7** |

On a loud test track (peaks at −0.3 dBFS), a +12 dB shelf at 58 Hz makes the bass **1.2 dB quieter** than no equalizer, and everything above 250 Hz 5.9 dB quieter.

Other causes, in order of weight:

1. **The first band sits at 45 Hz.** Even without the level cut, +12 dB there adds only 3 dB at 60 Hz and under 1 dB at 100 Hz, so most kick drums are barely touched.
2. **Q means something else for shelves.** Your screenshot of [untitled] shows 58 Hz, 14 dB, "Q: 1.0". Its drawn curve matches our shelf at Q 0.71 to 0.04 dB (RMS). Typing 1.0 into Shooting Star gives a different shape, with a dip of almost 1 dB around 150 Hz.
3. **Simple mode's Bass is a narrow bell** at 62 Hz with a cut at 270 Hz, plus the same level drop: +12 on the knob gives +5.8 dB at 62 Hz and −7.6 dB at 250 Hz.

What this does not tell us: the curve [untitled] draws is not proof of what it does to the sound. Section 6 has a way to measure that.

## 2. The signal path, checked

| Part | Finding |
|---|---|
| Coefficients: low shelf, bell, high shelf | Correct. Existing tests compare the drawn curve with rendered audio at 44.1, 48 and 96 kHz |
| dB to amplitude, frequency | Correct |
| Q | Correct, but on another scale than users expect for shelves (see above) |
| Stereo | Both channels share coefficients, so the image cannot shift |
| Insertion point | Song → speed and pitch → effects chain → output. Inside the chain: filter → EQ → compressor → … → limiter. Right place |
| Parameters reaching the engine | They do. The audio thread never waits for them, and changes glide over 12 ms |
| **Gain staging** | **The fault:** a hidden level cut in front of the EQ |
| **Graph against sound** | **Two mismatches:** the level cut is not drawn, and with processing set to *Bypassed* the graph still shows the curve |
| Limiter | 2.5 ms look-ahead, one band, fixed 90 ms release. Without the level cut it will work much harder than it does now, so it must be tested and probably improved |
| Gain range | ±15 dB |

The filter code stays. Replacing it with Apple's equalizer would gain nothing and lose smooth dragging.

## 3. Equalizer changes

- **The requested curve is what you get.** No hidden cut. +12 dB means +12 dB on the shelf.
- **Clipping is handled at the end, visibly.** The limiter catches peaks with look-ahead, and the page shows how many dB it is taking off. It gets a release that adapts to the music, checked for distortion on sustained bass. *Full headroom* stays as an option and says what it does.
- **An honest limit:** a song already mastered to full scale has no room left. There, a bass boost can only win by limiting peaks or by lowering everything else. On the loud test track, limiting alone kept 3.7 dB of extra bass and cost the rest 0.4 dB. Quieter songs get the full boost.
- **Low shelf starts at 90 Hz** (proposal), so the default reaches the kick. Shelf Q is shown so that 1.0 is the smooth shelf.
- **Saved sounds:** profiles on *Balanced* move to the new behaviour. They will be louder, which the changelog will say. *Full* and *Off* stay as chosen.
- **Simple mode** keeps its voicing. The Kick voice is narrow on purpose, so that it lifts the drum and not the whole low end; without the hidden cut its full +12 dB arrives. The low shelf is for more.

## 4. Parametric mode

**Three sections: low shelf, bell, high shelf,** on one graph, 20 Hz to 20 kHz, ±18 dB, with a clear zero line.

- Drag sideways for frequency, up and down for gain. Pinch or slide for the bell's Q.
- Frequency, gain and Q in a row above the graph; tap one to type an exact number.
- On/off and reset for each section, and *Reset all*. An inactive section is drawn hollow and pale.
- Live spectrum behind the curve, in its own colour and labelled. It shows the sound after the equalizer. The curve shows the filters only.
- The graph reads the same coefficients as the sound, and goes flat and grey when the EQ is off **or** bypassed.
- **The eight bands stay** as *8 bands* next to *Parametric*, because saved songs and presets use them.

Later changes to drawing: the spectrum gets its own layer, so the curve is not redrawn for every frame of music.

## 5. Three appearance styles

**How the 24 worlds work now.** Each is one shared `World` value: colours, lettering, panels, buttons, navigation, page layouts, player, sliders, waveform, EQ look, icons and motion. Every screen reads it. There are about 25 small exceptions in the screens for particular worlds.

**So the three styles become three new worlds** and reach every screen, sheet and control by the same route. Nothing is deleted.

| Style | Character |
|---|---|
| **Studio** (default on a fresh install) | Charcoal and neutral grey, almost flat surfaces, one warm accent, sober lettering, numbers in a monospaced face |
| **Vivid** (Apple Music direction) | Large headings, colour taken into soft gradients, big artwork, choice of accent colour |
| **Pulse** (Spotify direction) | Near-black, strong contrast, compact lists, green kept for what is active |

Names are proposals. No logos, icons, fonts or artwork from the three apps are used.

- **The appearance page shows exactly these three.** The 24 worlds move one tap deeper, to *Theme Worlds*, complete.
- **People who already use a world keep it** after updating.
- **New layouts are needed**, or the styles would only be recolours: a Home, list rows and a player for each.
- **Accent colours:** two worlds with the same name currently count as equal even if their colours differ. Changing the accent would leave old colours on screen. This has to change first.
- **System pieces** (spinners, menus, confirmation dialogs, the route button) take only the tint today. Spinners and dialogs get our own version; menus stay the system's with the right tint.
- Your pictures of the artwork trail and the spinning disc look like player visuals. I plan two such visuals for Studio, drawn from each song's own cover. Say so if you meant something else.

## 6. Comparing with [untitled]

I cannot run it, so I need one recording from you. `EQ test signal.wav` holds a quiet sweep, a quiet beat and a loud beat.

1. Import it into [untitled]. Set the low shelf to **58 Hz, +12 dB, Q 1.0**, everything else off.
2. Export or save the result as WAV if possible, and send it to me. Also send one export with the EQ flat.

From that I can measure its true response and how it treats loud songs. Without it, I can only match the drawn curve.

## 7. Tests

- Low shelf, bell and high shelf at plus and minus 3, 6, 12 and 15 dB, at several frequencies and Qs, at 44.1, 48, 88.2 and 96 kHz: rendered audio within 0.1 dB of the drawn curve.
- **With default settings**, not with headroom switched off as today's tests do. That is how this fault stayed hidden.
- Combined sections, bypass, each reset, left and right treated alike.
- +15 dB on a full-scale song: never above the ceiling, distortion on sustained bass below a set limit.
- Old profiles load and keep their curves.
- Interface: drag each point while music plays, change pages, and check that the sound changed.
- All three styles on every screen in pictures, switching back and forth, and the 24 worlds unchanged against 1.0.2.
- The launch, import and speed checks from 1.0.2.

## 8. Order of work

1. 1.0.2 finished: record its commit. Branch `claude/1.0.3` from it.
2. Equalizer and limiter, with tests.
3. Three-section graph and controls.
4. Accent and equality fix, then Studio, Vivid, Pulse, then the appearance page.
5. Full suite, memory and speed against 1.0.2, IPA 1.0.3 (4).

**Only your iPhone can settle:** how the bass sounds on your headphones and speaker, latency while dragging, and smoothness of the live spectrum.
