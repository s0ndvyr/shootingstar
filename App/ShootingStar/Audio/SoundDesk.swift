import Foundation
import Observation
import StarDSP
import StarLibrary

/// The sound being edited: for every song, or for this one only.
@MainActor @Observable
final class SoundDesk {
    private(set) var profile = SoundProfile()
    /// True when the current song carries its own sound.
    private(set) var own = false
    private(set) var slot = 0
    private(set) var canUndo = false
    private(set) var canRedo = false

    @ObservationIgnored private var slots: [SoundProfile?] = [nil, nil]
    @ObservationIgnored private var shared = SoundProfile()
    @ObservationIgnored private var past: [SoundProfile] = []
    @ObservationIgnored private var future: [SoundProfile] = []
    @ObservationIgnored private var lastEdit = Date.distantPast
    @ObservationIgnored private var saves: [String: Task<Void, Never>] = [:]
    @ObservationIgnored private let library: Library
    @ObservationIgnored private let engine: PlaybackEngine
    @ObservationIgnored weak var player: Player?

    init(library: Library, engine: PlaybackEngine) { self.library = library; self.engine = engine }

    func load() async {
        shared = (try? await library.store.setting("sound", as: SoundProfile.self)) ?? SoundProfile()
        songChanged()
    }

    static func stored(in t: Track?) -> SoundProfile? { t?.soundProfile.flatMap { try? JSONDecoder().decode(SoundProfile.self, from: $0) } }

    /// What a song sounds like, for export.
    func profile(for t: Track) -> SoundProfile { t.id == player?.current?.id ? profile : Self.stored(in: t) ?? shared }

    func songChanged() {
        let mine = Self.stored(in: player?.current)
        own = mine != nil
        let p = mine ?? shared
        if p != profile { past = []; future = []; slots = [nil, nil]; slot = 0; note() }
        profile = p; apply()
    }

    func apply() { engine.setSound(profile, gainDB: player?.current?.gainDB ?? 0, bpm: player?.current?.bpm) }

    /// Changes take effect at once. Edits in quick succession, such as a drag, undo together.
    func edit(_ f: (inout SoundProfile) -> Void) {
        var p = profile; f(&p)
        guard p != profile else { return }
        if Date().timeIntervalSince(lastEdit) > 0.7 { past.append(profile); if past.count > 60 { past.removeFirst() } }
        lastEdit = Date(); future = []
        set(p)
    }
    private func set(_ p: SoundProfile) { profile = p; if !own { shared = p }; apply(); note(); persist() }
    private func note() { canUndo = !past.isEmpty; canRedo = !future.isEmpty }
    func undo() { guard let p = past.popLast() else { return }; future.append(profile); lastEdit = .distantPast; set(p) }
    func redo() { guard let p = future.popLast() else { return }; past.append(profile); lastEdit = .distantPast; set(p) }

    /// Two complete sounds to flip between.
    func switchSlot() {
        slots[slot] = profile
        slot = 1 - slot
        lastEdit = .distantPast
        set(slots[slot] ?? profile)
    }
    func copyToOtherSlot() { slots[1 - slot] = profile }

    func setOwn(_ on: Bool) {
        guard on != own, player?.current != nil else { return }
        own = on
        if on { persist() } else { profile = shared; apply(); persist(clear: true) }
        past = []; future = []; note()
    }

    /// One pending save per destination, so moving to another song never drops the last edit.
    private func persist(clear: Bool = false) {
        let p = profile, id = own || clear ? player?.current?.id : nil, key = id?.uuidString ?? "shared"
        saves[key]?.cancel()
        saves[key] = Task {
            try? await Task.sleep(for: .milliseconds(clear ? 0 : 500))
            guard !Task.isCancelled else { return }
            if let id {
                let d = clear ? nil : try? JSONEncoder().encode(p)
                _ = try? await library.store.update([id], touch: false) { $0.soundProfile = d }
                await library.refresh()
            } else { try? await library.store.set("sound", p) }
            if !Task.isCancelled { saves[key] = nil }
        }
    }
}
