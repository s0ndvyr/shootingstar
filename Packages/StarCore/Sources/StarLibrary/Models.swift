import Foundation

public enum TrackSource: String, Codable, Sendable { case imported, recording, render, stem }

public struct Track: Identifiable, Hashable, Codable, Sendable {
    public var id = UUID()
    public var title = ""
    public var artist = ""
    public var album = ""
    public var albumArtist = ""
    public var genre = ""
    public var trackNumber: Int?
    public var discNumber: Int?
    public var year: Int?
    public var duration = 0.0
    public var bpm: Double?
    public var key: String?
    public var addedAt = Date()
    public var modifiedAt = Date()
    public var format = ""
    public var fileSize: Int64 = 0
    public var sampleRate = 0.0
    public var bitDepth: Int?
    public var channels = 2
    /// File name inside the managed media folder. Never an absolute path: containers move.
    public var fileName = ""
    public var contentHash = ""
    /// Name of the stored original artwork image, if any.
    public var artwork: String?
    public var isFavorite = false
    public var folderID: UUID?
    public var source = TrackSource.imported
    /// Tracks sharing a group are versions of one song; exactly one is primary.
    public var versionGroup: UUID?
    public var versionLabel = ""
    public var isPrimaryVersion = true
    public var playCount = 0
    public var lastPlayedAt: Date?
    /// Encoded `SoundProfile` when the track has its own; the library does not interpret it.
    public var soundProfile: Data?
    public var gainDB = 0.0
    public var loopStart: Double?
    public var loopEnd: Double?
    public var speed = 1.0
    public var pitchCents = 0.0
    public var deletedAt: Date?

    public init() {}
    public init(title: String, artist: String = "", album: String = "", duration: Double = 0) {
        self.title = title; self.artist = artist; self.album = album; self.duration = duration
    }

    public var displayArtist: String { artist.isEmpty ? "Unknown Artist" : artist }
    public var displayAlbum: String { album.isEmpty ? "Single" : album }
    public var albumCredit: String { albumArtist.isEmpty ? displayArtist : albumArtist }
}

public enum ContainerKind: String, Codable, CaseIterable, Sendable {
    /// A place: a track lives in at most one folder.
    case folder
    /// Groupings: a track may appear in any number of these, in a chosen order.
    case project, playlist, collection
    /// A saved rule set; its contents are computed.
    case smart
}

public struct Container: Identifiable, Hashable, Codable, Sendable {
    public var id = UUID()
    public var kind: ContainerKind
    public var name: String
    public var parentID: UUID?
    public var artwork: String?
    public var position = 0
    public var createdAt = Date()
    public var modifiedAt = Date()
    public var details = ""
    public var query: SmartQuery?

    public init(kind: ContainerKind, name: String, parentID: UUID? = nil, query: SmartQuery? = nil) {
        self.kind = kind; self.name = name; self.parentID = parentID; self.query = query
    }
}

public enum NoteKind: String, Codable, CaseIterable, Sendable { case note, mix, idea, memory, feedback, reminder }

public struct TrackNote: Identifiable, Hashable, Codable, Sendable {
    public var id = UUID()
    public var trackID: UUID
    public var kind = NoteKind.note
    public var text: String
    /// Optional position in the song the note refers to.
    public var time: Double?
    public var createdAt = Date()
    public init(trackID: UUID, kind: NoteKind = .note, text: String, time: Double? = nil) {
        self.trackID = trackID; self.kind = kind; self.text = text; self.time = time
    }
}

public struct PlayEvent: Hashable, Codable, Sendable {
    public var trackID: UUID
    public var startedAt: Date
    public var seconds: Double
    public var completed: Bool
    public init(trackID: UUID, startedAt: Date, seconds: Double, completed: Bool) {
        self.trackID = trackID; self.startedAt = startedAt; self.seconds = seconds; self.completed = completed
    }
}

public struct Preset: Identifiable, Hashable, Codable, Sendable {
    public var id = UUID()
    /// "chain" for a complete sound, otherwise the name of one effect.
    public var kind: String
    public var name: String
    public var payload: Data
    public var createdAt = Date()
    public init(kind: String, name: String, payload: Data) { self.kind = kind; self.name = name; self.payload = payload }
}

/// Journal entry that lets an interrupted recording be recovered at the next launch.
public struct RecordingSession: Identifiable, Hashable, Codable, Sendable {
    public var id = UUID()
    public var fileName: String
    public var name: String
    public var folderID: UUID?
    public var startedAt = Date()
    public init(fileName: String, name: String, folderID: UUID? = nil) { self.fileName = fileName; self.name = name; self.folderID = folderID }
}
