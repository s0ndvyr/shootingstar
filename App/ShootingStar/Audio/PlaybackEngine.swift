import AVFoundation
import StarDSP
import StarGuard

/// Something to play: one file, or several that must run in lockstep (stems, or versions being compared).
struct AudioSource: Equatable, Sendable {
    var id: UUID
    var urls: [URL]
    var gains: [Float]
    init(id: UUID, url: URL) { self.id = id; urls = [url]; gains = [1] }
    init(id: UUID, urls: [URL], gains: [Float]) { self.id = id; self.urls = urls; self.gains = gains }
}

/// The realtime graph.
///
///     player(s) ─▶ bus ─▶ time/pitch ─▶ sound chain ─▶ main mixer ─▶ output
///
/// It knows nothing about the library, the queue or the interface.
@MainActor
final class PlaybackEngine {
    private final class Deck {
        let source: AudioSource, files: [AVAudioFile], players: [AVAudioPlayerNode]
        var timeline = PlaybackTimeline()
        /// Player clock at which `timeline` starts; grows when tracks follow one another without a gap.
        var base: Int64 = 0
        var next: (source: AudioSource, file: AVAudioFile)?
        var gains: [Float]
        init(_ s: AudioSource) throws {
            source = s; gains = s.gains
            files = try s.urls.map { try PlaybackEngine.open($0) }
            players = files.map { _ in AVAudioPlayerNode() }
        }
        init(_ s: AudioSource, _ f: AVAudioFile, _ p: [AVAudioPlayerNode]) { source = s; gains = s.gains; files = [f]; players = p }
        var rate: Double { files[0].processingFormat.sampleRate }
        var duration: Double { Double(files[0].length) / rate }
        /// Mixers place a mono input between the speakers 3 dB down, which would make mono songs quieter than stereo ones.
        /// Any stereo companions are lowered to match, and the sound chain makes up the difference.
        var hasMono: Bool { files.contains { $0.processingFormat.channelCount == 1 } }
        func level(_ i: Int) -> Float { i < gains.count ? gains[i] * (hasMono && files[i].processingFormat.channelCount == 2 ? Float(0.5).squareRoot() : 1) : 1 }
    }

    nonisolated static func open(_ url: URL) throws -> AVAudioFile {
        guard FileManager.default.fileExists(atPath: url.path) else { throw Problem("The audio file is missing from the library.") }
        do {
            let f = try AVAudioFile(forReading: url)
            guard f.length > 0, (1...2).contains(f.processingFormat.channelCount) else { throw Problem("Only mono and stereo audio can be played.") }
            return f
        } catch let p as Problem { throw p } catch { throw Problem("This audio file can’t be read. It may be damaged.") }
    }

    private(set) var engine = AVAudioEngine()
    private var bus = AVAudioMixerNode(), stretch = AVAudioUnitTimePitch()
    private var effectNode: AVAudioUnit
    private(set) var effect: EffectUnit
    private let offline: AVAudioFormat?
    private var deck: Deck?
    private var generation = 0
    private var held = 0.0
    private var resting: Task<Void, Never>?
    private var observer: NSObjectProtocol?

    private(set) var isPlaying = false
    private(set) var loop: ClosedRange<Double>?
    private(set) var rate = 1.0, cents = 0.0
    private var sound = SoundProfile(), soundGain = 0.0, bpm: Double?

    /// The source ran out.
    var onEnd: (() -> Void)?
    /// Playback crossed into the queued source without stopping.
    var onAdvance: ((UUID) -> Void)?
    /// Hardware changed and playback could not continue.
    var onFailure: ((Error) -> Void)?

    /// With a format, the engine renders on demand instead of to the speaker. Used by tests.
    init(offline: AVAudioFormat? = nil) {
        self.offline = offline
        (effectNode, effect) = EffectUnit.make()
        if let offline { try? engine.enableManualRenderingMode(.offline, format: offline, maximumFrameCount: 1024) }
        build()
    }

    private func build() {
        [bus, stretch, effectNode].forEach(engine.attach)
        if offline != nil { connect() }
        observer = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.hardwareChanged() }
        }
    }

    /// Whether the graph reaches the hardware. Asking for the output makes the system set it up, and when its audio service
    /// does not answer in time, the system ends the app. So that waits for the first sound instead of happening at launch.
    private(set) var isConnected = false

    /// Overall level, used to fade out for the sleep timer.
    var level: Float = 1 { didSet { if isConnected { engine.mainMixerNode.outputVolume = level } } }

    private var graphRate: Double {
        if let offline { return offline.sampleRate }
        let r = engine.outputNode.outputFormat(forBus: 0).sampleRate
        return r > 0 ? r : 48_000
    }

    private func connect() {
        let f = AVAudioFormat(standardFormatWithSampleRate: graphRate, channels: 2)!
        engine.connect(bus, to: stretch, format: f)
        engine.connect(stretch, to: effectNode, format: f)
        engine.connect(effectNode, to: engine.mainMixerNode, format: f)
        engine.mainMixerNode.outputVolume = level
        isConnected = true
        applySound(); applyRate()
    }

    private func hardwareChanged() {
        guard offline == nil else { return }
        let at = position, was = isPlaying
        isPlaying = false; held = at
        deck?.players.forEach { $0.stop() }
        generation += 1
        connect()
        guard was else { return }
        do { try play() } catch { onFailure?(error) }
    }

    /// Recreates everything after the system audio service restarted.
    func rebuild() {
        let d = deck?.source, at = position, l = loop
        if let observer { NotificationCenter.default.removeObserver(observer) }
        engine.stop()
        engine = AVAudioEngine(); bus = AVAudioMixerNode(); stretch = AVAudioUnitTimePitch()
        (effectNode, effect) = EffectUnit.make()
        deck = nil; isPlaying = false; isConnected = false; generation += 1
        build()
        if let d { try? load(d, at: at, loop: l) }
    }

    // MARK: Loading and transport

    func load(_ s: AudioSource, at seconds: Double = 0, loop: ClosedRange<Double>? = nil) throws {
        let d = try Deck(s)
        unload()
        for (f, p) in zip(d.files, d.players) {
            engine.attach(p)
            engine.connect(p, to: bus, fromBus: 0, toBus: bus.nextAvailableInputBus, format: f.processingFormat)
        }
        deck = d
        held = min(max(0, seconds), d.duration)
        self.loop = loop.flatMap(valid)
        applyGains()
    }

    func unload() {
        generation += 1
        isPlaying = false; held = 0; loop = nil
        guard let d = deck else { return }
        for p in d.players { p.stop(); engine.disconnectNodeOutput(p); engine.detach(p) }
        deck = nil
    }

    var loaded: AudioSource? { deck?.source }
    var duration: Double { deck?.duration ?? 0 }

    func play() throws {
        guard deck != nil else { return }
        resting?.cancel(); resting = nil
        if !isConnected { connect() }
        if !engine.isRunning { engine.prepare(); try engine.start() }
        if held >= duration - 0.01 { held = loop?.lowerBound ?? 0 }
        isPlaying = true
        try schedule(from: held)
    }

    /// Schedules again after a change while playing. A failure here has no caller to report to.
    private func reschedule() {
        do { try schedule(from: held) } catch { let f = onFailure; Task { @MainActor in f?(error) } }
    }

    func pause() {
        guard isPlaying else { return }
        held = position
        isPlaying = false; generation += 1
        deck?.players.forEach { $0.stop() }
        rest()
    }

    /// Lets echoes ring out, then stops the hardware so a paused app costs no battery.
    private func rest() {
        guard offline == nil else { return }
        resting?.cancel()
        resting = Task { [weak self] in
            try? await Task.sleep(for: .seconds(6))
            guard !Task.isCancelled, let self, !self.isPlaying else { return }
            self.engine.pause()
        }
    }

    func seek(_ seconds: Double) {
        held = min(max(0, seconds), duration)
        if isPlaying { reschedule() }
    }

    private func valid(_ r: ClosedRange<Double>) -> ClosedRange<Double>? {
        let a = max(0, r.lowerBound), b = min(r.upperBound, duration)
        return b - a >= 0.02 ? a...b : nil
    }

    func setLoop(_ r: ClosedRange<Double>?) {
        let at = position
        loop = r.flatMap(valid)
        held = at
        // Starting past the end of the region would never return to it.
        if let loop, at >= loop.upperBound || at < loop.lowerBound { held = loop.lowerBound }
        if isPlaying { reschedule() }
    }

    // MARK: Scheduling

    private func frames(_ r: ClosedRange<Double>, _ f: AVAudioFile) -> Range<Int64> {
        let sr = f.processingFormat.sampleRate
        return Int64((r.lowerBound * sr).rounded())..<max(Int64((r.lowerBound * sr).rounded()) + 1, min(Int64((r.upperBound * sr).rounded()), f.length))
    }

    private func schedule(from seconds: Double) throws {
        guard let d = deck else { return }
        func failed() { held = seconds; isPlaying = false; generation += 1; d.players.forEach { $0.stop() } }
        // The system stops the engine when hardware changes and only then tells us, so it may need starting again.
        if !engine.isRunning {
            do { engine.prepare(); try engine.start() } catch { failed(); throw error }
        }
        generation += 1
        d.players.forEach { $0.stop() }
        d.timeline = .init(); d.base = 0; d.next = nil
        for (i, (f, p)) in zip(d.files, d.players).enumerated() {
            let sr = f.processingFormat.sampleRate
            let plan = PlaybackTimeline.plan(from: Int64(seconds * sr), loop: loop.map { frames($0, f) }, total: f.length, horizon: Int64(30 * sr))
            for (n, s) in plan.enumerated() { add(s, f, p, last: i == 0 && loop == nil && n == plan.count - 1) }
            if i == 0 { plan.forEach { d.timeline.append(source: $0.source, length: $0.length) } }
            p.prepare(withFrameCount: 8192)
        }
        guard start(d.players), engine.isRunning else { failed(); throw Problem("The audio system was interrupted.") }
    }

    private func add(_ s: (source: Int64, length: Int64), _ f: AVAudioFile, _ p: AVAudioPlayerNode, last: Bool) {
        let g = generation
        guard s.length > 0 else { return }
        // The callback fires on stop() as well; the generation tells a real ending from a flush.
        p.scheduleSegment(f, startingFrame: s.source, frameCount: AVAudioFrameCount(s.length), at: nil, completionCallbackType: offline == nil ? .dataPlayedBack : .dataRendered) { [weak self] _ in
            guard last else { return }
            Task { @MainActor in self?.finished(g) }
        }
    }

    private func start(_ players: [AVAudioPlayerNode]) -> Bool {
        let now = { players.allSatisfy { StarPlay($0, nil) } }
        guard players.count > 1, offline == nil else { return now() }
        // All nodes hang off one mixer and share its clock; a start a few buffers ahead lines them up exactly.
        for _ in 0..<4 {
            let times = players.map(\.lastRenderTime)
            guard times.allSatisfy({ $0?.isSampleTimeValid == true }) else { break }
            let host = times.map { $0!.hostTime }
            guard Set(host).count == 1 else { continue }
            return zip(players, times).allSatisfy { p, t in StarPlay(p, AVAudioTime(sampleTime: t!.sampleTime + AVAudioFramePosition(0.06 * t!.sampleRate), atRate: t!.sampleRate)) }
        }
        return now()
    }

    /// Queues another file to begin on the very next sample. Possible when both share a format.
    @discardableResult
    func enqueue(_ s: AudioSource) -> Bool {
        guard isPlaying, let d = deck, d.files.count == 1, s.urls.count == 1, loop == nil, d.next == nil,
              let f = try? Self.open(s.urls[0]), f.processingFormat == d.files[0].processingFormat else { return false }
        d.next = (s, f)
        add((0, f.length), f, d.players[0], last: true)
        return true
    }

    /// Takes back a queued successor, for when the queue changes.
    func dequeue() {
        guard let d = deck, d.next != nil else { return }
        if isPlaying { held = position; reschedule() } else { d.next = nil }
    }

    private func finished(_ g: Int) {
        guard g == generation, isPlaying, let d = deck else { return }
        if let n = d.next {
            let following = Deck(n.source, n.file, d.players)
            following.base = d.base + d.timeline.end
            following.timeline.append(source: 0, length: n.file.length)
            deck = following
            applyGains()
            onAdvance?(n.source.id)
        } else {
            held = d.duration
            isPlaying = false; generation += 1
            d.players.forEach { $0.stop() }
            rest()
            onEnd?()
        }
    }

    /// Keeps a loop supplied. Call a few times per second while playing.
    func tick() {
        guard isPlaying, let d = deck, let loop, let c = clock(d) else { return }
        let sr = d.rate
        guard d.timeline.remaining(atClock: c - d.base) < Int64(12 * sr), d.timeline.position(atClock: c - d.base) < frames(loop, d.files[0]).upperBound else { return }
        var covered = 0.0
        while covered < 20 {
            for (f, p) in zip(d.files, d.players) { let r = frames(loop, f); add((r.lowerBound, Int64(r.count)), f, p, last: false) }
            let r = frames(loop, d.files[0]); d.timeline.append(source: r.lowerBound, length: Int64(r.count))
            covered += Double(r.count) / sr
        }
    }

    private func clock(_ d: Deck) -> Int64? {
        guard let t = d.players[0].lastRenderTime, t.isSampleTimeValid, let p = d.players[0].playerTime(forNodeTime: t) else { return nil }
        var c = Double(p.sampleTime)
        // Between buffers, advance with the wall clock so the playhead moves smoothly.
        if offline == nil, t.isHostTimeValid {
            let dt = AVAudioTime.seconds(forHostTime: mach_absolute_time()) - AVAudioTime.seconds(forHostTime: t.hostTime)
            c += min(max(dt, -0.05), 0.05) * p.sampleRate * rate
        }
        return Int64(c)
    }

    /// The time/pitch unit pulls this many frames ahead of what it delivers, even while bypassed. Measured in EngineTests.
    private static let lookahead = 3072.0

    /// Seconds into the source, as heard: what the player has handed on minus what is still waiting in the graph.
    var position: Double {
        guard isPlaying, let d = deck, let c = clock(d) else { return held }
        let heard = c - Int64(Self.lookahead / graphRate * d.rate * (stretch.bypass ? 1 : rate))
        // Until the first new sample is out, the playhead rests where playback was asked to begin.
        let local = max(heard - d.base, 0)
        if d.next != nil, local > d.timeline.end { return d.duration }
        return min(Double(d.timeline.position(atClock: local)) / d.rate, d.duration)
    }

    // MARK: Sound

    func setGains(_ g: [Float]) { deck?.gains = g; applyGains() }
    private func applyGains() { guard let d = deck else { return }; for (i, p) in d.players.enumerated() { p.volume = d.level(i) }; applySound() }

    func setRate(_ r: Double, cents c: Double) { rate = min(max(r, 0.25), 4); cents = min(max(c, -2400), 2400); applyRate() }
    private func applyRate() {
        stretch.rate = Float(rate); stretch.pitch = Float(cents)
        // Untouched audio should stay untouched.
        stretch.bypass = abs(rate - 1) < 0.0005 && abs(cents) < 0.5
    }

    func setSound(_ s: SoundProfile, gainDB: Double, bpm: Double?) { sound = s; soundGain = gainDB; self.bpm = bpm; applySound() }
    private func applySound() { effect.chain.apply(sound, trackGainDB: soundGain + (deck?.hasMono == true ? 10 * log10(2) : 0), bpm: bpm) }
}
