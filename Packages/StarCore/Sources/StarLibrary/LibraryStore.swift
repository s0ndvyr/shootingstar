import Foundation

public struct ListeningStats: Sendable, Equatable {
    public struct Entry: Sendable, Equatable, Identifiable {
        public var id: String { name }
        public var name: String
        public var seconds: Double
        public var plays: Int
    }
    public var seconds = 0.0
    public var plays = 0
    public var songs: [(id: UUID, seconds: Double, plays: Int)] = []
    public var artists: [Entry] = []
    /// Seconds listened per calendar day, oldest first.
    public var days: [(day: Date, seconds: Double)] = []

    public static func == (a: Self, b: Self) -> Bool { a.seconds == b.seconds && a.plays == b.plays && a.artists == b.artists }
}

/// Owner of the library database. All access is serialised by the actor.
public actor LibraryStore {
    public enum Opening: Sendable, Equatable { case normal, restoredFromBackup, rebuilt }

    private let db: Database
    private let url: URL
    public nonisolated let opening: Opening

    /// Opens (and if necessary repairs) the library. A damaged database is set aside, never
    /// deleted; the newest healthy backup takes its place.
    public init(directory: URL) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: directory, withIntermediateDirectories: true)
        url = directory.appendingPathComponent("Library.sqlite")
        var state = Opening.normal
        var opened: Database?
        do {
            let d = try Database(path: url.path)
            if d.isHealthy() { opened = d }
        } catch let e as DatabaseError where !e.isCorruption { throw e } catch {}
        if opened == nil {
            let stamp = "\(Int(Date().timeIntervalSince1970))-\(UUID().uuidString.prefix(8))"
            for s in ["", "-wal", "-shm"] where fm.fileExists(atPath: url.path + s) {
                try fm.moveItem(atPath: url.path + s, toPath: directory.appendingPathComponent("Damaged-\(stamp).sqlite").path + s)
            }
            state = .rebuilt
            for b in Self.backups(in: directory).reversed() {
                try? fm.removeItem(at: url)
                try fm.copyItem(at: b, to: url)
                if let d = try? Database(path: url.path), d.isHealthy() { opened = d; state = .restoredFromBackup; break }
                for s in ["", "-wal", "-shm"] { try? fm.removeItem(atPath: url.path + s) }
            }
        }
        let ready = try opened ?? Database(path: url.path)
        try Self.migrate(ready)
        db = ready
        opening = state
    }

    // MARK: Schema

    static let migrations: [String] = [
        """
        CREATE TABLE containers(
          id TEXT PRIMARY KEY, kind TEXT NOT NULL, name TEXT NOT NULL,
          parent_id TEXT REFERENCES containers(id) ON DELETE CASCADE,
          artwork TEXT, position INTEGER NOT NULL DEFAULT 0, created_at REAL NOT NULL, modified_at REAL NOT NULL,
          details TEXT NOT NULL DEFAULT '', query BLOB);
        CREATE TABLE tracks(
          id TEXT PRIMARY KEY, title TEXT NOT NULL, artist TEXT NOT NULL, album TEXT NOT NULL, album_artist TEXT NOT NULL,
          genre TEXT NOT NULL, track_no INTEGER, disc_no INTEGER, year INTEGER, duration REAL NOT NULL, bpm REAL, song_key TEXT,
          added_at REAL NOT NULL, modified_at REAL NOT NULL, format TEXT NOT NULL, file_size INTEGER NOT NULL,
          sample_rate REAL NOT NULL, bit_depth INTEGER, channels INTEGER NOT NULL, file_name TEXT NOT NULL, content_hash TEXT NOT NULL,
          artwork TEXT, favorite INTEGER NOT NULL, folder_id TEXT REFERENCES containers(id) ON DELETE SET NULL, source TEXT NOT NULL,
          version_group TEXT, version_label TEXT NOT NULL, is_primary INTEGER NOT NULL, play_count INTEGER NOT NULL, last_played REAL,
          sound_profile BLOB, gain_db REAL NOT NULL, loop_start REAL, loop_end REAL, deleted_at REAL);
        CREATE INDEX tracks_hash ON tracks(content_hash);
        CREATE TABLE container_items(
          container_id TEXT NOT NULL REFERENCES containers(id) ON DELETE CASCADE,
          track_id TEXT NOT NULL REFERENCES tracks(id) ON DELETE CASCADE,
          position INTEGER NOT NULL, PRIMARY KEY(container_id, track_id)) WITHOUT ROWID;
        CREATE TABLE notes(
          id TEXT PRIMARY KEY, track_id TEXT NOT NULL REFERENCES tracks(id) ON DELETE CASCADE,
          kind TEXT NOT NULL, text TEXT NOT NULL, time REAL, created_at REAL NOT NULL);
        CREATE TABLE plays(
          id INTEGER PRIMARY KEY, track_id TEXT NOT NULL REFERENCES tracks(id) ON DELETE CASCADE,
          started_at REAL NOT NULL, seconds REAL NOT NULL, completed INTEGER NOT NULL);
        CREATE INDEX plays_started ON plays(started_at);
        CREATE TABLE presets(id TEXT PRIMARY KEY, kind TEXT NOT NULL, name TEXT NOT NULL, payload BLOB NOT NULL, created_at REAL NOT NULL);
        CREATE TABLE settings(key TEXT PRIMARY KEY, value BLOB NOT NULL) WITHOUT ROWID;
        CREATE TABLE recordings(id TEXT PRIMARY KEY, file_name TEXT NOT NULL, name TEXT NOT NULL, folder_id TEXT, started_at REAL NOT NULL);
        """,
        """
        ALTER TABLE tracks ADD COLUMN speed REAL NOT NULL DEFAULT 1;
        ALTER TABLE tracks ADD COLUMN pitch_cents REAL NOT NULL DEFAULT 0;
        """,
    ]

    static func migrate(_ db: Database, upTo limit: Int = migrations.count) throws {
        let current = try db.version
        guard current <= migrations.count else {
            throw DatabaseError(code: -1, message: "This library was created by a newer version of Shooting Star.")
        }
        for v in current..<max(current, limit) {
            try db.transaction { try db.execute(migrations[v]); try db.execute("PRAGMA user_version = \(v + 1)") }
        }
    }

    // MARK: Backups

    private static func backups(in directory: URL) -> [URL] {
        ((try? FileManager.default.contentsOfDirectory(at: directory.appendingPathComponent("Backups"), includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension == "sqlite" }.sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    /// Writes a consistent copy and keeps the three newest. Cheap enough to run once per day.
    public func backup(now: Date = Date()) throws {
        let dir = url.deletingLastPathComponent().appendingPathComponent("Backups")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let target = dir.appendingPathComponent("Library-\(Int(now.timeIntervalSince1970)).sqlite")
        try? FileManager.default.removeItem(at: target)
        try db.run("VACUUM INTO ?", [target.path])
        for old in Self.backups(in: url.deletingLastPathComponent()).dropLast(3) { try? FileManager.default.removeItem(at: old) }
    }

    public func lastBackup() -> Date? {
        Self.backups(in: url.deletingLastPathComponent()).last
            .flatMap { Double($0.deletingPathExtension().lastPathComponent.dropFirst("Library-".count)) }
            .map { Date(timeIntervalSince1970: $0) }
    }

    // MARK: Reading

    private static let columns = """
    id,title,artist,album,album_artist,genre,track_no,disc_no,year,duration,bpm,song_key,added_at,modified_at,format,file_size,\
    sample_rate,bit_depth,channels,file_name,content_hash,artwork,favorite,folder_id,source,version_group,version_label,is_primary,\
    play_count,last_played,sound_profile,gain_db,loop_start,loop_end,deleted_at,speed,pitch_cents
    """

    private static func values(_ t: Track) -> [Bindable] {
        [t.id, t.title, t.artist, t.album, t.albumArtist, t.genre, t.trackNumber, t.discNumber, t.year, t.duration, t.bpm, t.key,
         t.addedAt, t.modifiedAt, t.format, t.fileSize, t.sampleRate, t.bitDepth, t.channels, t.fileName, t.contentHash, t.artwork,
         t.isFavorite, t.folderID, t.source.rawValue, t.versionGroup, t.versionLabel, t.isPrimaryVersion, t.playCount, t.lastPlayedAt,
         t.soundProfile, t.gainDB, t.loopStart, t.loopEnd, t.deletedAt, t.speed, t.pitchCents]
    }

    private static func track(_ r: Row) -> Track {
        var t = Track()
        t.id = r.uuid(0) ?? UUID(); t.title = r.string(1); t.artist = r.string(2); t.album = r.string(3); t.albumArtist = r.string(4)
        t.genre = r.string(5); t.trackNumber = r.intOrNil(6); t.discNumber = r.intOrNil(7); t.year = r.intOrNil(8); t.duration = r.double(9)
        t.bpm = r.doubleOrNil(10); t.key = r.stringOrNil(11); t.addedAt = r.date(12); t.modifiedAt = r.date(13); t.format = r.string(14)
        t.fileSize = Int64(r.int(15)); t.sampleRate = r.double(16); t.bitDepth = r.intOrNil(17); t.channels = r.int(18); t.fileName = r.string(19)
        t.contentHash = r.string(20); t.artwork = r.stringOrNil(21); t.isFavorite = r.bool(22); t.folderID = r.uuid(23)
        t.source = TrackSource(rawValue: r.string(24)) ?? .imported; t.versionGroup = r.uuid(25); t.versionLabel = r.string(26)
        t.isPrimaryVersion = r.bool(27); t.playCount = r.int(28); t.lastPlayedAt = r.dateOrNil(29)
        let p = r.data(30); t.soundProfile = p.isEmpty ? nil : p
        t.gainDB = r.double(31); t.loopStart = r.doubleOrNil(32); t.loopEnd = r.doubleOrNil(33); t.deletedAt = r.dateOrNil(34)
        t.speed = r.double(35); t.pitchCents = r.double(36)
        return t
    }

    public func snapshot() throws -> LibrarySnapshot {
        let tracks = try db.query("SELECT \(Self.columns) FROM tracks ORDER BY added_at, rowid", [], Self.track)
        let containers = try db.query("SELECT id,kind,name,parent_id,artwork,position,created_at,modified_at,details,query FROM containers") { r -> Container in
            var c = Container(kind: ContainerKind(rawValue: r.string(1)) ?? .collection, name: r.string(2), parentID: r.uuid(3))
            c.id = r.uuid(0) ?? UUID(); c.artwork = r.stringOrNil(4); c.position = r.int(5); c.createdAt = r.date(6); c.modifiedAt = r.date(7)
            c.details = r.string(8); c.query = try? JSONDecoder().decode(SmartQuery.self, from: r.data(9))
            return c
        }
        var members: [UUID: [UUID]] = [:]
        try db.query("SELECT container_id, track_id FROM container_items ORDER BY container_id, position") { r in
            if let c = r.uuid(0), let t = r.uuid(1) { members[c, default: []].append(t) }
        }
        return LibrarySnapshot(tracks: tracks, containers: containers, members: members)
    }

    public func track(_ id: UUID) throws -> Track? {
        try db.query("SELECT \(Self.columns) FROM tracks WHERE id = ?", [id], Self.track).first
    }

    public func track(hash: String) throws -> Track? {
        try db.query("SELECT \(Self.columns) FROM tracks WHERE content_hash = ? AND deleted_at IS NULL LIMIT 1", [hash], Self.track).first
    }

    public func fileNames() throws -> Set<String> { Set(try db.query("SELECT file_name FROM tracks") { $0.string(0) }) }

    public func artworkInUse() throws -> Set<String> {
        Set(try db.query("SELECT artwork FROM tracks WHERE artwork IS NOT NULL UNION SELECT artwork FROM containers WHERE artwork IS NOT NULL") { $0.string(0) })
    }

    // MARK: Tracks

    public func save(_ tracks: [Track]) throws {
        let names = Self.columns.split(separator: ",").map(String.init)
        let sql = "INSERT INTO tracks(\(Self.columns)) VALUES(\(names.map { _ in "?" }.joined(separator: ","))) "
            + "ON CONFLICT(id) DO UPDATE SET " + names.dropFirst().map { "\($0)=excluded.\($0)" }.joined(separator: ",")
        try db.transaction { for t in tracks { try db.run(sql, Self.values(t)) } }
    }

    /// Changes only what `edit` touches, based on the stored row, so concurrent updates are not lost.
    @discardableResult
    public func update(_ ids: [UUID], touch: Bool = true, _ edit: @Sendable (inout Track) -> Void) throws -> [Track] {
        var out: [Track] = []
        for id in ids {
            guard var t = try track(id) else { continue }
            edit(&t); t.id = id
            if touch { t.modifiedAt = Date() }
            out.append(t)
        }
        try save(out)
        return out
    }

    public func moveToTrash(_ ids: [UUID], now: Date = Date()) throws {
        try db.transaction { for id in ids { try db.run("UPDATE tracks SET deleted_at = ? WHERE id = ?", [now, id]); try promoteVersion(after: id) } }
    }

    public func restore(_ ids: [UUID]) throws {
        try db.transaction {
            for id in ids {
                try db.run("UPDATE tracks SET deleted_at = NULL WHERE id = ?", [id])
                // Another version may have become primary meanwhile.
                try db.run("""
                UPDATE tracks SET is_primary = NOT EXISTS(SELECT 1 FROM tracks o WHERE o.version_group = tracks.version_group
                  AND o.id <> tracks.id AND o.is_primary AND o.deleted_at IS NULL) WHERE id = ? AND version_group IS NOT NULL
                """, [id])
            }
        }
    }

    /// Removes rows for good and returns the files nothing references any more.
    public func erase(_ ids: [UUID]) throws -> [String] {
        try db.transaction {
            var files: [String] = []
            for id in ids {
                guard let t = try track(id) else { continue }
                try promoteVersion(after: id)
                try db.run("DELETE FROM tracks WHERE id = ?", [id])
                if try db.query("SELECT 1 FROM tracks WHERE file_name = ? LIMIT 1", [t.fileName], { _ in }).isEmpty { files.append(t.fileName) }
            }
            return files
        }
    }

    public func expiredTrash(olderThanDays days: Int = 30, now: Date = Date()) throws -> [UUID] {
        try db.query("SELECT id FROM tracks WHERE deleted_at < ?", [now.addingTimeInterval(Double(-days) * 86_400)]) { $0.uuid(0) }.compactMap { $0 }
    }

    private func promoteVersion(after id: UUID) throws {
        guard let t = try track(id), t.isPrimaryVersion, let g = t.versionGroup else { return }
        guard let next = try db.query("SELECT id FROM tracks WHERE version_group = ? AND id <> ? AND deleted_at IS NULL ORDER BY added_at LIMIT 1", [g, id], { $0.uuid(0) }).first ?? nil else { return }
        try db.run("UPDATE tracks SET is_primary = 0 WHERE id = ?", [id])
        try db.run("UPDATE tracks SET is_primary = 1 WHERE id = ?", [next])
    }

    // MARK: Versions

    /// Joins tracks into one version group; the first id becomes the primary unless one already is.
    public func link(_ ids: [UUID]) throws {
        try db.transaction {
            let ts = try ids.compactMap { try track($0) }
            guard ts.count > 1 else { return }
            let group = ts.compactMap(\.versionGroup).first ?? UUID()
            let old = Set(ts.compactMap(\.versionGroup))
            for g in old where g != group { try db.run("UPDATE tracks SET version_group = ?, is_primary = 0 WHERE version_group = ?", [group, g]) }
            for t in ts where t.versionGroup == nil { try db.run("UPDATE tracks SET version_group = ?, is_primary = 0 WHERE id = ?", [group, t.id]) }
            let primary = try db.query("SELECT id FROM tracks WHERE version_group = ? AND is_primary AND deleted_at IS NULL", [group]) { $0.uuid(0) }.first ?? nil
            try setPrimary(primary ?? ts[0].id, in: group)
        }
    }

    public func makePrimary(_ id: UUID) throws {
        guard let g = try track(id)?.versionGroup else { return }
        try db.transaction { try setPrimary(id, in: g) }
    }

    private func setPrimary(_ id: UUID, in group: UUID) throws {
        try db.run("UPDATE tracks SET is_primary = (id = ?) WHERE version_group = ?", [id, group])
    }

    public func unlink(_ id: UUID) throws {
        try db.transaction {
            try promoteVersion(after: id)
            try db.run("UPDATE tracks SET version_group = NULL, is_primary = 1 WHERE id = ?", [id])
        }
    }

    // MARK: Containers

    public func save(_ c: Container) throws {
        try db.transaction {
            if let p = c.parentID { try validate(parent: p, for: c.id) }
            try db.run("""
            INSERT INTO containers(id,kind,name,parent_id,artwork,position,created_at,modified_at,details,query) VALUES(?,?,?,?,?,?,?,?,?,?)
            ON CONFLICT(id) DO UPDATE SET name=excluded.name, parent_id=excluded.parent_id, artwork=excluded.artwork,
              position=excluded.position, modified_at=excluded.modified_at, details=excluded.details, query=excluded.query
            """, [c.id, c.kind.rawValue, c.name, c.parentID, c.artwork, c.position, c.createdAt, Date(), c.details,
                  try c.query.map { try JSONEncoder().encode($0) }])
        }
    }

    public struct InvalidMove: Error, LocalizedError {
        public var errorDescription: String? { "A folder can’t be moved into itself." }
    }

    private func validate(parent: UUID, for id: UUID) throws {
        var at: UUID? = parent, steps = 0
        while let p = at, steps < 1_000 {
            if p == id { throw InvalidMove() }
            at = try db.query("SELECT parent_id FROM containers WHERE id = ?", [p]) { $0.uuid(0) }.first ?? nil
            steps += 1
        }
    }

    /// Deletes a container. Songs are never deleted with it: a folder's songs move to its parent.
    public func deleteContainer(_ id: UUID) throws {
        try db.transaction {
            let parent = try db.query("SELECT parent_id FROM containers WHERE id = ?", [id]) { $0.uuid(0) }.first ?? nil
            try db.run("""
            WITH RECURSIVE sub(id) AS (SELECT ? UNION ALL SELECT c.id FROM containers c JOIN sub ON c.parent_id = sub.id)
            UPDATE tracks SET folder_id = ? WHERE folder_id IN sub
            """, [id, parent])
            try db.run("DELETE FROM containers WHERE id = ?", [id])
        }
    }

    public func moveToFolder(_ tracks: [UUID], folder: UUID?) throws {
        try db.transaction { for t in tracks { try db.run("UPDATE tracks SET folder_id = ? WHERE id = ?", [folder, t]) } }
    }

    public func moveContainer(_ id: UUID, to parent: UUID?) throws {
        try db.transaction {
            if let parent { try validate(parent: parent, for: id) }
            try db.run("UPDATE containers SET parent_id = ?, modified_at = ? WHERE id = ?", [parent, Date(), id])
        }
    }

    public func add(_ tracks: [UUID], to container: UUID) throws {
        try db.transaction {
            var n = try db.query("SELECT COALESCE(MAX(position)+1, 0) FROM container_items WHERE container_id = ?", [container]) { $0.int(0) }[0]
            for t in tracks { try db.run("INSERT OR IGNORE INTO container_items VALUES(?,?,?)", [container, t, n]); n += 1 }
            try db.run("UPDATE containers SET modified_at = ? WHERE id = ?", [Date(), container])
        }
    }

    public func remove(_ tracks: [UUID], from container: UUID) throws {
        try db.transaction { for t in tracks { try db.run("DELETE FROM container_items WHERE container_id = ? AND track_id = ?", [container, t]) } }
    }

    public func reorder(_ container: UUID, _ order: [UUID]) throws {
        try db.transaction {
            for (i, t) in order.enumerated() { try db.run("UPDATE container_items SET position = ? WHERE container_id = ? AND track_id = ?", [i, container, t]) }
        }
    }

    public func reorderContainers(_ order: [UUID]) throws {
        try db.transaction { for (i, c) in order.enumerated() { try db.run("UPDATE containers SET position = ? WHERE id = ?", [i, c]) } }
    }

    // MARK: Notes

    public func notes(for track: UUID) throws -> [TrackNote] {
        try db.query("SELECT id,track_id,kind,text,time,created_at FROM notes WHERE track_id = ? ORDER BY created_at DESC", [track]) { r in
            var n = TrackNote(trackID: r.uuid(1)!, kind: NoteKind(rawValue: r.string(2)) ?? .note, text: r.string(3), time: r.doubleOrNil(4))
            n.id = r.uuid(0)!; n.createdAt = r.date(5); return n
        }
    }

    public func save(_ n: TrackNote) throws {
        try db.run("INSERT INTO notes VALUES(?,?,?,?,?,?) ON CONFLICT(id) DO UPDATE SET kind=excluded.kind, text=excluded.text, time=excluded.time",
                   [n.id, n.trackID, n.kind.rawValue, n.text, n.time, n.createdAt])
    }

    public func deleteNote(_ id: UUID) throws { try db.run("DELETE FROM notes WHERE id = ?", [id]) }

    // MARK: Listening

    /// Records real listening. Under five seconds is skipping, not playing, and is ignored.
    public func record(_ e: PlayEvent) throws {
        guard e.seconds >= 5 else { return }
        try db.transaction {
            try db.run("INSERT INTO plays(track_id,started_at,seconds,completed) SELECT ?,?,?,? WHERE EXISTS(SELECT 1 FROM tracks WHERE id = ?)", [e.trackID, e.startedAt, e.seconds, e.completed, e.trackID])
            try db.run("UPDATE tracks SET play_count = play_count + 1, last_played = MAX(COALESCE(last_played,0), ?) WHERE id = ?", [e.startedAt, e.trackID])
        }
    }

    public func history(limit: Int = 200) throws -> [PlayEvent] {
        try db.query("SELECT track_id,started_at,seconds,completed FROM plays ORDER BY started_at DESC LIMIT ?", [limit]) {
            PlayEvent(trackID: $0.uuid(0)!, startedAt: $0.date(1), seconds: $0.double(2), completed: $0.bool(3))
        }
    }

    public func clearHistory() throws {
        try db.transaction { try db.run("DELETE FROM plays"); try db.run("UPDATE tracks SET play_count = 0, last_played = NULL") }
    }

    public func stats(in range: ClosedRange<Date>, calendar: Calendar = .current) throws -> ListeningStats {
        var s = ListeningStats(), songs: [UUID: (Double, Int)] = [:], artists: [String: (String, Double, Int)] = [:], days: [Date: Double] = [:]
        try db.query("SELECT p.track_id,p.started_at,p.seconds,t.artist FROM plays p JOIN tracks t ON t.id = p.track_id WHERE p.started_at BETWEEN ? AND ?",
                     [range.lowerBound, range.upperBound]) { r in
            let sec = r.double(2), id = r.uuid(0)!, artist = r.string(3).isEmpty ? "Unknown Artist" : r.string(3)
            s.seconds += sec; s.plays += 1
            let a = songs[id] ?? (0, 0); songs[id] = (a.0 + sec, a.1 + 1)
            let k = artist.searchFolded, b = artists[k] ?? (artist, 0, 0); artists[k] = (b.0, b.1 + sec, b.2 + 1)
            days[calendar.startOfDay(for: r.date(1)), default: 0] += sec
        }
        s.songs = songs.map { ($0, $1.0, $1.1) }.sorted { ($0.2, $0.1) > ($1.2, $1.1) }.map { (id: $0.0, seconds: $0.1, plays: $0.2) }
        s.artists = artists.values.map { .init(name: $0.0, seconds: $0.1, plays: $0.2) }.sorted { ($0.seconds, $1.name) > ($1.seconds, $0.name) }
        s.days = days.sorted { $0.key < $1.key }.map { (day: $0.key, seconds: $0.value) }
        return s
    }

    // MARK: Presets, settings, recordings

    public func presets() throws -> [Preset] {
        try db.query("SELECT id,kind,name,payload,created_at FROM presets ORDER BY created_at") { r in
            var p = Preset(kind: r.string(1), name: r.string(2), payload: r.data(3)); p.id = r.uuid(0)!; p.createdAt = r.date(4); return p
        }
    }

    public func save(_ p: Preset) throws {
        try db.run("INSERT INTO presets VALUES(?,?,?,?,?) ON CONFLICT(id) DO UPDATE SET name=excluded.name, payload=excluded.payload", [p.id, p.kind, p.name, p.payload, p.createdAt])
    }

    public func deletePreset(_ id: UUID) throws { try db.run("DELETE FROM presets WHERE id = ?", [id]) }

    public func setting<T: Decodable>(_ key: String, as: T.Type) throws -> T? {
        try db.query("SELECT value FROM settings WHERE key = ?", [key]) { $0.data(0) }.first.flatMap { try? JSONDecoder().decode(T.self, from: $0) }
    }

    public func set<T: Encodable & Sendable>(_ key: String, _ value: T) throws {
        try db.run("INSERT INTO settings VALUES(?,?) ON CONFLICT(key) DO UPDATE SET value=excluded.value", [key, try JSONEncoder().encode(value)])
    }

    public func begin(_ r: RecordingSession) throws {
        try db.run("INSERT OR REPLACE INTO recordings VALUES(?,?,?,?,?)", [r.id, r.fileName, r.name, r.folderID, r.startedAt])
    }

    public func endRecording(_ id: UUID) throws { try db.run("DELETE FROM recordings WHERE id = ?", [id]) }

    public func unfinishedRecordings() throws -> [RecordingSession] {
        try db.query("SELECT id,file_name,name,folder_id,started_at FROM recordings") { r in
            var s = RecordingSession(fileName: r.string(1), name: r.string(2), folderID: r.uuid(3)); s.id = r.uuid(0)!; s.startedAt = r.date(4); return s
        }
    }
}
