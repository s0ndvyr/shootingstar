import Foundation

public struct Album: Identifiable, Hashable, Sendable {
    public var id: String
    public var title: String
    public var artist: String
    public var year: Int?
    public var artwork: String?
    public var tracks: [Track]
    public var addedAt: Date
}

public struct Artist: Identifiable, Hashable, Sendable {
    public var id: String
    public var name: String
    public var artwork: String?
    public var tracks: [Track]
}

public struct DuplicateGroup: Identifiable, Hashable, Sendable {
    public enum Reason: String, Sendable { case identicalAudio, sameSong }
    public var id: String
    public var reason: Reason
    public var tracks: [Track]
}

/// Immutable view of the library. Every derived list is a pure function of it, so screens
/// never query the database and can be computed off the main thread.
public struct LibrarySnapshot: Sendable {
    /// Everything that is not in the trash, one entry per version.
    public let all: [Track]
    /// What lists show: primary versions only.
    public let songs: [Track]
    public let trash: [Track]
    public let containers: [Container]
    public let members: [UUID: [UUID]]
    private let byID: [UUID: Track]
    private let index: [(track: Track, text: String)]

    public static let empty = LibrarySnapshot(tracks: [], containers: [], members: [:])

    /// Albums by key, worked out once per snapshot.
    private let grouped: [String: Album]

    public init(tracks: [Track], containers: [Container], members: [UUID: [UUID]]) {
        all = tracks.filter { $0.deletedAt == nil }
        trash = tracks.filter { $0.deletedAt != nil }
        songs = all.filter(\.isPrimaryVersion)
        self.containers = containers.sorted { ($0.position, $0.name.sortFolded) < ($1.position, $1.name.sortFolded) }
        self.members = members
        grouped = Self.group(songs)
        byID = Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        index = songs.map { ($0, [$0.title, $0.artist, $0.album, $0.albumArtist, $0.genre].joined(separator: "\u{1}").searchFolded) }
    }

    public func track(_ id: UUID) -> Track? { byID[id] }
    public func container(_ id: UUID) -> Container? { containers.first { $0.id == id } }

    public func children(of parent: UUID?, kind: ContainerKind = .folder) -> [Container] {
        containers.filter { $0.kind == kind && $0.parentID == parent }
    }

    public func path(to id: UUID) -> [Container] {
        var out: [Container] = [], at: UUID? = id
        while let i = at, let c = container(i), out.count < 64 { out.insert(c, at: 0); at = c.parentID }
        return out
    }

    public func contents(of c: Container, now: Date = Date()) -> [Track] {
        switch c.kind {
        case .folder: TrackSort(.title).apply(to: songs.filter { $0.folderID == c.id })
        case .smart: (c.query ?? .init()).run(on: songs, now: now)
        default: (members[c.id] ?? []).compactMap { byID[$0] }
        }
    }

    /// Track count including nested folders.
    public func deepCount(of folder: UUID) -> Int {
        var n = 0, queue = [folder]
        var counts: [UUID: Int] = [:]
        for t in songs { if let f = t.folderID { counts[f, default: 0] += 1 } }
        while let f = queue.popLast() { n += counts[f] ?? 0; queue += children(of: f).map(\.id) }
        return n
    }

    public func versions(of t: Track) -> [Track] {
        guard let g = t.versionGroup else { return [t] }
        return all.filter { $0.versionGroup == g }.sorted { ($0.isPrimaryVersion ? 0 : 1, $0.addedAt) < ($1.isPrimaryVersion ? 0 : 1, $1.addedAt) }
    }

    private static func albumKey(_ t: Track) -> String { t.album.searchFolded + "\u{1}" + (t.albumArtist.isEmpty ? t.artist : t.albumArtist).searchFolded }

    /// Albums have a name and more than one song; everything else is a single.
    public var albums: [Album] { grouped.values.filter { $0.tracks.count > 1 }.sorted { $0.title.sortFolded < $1.title.sortFolded } }

    public var singles: [Track] {
        let inAlbums = Set(grouped.values.filter { $0.tracks.count > 1 }.flatMap { $0.tracks.map(\.id) })
        return TrackSort(.title).apply(to: songs.filter { !inAlbums.contains($0.id) })
    }

    private static func group(_ songs: [Track]) -> [String: Album] {
        var groups: [String: [Track]] = [:]
        for t in songs where !t.album.isEmpty { groups[albumKey(t), default: []].append(t) }
        return Dictionary(uniqueKeysWithValues: groups.map { k, ts in
            let s = ts.sorted { TrackSort.pad($0) < TrackSort.pad($1) }
            return (k, Album(id: k, title: s[0].album, artist: s[0].albumCredit, year: s.compactMap(\.year).min(),
                         artwork: s.lazy.compactMap(\.artwork).first, tracks: s, addedAt: s.map(\.addedAt).max()!))
        })
    }

    /// Any album, including those with a single song.
    public func album(id: String) -> Album? { grouped[id] }
    public func album(containing t: Track) -> Album? { t.album.isEmpty ? nil : grouped[Self.albumKey(t)] }

    public var artists: [Artist] {
        var groups: [String: [Track]] = [:]
        for t in songs { groups[t.artist.searchFolded, default: []].append(t) }
        return groups.map { k, ts in
            let s = TrackSort(.album).apply(to: ts)
            return Artist(id: k, name: s[0].displayArtist, artwork: s.lazy.compactMap(\.artwork).first, tracks: s)
        }.sorted { $0.name.sortFolded < $1.name.sortFolded }
    }

    /// Every word must match somewhere; title prefixes rank first.
    public func search(_ text: String, limit: Int = 500) -> [Track] {
        let words = text.searchFolded.split(separator: " ")
        guard let first = words.first else { return [] }
        var ranked: [(Int, Track)] = []
        for (t, s) in index where words.allSatisfy({ s.contains($0) }) {
            ranked.append((s.hasPrefix(first) ? 0 : s.contains("\u{1}" + first) ? 1 : 2, t))
        }
        return ranked.enumerated().sorted { ($0.element.0, $0.offset) < ($1.element.0, $1.offset) }.prefix(limit).map(\.element.1)
    }

    /// Exact copies by content hash, then likely re-encodes by tags and duration.
    /// Deliberate versions of one song are never reported.
    public func duplicates() -> [DuplicateGroup] {
        var out: [DuplicateGroup] = [], claimed = Set<UUID>()
        func distinct(_ ts: [Track]) -> Bool {
            let groups = Set(ts.compactMap(\.versionGroup))
            return !(groups.count == 1 && ts.allSatisfy { $0.versionGroup != nil })
        }
        for (h, ts) in Dictionary(grouping: all.filter { !$0.contentHash.isEmpty }, by: \.contentHash) where ts.count > 1 && distinct(ts) {
            out.append(.init(id: "h" + h, reason: .identicalAudio, tracks: ts.sorted { $0.addedAt < $1.addedAt }))
            claimed.formUnion(ts.map(\.id))
        }
        let rest = songs.filter { !claimed.contains($0.id) && !$0.title.isEmpty }
        for (k, ts) in Dictionary(grouping: rest, by: { $0.title.searchFolded + "\u{1}" + $0.artist.searchFolded }) where ts.count > 1 {
            var run: [Track] = []
            func flush() {
                if run.count > 1, distinct(run) { out.append(.init(id: "m\(k)\(run[0].id)", reason: .sameSong, tracks: run.sorted { $0.addedAt < $1.addedAt })) }
                run = []
            }
            for t in ts.sorted(by: { $0.duration < $1.duration }) {
                if let l = run.last, t.duration - l.duration > 2 { flush() }
                run.append(t)
            }
            flush()
        }
        return out.sorted { $0.tracks[0].title.sortFolded < $1.tracks[0].title.sortFolded }
    }
}
