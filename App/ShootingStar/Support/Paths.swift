import Foundation

/// Where everything lives. Only file names are stored in the database, never absolute paths.
struct Paths: Sendable {
    let root: URL, caches: URL

    static let live = Paths(
        root: URL.applicationSupportDirectory.appending(path: "ShootingStar", directoryHint: .isDirectory),
        caches: URL.cachesDirectory.appending(path: "ShootingStar", directoryHint: .isDirectory))

    /// The user's music. Included in device backups.
    var media: URL { root.appending(path: "Media", directoryHint: .isDirectory) }
    var artwork: URL { root.appending(path: "Artwork", directoryHint: .isDirectory) }
    var database: URL { root.appending(path: "Library", directoryHint: .isDirectory) }
    var recordings: URL { root.appending(path: "Recordings", directoryHint: .isDirectory) }
    /// Can be recreated from the music at any time.
    var waveforms: URL { caches.appending(path: "Waveforms", directoryHint: .isDirectory) }
    var thumbnails: URL { caches.appending(path: "Thumbnails", directoryHint: .isDirectory) }
    /// Separated stems take minutes to make, so they are kept outside the purgeable cache but out of backups.
    var stems: URL { root.appending(path: "Stems", directoryHint: .isDirectory) }
    var work: URL { FileManager.default.temporaryDirectory.appending(path: "ShootingStar", directoryHint: .isDirectory) }

    func prepare() throws {
        for d in [media, artwork, database, recordings, waveforms, thumbnails, stems, work] {
            try FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        }
        var v = URLResourceValues(); v.isExcludedFromBackup = true
        var s = stems; try? s.setResourceValues(v)
    }

    static func size(of directory: URL) -> Int64 {
        guard let e = FileManager.default.enumerator(at: directory, includingPropertiesForKeys: [.totalFileAllocatedSizeKey, .fileSizeKey]) else { return 0 }
        var n: Int64 = 0
        for case let u as URL in e {
            let v = try? u.resourceValues(forKeys: [.totalFileAllocatedSizeKey, .fileSizeKey])
            n += Int64(v?.totalFileAllocatedSize ?? v?.fileSize ?? 0)
        }
        return n
    }

    static var freeSpace: Int64 {
        let v = try? URL.homeDirectory.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        return v?.volumeAvailableCapacityForImportantUsage ?? 0
    }

    /// A readable file name that is safe on every file system.
    static func safeName(_ s: String, fallback: String = "Untitled") -> String {
        let bad = CharacterSet(charactersIn: "/\\:?%*|\"<>").union(.controlCharacters).union(.newlines)
        let t = s.components(separatedBy: bad).joined(separator: "-").trimmingCharacters(in: .whitespaces.union(CharacterSet(charactersIn: ".")))
        return t.isEmpty ? fallback : String(t.prefix(120))
    }

    static func unique(_ name: String, _ ext: String, in directory: URL) -> URL {
        var u = directory.appending(path: "\(name).\(ext)"), n = 2
        while FileManager.default.fileExists(atPath: u.path) { u = directory.appending(path: "\(name) \(n).\(ext)"); n += 1 }
        return u
    }
}

/// An error whose text is meant for people.
struct Problem: LocalizedError, Equatable {
    var errorDescription: String?
    init(_ s: String) { errorDescription = s }
}

enum Format {
    static func time(_ s: Double) -> String {
        guard s.isFinite, s >= 0 else { return "0:00" }
        let t = Int(s.rounded(.down))
        return t >= 3600 ? String(format: "%d:%02d:%02d", t / 3600, t / 60 % 60, t % 60) : String(format: "%d:%02d", t / 60, t % 60)
    }
    static func precise(_ s: Double) -> String { let v = max(0, s); return String(format: "%d:%05.2f", Int(v) / 60, v.truncatingRemainder(dividingBy: 60)) }
    static func spoken(_ s: Double) -> String { Duration.seconds(max(0, s.rounded())).formatted(.units(allowed: [.hours, .minutes, .seconds], width: .wide)) }
    static func long(_ s: Double) -> String {
        s < 60 ? "\(Int(s)) sec" : Duration.seconds(s).formatted(.units(allowed: [.days, .hours, .minutes], width: .abbreviated, maximumUnitCount: 2))
    }
    static func bytes(_ n: Int64) -> String { ByteCountFormatter.string(fromByteCount: n, countStyle: .file) }
    static func db(_ v: Double) -> String { abs(v) < 0.05 ? "0 dB" : String(format: "%+.1f dB", v) }
    static func hz(_ f: Double) -> String { f >= 1000 ? String(format: f >= 9950 ? "%.0f kHz" : "%.1f kHz", f / 1000) : String(format: "%.0f Hz", f) }
    static func count(_ n: Int, _ noun: String) -> String { "\(n.formatted()) \(noun)\(n == 1 ? "" : "s")" }
}
