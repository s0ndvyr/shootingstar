import StarDSP
import StarThemes
import SwiftUI

/// The equalizer: low shelf, bell and high shelf on one graph, three plain knobs, or eight free bands.
struct SoundTab: View {
    @Environment(AppModel.self) private var app
    @Environment(\.world) private var w
    @Environment(\.calm) private var calm
    @State private var section: Int? = 0
    @State private var band: Int? = 1
    @AppStorage("eqSpectrum") private var spectrum = true

    /// For everything but dragging: the curve, the points and the numbers glide to where they go.
    private func glide(_ f: (inout EqualizerSettings) -> Void) { withAnimation(calm ? nil : .smooth(duration: 0.3)) { app.player.sound.edit { f(&$0.equalizer) } } }

    var body: some View {
        let d = app.player.sound, eq = d.profile.equalizer
        SoundHeader()
        PanelView("Equalizer", glyph: .eq) {
            VStack(spacing: 12) {
                HStack(spacing: 8) {
                    Chips(EqualizerMode.allCases, selection: Binding(get: { eq.mode }, set: { open($0) })) { switch $0 { case .parametric: "Parametric"; case .simple: "Simple"; case .bands: "8 Bands" } }
                    TextButton(eq.enabled ? "On" : "Off", active: eq.enabled) { glide { $0.enabled.toggle() } }.accessibilityLabel("Equalizer").accessibilityValue(eq.enabled ? "On" : "Off").accessibilityIdentifier("eq-on")
                }
                if eq.mode == .parametric, let i = section { values(eq.sections[i]) }
                graph(d, eq)
                switch eq.mode { case .parametric: sections(d, eq); case .simple: simple(d, eq); case .bands: bands(d, eq) }
                LevelStrip(explains: true)
            }
        }
        PanelView("Headroom", glyph: .sound) {
            VStack(alignment: .leading, spacing: 10) {
                Chips(HeadroomMode.allCases, selection: Binding(get: { eq.headroom }, set: { v in d.edit { $0.equalizer.headroom = v } })) { switch $0 { case .off: "Off"; case .balanced: "Half"; case .full: "Full" } }
                Text({ switch eq.headroom { case .off: "The song keeps its level and boosts sound as drawn. The limiter catches peaks."; case .balanced: "Turns the whole song down by half of the largest boost, so the limiter works less."; case .full: "Turns the whole song down by the largest boost. Cleanest, and quietest." } }() + (eq.headroomDB() < -0.05 ? " Now \(Format.db(eq.headroomDB()))." : "")).voice(.caption).inked(.soft)
                WorldSlider("Output", Binding(get: { d.profile.gainDB }, set: { v in d.edit { $0.gainDB = v } }), in: -12...12, reset: 0, centre: 0, step: 0.1, format: Format.db)
            }
        }
    }

    private func open(_ m: EqualizerMode) {
        glide {
            // The eight bands start from the knobs, until they have been set by hand.
            if m == .bands, $0.mode == .simple, $0.bands == EqualizerSettings.defaultBands { $0.expandToBands() } else { $0.mode = m }
        }
    }

    private func graph(_ d: SoundDesk, _ eq: EqualizerSettings) -> some View {
        VStack(spacing: 6) {
            EQGraph(desk: d, player: app.player, selected: eq.mode == .parametric ? $section : $band, spectrum: spectrum).frame(height: eq.mode == .parametric ? 220 : 200)
                .background { SurfaceView(w.eq.grid == .scope && w.id != .retroTech ? .rounded(8) : .rounded(10), Material(.solid(w.well), edge: .solid(w.palette.line), 1)) }
                .clipShape(RoundedRectangle(cornerRadius: 10))
            HStack(spacing: 14) {
                HStack(spacing: 6) { Capsule().fill(w.eq.line.style).frame(width: 16, height: 3); Text(d.profile.bypassed ? "Equalizer, bypassed" : eq.enabled ? "Equalizer" : "Equalizer, off").voice(.caption).inked(.soft) }
                Button { Haptics.tick(); spectrum.toggle() } label: {
                    HStack(spacing: 6) { RoundedRectangle(cornerRadius: 2).fill(w.palette.panelSoft.alpha(spectrum ? 0.5 : 0.12).color).frame(width: 16, height: 9); Text(spectrum ? "Sound now" : "Sound hidden").voice(.caption).inked(.soft) }.frame(minHeight: 36).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel("Live spectrum").accessibilityValue(spectrum ? "On" : "Off").accessibilityAddTraits(.isToggle)
                Spacer()
            }
        }
    }

    // MARK: Parametric

    /// What the point under the finger is set to, right above the graph.
    private func values(_ b: EqualizerBand) -> some View {
        HStack(spacing: 12) {
            FilterGlyph(kind: b.kind).stroke(w.palette.panelInk.color, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)).frame(width: 20, height: 10)
            if b.enabled {
                Text(Format.hz(b.frequency)).contentTransition(.numericText(value: b.frequency)).frame(maxWidth: .infinity, alignment: .leading)
                Text(Format.db(b.gainDB)).contentTransition(.numericText(value: b.gainDB)).frame(maxWidth: .infinity)
                Text("Q " + String(format: "%.2f", b.shownQ)).contentTransition(.numericText(value: b.shownQ)).frame(maxWidth: .infinity, alignment: .trailing)
            } else { Text("\(b.kind.title) is off").frame(maxWidth: .infinity, alignment: .leading) }
        }.voice(.numeral, size: 15).inked().lineLimit(1).minimumScaleFactor(0.7).frame(minHeight: 20).accessibilityHidden(true)
    }

    private func readout(_ eq: EqualizerSettings, _ i: Int) -> some View {
        let b = eq.sections[i]
        return VStack(spacing: 8) {
            HStack(spacing: 8) {
                Text(b.kind.title).voice(.heading).inked().contentTransition(.opacity).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 4)
                TextButton(b.enabled ? "On" : "Off", active: b.enabled) { glide { $0.sections[i].enabled.toggle() } }.accessibilityLabel(b.kind.title).accessibilityValue(b.enabled ? "On" : "Off").accessibilityIdentifier("eq-section-on")
                TextButton("Reset") { glide { $0.sections[i] = EqualizerSettings.defaultSections[i] } }.accessibilityLabel("Reset \(b.kind.title)").accessibilityIdentifier("eq-section-reset")
            }
            HStack(spacing: 8) {
                NumberBox("Frequency", b.frequency, in: EqualizerSettings.frequencyRange, format: Format.hz) { v in glide { $0.sections[i].frequency = v } }
                NumberBox("Gain", b.gainDB, in: EqualizerSettings.gainRange, format: Format.db) { v in glide { $0.sections[i].gainDB = v } }
                NumberBox("Q", b.shownQ, in: shownQ(b), format: { String(format: "%.2f", $0) }) { v in glide { $0.sections[i].shownQ = v } }
            }
        }
    }
    private func shownQ(_ b: EqualizerBand) -> ClosedRange<Double> { let k = b.kind.isShelf ? 2.0.squareRoot() : 1; return EqualizerSettings.qRange.lowerBound * k...EqualizerSettings.qRange.upperBound * k }

    @ViewBuilder private func sections(_ d: SoundDesk, _ eq: EqualizerSettings) -> some View {
        HStack(spacing: 8) {
            ForEach(eq.sections) { b in
                let on = section == b.id, c = on ? w.nav.selected : w.button
                Button { Haptics.tick(); withAnimation(calm ? nil : .snappy(duration: 0.25)) { section = b.id } } label: {
                    VStack(spacing: 5) {
                        FilterGlyph(kind: b.kind).stroke(c.ink.color, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)).frame(width: 26, height: 13)
                        Text(b.kind.title).voice(.caption).lineLimit(1).minimumScaleFactor(0.8).foregroundStyle(c.ink.color)
                    }.frame(maxWidth: .infinity, minHeight: 52).background { SurfaceView(c.figure.forText, c.material) }.opacity(b.enabled ? 1 : 0.5).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel(b.kind.title).accessibilityValue(b.enabled ? "\(Format.hz(b.frequency)), \(Format.db(b.gainDB))" : "Off").accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton).accessibilityIdentifier("eq-section-\(b.id)")
            }
        }
        if let i = section {
            readout(eq, i)
            let b = eq.sections[i], at = EqualizerSettings.defaultSections[i], path = \EqualizerSettings.sections[i]
            WorldSlider("Frequency", bind(d, path.appending(path: \.frequency)), in: EqualizerSettings.frequencyRange, reset: at.frequency, log: true, format: Format.hz)
            WorldSlider("Gain", bind(d, path.appending(path: \.gainDB)), in: EqualizerSettings.gainRange, reset: 0, centre: 0, step: 0.1, format: Format.db)
            WorldSlider(b.kind.isShelf ? "Slope (Q)" : "Width (Q)", bind(d, path.appending(path: \.shownQ)), in: shownQ(b), reset: at.shownQ, log: true, format: { String(format: "%.2f", $0) })
            Text(b.kind.isShelf ? "Drag a point: sideways for frequency, up or down for gain. Tap a number to type it. A Q of 1 is the smoothest shelf." : "Drag a point: sideways for frequency, up or down for gain. Pinch, or use the slider, to make the bell wider or narrower.")
                .voice(.caption).inked(.soft).frame(maxWidth: .infinity, alignment: .leading)
        }
        TextButton("Reset All", .undo, wide: true) { glide { $0.sections = EqualizerSettings.defaultSections } }.accessibilityIdentifier("eq-reset-all")
    }

    private func bind(_ d: SoundDesk, _ k: WritableKeyPath<EqualizerSettings, Double>) -> Binding<Double> { Binding(get: { d.profile.equalizer[keyPath: k] }, set: { v in d.edit { $0.equalizer[keyPath: k] = v } }) }

    // MARK: Simple

    @ViewBuilder private func simple(_ d: SoundDesk, _ eq: EqualizerSettings) -> some View {
        knob("Bass", d, \.bass); knob("Middle", d, \.mid); knob("Treble", d, \.treble)
        VStack(alignment: .leading, spacing: 4) {
            Text("Bass character").voice(.label).inked()
            Chips(BassVoice.allCases, selection: Binding(get: { eq.bassVoice }, set: { v in glide { $0.bassVoice = v } })) { switch $0 { case .kick: "Kick"; case .sub: "Sub"; case .warm: "Warm" } }
            Text({ switch eq.bassVoice { case .kick: "Punch around 60 Hz, with a little mud cleared away."; case .sub: "The deepest octave, for big speakers and headphones."; case .warm: "A broad lift up to the low middle." } }()).voice(.caption).inked(.soft)
        }.frame(maxWidth: .infinity, alignment: .leading)
        TextButton("Reset", .undo, wide: true) { glide { $0.bass = 0; $0.mid = 0; $0.treble = 0; $0.bassVoice = .kick } }
    }
    private func knob(_ t: String, _ d: SoundDesk, _ k: WritableKeyPath<EqualizerSettings, Double>) -> some View {
        WorldSlider(t, bind(d, k), in: -1...1, reset: 0, centre: 0, format: { Format.db(EqualizerSettings.gain(forPosition: $0)) })
    }

    // MARK: Eight bands

    @ViewBuilder private func bands(_ d: SoundDesk, _ eq: EqualizerSettings) -> some View {
        ScrollView(.horizontal) { HStack(spacing: 6) { ForEach(eq.bands) { b in TextButton("\(b.id + 1)", active: band == b.id) { band = b.id }.opacity(b.enabled ? 1 : 0.5).accessibilityLabel("Band \(b.id + 1)") } }.padding(.vertical, 5) }.scrollIndicators(.hidden)
        if let i = band, eq.bands.indices.contains(i) {
            let b = eq.bands[i], at = EqualizerSettings.defaultBands[i], path = \EqualizerSettings.bands[i]
            HStack {
                Menu { ForEach(FilterKind.allCases, id: \.self) { k in Button(k.title) { glide { $0.bands[i].kind = k } } } } label: { HStack(spacing: 6) { Text(b.kind.title).voice(.label); Image(systemName: "chevron.up.chevron.down").font(.caption2) }.inked(.accent).frame(minHeight: 44) }.accessibilityLabel("Filter type, \(b.kind.title)")
                Spacer()
                TextButton(b.enabled ? "On" : "Off", active: b.enabled) { glide { $0.bands[i].enabled.toggle() } }
                TextButton("Reset") { glide { $0.bands[i] = at } }
            }
            WorldSlider("Frequency", bind(d, path.appending(path: \.frequency)), in: EqualizerSettings.frequencyRange, reset: at.frequency, log: true, format: Format.hz)
            if b.kind.usesGain { WorldSlider("Gain", bind(d, path.appending(path: \.gainDB)), in: EqualizerSettings.gainRange, reset: 0, centre: 0, step: 0.1, format: Format.db) }
            WorldSlider(b.kind.isShelf ? "Slope (Q)" : "Width (Q)", bind(d, path.appending(path: \.shownQ)), in: shownQ(b), reset: at.shownQ, log: true, format: { String(format: "%.2f", $0) })
            Text("Drag points on the curve. Pinch to change the width.").voice(.caption).inked(.soft)
        }
        TextButton("Flatten all bands", .undo, wide: true) { glide { $0.bands = EqualizerSettings.defaultBands } }
    }
}

private extension World {
    /// The ground of graphs and number fields. On glass it darkens what is behind, so curves keep their contrast.
    var well: RGBA { let f = panel.material.fill.average; return id.isStyle && f.a < 0.6 ? RGBA.black.alpha(0.3) : f.mix(dark ? .black : .white, 0.22) }
}

/// A value that can be typed. Anything that is not a number leaves it as it was.
struct NumberBox: View {
    let label: String, value: Double, range: ClosedRange<Double>, format: (Double) -> String, set: (Double) -> Void
    @Environment(\.world) private var w
    @State private var text = ""
    @FocusState private var typing: Bool
    init(_ label: String, _ v: Double, in r: ClosedRange<Double>, format: @escaping (Double) -> String, set: @escaping (Double) -> Void) { self.label = label; value = v; range = r; self.format = format; self.set = set }

    var body: some View {
        VStack(spacing: 1) {
            Text(label).voice(.caption).inked(.soft)
            ZStack {
                // Old numbers stay in sight until the first new digit.
                if !typing || text.isEmpty { Text(format(value)).voice(.numeral, size: 16).inked(typing ? .soft : .ink).lineLimit(1).minimumScaleFactor(0.7).contentTransition(.numericText(value: value)).allowsHitTesting(false).accessibilityHidden(true) }
                TextField("", text: $text).focused($typing).keyboardType(.numbersAndPunctuation).submitLabel(.done).autocorrectionDisabled().textInputAutocapitalization(.never)
                    .multilineTextAlignment(.center).voice(.numeral, size: 16).inked().tint(w.palette.accent.color).onSubmit { typing = false }
                    .accessibilityLabel(label).accessibilityValue(format(value)).accessibilityHint("Type an exact value").accessibilityIdentifier("eq-number-\(label)")
            }.frame(minHeight: 24)
        }
        .padding(.vertical, 6).padding(.horizontal, 6).frame(maxWidth: .infinity, minHeight: 50)
        .background { SurfaceView(.rounded(9), Material(.solid(w.well), edge: .solid(typing ? w.palette.accent : w.palette.line), typing ? 2 : 1)) }
        .contentShape(Rectangle()).onTapGesture { typing = true }
        .onChange(of: typing) { _, now in
            if !now, let v = NumberEntry.value(text) { Haptics.tick(); set(v.clamped(to: range)) }
            text = ""
        }
    }
}
