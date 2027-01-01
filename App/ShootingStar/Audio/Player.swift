import Foundation
import Observation
import StarDSP
import StarLibrary

enum RepeatMode: String, Codable, CaseIterable, Sendable { case off, all, one }

/// The queue and everything a listener does to it. Theme changes never reach this class.
@MainActor @Observable
final class Player {
    struct Entry: Identifiable, Codable, Hashable, Sendable { var id = UUID(); var track: UUID }
    private struct Saved: Codable, Sendable { var queue: [Entry]; var original: [Entry]; var index: Int?; var position: Double; var shuffle: Bool; var repeatMode: RepeatMode }
    enum SleepTimer: Equatable { case off, at(Date), endOfSong }

    private(set) var queue: [Entry] = []
    private(set) var index: Int?
    private(set) var current: Track?
    private(set) var isPlaying = false
    private(set) var shuffle = false
    var repeatMode = RepeatMode.off { didSet { engine.dequeue(); save(); nowPlaying?.update() } }
    private(set) var sleep = SleepTimer.off
    /// Updated a few times per second; views that need more ask `position` directly.
    private(set) var clock = 0.0
    private(set) var loop: ClosedRange<Double>?
    private(set) var speed = 1.0
    private(set) var cents = 0.0
    /// Whether the four stems are playing instead of the mix.
    private(set) var stemGains: [Stem: StemLevel]?
    private(set) var comparison: Comparison?
    @ObservationIgnored private var restarting: Task<Void, Never>?
    @ObservationIgnored private var savingStems: Task<Void, Never>?
    private(set) var clipped = false
    var problem: String?

    struct StemLevel: Codable, Equatable, Sendable { var volume = 1.0; var muted = false; var solo = false }
    struct Comparison: Equatable { var tracks: [Track]; var active: Int; var trims: [Double] }

    let library: Library
    @ObservationIgnored let engine: PlaybackEngine
    @ObservationIgnored let session: AudioSession
    @ObservationIgnored let sound: SoundDesk
    @ObservationIgnored private(set) var nowPlaying: NowPlaying?
    @ObservationIgnored private var original: [Entry] = []
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var heard = 0.0
    @ObservationIgnored private var began = Date()
    @ObservationIgnored private var lastTick = Date()
    @ObservationIgnored private var resumeAfterInterruption = false
    @ObservationIgnored private var saving: Task<Void, Never>?
    @ObservationIgnored private var loadedID: UUID?
    @ObservationIgnored private var restoredPosition = 0.0
    @ObservationIgnored var isRecording: () -> Bool = { false }
    @ObservationIgnored var onInterrupt: () -> Void = {}

    init(library: Library, session: AudioSession, engine: PlaybackEngine? = nil) {
        self.library = library; self.session = session
        let e = engine ?? PlaybackEngine()
        self.engine = e
        sound = SoundDesk(library: library, engine: e)
        sound.player = self
        e.onEnd = { [weak self] in self?.ended() }
        e.onAdvance = { [weak self] _ in self?.advanced() }
        // Goes through the same patient retries as pressing play.
        e.onFailure = { [weak self] _ in self?.stopped(); self?.start() }
        session.onEvent = { [weak self] in self?.handle($0) }
        nowPlaying = NowPlaying(player: self, artwork: library.artwork)
    }

    // MARK: Reading

    var position: Double { loadedID == nil ? restoredPosition : engine.position }
    var duration: Double { loadedID == nil ? current?.duration ?? 0 : engine.duration }
    var upcoming: ArraySlice<Entry> { index.map { queue[min($0 + 1, queue.count)...] } ?? [] }
    var hasNext: Bool { following(automatic: false) != nil }

    // MARK: Starting something

    func play(_ tracks: [Track], at i: Int = 0, shuffled: Bool = false) {
        guard !tracks.isEmpty else { return }
        original = tracks.map { Entry(track: $0.id) }
        shuffle = shuffled
        if shuffled {
            queue = original.shuffled(); index = 0
        } else { queue = original; index = min(max(i, 0), queue.count - 1) }
        open(autoplay: true)
    }

    /// Opens the entry at `index`.
    private func open(autoplay: Bool, at seconds: Double = 0) {
        restarting?.cancel(); restarting = nil
        flushHeard(completed: false)
        comparison = nil; stemGains = nil
        guard let i = index, queue.indices.contains(i), let t = library.snapshot.track(queue[i].track) else { current = nil; engine.unload(); loadedID = nil; stopped(); nowPlaying?.update(); save(); return }
        adopt(t)
        do {
            try engine.load(AudioSource(id: t.id, url: library.url(t)), at: seconds, loop: loop)
            loadedID = t.id
            clock = seconds
            if autoplay { start() } else { stopped() }
        } catch {
            loadedID = nil; restoredPosition = 0; stopped()
            problem = "“\(t.title)” can’t be played. \(error.localizedDescription)"
        }
        nowPlaying?.update(); save()
    }

    /// Applies what is stored with a song.
    private func adopt(_ t: Track) {
        current = t; began = Date(); heard = 0
        speed = t.speed; cents = t.pitchCents
        loop = t.loopStart.flatMap { a in t.loopEnd.flatMap { b in b > a ? a...b : nil } }
        engine.setRate(speed, cents: cents)
        sound.songChanged()
    }

    private func start(attempt: Int = 0) {
        restarting?.cancel(); restarting = nil
        guard !isRecording() else { problem = "Stop recording before playing music."; return }
        do {
            try session.usePlayback()
            try engine.play()
            isPlaying = true; lastTick = Date(); startTimer()
        } catch {
            stopped()
            // The system's audio service can be busy for a moment, for example right after a call.
            guard attempt < 3 else { problem = "Playback could not start. Another app may be holding the sound. Try again in a moment."; return }
            restarting = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(300 * (attempt + 1)))
                guard !Task.isCancelled, let self, !self.isPlaying, self.loadedID != nil else { return }
                self.start(attempt: attempt + 1); self.nowPlaying?.update()
            }
        }
    }

    private func stopped() { isPlaying = false; timer?.invalidate(); timer = nil; clock = position }

    // MARK: Transport

    func play() {
        if current == nil { if !library.snapshot.songs.isEmpty { play(library.shelves.added, at: 0) }; return }
        if loadedID == nil { open(autoplay: true, at: restoredPosition); return }
        start(); nowPlaying?.update()
    }
    func pause() { restarting?.cancel(); restarting = nil; guard isPlaying else { return }; engine.pause(); stopped(); nowPlaying?.update(); save() }
    func toggle() { isPlaying ? pause() : play() }
    func seek(_ s: Double) {
        if loadedID == nil { restoredPosition = min(max(0, s), duration) } else { engine.seek(s) }
        clock = position; nowPlaying?.update(); save()
    }
    func skip(_ s: Double) { seek(position + s) }

    private func following(automatic: Bool) -> Int? {
        guard let i = index, !queue.isEmpty else { return nil }
        if automatic, repeatMode == .one { return i }
        if i + 1 < queue.count { return i + 1 }
        return repeatMode == .all || (repeatMode == .one && queue.count > 1) ? 0 : nil
    }
    func next() { guard let n = following(automatic: false) else { seek(duration); pause(); return }; index = n; open(autoplay: isPlaying || loadedID != nil) }
    func previous() {
        if position > 3 || index == nil { seek(0); return }
        guard let i = index else { return }
        if i > 0 { index = i - 1 } else if repeatMode == .all { index = queue.count - 1 } else { seek(0); return }
        open(autoplay: isPlaying)
    }
    func jump(to e: Entry) { guard let i = queue.firstIndex(of: e) else { return }; index = i; open(autoplay: true) }

    // MARK: Queue

    func setShuffle(_ on: Bool) {
        guard on != shuffle else { return }
        shuffle = on
        let now = index.map { queue[$0] }
        if on {
            queue = (now.map { [$0] } ?? []) + queue.filter { $0 != now }.shuffled(); index = now == nil ? nil : 0
        } else { queue = original; index = now.flatMap { queue.firstIndex(of: $0) } ?? (queue.isEmpty ? nil : 0) }
        changedQueue()
    }
    func playNext(_ t: [Track]) { insert(t, at: (index ?? -1) + 1) }
    func append(_ t: [Track]) { insert(t, at: queue.count) }
    private func insert(_ t: [Track], at i: Int) {
        guard !t.isEmpty else { return }
        if current == nil { play(t); return }
        let e = t.map { Entry(track: $0.id) }
        queue.insert(contentsOf: e, at: min(i, queue.count))
        if let n = index, let o = original.firstIndex(of: queue[n]), i == n + 1 { original.insert(contentsOf: e, at: o + 1) } else { original += e }
        changedQueue()
    }
    func remove(_ e: Entry) {
        guard let i = queue.firstIndex(of: e), i != index else { return }
        queue.remove(at: i); original.removeAll { $0 == e }
        if let n = index, i < n { index = n - 1 }
        changedQueue()
    }
    func moveUpcoming(from: IndexSet, to: Int) {
        guard let n = index else { return }
        var tail = Array(upcoming)
        let moving = from.map { tail[$0] }
        let target = to - from.count { $0 < to }
        for i in from.reversed() { tail.remove(at: i) }
        tail.insert(contentsOf: moving, at: min(target, tail.count))
        queue = Array(queue[...n]) + tail
        if !shuffle { original = queue }
        changedQueue()
    }
    func clearUpcoming() { guard let n = index else { return }; queue = Array(queue[...n]); original = original.filter(queue.contains); changedQueue() }
    private func changedQueue() { engine.dequeue(); save(); nowPlaying?.update() }

    // MARK: Endings

    private func advanced() {
        flushHeard(completed: true)
        guard let n = following(automatic: true) else { return }
        index = n
        guard let t = library.snapshot.track(queue[n].track) else { open(autoplay: true); return }
        loadedID = t.id; adopt(t)
        if loop != nil { engine.setLoop(loop) }
        if sleep == .endOfSong { sleep = .off; pause() }
        nowPlaying?.update(); save()
    }

    private func ended() {
        flushHeard(completed: true)
        if sleep == .endOfSong { sleep = .off; stopped(); engine.seek(0); nowPlaying?.update(); return }
        if comparison != nil || stemGains != nil, repeatMode != .off { engine.seek(0); start(); return }
        if let n = following(automatic: true) { index = n; open(autoplay: true) } else { engine.seek(0); stopped(); nowPlaying?.update(); save() }
    }

    // MARK: Clock

    private func startTimer() {
        timer?.invalidate()
        let t = Timer(timeInterval: 0.2, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.tick() } }
        RunLoop.main.add(t, forMode: .common); timer = t
    }

    private func tick() {
        let now = Date(); heard += min(now.timeIntervalSince(lastTick), 1); lastTick = now
        engine.tick()
        clock = engine.position
        let m = engine.effect.chain.meters
        if m.overs > 0 { clipped = true }
        if case .at(let d) = sleep {
            let left = d.timeIntervalSinceNow
            if left <= 0 { sleep = .off; pause(); engine.engine.mainMixerNode.outputVolume = 1; return }
            // The last stretch fades instead of cutting off.
            engine.engine.mainMixerNode.outputVolume = Float(min(1, left / 12))
        }
        if sleep != .endOfSong, loop == nil, stemGains == nil, comparison == nil, duration - clock < 15, let n = following(automatic: true), let t = library.snapshot.track(queue[n].track), t.loopStart == nil {
            engine.enqueue(AudioSource(id: t.id, url: library.url(t)))
        }
    }

    func clearClip() { clipped = false; engine.effect.chain.resetOvers() }

    func setSleep(_ s: SleepTimer) { sleep = s; engine.engine.mainMixerNode.outputVolume = 1; if s == .endOfSong { engine.dequeue() } }

    private func flushHeard(completed: Bool) {
        guard let t = current, heard >= 5 else { heard = 0; return }
        let e = PlayEvent(trackID: t.id, startedAt: began, seconds: heard, completed: completed || heard > t.duration * 0.5)
        heard = 0; began = Date()
        Task { try? await library.store.record(e); await library.refresh() }
    }

    // MARK: Per-song settings

    func setLoop(_ r: ClosedRange<Double>?) { loop = r; engine.setLoop(r); store { $0.loopStart = r?.lowerBound; $0.loopEnd = r?.upperBound } }
    /// A momentary loop that is not remembered.
    func holdLoop(_ r: ClosedRange<Double>?) { engine.setLoop(r ?? loop) }
    func setSpeed(_ s: Double, cents c: Double) {
        speed = min(max(s, 0.25), 4); cents = min(max(c, -2400), 2400)
        engine.setRate(speed, cents: cents); nowPlaying?.update()
        let s = speed, c = cents
        store { $0.speed = s; $0.pitchCents = c }
    }
    func setGain(_ dB: Double) { current?.gainDB = dB; sound.apply(); store { $0.gainDB = dB } }

    @ObservationIgnored private var edits: [(id: UUID, edit: @Sendable (inout Track) -> Void)] = []
    @ObservationIgnored private var storing: Task<Void, Never>?
    /// Shows a change now and saves it shortly after, so dragging a slider writes once.
    private func store(_ edit: @escaping @Sendable (inout Track) -> Void) {
        guard let id = current?.id, comparison == nil else { return }
        if var t = current { edit(&t); current = t }
        edits.append((id, edit))
        storing?.cancel()
        storing = Task { try? await Task.sleep(for: .milliseconds(350)); guard !Task.isCancelled else { return }; await flushEdits() }
    }
    private func flushEdits() async {
        let work = edits; edits = []
        guard !work.isEmpty else { return }
        for id in Set(work.map(\.id)) {
            let mine = work.filter { $0.id == id }.map(\.edit)
            _ = try? await library.store.update([id], touch: false) { t in mine.forEach { $0(&t) } }
        }
        await library.refresh()
    }

    // MARK: Stems and comparison

    func useStems(_ urls: [URL]?) {
        guard let t = current, urls != nil || stemGains != nil else { return }
        let at = position, was = isPlaying
        do {
            if let urls {
                stemGains = Dictionary(uniqueKeysWithValues: Stem.allCases.map { ($0, StemLevel()) })
                try engine.load(AudioSource(id: t.id, urls: urls, gains: urls.map { _ in 1 }), at: at, loop: loop)
                recallStems(t)
            } else { stemGains = nil; try engine.load(AudioSource(id: t.id, url: library.url(t)), at: at, loop: loop) }
            loadedID = t.id
            if was { start() }
        } catch { stemGains = nil; problem = error.localizedDescription; stopped() }
    }
    func setStem(_ s: Stem, _ l: StemLevel) {
        stemGains?[s] = l; engine.setGains(stemMix)
        guard let g = stemGains, let key = current.map({ "stems." + $0.contentHash }) else { return }
        let store = library.store, mix = Dictionary(uniqueKeysWithValues: g.map { ($0.key.rawValue, $0.value) })
        savingStems?.cancel()
        savingStems = Task { try? await Task.sleep(for: .milliseconds(300)); if !Task.isCancelled { try? await store.set(key, mix) } }
    }
    /// Each song keeps its own stem mix.
    private func recallStems(_ t: Track) {
        Task {
            guard let m = try? await library.store.setting("stems." + t.contentHash, as: [String: StemLevel].self), current?.id == t.id, stemGains != nil else { return }
            for s in Stem.allCases { if let l = m[s.rawValue] { stemGains?[s] = l } }
            engine.setGains(stemMix)
        }
    }
    var stemMix: [Float] {
        guard let g = stemGains else { return [1] }
        let solo = g.values.contains { $0.solo }
        return Stem.allCases.map { s in let l = g[s] ?? .init(); return l.muted || (solo && !l.solo) ? 0 : Float(l.volume) }
    }

    /// Plays several versions in lockstep with only one audible. `trims` evens out their loudness.
    func compare(_ tracks: [Track], trims: [Double]) {
        guard tracks.count > 1 else { return }
        let at = tracks.contains { $0.id == current?.id } ? position : 0, was = isPlaying
        flushHeard(completed: false)
        do {
            let c = Comparison(tracks: tracks, active: 0, trims: trims)
            try engine.load(AudioSource(id: tracks[0].id, urls: tracks.map(library.url), gains: gains(c)), at: at)
            stemGains = nil; comparison = c; current = tracks[0]; loop = nil; loadedID = tracks[0].id
            sound.songChanged()
            if was { start() } else { stopped() }
            nowPlaying?.update()
        } catch { problem = error.localizedDescription }
    }
    private func gains(_ c: Comparison) -> [Float] { c.tracks.indices.map { $0 == c.active ? Float(decibelsToGain(c.trims[$0])) : 0 } }
    func listen(to i: Int) {
        guard var c = comparison, c.tracks.indices.contains(i) else { return }
        c.active = i; comparison = c; current = c.tracks[i]; engine.setGains(gains(c)); nowPlaying?.update()
    }
    func endComparison() {
        guard let c = comparison else { return }
        let at = position, was = isPlaying, t = c.tracks[c.active]
        comparison = nil
        if let i = index, queue[i].track != t.id { queue[i].track = t.id } else if index == nil { queue = [Entry(track: t.id)]; original = queue; index = 0 }
        open(autoplay: was, at: at)
    }

    // MARK: System

    private func handle(_ e: AudioSession.Event) {
        switch e {
        case .interrupted:
            onInterrupt()
            if isPlaying { resumeAfterInterruption = true; pause() }
        case .resumable: if resumeAfterInterruption { resumeAfterInterruption = false; play() }
        // Unplugging headphones must never blast the speaker.
        case .outputLost: if !isRecording() { pause() }
        case .servicesReset: let was = isPlaying; stopped(); engine.rebuild(); engine.setRate(speed, cents: cents); sound.apply(); if was { start() }
        case .routeChanged: break
        }
    }

    /// The library changed; keep the song on show in step with it.
    func libraryChanged() {
        guard comparison == nil, edits.isEmpty, let t = current else { return }
        if let n = library.snapshot.track(t.id) { current = n; if n.title != t.title || n.artwork != t.artwork || n.isFavorite != t.isFavorite || n.artist != t.artist { nowPlaying?.update() } } else {
            // The song was deleted while loaded.
            queue.removeAll { $0.track == t.id }; original.removeAll { $0.track == t.id }
            index = queue.isEmpty ? nil : min(index ?? 0, queue.count - 1)
            open(autoplay: false)
        }
    }

    func save() {
        let s = Saved(queue: Array(queue.prefix(5000)), original: Array(original.prefix(5000)), index: index, position: position, shuffle: shuffle, repeatMode: repeatMode)
        saving?.cancel()
        saving = Task { try? await Task.sleep(for: .milliseconds(400)); guard !Task.isCancelled else { return }; try? await library.store.set("player", s) }
    }
    func saveNow() async {
        saving?.cancel(); flushHeard(completed: false); await flushEdits()
        try? await library.store.set("player", Saved(queue: Array(queue.prefix(5000)), original: Array(original.prefix(5000)), index: index, position: position, shuffle: shuffle, repeatMode: repeatMode))
    }

    /// Brings back the last session without touching the audio hardware.
    func restore() async {
        guard let s = try? await library.store.setting("player", as: Saved.self), current == nil else { return }
        let alive = { (e: Entry) in self.library.snapshot.track(e.track) != nil }
        let now = s.index.flatMap { s.queue.indices.contains($0) ? s.queue[$0] : nil }
        queue = s.queue.filter(alive); original = s.original.filter(alive); shuffle = s.shuffle; repeatMode = s.repeatMode
        index = now.flatMap { queue.firstIndex(of: $0) }
        if let i = index, let t = library.snapshot.track(queue[i].track) { adopt(t); restoredPosition = min(s.position, t.duration); clock = restoredPosition; nowPlaying?.update() }
    }
}
