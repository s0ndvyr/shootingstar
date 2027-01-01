import Foundation
import StarAtomics

public struct ChainMeters: Sendable, Equatable {
    public var inputPeak: Float = 0
    public var outputPeak: Float = 0
    public var compressorReductionDB: Float = 0
    public var limiterReductionDB: Float = 0
    /// Samples that arrived at the output stage above full scale and were caught by the limiter.
    public var overs: UInt64 = 0
}

/// The complete processing chain, shared by live playback and offline export.
///
/// filter → EQ → compressor → saturation → distortion → chorus → width → delay → reverb →
/// output gain → limiter. Dynamics come after the EQ so they react to what is heard, time-based
/// effects follow so their tails are not pumped, and the limiter always has the last word.
///
/// Threading: `apply` may be called from any non-real-time thread. `process` belongs to the
/// render thread. `prepare` must not overlap with `process`.
public final class DSPChain: @unchecked Sendable {
    public private(set) var sampleRate: Double
    /// Added delay, in frames (the limiter's look-ahead).
    public var latencyFrames: Int { limiter.window - 1 }

    private let exchange = ParameterExchange()
    private let publishLock = NSLock()
    private var eq = EqualizerStage()
    private var filter = FilterStage()
    private var comp = CompressorStage()
    private var sat = DriveStage(), dist = DriveStage()
    private var chorus: ChorusStage
    private var width = WidthStage()
    private var delay: DelayStage
    private var reverb: ReverbStage
    private var limiter: LimiterStage
    private var pre = Glide(1), track = Glide(1), out = Glide(1), dryMix = Glide(0)
    private var first = true
    private var k = 0.001
    private let maxBlock = 512
    private let dryL: Channel, dryR: Channel

    private let meterBits: UnsafeMutablePointer<star_atomic_u32>
    private let overs: UnsafeMutablePointer<star_atomic_u64>

    /// Mono copy of the processed output for visualizers; lossy by design.
    public static let tapLength = 16_384
    private let tap: UnsafeMutablePointer<Float>
    private let tapAt: UnsafeMutablePointer<star_atomic_u64>

    public init(sampleRate: Double) {
        self.sampleRate = sampleRate
        chorus = ChorusStage(sampleRate: sampleRate)
        delay = DelayStage(sampleRate: sampleRate)
        reverb = ReverbStage(sampleRate: sampleRate)
        limiter = LimiterStage(sampleRate: sampleRate)
        dryL = .allocate(capacity: maxBlock); dryR = .allocate(capacity: maxBlock)
        dryL.initialize(repeating: 0, count: maxBlock); dryR.initialize(repeating: 0, count: maxBlock)
        meterBits = .allocate(capacity: 4)
        for i in 0..<4 { star_u32_init(meterBits + i, 0) }
        overs = .allocate(capacity: 1); star_u64_init(overs, 0)
        tap = .allocate(capacity: Self.tapLength); tap.initialize(repeating: 0, count: Self.tapLength)
        tapAt = .allocate(capacity: 1); star_u64_init(tapAt, 0)
        prepare(sampleRate: sampleRate)
        apply(SoundProfile())
    }

    deinit {
        eq.free(); chorus.free(); delay.free(); reverb.free(); limiter.free()
        dryL.deallocate(); dryR.deallocate(); meterBits.deallocate(); overs.deallocate(); tap.deallocate(); tapAt.deallocate()
    }

    /// Reconfigures for a new rate and clears all tails. Only while not rendering.
    public func prepare(sampleRate sr: Double) {
        if sr != sampleRate {
            chorus.free(); delay.free(); reverb.free(); limiter.free()
            chorus = ChorusStage(sampleRate: sr); delay = DelayStage(sampleRate: sr)
            reverb = ReverbStage(sampleRate: sr); limiter = LimiterStage(sampleRate: sr)
            sampleRate = sr
        }
        k = 1 - exp(-1 / (0.015 * sr))
        eq.prepare(sr); filter.prepare(sr); comp.prepare(sr); sat.prepare(sr); dist.prepare(sr)
        chorus.prepare(sr); width.prepare(sr); delay.prepare(sr); reverb.prepare(sr); limiter.prepare(sr)
        first = true
        if let last { apply(last.0, trackGainDB: last.1, bpm: last.2) }
    }

    private var last: (SoundProfile, Double, Double?)?

    public func apply(_ s: SoundProfile, trackGainDB: Double = 0, bpm: Double? = nil) {
        publishLock.lock(); defer { publishLock.unlock() }
        last = (s, trackGainDB, bpm)
        let bands = s.equalizer.activeBands.prefix(EqualizerSettings.bandCount)
        let head = s.equalizer.headroomDB(sampleRate: sampleRate)
        let sr = sampleRate
        exchange.publish { p in
            p[Slot.eqOn] = s.equalizer.enabled ? 1 : 0
            p[Slot.preGain] = decibelsToGain(head)
            // Applied before the dry copy is taken: bypassing the sound must not change a song's own volume.
            p[Slot.trackGain] = decibelsToGain(trackGainDB)
            p[Slot.outGain] = decibelsToGain(s.gainDB)
            p[Slot.bypass] = s.bypassed ? 1 : 0
            p[Slot.filterOn] = s.filter.enabled ? 1 : 0
            p[Slot.filterKind] = Double(s.filter.kind.rawValue)
            p[Slot.filterFreq] = min(s.filter.cutoff, sr * 0.49); p[Slot.filterQ] = s.filter.resonance
            p[Slot.compOn] = s.compressor.enabled ? 1 : 0
            p[Slot.compThreshold] = s.compressor.thresholdDB; p[Slot.compRatio] = s.compressor.ratio
            p[Slot.compAttack] = s.compressor.attackMS; p[Slot.compRelease] = s.compressor.releaseMS
            p[Slot.compKnee] = s.compressor.kneeDB; p[Slot.compMakeup] = s.compressor.makeupDB
            p[Slot.satOn] = s.saturation.enabled ? 1 : 0; p[Slot.satShape] = Double(s.saturation.shape.rawValue)
            p[Slot.satDrive] = s.saturation.drive; p[Slot.satTone] = s.saturation.toneHz; p[Slot.satMix] = s.saturation.mix
            p[Slot.distOn] = s.distortion.enabled ? 1 : 0; p[Slot.distShape] = Double(s.distortion.shape.rawValue)
            p[Slot.distDrive] = s.distortion.drive; p[Slot.distTone] = s.distortion.toneHz; p[Slot.distMix] = s.distortion.mix
            p[Slot.chorusOn] = s.chorus.enabled ? 1 : 0; p[Slot.chorusRate] = s.chorus.rateHz
            p[Slot.chorusDepth] = s.chorus.depth; p[Slot.chorusMix] = s.chorus.mix
            p[Slot.widthOn] = s.width.enabled ? 1 : 0; p[Slot.width] = s.width.width; p[Slot.widthMono] = s.width.monoBelowHz
            p[Slot.delayOn] = s.delay.enabled ? 1 : 0; p[Slot.delayTime] = s.delay.seconds(bpm: bpm)
            p[Slot.delayFeedback] = s.delay.feedback; p[Slot.delayMix] = s.delay.mix
            p[Slot.delayTone] = s.delay.toneHz; p[Slot.delayPing] = s.delay.pingPong ? 1 : 0
            p[Slot.reverbOn] = s.reverb.enabled ? 1 : 0; p[Slot.reverbSpace] = Double(s.reverb.space.rawValue)
            p[Slot.reverbDecay] = s.reverb.decay; p[Slot.reverbPre] = s.reverb.preDelayMS; p[Slot.reverbMix] = s.reverb.mix
            p[Slot.limiterOn] = s.limiter.enabled ? 1 : 0
            p[Slot.limiterCeiling] = s.limiter.ceilingDB; p[Slot.limiterRelease] = s.limiter.releaseMS
            for i in 0..<EqualizerSettings.bandCount {
                let b = p + Slot.bands + i * Slot.bandStride
                // Unused slots keep their last frequency so they fade out where they were.
                if i < bands.count {
                    let band = bands[bands.startIndex + i]
                    b[0] = 1; b[1] = Double(band.kind.rawValue); b[2] = band.frequency
                    b[3] = band.gainDB; b[4] = band.q
                } else {
                    b[0] = 0; b[1] = 0; b[2] = 1000; b[3] = 0; b[4] = 1
                }
            }
        }
    }

    public func process(left: UnsafeMutablePointer<Float>, right: UnsafeMutablePointer<Float>, frames: Int) {
        let fp = star_denormals_disable()
        defer { star_denormals_restore(fp) }
        if let p = exchange.takeIfNew() { adopt(p) }

        var inPeak: Float = 0, outPeak: Float = 0, compGR = 0.0, limGR = 1.0, over = 0
        var at = 0
        while at < frames {
            let n = min(maxBlock, frames - at)
            let l = left + at, r = right + at
            for j in 0..<n {
                inPeak = max(inPeak, abs(l[j]), abs(r[j]))
                if track.isMoving { track.step(k) }
                let own = Float(track.value)
                l[j] *= own; r[j] *= own
                dryL[j] = l[j]; dryR[j] = r[j]
                if pre.isMoving { pre.step(k) }
                let g = Float(pre.value)
                l[j] *= g; r[j] *= g
            }
            filter.process(l, r, n)
            eq.process(l, r, n)
            comp.process(l, r, n)
            sat.process(l, r, n)
            dist.process(l, r, n)
            chorus.process(l, r, n)
            width.process(l, r, n)
            delay.process(l, r, n)
            reverb.process(l, r, n)
            for j in 0..<n {
                if out.isMoving { out.step(k) }
                if dryMix.isMoving { dryMix.step(k) }
                let g = Float(out.value), d = Float(dryMix.value)
                l[j] = d == 1 ? dryL[j] : l[j] * g * (1 - d) + dryL[j] * d
                r[j] = d == 1 ? dryR[j] : r[j] * g * (1 - d) + dryR[j] * d
                // A runaway value must never reach the output or poison filter state.
                if !l[j].isFinite || !r[j].isFinite { l[j] = 0; r[j] = 0; recover() }
            }
            limiter.process(l, r, n)
            compGR = min(compGR, comp.reduction); limGR = min(limGR, limiter.reduction); over &+= limiter.overs
            var w = Int(truncatingIfNeeded: star_u64_load(tapAt))
            for j in 0..<n {
                outPeak = max(outPeak, abs(l[j]), abs(r[j]))
                tap[w & (Self.tapLength - 1)] = (l[j] + r[j]) * 0.5
                w &+= 1
            }
            star_u64_store(tapAt, UInt64(truncatingIfNeeded: w))
            at += n
        }
        star_f32_store(meterBits, inPeak); star_f32_store(meterBits + 1, outPeak)
        star_f32_store(meterBits + 2, Float(compGR)); star_f32_store(meterBits + 3, Float(20 * log10(limGR)))
        if over > 0 { _ = star_u64_add(overs, UInt64(over)) }
    }

    private func adopt(_ p: UnsafePointer<Double>) {
        let snap = first
        first = false
        pre.target = p[Slot.preGain]; track.target = p[Slot.trackGain]; out.target = p[Slot.outGain]; dryMix.target = p[Slot.bypass]
        if snap { pre.snap(); track.snap(); out.snap(); dryMix.snap() }
        eq.set(p, enabled: p[Slot.eqOn] > 0.5, snap: snap)
        filter.set(p, snap: snap); comp.set(p, snap: snap)
        sat.set(on: p[Slot.satOn], shape: p[Slot.satShape], drive: p[Slot.satDrive], tone: p[Slot.satTone], mix: p[Slot.satMix], snap: snap)
        dist.set(on: p[Slot.distOn], shape: p[Slot.distShape], drive: p[Slot.distDrive], tone: p[Slot.distTone], mix: p[Slot.distMix], snap: snap)
        chorus.set(p, snap: snap); width.set(p, snap: snap); delay.set(p, snap: snap); reverb.set(p, snap: snap); limiter.set(p, snap: snap)
    }

    private func recover() {
        for i in 0..<eq.n { eq.sections[i].reset() }
        filter.svf.reset(); reverb.prepare(sampleRate); delay.prepare(sampleRate)
        reverb.space = -1; reverb.pendingSpace = max(reverb.pendingSpace, 0)
    }

    public var meters: ChainMeters {
        ChainMeters(inputPeak: star_f32_load(meterBits), outputPeak: star_f32_load(meterBits + 1),
                    compressorReductionDB: star_f32_load(meterBits + 2), limiterReductionDB: star_f32_load(meterBits + 3),
                    overs: star_u64_load(overs))
    }

    public func resetOvers() { star_u64_store(overs, 0) }

    /// Copies the most recent `into.count` output samples, oldest first.
    public func copyTap(into buffer: inout [Float]) {
        let n = min(buffer.count, Self.tapLength / 2)
        let end = Int(truncatingIfNeeded: star_u64_load(tapAt))
        for i in 0..<n { buffer[i] = tap[(end &- n &+ i) & (Self.tapLength - 1)] }
    }
}
