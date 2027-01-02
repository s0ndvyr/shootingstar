import StarDSP
import StarLibrary
import StarThemes
import SwiftUI

enum StudioTab: String, CaseIterable, Codable, Identifiable {
    case sound, effects, adjust, stems, edit, export
    var id: String { rawValue }
    var title: String { switch self { case .sound: "Equalizer"; case .effects: "Effects"; case .adjust: "Adjust"; case .stems: "Stems"; case .edit: "Edit"; case .export: "Export" } }
}

/// Where songs are shaped. Everything acts on the song that is loaded, and nothing touches its file.
struct StudioScreen: View {
    @Environment(AppModel.self) private var app
    var body: some View {
        @Bindable var app = app
        Page("Studio", subtitle: app.player.current.map { "\($0.title) · \($0.displayArtist)" } ?? "No song loaded", actions: {
            if app.player.current != nil { GlyphButton(app.player.isPlaying ? .pause : .play, app.player.isPlaying ? "Pause" : "Play", role: .primary, size: 46) { app.player.toggle() } }
        }) {
            Chips(StudioTab.allCases, selection: $app.studioTab) { $0.title }.padding(.horizontal, -2)
            switch app.studioTab {
            case .sound: SoundTab()
            case .effects: EffectsTab()
            case .adjust: needsSong { AdjustTab(track: $0) }
            case .stems: needsSong { StemsTab(track: $0) }
            // Each page starts afresh for a new song. The ids must differ between pages: a lazy stack keeps a view whose id it already shows.
            case .edit: needsSong { EditTab(track: $0).id("edit-\($0.id)") }
            case .export: needsSong { ExportForm(track: $0).id("export-\($0.id)") }
            }
        }
    }
    @ViewBuilder private func needsSong<V: View>(@ViewBuilder _ f: (Track) -> V) -> some View {
        if let t = app.player.current { f(t) } else { EmptyState(.song, "Choose a song first", "Play something from your library and it opens here.", action: ("Open Library", { app.go(.library) })) }
    }
}

// MARK: Sound

/// Who the sound belongs to, and the tools shared by every sound page.
private struct SoundHeader: View {
    @Environment(AppModel.self) private var app
    var body: some View {
        let d = app.player.sound
        PanelView {
            VStack(spacing: 4) {
                HStack(spacing: 2) {
                    TextButton(d.slot == 0 ? "A" : "B", .compare, active: d.slot == 1) { d.switchSlot() }.accessibilityLabel("Sound \(d.slot == 0 ? "A" : "B")").accessibilityHint("Switches between two sounds")
                    Spacer()
                    BareButton(.undo, "Undo") { d.undo() }.disabled(!d.canUndo).opacity(d.canUndo ? 1 : 0.35)
                    Button { Haptics.tap(); d.redo() } label: { Icon(.undo).scaleEffect(x: -1).inked().frame(width: 44, height: 44) }.buttonStyle(.plain).disabled(!d.canRedo).opacity(d.canRedo ? 1 : 0.35).accessibilityLabel("Redo")
                    BareButton(.preset, "Presets") { app.sheet = .presets }
                    TextButton(d.profile.bypassed ? "Bypassed" : "On", active: !d.profile.bypassed) { d.edit { $0.bypassed.toggle() } }.accessibilityLabel("Sound processing").accessibilityValue(d.profile.bypassed ? "Bypassed" : "On")
                }
                if let t = app.player.current { WorldToggle("Only for this song", d.own ? "“\(t.title)” has its own sound" : "Changes apply to all songs", on: Binding(get: { d.own }, set: { d.setOwn($0) })) }
            }
        }
    }
}

/// Peak level after all processing, and whether anything ran over.
private struct LevelStrip: View {
    @Environment(\.onScreen) private var onScreen
    @Environment(AppModel.self) private var app
    @Environment(\.world) private var w
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20, paused: !app.player.isPlaying || !onScreen)) { _ in
            let m = app.player.engine.effect.chain.meters, peak = app.player.isPlaying ? gainToDecibels(Double(m.outputPeak)) : -60
            HStack(spacing: 10) {
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(w.palette.line.color)
                        Capsule().fill(w.slider.fill.style).frame(width: max(0, g.size.width * ((peak + 48) / 48).clamped(to: 0...1)))
                        if m.limiterReductionDB > 0.05 { Capsule().fill(w.palette.second.color).frame(width: min(g.size.width, g.size.width * Double(m.limiterReductionDB) / 24)).frame(maxWidth: .infinity, alignment: .trailing) }
                    }
                }.frame(height: 7)
                Text(peak < -50 ? "−∞" : String(format: "%.1f dB", peak)).voice(.numeral).inked(.soft).frame(width: 62, alignment: .trailing)
                Button { app.player.clearClip() } label: { HStack(spacing: 5) { Circle().fill(app.player.clipped ? RGBA(0xe5383b).color : w.palette.line.color).frame(width: 9, height: 9); Text("Peak").voice(.caption).inked(.soft) }.frame(minHeight: 44) }.buttonStyle(.plain).accessibilityLabel("Level exceeded full scale before the limiter").accessibilityValue(app.player.clipped ? "Yes. Tap to clear" : "No")
            }
        }
    }
}

private struct SoundTab: View {
    @Environment(AppModel.self) private var app
    @Environment(\.world) private var w
    @State private var band: Int? = 1

    var body: some View {
        let d = app.player.sound, eq = d.profile.equalizer
        SoundHeader()
        PanelView("Equalizer", glyph: .eq) {
            VStack(spacing: 14) {
                HStack {
                    TextButton("Simple", active: !eq.advanced) { d.edit { $0.equalizer.advanced = false } }
                    TextButton("Parametric", active: eq.advanced) { d.edit { $0.equalizer.expandToParametric() } }
                    Spacer()
                    TextButton(eq.enabled ? "On" : "Off", active: eq.enabled) { d.edit { $0.equalizer.enabled.toggle() } }.accessibilityLabel("Equalizer").accessibilityValue(eq.enabled ? "On" : "Off")
                }
                EQGraph(desk: d, sampleRate: app.player.engine.effect.chain.sampleRate, selected: $band).frame(height: 200)
                    .background { SurfaceView(w.eq.grid == .scope && w.id != .retroTech ? .rounded(8) : .rounded(10), Material(.solid(w.panel.material.fill.average.mix(w.dark ? .black : .white, 0.22)), edge: .solid(w.palette.line), 1)) }
                if eq.advanced { bands(d, eq) } else { simple(d, eq) }
                LevelStrip()
            }
        }
        PanelView("Headroom", glyph: .sound) {
            VStack(alignment: .leading, spacing: 10) {
                Chips(HeadroomMode.allCases, selection: Binding(get: { eq.headroom }, set: { v in d.edit { $0.equalizer.headroom = v } })) { switch $0 { case .off: "Off"; case .balanced: "Balanced"; case .full: "Full" } }
                Text({ switch eq.headroom { case .off: "No level change. The limiter catches any overs."; case .balanced: "Turns the song down by half of the largest boost."; case .full: "Turns the song down by the whole boost, so the equalizer can never overload." } }() + (eq.headroomDB() < -0.05 ? " Now \(Format.db(eq.headroomDB()))." : "")).voice(.caption).inked(.soft)
                WorldSlider("Output", Binding(get: { d.profile.gainDB }, set: { v in d.edit { $0.gainDB = v } }), in: -12...12, reset: 0, centre: 0, step: 0.1, format: Format.db)
            }
        }
    }

    @ViewBuilder private func simple(_ d: SoundDesk, _ eq: EqualizerSettings) -> some View {
        knob("Bass", d, \.bass); knob("Middle", d, \.mid); knob("Treble", d, \.treble)
        VStack(alignment: .leading, spacing: 4) {
            Text("Bass character").voice(.label).inked()
            Chips(BassVoice.allCases, selection: Binding(get: { eq.bassVoice }, set: { v in d.edit { $0.equalizer.bassVoice = v } })) { switch $0 { case .kick: "Kick"; case .sub: "Sub"; case .warm: "Warm" } }
            Text({ switch eq.bassVoice { case .kick: "Punch around 60 Hz, with a little mud cleared away."; case .sub: "The deepest octave, for big speakers and headphones."; case .warm: "A broad lift up to the low middle." } }()).voice(.caption).inked(.soft)
        }.frame(maxWidth: .infinity, alignment: .leading)
        TextButton("Reset", .undo, wide: true) { d.edit { let h = $0.equalizer.headroom; $0.equalizer = .init(); $0.equalizer.headroom = h } }
    }
    private func knob(_ t: String, _ d: SoundDesk, _ k: WritableKeyPath<EqualizerSettings, Double>) -> some View {
        WorldSlider(t, Binding(get: { d.profile.equalizer[keyPath: k] }, set: { v in d.edit { $0.equalizer[keyPath: k] = v } }), in: -1...1, reset: 0, centre: 0, format: { Format.db(EqualizerSettings.gain(forPosition: $0)) })
    }

    private func bind(_ d: SoundDesk, _ i: Int, _ k: WritableKeyPath<EqualizerBand, Double>) -> Binding<Double> { Binding(get: { d.profile.equalizer.bands[i][keyPath: k] }, set: { v in d.edit { $0.equalizer.bands[i][keyPath: k] = v } }) }
    @ViewBuilder private func bands(_ d: SoundDesk, _ eq: EqualizerSettings) -> some View {
        ScrollView(.horizontal) { HStack(spacing: 6) { ForEach(eq.bands) { b in TextButton("\(b.id + 1)", active: band == b.id) { band = b.id }.opacity(b.enabled ? 1 : 0.5).accessibilityLabel("Band \(b.id + 1)") } }.padding(.vertical, 5) }.scrollIndicators(.hidden)
        if let i = band, eq.bands.indices.contains(i) {
            let b = eq.bands[i]
            HStack {
                Menu { ForEach(FilterKind.allCases, id: \.self) { k in Button(k.title) { d.edit { $0.equalizer.bands[i].kind = k } } } } label: { HStack(spacing: 6) { Text(b.kind.title).voice(.label); Image(systemName: "chevron.up.chevron.down").font(.caption2) }.inked(.accent).frame(minHeight: 44) }.accessibilityLabel("Filter type, \(b.kind.title)")
                Spacer()
                TextButton(b.enabled ? "On" : "Off", active: b.enabled) { d.edit { $0.equalizer.bands[i].enabled.toggle() } }
                TextButton("Reset") { d.edit { $0.equalizer.bands[i] = EqualizerSettings.defaultBands[i] } }
            }
            WorldSlider("Frequency", bind(d, i, \.frequency), in: 20...20_000, reset: EqualizerSettings.defaultBands[i].frequency, log: true, format: Format.hz)
            if b.kind.usesGain { WorldSlider("Gain", bind(d, i, \.gainDB), in: -15...15, reset: 0, centre: 0, step: 0.1, format: Format.db) }
            WorldSlider("Width (Q)", bind(d, i, \.q), in: 0.2...8, reset: EqualizerSettings.defaultBands[i].q, log: true, format: { String(format: "%.2f", $0) })
            Text("Drag points on the curve. Pinch to change the width.").voice(.caption).inked(.soft)
        }
        TextButton("Flatten all bands", .undo, wide: true) { d.edit { $0.equalizer.bands = EqualizerSettings.defaultBands } }
    }
}

// MARK: Effects

private struct EffectsTab: View {
    @Environment(AppModel.self) private var app
    private var d: SoundDesk { app.player.sound }
    private func b<T: Equatable>(_ k: WritableKeyPath<SoundProfile, T>) -> Binding<T> { Binding(get: { d.profile[keyPath: k] }, set: { v in d.edit { $0[keyPath: k] = v } }) }

    var body: some View {
        let p = d.profile
        SoundHeader()
        PanelView { LevelStrip() }
        box("Compressor", \.compressor.enabled) {
            WorldSlider("Threshold", b(\.compressor.thresholdDB), in: -60...0, reset: -20, step: 0.5, format: Format.db)
            WorldSlider("Ratio", b(\.compressor.ratio), in: 1...20, reset: 3, log: true, format: { String(format: "%.1f : 1", $0) })
            WorldSlider("Attack", b(\.compressor.attackMS), in: 0.1...150, reset: 12, log: true, format: ms)
            WorldSlider("Release", b(\.compressor.releaseMS), in: 10...1500, reset: 140, log: true, format: ms)
            WorldSlider("Knee", b(\.compressor.kneeDB), in: 0...24, reset: 6, format: Format.db)
            WorldSlider("Make-up gain", b(\.compressor.makeupDB), in: 0...24, reset: 0, step: 0.1, format: Format.db)
            Reduction()
        }
        box("Saturation", \.saturation.enabled) { drive(\.saturation, [.tape, .tube]) }
        box("Distortion", \.distortion.enabled) { drive(\.distortion, [.hard, .fold]) }
        box("Filter", \.filter.enabled) {
            Chips([FilterKind.lowPass, .highPass, .bandPass, .notch], selection: b(\.filter.kind)) { $0.title }
            WorldSlider("Cutoff", b(\.filter.cutoff), in: 20...20_000, reset: 1200, log: true, format: Format.hz)
            WorldSlider("Resonance", b(\.filter.resonance), in: 0.3...8, reset: 0.9, log: true, format: { String(format: "%.2f", $0) })
        }
        box("Chorus", \.chorus.enabled) {
            WorldSlider("Rate", b(\.chorus.rateHz), in: 0.05...6, reset: 0.6, log: true, format: { String(format: "%.2f Hz", $0) })
            WorldSlider("Depth", b(\.chorus.depth), in: 0...1, reset: 0.45); WorldSlider("Mix", b(\.chorus.mix), in: 0...1, reset: 0.4)
        }
        box("Width", \.width.enabled) {
            WorldSlider("Stereo width", b(\.width.width), in: 0...2, reset: 1, centre: 1, format: { $0 < 0.01 ? "Mono" : String(format: "%.0f%%", $0 * 100) })
            WorldSlider("Keep bass centred below", b(\.width.monoBelowHz), in: 0...300, reset: 110, format: { $0 < 20 ? "Off" : Format.hz($0) })
        }
        box("Delay", \.delay.enabled) {
            let tempo = app.player.current?.bpm
            Chips([nil] + NoteDivision.allCases.map { Optional($0) }, selection: b(\.delay.sync)) { $0?.title ?? "Free" }.disabled(tempo == nil).opacity(tempo == nil ? 0.5 : 1)
            Text(tempo.map { "Follows the song at \(Int($0.rounded())) BPM: \(ms(p.delay.seconds(bpm: $0) * 1000))" } ?? "This song has no tempo yet. Set one in Edit Details to lock the delay to the beat.").voice(.caption).inked(.soft)
            if p.delay.sync == nil || tempo == nil { WorldSlider("Time", b(\.delay.timeMS), in: 10...2000, reset: 380, log: true, format: ms) }
            WorldSlider("Feedback", b(\.delay.feedback), in: 0...0.95, reset: 0.35); WorldSlider("Mix", b(\.delay.mix), in: 0...1, reset: 0.25)
            WorldSlider("Tone", b(\.delay.toneHz), in: 400...16_000, reset: 5500, log: true, format: Format.hz)
            WorldToggle("Ping-pong", on: b(\.delay.pingPong))
        }
        box("Reverb", \.reverb.enabled) {
            Chips(ReverbSpace.allCases, selection: Binding(get: { p.reverb.space }, set: { v in d.edit { $0.reverb.space = v; $0.reverb.decay = v.suggestedDecay } })) { "\($0)".capitalized }
            WorldSlider("Decay", b(\.reverb.decay), in: 0.2...12, reset: p.reverb.space.suggestedDecay, log: true, format: { String(format: "%.1f s", $0) })
            WorldSlider("Pre-delay", b(\.reverb.preDelayMS), in: 0...200, reset: 12, format: ms); WorldSlider("Mix", b(\.reverb.mix), in: 0...1, reset: 0.22)
        }
        box("Limiter", \.limiter.enabled) {
            WorldSlider("Ceiling", b(\.limiter.ceilingDB), in: -12...0, reset: -0.5, step: 0.1, format: Format.db)
            WorldSlider("Release", b(\.limiter.releaseMS), in: 10...1000, reset: 90, log: true, format: ms)
            if !p.limiter.enabled { Text("Without the limiter, loud boosts can distort.").voice(.caption).inked(.soft) }
        }
    }
    private func ms(_ v: Double) -> String { v < 10 ? String(format: "%.1f ms", v) : String(format: "%.0f ms", v) }
    @ViewBuilder private func drive(_ k: WritableKeyPath<SoundProfile, DriveSettings>, _ shapes: [DriveShape]) -> some View {
        Chips(shapes, selection: b(k.appending(path: \.shape))) { switch $0 { case .tape: "Tape"; case .tube: "Tube"; case .hard: "Hard"; case .fold: "Fold" } }
        WorldSlider("Drive", b(k.appending(path: \.drive)), in: 0...1, reset: 0.35); WorldSlider("Tone", b(k.appending(path: \.toneHz)), in: 800...18_000, reset: 12_000, log: true, format: Format.hz); WorldSlider("Mix", b(k.appending(path: \.mix)), in: 0...1, reset: 1)
    }
    private func box<V: View>(_ t: String, _ on: WritableKeyPath<SoundProfile, Bool>, @ViewBuilder _ c: @escaping () -> V) -> some View {
        EffectBox(title: t, on: b(on), reset: {
            let n = SoundProfile()
            d.edit {
                switch on {
                case \.compressor.enabled: $0.compressor = n.compressor; case \.saturation.enabled: $0.saturation = n.saturation; case \.distortion.enabled: $0.distortion = n.distortion
                case \.filter.enabled: $0.filter = n.filter; case \.chorus.enabled: $0.chorus = n.chorus; case \.width.enabled: $0.width = n.width
                case \.delay.enabled: $0.delay = n.delay; case \.reverb.enabled: $0.reverb = n.reverb; default: $0.limiter = n.limiter
                }
                $0[keyPath: on] = true
            }
        }, content: c)
    }
}

private struct Reduction: View {
    @Environment(\.onScreen) private var onScreen
    @Environment(AppModel.self) private var app
    @Environment(\.world) private var w
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20, paused: !app.player.isPlaying || !onScreen)) { _ in
            let r = app.player.isPlaying ? Double(app.player.engine.effect.chain.meters.compressorReductionDB) : 0
            HStack { Text("Reduction").voice(.label).inked(); GeometryReader { g in ZStack(alignment: .trailing) { Capsule().fill(w.palette.line.color); Capsule().fill(w.palette.second.color).frame(width: g.size.width * (abs(r) / 24).clamped(to: 0...1)) } }.frame(height: 7); Text(String(format: "%.1f dB", abs(r))).voice(.numeral).inked(.soft).frame(width: 60, alignment: .trailing) }
        }.accessibilityElement(children: .combine)
    }
}

/// One effect: a switch, and its controls while it is on.
private struct EffectBox<Content: View>: View {
    let title: String
    @Binding var on: Bool
    let reset: () -> Void
    @ViewBuilder var content: () -> Content
    @Environment(\.calm) private var calm
    var body: some View {
        PanelView { VStack(alignment: .leading, spacing: 10) { WorldToggle(title, on: $on); if on { content(); TextButton("Reset \(title)", .undo, wide: true, action: reset) } } }.animation(calm ? nil : .spring(duration: 0.35), value: on)
    }
}
extension NoteDivision { var title: String { switch self { case .half: "1/2"; case .dottedQuarter: "1/4 ·"; case .quarter: "1/4"; case .dottedEighth: "1/8 ·"; case .eighth: "1/8"; case .tripletEighth: "1/8 T"; case .sixteenth: "1/16" } } }

// MARK: Adjust

private struct AdjustTab: View {
    let track: Track
    @Environment(AppModel.self) private var app
    @Environment(\.world) private var w
    @State private var holding = false

    var body: some View {
        @Bindable var app = app
        let p = app.player
        PanelView("Loop", glyph: .loop) {
            VStack(spacing: 12) {
                WaveLoader(url: app.library.url(track)) { LoopEditor(wave: $0, duration: p.duration, loop: Binding(get: { p.loop }, set: { p.setLoop($0) })) }
                HStack {
                    TextButton("Start here") { let s = p.position; p.setLoop(s...min(p.duration, max(s + 0.05, p.loop?.upperBound ?? s + app.settings.loopLength))) }
                    TextButton("End here") { let e = p.position; if e > 0.05 { p.setLoop(min(p.loop?.lowerBound ?? max(0, e - app.settings.loopLength), e - 0.05)...e) } }
                    Spacer()
                    TextButton("Clear") { p.setLoop(nil) }.disabled(p.loop == nil)
                }
                if let l = p.loop { Text("\(Format.precise(l.lowerBound)) – \(Format.precise(l.upperBound)) · \(String(format: "%.2f", l.upperBound - l.lowerBound)) s").voice(.numeral).inked(.soft) }
                hold
                Chips(lengths, selection: $app.settings.loopLength) { length($0) }
            }
        }
        PanelView("Speed and Pitch", glyph: .speed) {
            VStack(spacing: 12) {
                WorldSlider("Speed", Binding(get: { p.speed }, set: { p.setSpeed($0, cents: p.cents) }), in: 0.25...2.5, reset: 1, centre: 1, log: true, step: 0.01, format: { v in String(format: "%.2f×", v) + (track.bpm.map { String(format: " · %.0f BPM", $0 * v) } ?? "") })
                Chips([0.5, 0.75, 1, 1.25, 1.5, 2], selection: Binding(get: { p.speed }, set: { p.setSpeed($0, cents: p.cents) })) { String(format: $0 == 1 ? "1×" : "%.4g×", $0) }
                WorldSlider("Pitch", Binding(get: { p.cents / 100 }, set: { p.setSpeed(p.speed, cents: ($0 * 100).rounded()) }), in: -12...12, reset: 0, centre: 0, step: 0.1, format: { v in String(format: "%+.1f semitones", v) })
                HStack { TextButton("−1") { p.setSpeed(p.speed, cents: p.cents - 100) }.accessibilityLabel("One semitone down"); TextButton("+1") { p.setSpeed(p.speed, cents: p.cents + 100) }.accessibilityLabel("One semitone up"); Spacer(); TextButton("Reset") { p.setSpeed(1, cents: 0) } }
                WorldSlider("Volume of this song", Binding(get: { p.current?.gainDB ?? 0 }, set: { p.setGain($0) }), in: -12...12, reset: 0, centre: 0, step: 0.1, format: Format.db)
            }
        }
        TextButton("Record over an idea", .mic, wide: true) { app.go(.record) }
    }

    private var lengths: [Double] { [0.25, 0.5, 1, 2, 4, 8] }
    private func length(_ s: Double) -> String {
        if let b = track.bpm { let beats = s * b / 60; return beats < 0.9 ? String(format: "%.2g s", s) : String(format: "%.2g s", s) }
        return String(format: "%.2g s", s)
    }

    /// Repeats for exactly as long as a finger rests on it.
    private var hold: some View {
        let c = holding ? w.nav.selected : w.primary
        return HStack(spacing: 8) { Icon(.loop, size: 18); Text(holding ? "Looping" : "Hold to loop \(length(app.settings.loopLength))").voice(.heading) }
            .foregroundStyle(c.ink.color).frame(maxWidth: .infinity, minHeight: 64).background { SurfaceView(c.figure.forText, c.material, depth: holding ? 1 : 0) }
            .gesture(DragGesture(minimumDistance: 0).onChanged { _ in
                guard !holding, app.player.isPlaying else { return }
                holding = true; Haptics.thud()
                let s = app.player.position; app.player.holdLoop(s...min(app.player.duration, s + app.settings.loopLength))
            }.onEnded { _ in if holding { holding = false; app.player.holdLoop(nil) } })
            .opacity(app.player.isPlaying ? 1 : 0.5)
            .accessibilityElement().accessibilityLabel("Hold to loop").accessibilityAddTraits(.isToggle).accessibilityValue(holding ? "On" : "Off")
            .accessibilityAction { holding.toggle(); let s = app.player.position; app.player.holdLoop(holding ? s...min(app.player.duration, s + app.settings.loopLength) : nil) }
    }
}

/// A zoomable waveform with a draggable region.
struct LoopEditor: View {
    let wave: Waveform?
    let duration: Double
    @Binding var loop: ClosedRange<Double>?
    var label = "Loop"
    @Environment(\.onScreen) private var onScreen
    @Environment(AppModel.self) private var app
    @Environment(\.world) private var w
    /// Visible part of the song, in seconds.
    @State private var view: ClosedRange<Double>?
    @State private var grabbed: Int?
    @State private var origin: ClosedRange<Double>?
    @State private var draft: ClosedRange<Double>?
    @State private var zoomFrom: ClosedRange<Double>?

    private var shown: ClosedRange<Double> { view ?? 0...max(duration, 0.01) }

    var body: some View {
        let v = shown, span = v.upperBound - v.lowerBound, current = draft ?? loop
        VStack(spacing: 8) {
            GeometryReader { g in
                let s = g.size
                TimelineView(.animation(minimumInterval: 1.0 / 20, paused: !app.player.isPlaying || !onScreen)) { _ in
                    Canvas { c, s in
                        func x(_ t: Double) -> Double { (t - v.lowerBound) / span * s.width }
                        let d = WaveDrawing(style: w.wave), r = CGRect(x: 0, y: 6, width: s.width, height: s.height - 12)
                        if let wave, duration > 0 {
                            let cols = wave.columns(d.count(s.width), in: (v.lowerBound / duration).clamped(to: 0...1)...(v.upperBound / duration).clamped(to: 0...1))
                            d.draw(c, cols, in: r, played: x(app.player.position).clamped(to: 0...s.width), dim: current == nil ? 1 : 0.45)
                            if let l = current { var q = c; q.clip(to: Path(CGRect(x: x(l.lowerBound), y: 0, width: x(l.upperBound) - x(l.lowerBound), height: s.height))); q.fill(Path(CGRect(origin: .zero, size: s)), with: .color(w.palette.second.alpha(0.2).color)); d.draw(q, cols, in: r, played: x(app.player.position).clamped(to: 0...s.width)) }
                        }
                        if let l = current { for t in [l.lowerBound, l.upperBound] { c.fill(Path(CGRect(x: x(t) - 1, y: 0, width: 2, height: s.height)), with: .color(w.palette.second.color)); c.fill(Path(ellipseIn: CGRect(x: x(t) - 7, y: s.height / 2 - 7, width: 14, height: 14)), with: .color(w.palette.second.color)) } }
                        c.fill(Path(CGRect(x: x(app.player.position) - 0.75, y: 0, width: 1.5, height: s.height)), with: .color(w.palette.panelInk.color))
                    }
                }
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { d in
                    func t(_ x: Double) -> Double { (v.lowerBound + x / s.width * span).clamped(to: 0...duration) }
                    if grabbed == nil {
                        let a = d.startLocation.x, near = 26.0 / s.width * span
                        origin = loop
                        if let l = loop, abs(t(a) - l.lowerBound) < near { grabbed = 0 } else if let l = loop, abs(t(a) - l.upperBound) < near { grabbed = 1 } else if let l = loop, l.contains(t(a)) { grabbed = 2 } else { grabbed = 3 }
                    }
                    guard abs(d.translation.width) > 4 || draft != nil else { return }
                    let move = d.translation.width / s.width * span
                    switch (grabbed, origin) {
                    case (0, let l?): draft = min(max(0, l.lowerBound + move), l.upperBound - 0.05)...l.upperBound
                    case (1, let l?): draft = l.lowerBound...max(min(duration, l.upperBound + move), l.lowerBound + 0.05)
                    case (2, let l?): let n = l.upperBound - l.lowerBound, a = (l.lowerBound + move).clamped(to: 0...max(0, duration - n)); draft = a...(a + n)
                    default: let a = t(d.startLocation.x), b = t(d.location.x); if abs(a - b) > 0.05 { draft = min(a, b)...max(a, b) }
                    }
                }.onEnded { d in
                    if let draft { loop = draft } else { app.player.seek((v.lowerBound + d.location.x / s.width * span).clamped(to: 0...duration)) }
                    draft = nil; grabbed = nil; origin = nil
                })
                .simultaneousGesture(MagnifyGesture().onChanged { m in if zoomFrom == nil { zoomFrom = v }; draft = nil; zoom(zoomFrom!, 1 / m.magnification, v.lowerBound + m.startAnchor.x * span) }.onEnded { _ in zoomFrom = nil })
            }
            .frame(height: 112)
            .accessibilityElement().accessibilityLabel("\(label) region").accessibilityValue(current.map { "\(Format.spoken($0.lowerBound)) to \(Format.spoken($0.upperBound))" } ?? "None")
            .accessibilityAdjustableAction { d in guard let l = loop else { return }; let m = d == .increment ? 0.5 : -0.5, a = (l.lowerBound + m).clamped(to: 0...max(0, duration - (l.upperBound - l.lowerBound))); loop = a...(a + l.upperBound - l.lowerBound) }
            HStack(spacing: 4) {
                BareButton(.search, "Zoom to selection", size: 15) { if let l = loop { let n = (l.upperBound - l.lowerBound) * 0.25; view = max(0, l.lowerBound - n)...min(duration, l.upperBound + n) } else { zoom(v, 0.5, app.player.position) } }
                Button { zoom(v, 2, (v.lowerBound + v.upperBound) / 2) } label: { Text("−").voice(.title).inked().frame(width: 44, height: 44) }.buttonStyle(.plain).accessibilityLabel("Zoom out")
                Button { zoom(v, 0.5, app.player.position) } label: { Text("+").voice(.title).inked().frame(width: 44, height: 44) }.buttonStyle(.plain).accessibilityLabel("Zoom in")
                if view != nil { WorldSlider("Scroll", Binding(get: { v.lowerBound }, set: { view = $0...min(duration, $0 + span) }), in: 0...max(0.01, duration - span), showsText: false, format: Format.time) } else { Spacer() }
                Text(Format.time(span)).voice(.numeral).inked(.soft)
            }
        }
    }
    private func zoom(_ r: ClosedRange<Double>, _ k: Double, _ at: Double) {
        let n = ((r.upperBound - r.lowerBound) * k).clamped(to: 0.2...max(0.2, duration))
        if n >= duration * 0.98 { view = nil; return }
        let a = (at - n * ((at - r.lowerBound) / (r.upperBound - r.lowerBound)).clamped(to: 0...1)).clamped(to: 0...max(0, duration - n)); view = a...(a + n)
    }
}

// MARK: Stems

extension Stem { var title: String { switch self { case .vocals: "Vocals"; case .drums: "Drums"; case .bass: "Bass"; case .other: "Everything else" } } }

private struct StemsTab: View {
    let track: Track
    @Environment(AppModel.self) private var app
    @Environment(\.world) private var w
    @State private var exporting = false

    var body: some View {
        let hash = track.contentHash, p = app.player
        switch app.stems.state(hash) {
        case .none:
            PanelView("Separate this song", glyph: .stems) {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Splits “\(track.title)” into vocals, drums, bass and everything else, on this iPhone. Nothing is uploaded.").voice(.body).inked()
                    Text("Needs about \(Format.bytes(Int64(track.duration * 44_100 * 2 * 3 * 4 * 0.5))) of space. Expect some bleed between parts: separation is an estimate, not the original multitrack.").voice(.caption).inked(.soft)
                    TextButton("Separate", .stems, role: .primary, wide: true) { app.stems.separate(app.library.url(track), hash: hash) }
                }
            }
        case .working(let f):
            PanelView("Separating", glyph: .stems) { VStack(alignment: .leading, spacing: 12) { ProgressBar(value: f); Text("\(Int(f * 100))%. You can keep listening.").voice(.label).inked(.soft); TextButton("Cancel", wide: true) { app.stems.cancel(hash) } } }
        case .failed(let e): EmptyState(.info, "Separation stopped", e, action: ("Try Again", { app.stems.separate(app.library.url(track), hash: hash) }))
        case .ready:
            PanelView {
                VStack(spacing: 8) {
                    WorldToggle("Play stems", p.stemGains == nil ? "Hearing the original mix" : "Hearing the separated parts", on: Binding(get: { p.stemGains != nil }, set: { p.useStems($0 ? app.stems.urls(hash) : nil) })).disabled(p.comparison != nil)
                }
            }
            ForEach(Array(Stem.allCases.enumerated()), id: \.element) { i, s in StemRow(stem: s, url: app.stems.urls(hash)?[i]) }
            HStack { TextButton("Export Stems", .export, wide: true) { export(hash) }.disabled(exporting); TextButton("Delete Stems", .trash, wide: true) { p.useStems(nil); app.stems.remove(hash) } }
            if exporting { ProgressView().frame(maxWidth: .infinity) }
        }
    }

    private func export(_ hash: String) {
        guard let urls = app.stems.urls(hash) else { return }
        exporting = true
        let dir = app.paths.work.appending(path: Paths.safeName(track.title) + " Stems", directoryHint: .isDirectory), settings = app.settings.export, title = track.title
        Task {
            defer { exporting = false }
            do {
                try? FileManager.default.removeItem(at: dir); try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                for (s, u) in zip(Stem.allCases, urls) { try await Renderer.render(RenderRequest(sources: [u], output: settings), to: dir.appending(path: "\(Paths.safeName(title)) - \(s.title).\(settings.format.fileExtension)")) }
                app.share(dir)
            } catch { app.library.problem = error.localizedDescription }
        }
    }
}

private struct PlayedThumb: View {
    let wave: Waveform?, player: Player
    @Environment(\.onScreen) private var onScreen
    var body: some View { WaveThumb(wave: wave, progress: onScreen && player.duration > 0 ? player.clock / player.duration : 0) }
}

private struct StemRow: View {
    let stem: Stem, url: URL?
    @Environment(AppModel.self) private var app
    @Environment(\.world) private var w
    var body: some View {
        let p = app.player, l = p.stemGains?[stem] ?? .init(), live = p.stemGains != nil
        PanelView {
            VStack(spacing: 6) {
                HStack {
                    Text(stem.title).voice(.heading).inked(); Spacer()
                    GlyphButton(.mute, "Mute \(stem.title)", size: 40, active: l.muted) { var n = l; n.muted.toggle(); p.setStem(stem, n) }
                    GlyphButton(.solo, "Solo \(stem.title)", size: 40, active: l.solo) { var n = l; n.solo.toggle(); p.setStem(stem, n) }
                }
                WaveLoader(url: url) { PlayedThumb(wave: $0, player: p) }.frame(height: 38)
                WorldSlider("Volume of \(stem.title)", Binding(get: { l.volume }, set: { var n = l; n.volume = $0; p.setStem(stem, n) }), in: 0...1.5, reset: 1, centre: 1, showsText: false)
            }.opacity(live ? 1 : 0.55).disabled(!live)
        }
    }
}

struct ProgressBar: View {
    let value: Double
    @Environment(\.world) private var w
    var body: some View {
        GeometryReader { g in ZStack(alignment: .leading) { SurfaceView(w.slider.trackFigure == .wave ? .capsule : w.slider.trackFigure, w.slider.track); FigureShape(w.slider.trackFigure == .wave ? .capsule : w.slider.trackFigure).fill(w.slider.fill.style).frame(width: max(8, g.size.width * value.clamped(to: 0...1))) } }
            .frame(height: max(8, w.slider.trackHeight)).animation(.linear(duration: 0.2), value: value).accessibilityElement().accessibilityLabel("Progress").accessibilityValue("\(Int(value * 100)) percent")
    }
}

// MARK: Edit

/// Cuts and fades kept as a recipe. Saving renders a new version and links it to the original.
struct EditRecipe: Equatable {
    var keep: [ClosedRange<Double>]
    var fadeIn = 0.0, fadeOut = 0.0, gainDB = 0.0
    var length: Double { keep.reduce(0) { $0 + $1.upperBound - $1.lowerBound } }
    /// Removes a stretch wherever it overlaps what is kept.
    mutating func cut(_ r: ClosedRange<Double>) {
        keep = keep.flatMap { k -> [ClosedRange<Double>] in
            guard r.upperBound > k.lowerBound, r.lowerBound < k.upperBound else { return [k] }
            var o: [ClosedRange<Double>] = []
            if r.lowerBound - k.lowerBound > 0.01 { o.append(k.lowerBound...r.lowerBound) }
            if k.upperBound - r.upperBound > 0.01 { o.append(r.upperBound...k.upperBound) }
            return o
        }
    }
    mutating func trim(to r: ClosedRange<Double>) { keep = keep.compactMap { k in let a = max(k.lowerBound, r.lowerBound), b = min(k.upperBound, r.upperBound); return b - a > 0.01 ? a...b : nil } }
}

private struct EditTab: View {
    let track: Track
    @Environment(AppModel.self) private var app
    @Environment(\.world) private var w
    @State private var recipe: EditRecipe
    @State private var past: [EditRecipe] = []
    @State private var future: [EditRecipe] = []
    @State private var region: ClosedRange<Double>?
    @State private var working: Double?
    @State private var job: Task<Void, Never>?
    @State private var name = ""
    @State private var withSound = false

    init(track: Track) { self.track = track; _recipe = State(initialValue: EditRecipe(keep: [0...max(track.duration, 0.01)])) }
    private func change(_ f: (inout EditRecipe) -> Void) { var r = recipe; f(&r); guard r != recipe else { return }; past.append(recipe); future = []; recipe = r; region = nil }

    var body: some View {
        let dirty = recipe != EditRecipe(keep: [0...max(track.duration, 0.01)])
        PanelView("Trim and cut", glyph: .trim) {
            VStack(spacing: 12) {
                WaveLoader(url: app.library.url(track)) { LoopEditor(wave: $0, duration: track.duration, loop: $region, label: "Edit") }
                kept
                HStack {
                    TextButton("Keep selection") { if let r = region { change { $0.trim(to: r) } } }.disabled(region == nil)
                    TextButton("Cut selection", .trim) { if let r = region { change { $0.cut(r) } } }.disabled(region == nil || region!.upperBound - region!.lowerBound > recipe.length - 0.1)
                    Spacer()
                }
                HStack {
                    Text("New length \(Format.precise(recipe.length))").voice(.numeral).inked(.soft); Spacer()
                    BareButton(.undo, "Undo edit") { if let p = past.popLast() { future.append(recipe); recipe = p } }.disabled(past.isEmpty).opacity(past.isEmpty ? 0.35 : 1)
                    Button { Haptics.tap(); if let f = future.popLast() { past.append(recipe); recipe = f } } label: { Icon(.undo).scaleEffect(x: -1).inked().frame(width: 44, height: 44) }.buttonStyle(.plain).disabled(future.isEmpty).opacity(future.isEmpty ? 0.35 : 1).accessibilityLabel("Redo edit")
                }
                WorldSlider("Fade in", $recipe.fadeIn, in: 0...10, reset: 0, step: 0.05, format: sec); WorldSlider("Fade out", $recipe.fadeOut, in: 0...20, reset: 0, step: 0.05, format: sec)
                WorldSlider("Gain", $recipe.gainDB, in: -24...24, reset: 0, centre: 0, step: 0.1, format: Format.db)
                TextButton("Bring loudest peak to −1 dB", wide: true) { normalise() }
            }
        }
        PanelView("Save as a new version", glyph: .versions) {
            VStack(alignment: .leading, spacing: 12) {
                ThemedField("Version name", $name)
                WorldToggle("Include equalizer and effects", "Renders the sound you hear into the new version", on: $withSound)
                Text("The original file stays exactly as it is. You can switch back at any time in Versions.").voice(.caption).inked(.soft)
                if let working { ProgressBar(value: working); TextButton("Cancel", wide: true) { job?.cancel() } } else {
                    HStack { TextButton("Discard", wide: true) { recipe = EditRecipe(keep: [0...track.duration]); past = []; future = []; region = nil }.disabled(!dirty); TextButton("Save Version", .check, role: .primary, wide: true) { save() }.disabled(!dirty && !withSound) }
                }
            }
        }
    }
    private func sec(_ v: Double) -> String { String(format: "%.2f s", v) }
    private var kept: some View {
        GeometryReader { g in ZStack(alignment: .leading) { Capsule().fill(w.palette.line.color); ForEach(Array(recipe.keep.enumerated()), id: \.offset) { _, k in Capsule().fill(w.slider.fill.style).frame(width: max(2, (k.upperBound - k.lowerBound) / max(track.duration, 0.01) * g.size.width)).offset(x: k.lowerBound / max(track.duration, 0.01) * g.size.width) } } }.frame(height: 6).accessibilityElement().accessibilityLabel("Kept parts").accessibilityValue(recipe.keep.map { "\(Format.time($0.lowerBound)) to \(Format.time($0.upperBound))" }.joined(separator: ", "))
    }
    private func normalise() {
        Task {
            guard let wave = try? await app.analysis.waveform(for: app.library.url(track)) else { return }
            let peak = wave.columns(1200).map { Double($0.magnitude) }.max() ?? 1
            change { $0.gainDB = (-1 - gainToDecibels(max(peak, 0.0001))).clamped(to: -24...24) }
        }
    }
    private func save() {
        let p = app.player, label = name.trimmingCharacters(in: .whitespaces).isEmpty ? "Edit \(Date().formatted(date: .abbreviated, time: .shortened))" : name
        let rate = min(96_000, ExportFormat.flac.rates.contains(track.sampleRate) ? track.sampleRate : track.sampleRate > 48_000 ? 96_000 : 48_000)
        var r = RenderRequest(sources: [app.library.url(track)], keep: recipe.keep, fadeIn: recipe.fadeIn, fadeOut: recipe.fadeOut, gainDB: recipe.gainDB, output: ExportSettings(format: .flac, sampleRate: rate, bitDepth: 24))
        if withSound { r.sound = p.sound.profile(for: track); r.gainDB += track.gainDB; r.bpm = track.bpm }
        let tmp = app.paths.work.appending(path: UUID().uuidString + ".flac"), request = r, lib = app.library, source = track
        working = 0
        job = Task {
            defer { working = nil }
            do {
                try await Renderer.render(request, to: tmp) { f in Task { @MainActor in working = f } }
                let id = try await Importer.adopt(recording: tmp, name: source.title, folder: source.folderID, source: .render, like: source, label: label, paths: lib.paths, store: lib.store)
                await lib.perform { try await $0.link([source.id, id]) }
                app.say("Saved as a new version"); past = []; future = []; recipe = EditRecipe(keep: [0...source.duration]); name = ""
                app.sheet = .versions(source.id)
            } catch is CancellationError {} catch { app.library.problem = error.localizedDescription }
        }
    }
}

// MARK: Export

struct ExportForm: View {
    let track: Track
    @Environment(AppModel.self) private var app
    @State private var name: String
    @State private var sound = true
    @State private var tempo = true
    @State private var onlyLoop = false
    @State private var tail = true
    @State private var progress: Double?
    @State private var job: Task<Void, Never>?
    @State private var done: URL?
    @State private var saving = false
    init(track: Track) { self.track = track; _name = State(initialValue: track.artist.isEmpty ? track.title : "\(track.artist) - \(track.title)") }

    var body: some View {
        @Bindable var app = app
        let s = app.settings.export, f = s.format, changed = track.speed != 1 || track.pitchCents != 0, loop = track.loopStart.flatMap { a in track.loopEnd.map { (a, $0) } }
        let seconds = ((onlyLoop ? loop.map { $0.1 - $0.0 } : nil) ?? track.duration) / (tempo && changed ? track.speed : 1)
        PanelView("Format", glyph: .export) {
            VStack(alignment: .leading, spacing: 10) {
                Chips(ExportFormat.allCases, selection: $app.settings.export.format) { $0.name }.onChange(of: f) { app.settings.export = app.settings.export.resolved }
                Text(f.summary).voice(.caption).inked(.soft)
                Text("Sample rate").voice(.label).inked(); Chips(f.rates, selection: $app.settings.export.sampleRate) { String(format: "%g kHz", $0 / 1000) }
                if !f.depths.isEmpty { Text("Bit depth").voice(.label).inked(); Chips(f.depths, selection: $app.settings.export.bitDepth) { $0 == 32 ? "32-bit float" : "\($0)-bit" } }
                if !f.bitRates.isEmpty { Text("Quality").voice(.label).inked(); Chips(f.bitRates, selection: $app.settings.export.kbps) { "\($0) kbps" } }
                Text("About \(Format.bytes(s.resolved.estimatedBytes(seconds)))").voice(.numeral).inked(.soft)
            }
        }
        PanelView("Contents", glyph: .sound) {
            VStack(alignment: .leading, spacing: 8) {
                ThemedField("File name", $name)
                WorldToggle("Equalizer and effects", "Exactly as it plays now", on: $sound)
                if sound { WorldToggle("Let echoes ring out", "Adds time at the end for reverb and delay", on: $tail) }
                if changed { WorldToggle("Speed and pitch", on: $tempo) }
                if loop != nil { WorldToggle("Only the loop", on: $onlyLoop) }
            }
        }
        if let progress { PanelView("Exporting") { VStack(spacing: 12) { ProgressBar(value: progress); TextButton("Cancel", wide: true) { job?.cancel() } } } } else if let done {
            PanelView("Ready", glyph: .check) {
                VStack(alignment: .leading, spacing: 10) {
                    Text(done.lastPathComponent).voice(.body).inked()
                    HStack { TextButton("Save to Files", .folder, role: .primary, wide: true) { saving = true }; TextButton("Share", .share, wide: true) { app.share(done) } }
                    TextButton("Export Again", wide: true) { self.done = nil }
                }
            }.fileMover(isPresented: $saving, file: done) { r in if case .success = r { self.done = nil; app.say("Saved") } }
        } else {
            TextButton("Export", .export, role: .primary, wide: true) { export(loop) }.accessibilityIdentifier("export-start")
            TextButton("Share original file", .share, wide: true) { app.shareOriginal(track) }
        }
    }

    private func export(_ loop: (Double, Double)?) {
        let s = app.settings.export.resolved, url = Paths.unique(Paths.safeName(name), s.format.fileExtension, in: app.paths.work), t = track, p = app.player.sound.profile(for: t)
        var r = RenderRequest(sources: [app.library.url(t)], output: s)
        if sound { r.sound = p; r.gainDB = t.gainDB; r.bpm = t.bpm; if tail, !p.bypassed { r.tail = max(p.reverb.enabled ? min(p.reverb.decay, 12) : 0, p.delay.enabled ? min(6, p.delay.seconds(bpm: t.bpm) * 8) : 0) } }
        if tempo { r.speed = t.speed; r.cents = t.pitchCents }
        if onlyLoop, let loop { r.keep = [loop.0...loop.1] }
        let request = r, art = t.artwork.flatMap { app.artwork.data($0) }
        progress = 0
        job = Task {
            defer { progress = nil }
            do {
                try await Renderer.render(request, to: url) { f in Task { @MainActor in if progress != nil { progress = f } } }
                await Renderer.tag(url, title: t.title, artist: t.artist, album: t.album, artwork: art)
                Haptics.thud(); done = url
            } catch is CancellationError {} catch { app.library.problem = error.localizedDescription }
        }
    }
}
