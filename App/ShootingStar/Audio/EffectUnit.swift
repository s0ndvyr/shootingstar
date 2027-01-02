import AVFoundation
import StarDSP

/// Runs `DSPChain` inside the audio graph. The same class serves playback and export, so what
/// is heard is what is rendered.
final class EffectUnit: AUAudioUnit {
    private static let component = AudioComponentDescription(
        componentType: kAudioUnitType_Effect, componentSubType: 0x5374_6172, componentManufacturer: 0x5368_5374, componentFlags: 0, componentFlagsMask: 0)
    private static let registered: Void = AUAudioUnit.registerSubclass(EffectUnit.self, as: component, name: "Shooting Star: Sound", version: 1)

    static func make() -> (node: AVAudioUnit, unit: EffectUnit) {
        _ = registered
        let node = AVAudioUnitEffect(audioComponentDescription: component)
        return (node, node.auAudioUnit as! EffectUnit)
    }

    /// Storage the render block may use when the host passes no buffers of its own.
    private final class Scratch: @unchecked Sendable {
        var channels: [UnsafeMutablePointer<Float>] = [], capacity = 0
        func allocate(_ n: Int) { free(); capacity = n; channels = (0..<2).map { _ in let p = UnsafeMutablePointer<Float>.allocate(capacity: n); p.initialize(repeating: 0, count: n); return p } }
        func free() { channels.forEach { $0.deallocate() }; channels = [] }
        deinit { free() }
    }

    let chain = DSPChain(sampleRate: 48_000)
    private let scratch = Scratch()
    private var inBus: AUAudioUnitBus!, outBus: AUAudioUnitBus!
    private var inArray: AUAudioUnitBusArray!, outArray: AUAudioUnitBusArray!

    override init(componentDescription d: AudioComponentDescription, options: AudioComponentInstantiationOptions = []) throws {
        try super.init(componentDescription: d, options: options)
        let f = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 2)!
        inBus = try AUAudioUnitBus(format: f); outBus = try AUAudioUnitBus(format: f)
        inArray = AUAudioUnitBusArray(audioUnit: self, busType: .input, busses: [inBus])
        outArray = AUAudioUnitBusArray(audioUnit: self, busType: .output, busses: [outBus])
        maximumFramesToRender = 4096
    }

    override var inputBusses: AUAudioUnitBusArray { inArray }
    override var outputBusses: AUAudioUnitBusArray { outArray }
    override var channelCapabilities: [NSNumber]? { [2, 2] }
    override var latency: TimeInterval { Double(chain.latencyFrames) / max(outBus.format.sampleRate, 1) }

    override func allocateRenderResources() throws {
        try super.allocateRenderResources()
        scratch.allocate(Int(maximumFramesToRender))
        chain.prepare(sampleRate: outBus.format.sampleRate)
    }

    override var internalRenderBlock: AUInternalRenderBlock {
        let chain = chain, scratch = scratch
        return { _, timestamp, frames, _, output, _, pull in
            guard let pull else { return kAudioUnitErr_NoConnection }
            let list = UnsafeMutableAudioBufferListPointer(output)
            guard list.count == 2, scratch.channels.count == 2 else { return kAudioUnitErr_FormatNotSupported }
            for i in 0..<2 {
                if list[i].mData == nil { guard Int(frames) <= scratch.capacity else { return kAudioUnitErr_TooManyFramesToProcess }; list[i].mData = UnsafeMutableRawPointer(scratch.channels[i]) }
                list[i].mDataByteSize = frames * 4
            }
            var flags = AudioUnitRenderActionFlags()
            let status = pull(&flags, timestamp, frames, 0, output)
            guard status == noErr, let l = list[0].mData, let r = list[1].mData else { return status }
            chain.process(left: l.assumingMemoryBound(to: Float.self), right: r.assumingMemoryBound(to: Float.self), frames: Int(frames))
            return noErr
        }
    }
}
