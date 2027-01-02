import Foundation

// Each stage works in place on two channel pointers, owns preallocated memory, and never
// allocates or locks while processing. Switching a stage on or off crossfades.

typealias Channel = UnsafeMutablePointer<Float>

/// Fixed-size circular line with a power-of-two length.
struct DelayLine {
    let data: UnsafeMutablePointer<Float>
    let capacity: Int
    let mask: Int
    var head = 0

    init(minimum: Int) {
        var n = 64
        while n < minimum + 4 { n <<= 1 }
        capacity = n; mask = n - 1
        data = .allocate(capacity: n)
        data.initialize(repeating: 0, count: n)
    }

    func free() { data.deallocate() }
    mutating func clear() { data.update(repeating: 0, count: capacity) }

    @inline(__always) mutating func push(_ x: Float) { data[head] = x; head = (head &+ 1) & mask }
    /// The sample pushed `n` pushes ago; 1 is the most recent.
    @inline(__always) func tap(_ n: Int) -> Float { data[(head &- n) & mask] }
    @inline(__always) func tap(_ d: Double) -> Float {
        let n = Int(d), f = Float(d - Double(n))
        let a = tap(n), b = tap(n + 1)
        return a + (b - a) * f
    }
}

struct EqualizerStage {
    static let sub = 16
    let n = EqualizerSettings.bandCount
    let sections: UnsafeMutablePointer<StereoSVF>
    /// `mix` fades a band in and out, so adding, removing or retyping one never steps the signal.
    let freq, gain, q, mix: UnsafeMutablePointer<Glide>
    let kind, wanted: UnsafeMutablePointer<FilterKind>
    let on: UnsafeMutablePointer<Bool>
    var sampleRate = 48_000.0
    var glide = 0.02

    init() {
        func make<T>(_ v: T, _ n: Int) -> UnsafeMutablePointer<T> {
            let p = UnsafeMutablePointer<T>.allocate(capacity: n); p.initialize(repeating: v, count: n); return p
        }
        sections = make(StereoSVF(), n)
        freq = make(Glide(log2(1000)), n); gain = make(Glide(0), n); q = make(Glide(1), n); mix = make(Glide(0), n)
        kind = make(.bell, n); wanted = make(.bell, n); on = make(false, n)
    }

    func free() {
        sections.deallocate(); freq.deallocate(); gain.deallocate(); q.deallocate(); mix.deallocate()
        kind.deallocate(); wanted.deallocate(); on.deallocate()
    }

    mutating func prepare(_ sr: Double) {
        sampleRate = sr
        glide = 1 - exp(-Double(Self.sub) / (0.012 * sr))
        for i in 0..<n { sections[i].reset(); update(i) }
    }

    mutating func set(_ p: UnsafePointer<Double>, enabled: Bool, snap: Bool) {
        for i in 0..<n {
            let b = p + Slot.bands + i * Slot.bandStride
            on[i] = enabled && b[0] > 0.5
            guard on[i] else { if snap { mix[i] = Glide(0) }; continue }
            wanted[i] = FilterKind(rawValue: Int(b[1])) ?? .bell
            freq[i].target = log2(max(b[2], 10)); gain[i].target = b[3]; q[i].target = b[4]
            if snap || mix[i].value == 0 {
                kind[i] = wanted[i]
                freq[i].snap(); gain[i].snap(); q[i].snap()
                sections[i].reset()
                if snap { mix[i] = Glide(1) }
            }
            update(i)
        }
    }

    private func update(_ i: Int) {
        sections[i].c = SVFCoefficients(kind: kind[i], frequency: exp2(freq[i].value), gain: gain[i].value, q: q[i].value, sampleRate: sampleRate)
    }

    mutating func process(_ l: Channel, _ r: Channel, _ frames: Int) {
        for i in 0..<n {
            mix[i].target = on[i] && kind[i] == wanted[i] ? 1 : 0
            if mix[i].value == 0 && mix[i].target == 0 {
                if on[i] { // Faded out in order to change type.
                    kind[i] = wanted[i]; sections[i].reset(); gain[i].snap(); freq[i].snap(); q[i].snap(); update(i)
                    mix[i].target = 1
                } else { continue }
            }
            if kind[i].usesGain && gain[i].value == 0 && gain[i].target == 0 {
                // Flat bands cost nothing and leave the signal bit-exact.
                sections[i].reset(); freq[i].snap(); q[i].snap(); mix[i].snap(); update(i)
                continue
            }
            var s = sections[i]
            var at = 0
            while at < frames {
                let end = min(at + Self.sub, frames)
                // Parameters glide per sub-block; coefficients and fades are then interpolated per
                // sample, which is what keeps fast drags free of stepping.
                let m0 = mix[i].value
                mix[i].step(glide)
                let dm = (mix[i].value - m0) / Double(Self.sub)
                if freq[i].isMoving || gain[i].isMoving || q[i].isMoving {
                    freq[i].step(glide); gain[i].step(glide); q[i].step(glide)
                    let next = SVFCoefficients(kind: kind[i], frequency: exp2(freq[i].value), gain: gain[i].value, q: q[i].value, sampleRate: sampleRate)
                    let d = next.delta(from: s.c, over: Double(Self.sub))
                    for j in at..<end {
                        s.c.advance(d)
                        let x = SIMD2(Double(l[j]), Double(r[j]))
                        let o = x + (s.tick(x) - x) * (m0 + dm * Double(j - at + 1))
                        l[j] = Float(o.x); r[j] = Float(o.y)
                    }
                    s.c = next
                } else {
                    for j in at..<end {
                        let x = SIMD2(Double(l[j]), Double(r[j]))
                        let y = s.tick(x)
                        let o = m0 == 1 && dm == 0 ? y : x + (y - x) * (m0 + dm * Double(j - at + 1))
                        l[j] = Float(o.x); r[j] = Float(o.y)
                    }
                }
                at = end
            }
            sections[i] = s
        }
    }
}

struct FilterStage {
    var svf = StereoSVF()
    var wet = Glide(0), freq = Glide(10), q = Glide(0.9)
    var kind = FilterKind.lowPass
    var sampleRate = 48_000.0, k = 0.02

    mutating func prepare(_ sr: Double) { sampleRate = sr; k = 1 - exp(-16 / (0.012 * sr)); svf.reset() }

    mutating func set(_ p: UnsafePointer<Double>, snap: Bool) {
        wet.target = p[Slot.filterOn]; freq.target = log2(max(p[Slot.filterFreq], 10)); q.target = p[Slot.filterQ]
        kind = FilterKind(rawValue: Int(p[Slot.filterKind])) ?? .lowPass
        if snap { wet.snap(); freq.snap(); q.snap() }
    }

    mutating func process(_ l: Channel, _ r: Channel, _ frames: Int) {
        if wet.value == 0 && wet.target == 0 { svf.reset(); return }
        var at = 0
        while at < frames {
            let end = min(at + 16, frames)
            let w0 = wet.value
            wet.step(k); freq.step(k); q.step(k)
            let dw = (wet.value - w0) / 16
            let next = SVFCoefficients(kind: kind, frequency: exp2(freq.value), gain: 0, q: q.value, sampleRate: sampleRate)
            if svf.c.k == 1 && svf.c.m0 == 1 && svf.c.m1 == 0 { svf.c = next }
            let d = next.delta(from: svf.c, over: 16)
            for j in at..<end {
                svf.c.advance(d)
                let x = SIMD2(Double(l[j]), Double(r[j]))
                let y = x + (svf.tick(x) - x) * (w0 + dw * Double(j - at + 1))
                l[j] = Float(y.x); r[j] = Float(y.y)
            }
            if end - at == 16 { svf.c = next }
            at = end
        }
    }
}

struct CompressorStage {
    var settings = CompressorSettings()
    var wet = Glide(0), makeup = Glide(0), threshold = Glide(-20)
    var held = -120.0, level = -120.0
    var attack = 0.0, release = 0.0, k = 0.001
    var sampleRate = 48_000.0
    /// Deepest reduction in the last block, in dB (≤ 0), for the meter.
    var reduction = 0.0

    mutating func prepare(_ sr: Double) { sampleRate = sr; k = 1 - exp(-1 / (0.015 * sr)); held = -120; level = -120 }

    mutating func set(_ p: UnsafePointer<Double>, snap: Bool) {
        wet.target = p[Slot.compOn]
        threshold.target = p[Slot.compThreshold]
        settings.ratio = p[Slot.compRatio]; settings.kneeDB = p[Slot.compKnee]
        attack = exp(-1 / (max(p[Slot.compAttack], 0.05) * 0.001 * sampleRate))
        release = exp(-1 / (max(p[Slot.compRelease], 1) * 0.001 * sampleRate))
        makeup.target = p[Slot.compMakeup]
        if snap { wet.snap(); makeup.snap(); threshold.snap() }
    }

    mutating func process(_ l: Channel, _ r: Channel, _ frames: Int) {
        reduction = 0
        if wet.value == 0 && wet.target == 0 { held = -120; level = -120; return }
        for j in 0..<frames {
            wet.step(k); makeup.step(k); threshold.step(k)
            settings.thresholdDB = threshold.value
            // Linked detector: both channels always receive the same gain.
            let x = 20 * log10(Double(max(abs(l[j]), abs(r[j]))) + 1e-6)
            held = max(x, release * held + (1 - release) * x)
            level = attack * level + (1 - attack) * held
            let change = settings.gainChangeDB(forLevel: level)
            reduction = min(reduction, change)
            let g = Float(1 + (pow(10, (change + makeup.value) / 20) - 1) * wet.value)
            l[j] *= g; r[j] *= g
        }
    }
}

/// Waveshaper with first-order antiderivative anti-aliasing, level-compensated.
struct DriveStage {
    var shape = DriveShape.tape
    var wet = Glide(0), drive = Glide(0), tone = Glide(13)
    var x1 = SIMD2<Double>.zero, dc = SIMD2<Double>.zero, lp = SIMD2<Double>.zero
    var sampleRate = 48_000.0, k = 0.001

    mutating func prepare(_ sr: Double) { sampleRate = sr; k = 1 - exp(-1 / (0.015 * sr)); x1 = .zero; dc = .zero; lp = .zero }

    mutating func set(on: Double, shape: Double, drive d: Double, tone t: Double, mix: Double, snap: Bool) {
        wet.target = on > 0.5 ? mix : 0
        drive.target = d * 30; tone.target = log2(max(t, 200))
        self.shape = DriveShape(rawValue: Int(shape)) ?? .tape
        if snap { wet.snap(); drive.snap(); tone.snap() }
    }

    @inline(__always) private func bias() -> Double { shape == .tube ? 0.35 : 0 }

    @inline(__always) func f(_ x: Double) -> Double {
        switch shape {
        case .tape, .tube: tanh(x)
        case .hard: max(-1, min(1, x))
        case .fold: sin(x)
        }
    }

    /// Antiderivative of `f`.
    @inline(__always) func F(_ x: Double) -> Double {
        switch shape {
        case .tape, .tube: let a = abs(x); return a + log1p(exp(-2 * a)) - 0.6931471805599453
        case .hard: let a = abs(x); return a < 1 ? 0.5 * x * x : a - 0.5
        case .fold: return 1 - cos(x)
        }
    }

    @inline(__always) func shaped(_ x: Double, _ prev: Double) -> Double {
        let d = x - prev
        return abs(d) < 1e-4 ? f(0.5 * (x + prev)) : (F(x) - F(prev)) / d
    }

    mutating func process(_ l: Channel, _ r: Channel, _ frames: Int) {
        if wet.value == 0 && wet.target == 0 { x1 = .zero; return }
        let dcK = 1 - exp(-2 * .pi * 12 / sampleRate)
        var g = pow(10, drive.value / 20), comp = pow(g, -0.72)
        var toneK = 1 - exp(-2 * .pi * exp2(tone.value) / sampleRate)
        let b = bias()
        for j in 0..<frames {
            if drive.isMoving || tone.isMoving {
                drive.step(k); tone.step(k)
                g = pow(10, drive.value / 20); comp = pow(g, -0.72)
                toneK = 1 - exp(-2 * .pi * exp2(tone.value) / sampleRate)
            }
            wet.step(k)
            let dry = SIMD2(Double(l[j]), Double(r[j]))
            let x = dry * g + b
            var y = SIMD2(shaped(x.x, x1.x), shaped(x.y, x1.y))
            x1 = x
            dc += (y - dc) * dcK
            y = (y - dc) * comp
            lp += (y - lp) * toneK
            let o = dry + (lp - dry) * wet.value
            l[j] = Float(o.x); r[j] = Float(o.y)
        }
    }
}

struct ChorusStage {
    var a: DelayLine, b: DelayLine
    var wet = Glide(0), depth = Glide(0), rate = 0.6, phase = 0.0
    var sampleRate = 48_000.0, k = 0.001

    init(sampleRate: Double) { a = DelayLine(minimum: Int(sampleRate * 0.05)); b = DelayLine(minimum: Int(sampleRate * 0.05)) }
    func free() { a.free(); b.free() }
    mutating func prepare(_ sr: Double) { sampleRate = sr; k = 1 - exp(-1 / (0.02 * sr)); a.clear(); b.clear() }

    mutating func set(_ p: UnsafePointer<Double>, snap: Bool) {
        wet.target = p[Slot.chorusOn] > 0.5 ? p[Slot.chorusMix] : 0
        depth.target = p[Slot.chorusDepth]; rate = p[Slot.chorusRate]
        if snap { wet.snap(); depth.snap() }
    }

    mutating func process(_ l: Channel, _ r: Channel, _ frames: Int) {
        if wet.value == 0 && wet.target == 0 { return }
        let base = 0.012 * sampleRate, swing = 0.007 * sampleRate, inc = 2 * Double.pi * rate / sampleRate
        for j in 0..<frames {
            wet.step(k); depth.step(k)
            a.push(l[j]); b.push(r[j])
            phase += inc; if phase > 2 * .pi { phase -= 2 * .pi }
            let s = sin(phase) * swing * depth.value, c = cos(phase) * swing * depth.value
            let wl = 0.5 * (a.tap(base + s) + a.tap(base * 1.4 - c))
            let wr = 0.5 * (b.tap(base + c) + b.tap(base * 1.4 - s))
            let w = Float(wet.value)
            l[j] = l[j] * (1 - 0.35 * w) + wl * w
            r[j] = r[j] * (1 - 0.35 * w) + wr * w
        }
    }
}

struct WidthStage {
    var on = Glide(0), width = Glide(1), low = 0.0, lowK = 0.0, k = 0.001
    var sampleRate = 48_000.0
    mutating func prepare(_ sr: Double) { sampleRate = sr; k = 1 - exp(-1 / (0.02 * sr)); low = 0 }
    mutating func set(_ p: UnsafePointer<Double>, snap: Bool) {
        on.target = p[Slot.widthOn]; width.target = p[Slot.width]
        lowK = p[Slot.widthMono] > 1 ? 1 - exp(-2 * .pi * p[Slot.widthMono] / sampleRate) : 0
        if snap { on.snap(); width.snap() }
    }
    mutating func process(_ l: Channel, _ r: Channel, _ frames: Int) {
        if on.value == 0 && on.target == 0 { low = 0; return }
        for j in 0..<frames {
            on.step(k); width.step(k)
            let m = Double(l[j] + r[j]) * 0.5, s = Double(l[j] - r[j]) * 0.5
            low += (s - low) * lowK
            let wide = (s - low) * width.value
            let side = s + (wide - s) * on.value
            l[j] = Float(m + side); r[j] = Float(m - side)
        }
    }
}

struct DelayStage {
    var a: DelayLine, b: DelayLine
    var wet = Glide(0), time = Glide(0.3), feedback = Glide(0), ping = Glide(0)
    var toneK: Float = 1, fa: Float = 0, fb: Float = 0
    var sampleRate = 48_000.0, k = 0.001, slow = 0.0001
    var idle = 0

    init(sampleRate: Double) {
        let n = Int(sampleRate * (DelaySettings.maximumSeconds + 0.1))
        a = DelayLine(minimum: n); b = DelayLine(minimum: n)
    }
    func free() { a.free(); b.free() }
    mutating func prepare(_ sr: Double) {
        sampleRate = sr; k = 1 - exp(-1 / (0.02 * sr)); slow = 1 - exp(-1 / (0.08 * sr)); a.clear(); b.clear(); fa = 0; fb = 0
    }
    mutating func set(_ p: UnsafePointer<Double>, snap: Bool) {
        wet.target = p[Slot.delayOn] > 0.5 ? p[Slot.delayMix] : 0
        time.target = p[Slot.delayTime]; feedback.target = min(p[Slot.delayFeedback], 0.95); ping.target = p[Slot.delayPing]
        toneK = Float(1 - exp(-2 * .pi * min(p[Slot.delayTone], sampleRate * 0.45) / sampleRate))
        if snap { wet.snap(); time.snap(); feedback.snap(); ping.snap() }
    }
    mutating func process(_ l: Channel, _ r: Channel, _ frames: Int) {
        if wet.value == 0 && wet.target == 0 {
            if idle == 1 { a.clear(); b.clear(); fa = 0; fb = 0; idle = 0 }
            return
        }
        idle = 1
        for j in 0..<frames {
            wet.step(k); time.step(slow); feedback.step(k); ping.step(k)
            // The echo is written after reading, so a tap of n returns the input n samples ago.
            let d = max(time.value * sampleRate, 1)
            let ea = a.tap(d), eb = b.tap(d)
            fa += (ea - fa) * toneK; fb += (eb - fb) * toneK
            let g = Float(feedback.value), pp = Float(ping.value)
            let mono = (l[j] + r[j]) * 0.5
            let ia = l[j] + (mono - l[j]) * pp, ib = r[j] * (1 - pp)
            a.push(ia + (fa + (fb - fa) * pp) * g)
            b.push(ib + (fb + (fa - fb) * pp) * (pp > 0.5 ? max(g, 0.0001) : g))
            let w = Float(wet.value)
            l[j] += ea * w; r[j] += eb * w
        }
    }
}

/// Eight-line feedback delay network with input diffusion and per-line damping.
struct ReverbStage {
    static let lengths: [Double] = [0.0297, 0.0371, 0.0411, 0.0437, 0.0533, 0.0617, 0.0683, 0.0797]
    static let diffusers: [Double] = [0.0047, 0.0036, 0.0127, 0.0093]
    let lines: UnsafeMutablePointer<DelayLine>
    let pre: UnsafeMutablePointer<DelayLine>
    let diff: UnsafeMutablePointer<DelayLine>
    let len, gain, damp, ap: UnsafeMutablePointer<Float>
    let base: UnsafeMutablePointer<Double>
    var wet = Glide(0), preDelay = Glide(0), duck = Glide(1)
    var space = -1, pendingSpace = 1, decay = 1.2
    var dampK: Float = 0.5, hpL: Float = 0, hpR: Float = 0, hpK: Float = 0.01
    var phase = 0.0
    var sampleRate = 48_000.0, k = 0.001
    var dirty = false

    init(sampleRate sr: Double) {
        lines = .allocate(capacity: 8); pre = .allocate(capacity: 2); diff = .allocate(capacity: 8)
        len = .allocate(capacity: 8); gain = .allocate(capacity: 8); damp = .allocate(capacity: 8); ap = .allocate(capacity: 8)
        base = .allocate(capacity: 12)
        for i in 0..<8 {
            (lines + i).initialize(to: DelayLine(minimum: Int(Self.lengths[i] * 2 * sr) + 64))
            (diff + i).initialize(to: DelayLine(minimum: Int(Self.diffusers[i % 4] * 1.2 * sr) + 8))
            len[i] = 1000; gain[i] = 0; damp[i] = 0; ap[i] = 1
            base[i] = Self.lengths[i]
        }
        for i in 0..<4 { base[8 + i] = Self.diffusers[i] }
        for i in 0..<2 { (pre + i).initialize(to: DelayLine(minimum: Int(0.26 * sr))) }
    }

    func free() {
        for i in 0..<8 { lines[i].free(); diff[i].free() }
        for i in 0..<2 { pre[i].free() }
        lines.deallocate(); pre.deallocate(); diff.deallocate(); len.deallocate(); gain.deallocate(); damp.deallocate(); ap.deallocate(); base.deallocate()
    }

    mutating func prepare(_ sr: Double) {
        sampleRate = sr; k = 1 - exp(-1 / (0.015 * sr)); hpK = Float(1 - exp(-2 * .pi * 130 / sr))
        clear(); space = -1
    }

    private mutating func clear() {
        for i in 0..<8 { lines[i].clear(); diff[i].clear(); damp[i] = 0 }
        pre[0].clear(); pre[1].clear(); hpL = 0; hpR = 0; dirty = false
    }

    private mutating func configure(_ s: Int) {
        space = s
        let sp = ReverbSpace(rawValue: s) ?? .room
        for i in 0..<8 { len[i] = Float((base[i] * sp.size * sampleRate).rounded()) }
        for i in 0..<8 { ap[i] = Float(max(2, (base[8 + i % 4] * (i < 4 ? 1 : 1.09) * sampleRate).rounded())) }
        dampK = Float(1 - exp(-2 * .pi * sp.dampingHz / sampleRate))
        setDecay()
    }

    private mutating func setDecay() {
        // -60 dB after `decay` seconds, independent of each line's length.
        for i in 0..<8 { gain[i] = Float(pow(10, -3 * Double(len[i]) / (sampleRate * max(decay, 0.05)))) }
    }

    mutating func set(_ p: UnsafePointer<Double>, snap: Bool) {
        wet.target = p[Slot.reverbOn] > 0.5 ? p[Slot.reverbMix] : 0
        preDelay.target = min(p[Slot.reverbPre], 250) * 0.001
        decay = p[Slot.reverbDecay]
        pendingSpace = Int(p[Slot.reverbSpace])
        if space < 0 || snap { if space != pendingSpace { clear(); configure(pendingSpace) } }
        setDecay()
        if snap { wet.snap(); preDelay.snap() }
    }

    mutating func process(_ l: Channel, _ r: Channel, _ frames: Int) {
        if wet.value == 0 && wet.target == 0 { if dirty { clear() }; return }
        dirty = true
        let inc = 2 * Double.pi * 0.7 / sampleRate
        var o0 = SIMD8<Float>.zero
        for j in 0..<frames {
            wet.step(k); preDelay.step(k); duck.step(k * 2)
            if space != pendingSpace {
                // Fade the tail out before resizing the room, then fade the new one in.
                duck.target = 0
                if duck.value < 0.002 { clear(); dirty = true; configure(pendingSpace); duck.target = 1 }
            }
            pre[0].push(l[j]); pre[1].push(r[j])
            let d = preDelay.value * sampleRate + 1
            var xl = pre[0].tap(d), xr = pre[1].tap(d)
            for i in 0..<4 {
                let nl = Int(ap[i]), nr = Int(ap[i + 4])
                let dl = diff[i].tap(nl), dr = diff[i + 4].tap(nr)
                let vl = xl - 0.62 * dl, vr = xr - 0.62 * dr
                diff[i].push(vl); diff[i + 4].push(vr)
                xl = dl + 0.62 * vl; xr = dr + 0.62 * vr
            }
            phase += inc; if phase > 2 * .pi { phase -= 2 * .pi }
            let wob = sin(phase) * 6
            var sum: Float = 0
            for i in 0..<8 {
                let v: Float = i < 2 ? lines[i].tap(Double(len[i]) + (i == 0 ? wob : -wob)) : lines[i].tap(Int(len[i]))
                damp[i] += (v - damp[i]) * dampK
                let y = damp[i] * gain[i]
                o0[i] = y; sum += y
            }
            sum *= 0.25
            for i in 0..<8 { lines[i].push((i & 1 == 0 ? xl : xr) * 0.5 + o0[i] - sum) }
            var wl = o0[0] - o0[1] + o0[2] - o0[3] + o0[4] - o0[5] + o0[6] - o0[7]
            var wr = o0[0] + o0[1] - o0[2] - o0[3] + o0[4] + o0[5] - o0[6] - o0[7]
            wl *= 0.42; wr *= 0.42
            hpL += (wl - hpL) * hpK; hpR += (wr - hpR) * hpK
            let w = Float(wet.value), g = w * Float(duck.value) * 1.4, dry = 1 - 0.5 * w
            l[j] = l[j] * dry + (wl - hpL) * g
            r[j] = r[j] * dry + (wr - hpR) * g
        }
    }
}

/// Look-ahead brickwall limiter. The gain envelope is a sliding minimum followed by a moving
/// average of the same length, so no output sample can exceed the ceiling.
struct LimiterStage {
    let window: Int
    /// How long the lowest gain stays after the peak that asked for it: half a wave at 40 Hz. Without it the gain climbs and
    /// falls within every wave of a bass note, which bends the wave and is heard as distortion.
    let hold: Int
    var a: DelayLine, b: DelayLine
    let dequeValue: UnsafeMutablePointer<Double>
    let dequeTime: UnsafeMutablePointer<Int>
    let average: UnsafeMutablePointer<Double>
    var dqHead = 0, dqCount = 0, time = 0, avgAt = 0, avgSum = 0.0
    var env = 1.0, release = 0.0
    /// Follows steady limiting and lets go slowly. A lone peak is over before this notices, so it recovers at once; a loud
    /// passage holds one steady level in place of pumping with every beat.
    var steady = 1.0, settle = 0.0, relax = 0.0
    var ceiling = Glide(0.94), on = true
    var sampleRate = 48_000.0, k = 0.001
    var reduction = 1.0
    var overs = 0

    init(sampleRate: Double) {
        window = max(16, Int(sampleRate * 0.0025))
        a = DelayLine(minimum: window + 2); b = DelayLine(minimum: window + 2)
        hold = Int(sampleRate * 0.0125)
        let cap = window + hold + 1
        dequeValue = .allocate(capacity: cap); dequeValue.initialize(repeating: 1, count: cap)
        dequeTime = .allocate(capacity: cap); dequeTime.initialize(repeating: 0, count: cap)
        average = .allocate(capacity: window); average.initialize(repeating: 1, count: window)
    }
    func free() { a.free(); b.free(); dequeValue.deallocate(); dequeTime.deallocate(); average.deallocate() }

    mutating func prepare(_ sr: Double) {
        sampleRate = sr; k = 1 - exp(-1 / (0.02 * sr)); a.clear(); b.clear()
        average.update(repeating: 1, count: window); avgSum = Double(window); env = 1; steady = 1; dqCount = 0; dqHead = 0
        settle = 1 - exp(-1 / (0.7 * sr)); relax = 1 - exp(-1 / (0.35 * sr))
    }
    mutating func set(_ p: UnsafePointer<Double>, snap: Bool) {
        on = p[Slot.limiterOn] > 0.5
        ceiling.target = pow(10, min(p[Slot.limiterCeiling], 0) / 20)
        release = 1 - exp(-1 / (max(p[Slot.limiterRelease], 5) * 0.001 * sampleRate))
        if snap { ceiling.snap() }
    }
    mutating func process(_ l: Channel, _ r: Channel, _ frames: Int) {
        reduction = 1; overs = 0
        let keep = window + hold, cap = keep + 1
        for j in 0..<frames {
            ceiling.step(k)
            let peak = Double(max(abs(l[j]), abs(r[j])))
            if peak > 1 { overs &+= 1 }
            let need = on && peak > ceiling.value ? ceiling.value / peak : 1
            time &+= 1
            while dqCount > 0, dequeValue[(dqHead + dqCount - 1) % cap] >= need { dqCount -= 1 }
            let slot = (dqHead + dqCount) % cap
            dequeValue[slot] = need; dequeTime[slot] = time; dqCount += 1
            if dequeTime[dqHead] <= time - keep { dqHead = (dqHead + 1) % cap; dqCount -= 1 }
            let low = dequeValue[dqHead]
            env = low < env ? low : env + (low - env) * release
            if env > 0.999999 { env = min(low, 1) }
            steady += (env - steady) * (env < steady ? settle : relax)
            if env == 1, steady > 0.9999 { steady = 1 }
            let now = min(env, steady)
            avgSum += now - average[avgAt]; average[avgAt] = now
            avgAt += 1
            if avgAt == window {
                avgAt = 0
                // Re-sum once per window so rounding never accumulates.
                var s = 0.0; for i in 0..<window { s += average[i] }; avgSum = s
            }
            let g = min(avgSum / Double(window), 1)
            reduction = min(reduction, g)
            a.push(l[j]); b.push(r[j])
            l[j] = a.tap(window) * Float(g); r[j] = b.tap(window) * Float(g)
        }
    }
}
