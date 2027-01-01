import Foundation

/// Rules shared by smart collections, filters and "recently…" shelves.
public struct SmartQuery: Codable, Hashable, Sendable {
    public enum Field: String, Codable, CaseIterable, Sendable {
        case title, artist, album, genre, format, key, source
        case year, bpm, duration, playCount, sampleRate, bitDepth
        case addedAt, modifiedAt, lastPlayedAt
        case isFavorite, hasArtwork, hasBPM, hasOwnSound

        public enum Kind: Sendable { case text, number, date, flag }
        public var kind: Kind {
            switch self {
            case .title, .artist, .album, .genre, .format, .key, .source: .text
            case .year, .bpm, .duration, .playCount, .sampleRate, .bitDepth: .number
            case .addedAt, .modifiedAt, .lastPlayedAt: .date
            case .isFavorite, .hasArtwork, .hasBPM, .hasOwnSound: .flag
            }
        }
        public var operators: [Operator] {
            switch kind {
            case .text: [.contains, .equals, .notEquals, .beginsWith]
            case .number: [.equals, .greaterThan, .lessThan]
            case .date: [.inLastDays, .notInLastDays]
            case .flag: [.isTrue, .isFalse]
            }
        }
    }

    public enum Operator: String, Codable, CaseIterable, Sendable {
        case contains, equals, notEquals, beginsWith, greaterThan, lessThan, inLastDays, notInLastDays, isTrue, isFalse
    }

    public struct Rule: Codable, Hashable, Sendable, Identifiable {
        public var id = UUID()
        public var field: Field
        public var op: Operator
        public var text = ""
        public var number = 0.0
        public init(_ field: Field, _ op: Operator, text: String = "", number: Double = 0) {
            self.field = field; self.op = op; self.text = text; self.number = number
        }
    }

    public var matchAll = true
    public var rules: [Rule] = []
    public var sort = TrackSort(.addedAt, ascending: false)
    public var limit: Int?

    public init(rules: [Rule] = [], matchAll: Bool = true, sort: TrackSort = .init(.addedAt, ascending: false), limit: Int? = nil) {
        self.rules = rules; self.matchAll = matchAll; self.sort = sort; self.limit = limit
    }

    public func matches(_ t: Track, now: Date = Date()) -> Bool {
        guard !rules.isEmpty else { return true }
        return matchAll ? rules.allSatisfy { $0.matches(t, now: now) } : rules.contains { $0.matches(t, now: now) }
    }

    public func run(on tracks: [Track], now: Date = Date()) -> [Track] {
        let hits = sort.apply(to: tracks.filter { matches($0, now: now) })
        return limit.map { Array(hits.prefix($0)) } ?? hits
    }

    public static let builtIn: [(name: String, query: SmartQuery)] = [
        ("Recently Added", .init(rules: [.init(.addedAt, .inLastDays, number: 30)])),
        ("Favorites", .init(rules: [.init(.isFavorite, .isTrue)], sort: .init(.title))),
        ("Most Played", .init(rules: [.init(.playCount, .greaterThan, number: 0)], sort: .init(.playCount, ascending: false), limit: 50)),
        ("Missing Artwork", .init(rules: [.init(.hasArtwork, .isFalse)], sort: .init(.title))),
        ("Recent Recordings", .init(rules: [.init(.source, .equals, text: "recording"), .init(.modifiedAt, .inLastDays, number: 30)], sort: .init(.modifiedAt, ascending: false))),
    ]
}

extension SmartQuery.Rule {
    func matches(_ t: Track, now: Date) -> Bool {
        switch field.kind {
        case .text:
            let v: String = switch field {
            case .title: t.title
            case .artist: t.artist + "\u{1}" + t.albumArtist
            case .album: t.album
            case .genre: t.genre
            case .format: t.format
            case .key: t.key ?? ""
            default: t.source.rawValue
            }
            let parts = v.split(separator: "\u{1}", omittingEmptySubsequences: false).map { String($0).searchFolded }, q = text.searchFolded
            switch op {
            case .equals: return parts.contains(q)
            case .notEquals: return !parts.contains(q)
            case .beginsWith: return parts.contains { $0.hasPrefix(q) }
            default: return parts.contains { q.isEmpty || $0.contains(q) }
            }
        case .number:
            let v: Double? = switch field {
            case .year: t.year.map(Double.init)
            case .bpm: t.bpm
            case .duration: t.duration
            case .playCount: Double(t.playCount)
            case .sampleRate: t.sampleRate
            default: t.bitDepth.map(Double.init)
            }
            guard let v else { return false }
            switch op {
            case .greaterThan: return v > number
            case .lessThan: return v < number
            default: return abs(v - number) < 0.5
            }
        case .date:
            let d = field == .addedAt ? t.addedAt : field == .modifiedAt ? t.modifiedAt : t.lastPlayedAt
            let recent = d.map { now.timeIntervalSince($0) <= number * 86_400 } ?? false
            return op == .notInLastDays ? !recent : recent
        case .flag:
            let v = switch field {
            case .isFavorite: t.isFavorite
            case .hasArtwork: t.artwork != nil
            case .hasBPM: t.bpm != nil
            default: t.soundProfile != nil
            }
            return op == .isFalse ? !v : v
        }
    }
}

public struct TrackSort: Codable, Hashable, Sendable {
    public enum Key: String, Codable, CaseIterable, Sendable {
        case title, artist, album, addedAt, lastPlayedAt, playCount, duration, bpm, year, format, fileSize, modifiedAt
    }
    public var key: Key
    public var ascending: Bool
    public init(_ key: Key, ascending: Bool = true) { self.key = key; self.ascending = ascending }

    public func apply(to tracks: [Track]) -> [Track] {
        // Sort keys are prepared once; comparing folded strings n·log n times is what makes big lists slow.
        func by<K: Comparable>(_ f: (Track) -> K) -> [Track] {
            let keyed = tracks.enumerated().map { (k: f($1), i: $0, t: $1) }
            return keyed.sorted { a, b in a.k == b.k ? a.i < b.i : (a.k < b.k) == ascending }.map(\.t)
        }
        switch key {
        case .title: return by { $0.title.sortFolded }
        case .artist: return by { "\($0.artist.sortFolded)\u{1}\($0.album.sortFolded)\u{1}\(Self.pad($0))" }
        case .album: return by { "\($0.album.sortFolded)\u{1}\(Self.pad($0))" }
        case .addedAt: return by { $0.addedAt }
        case .modifiedAt: return by { $0.modifiedAt }
        case .lastPlayedAt: return by { $0.lastPlayedAt ?? .distantPast }
        case .playCount: return by { $0.playCount }
        case .duration: return by { $0.duration }
        case .bpm: return by { $0.bpm ?? 0 }
        case .year: return by { $0.year ?? 0 }
        case .format: return by { $0.format }
        case .fileSize: return by { $0.fileSize }
        }
    }

    static func pad(_ t: Track) -> String {
        func p(_ n: Int) -> String { let s = String(n); return String(repeating: "0", count: max(0, 5 - s.count)) + s }
        return p(t.discNumber ?? 1) + p(t.trackNumber ?? 9_999) + t.title.sortFolded
    }
}

extension String {
    /// Case-, accent- and width-insensitive form used for search and matching.
    public var searchFolded: String {
        // ASCII needs no locale machinery, and that is most of a typical library.
        if utf8.allSatisfy({ $0 < 128 }) { return lowercased() }
        return folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
    }
    /// Search form without a leading article, so "The Cure" sorts under C.
    public var sortFolded: String {
        let s = searchFolded
        for a in ["the ", "a ", "an "] where s.hasPrefix(a) && s.count > a.count { return String(s.dropFirst(a.count)) }
        return s
    }
}
