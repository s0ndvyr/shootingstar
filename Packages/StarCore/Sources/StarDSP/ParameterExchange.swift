import StarAtomics

/// Flat slots of the block handed to the audio thread. A plain float vector keeps the
/// real-time side free of ARC, optionals and enum payloads.
enum Slot {
    static let eqOn = 0, preGain = 1, outGain = 2, bypass = 3
    static let filterOn = 4, filterKind = 5, filterFreq = 6, filterQ = 7
    static let compOn = 8, compThreshold = 9, compRatio = 10, compAttack = 11, compRelease = 12, compKnee = 13, compMakeup = 14
    static let satOn = 15, satShape = 16, satDrive = 17, satTone = 18, satMix = 19
    static let distOn = 20, distShape = 21, distDrive = 22, distTone = 23, distMix = 24
    static let chorusOn = 25, chorusRate = 26, chorusDepth = 27, chorusMix = 28
    static let widthOn = 29, width = 30, widthMono = 31
    static let delayOn = 32, delayTime = 33, delayFeedback = 34, delayMix = 35, delayTone = 36, delayPing = 37
    static let reverbOn = 38, reverbSpace = 39, reverbDecay = 40, reverbPre = 41, reverbMix = 42
    static let limiterOn = 43, limiterCeiling = 44, limiterRelease = 45
    static let trackGain = 46
    static let bands = 47, bandStride = 5 // on, kind, freq, gain, q
    static let count = bands + EqualizerSettings.bandCount * bandStride
}

/// Wait-free triple buffer: the UI publishes, the audio thread picks up the newest block.
/// Publishing must come from one thread at a time; `DSPChain.apply` guards that.
final class ParameterExchange {
    private let storage: UnsafeMutablePointer<Double>
    private let state: UnsafeMutablePointer<star_atomic_u32>
    private var back: UInt32 = 0
    private var front: UInt32 = 1

    init() {
        storage = .allocate(capacity: Slot.count * 3)
        storage.initialize(repeating: 0, count: Slot.count * 3)
        state = .allocate(capacity: 1)
        star_u32_init(state, 2)
    }

    deinit { storage.deallocate(); state.deallocate() }

    func publish(_ write: (UnsafeMutablePointer<Double>) -> Void) {
        write(storage + Int(back) * Slot.count)
        back = star_u32_exchange(state, back | 4) & 3
    }

    /// Returns the newest block when one arrived since the last call.
    @inline(__always)
    func takeIfNew() -> UnsafePointer<Double>? {
        guard star_u32_load(state) & 4 != 0 else { return nil }
        front = star_u32_exchange(state, front) & 3
        return UnsafePointer(storage + Int(front) * Slot.count)
    }
}
