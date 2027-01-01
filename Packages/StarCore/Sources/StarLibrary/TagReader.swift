import Foundation

public enum AudioFormat: String, Codable, CaseIterable, Sendable {
    case mp3 = "MP3", aac = "AAC", alac = "ALAC", wav = "WAV", aiff = "AIFF", flac = "FLAC", caf = "CAF"
    public var isLossless: Bool { self != .mp3 && self != .aac }
}

public struct Tags: Equatable, Sendable {
    public var format: AudioFormat?
    public var title, artist, album, albumArtist, genre, key: String?
    public var trackNumber, discNumber, year, bitDepth: Int?
    public var bpm: Double?
    public var artwork: Data?
    public init() {}
}

/// Reads tags straight from the file structure. Works from the file's own signature rather
/// than its extension, touches only headers, and treats every length as hostile.
public enum TagReader {
    public static func read(_ url: URL) throws -> Tags {
        let f = try File(url)
        defer { f.close() }
        var t = Tags()
        let head = f.read(0, 16)
        if head.starts(with: "fLaC") { t.format = .flac; flac(f, 0, &t) }
        else if head.starts(with: "RIFF") || head.starts(with: "RF64"), head.ascii(8, 4) == "WAVE" { t.format = .wav; riff(f, &t) }
        else if head.starts(with: "FORM"), ["AIFF", "AIFC"].contains(head.ascii(8, 4)) { t.format = .aiff; aiff(f, &t) }
        else if head.starts(with: "caff") { t.format = .caf; caf(f, &t) }
        else if head.ascii(4, 4) == "ftyp" { mp4(f, &t) }
        else if head.starts(with: "ID3") {
            let size = id3Length(head)
            id3(f.read(0, min(size, 64 << 20)), &t)
            let next = f.read(UInt64(size), 4)
            if next.starts(with: "fLaC") { t.format = .flac; flac(f, UInt64(size), &t) } else { t.format = firstFrame(f, from: UInt64(size)) }
        } else { t.format = firstFrame(f, from: 0) }
        if t.format == .mp3 { id3v1(f, &t) }
        return t
    }

    // MARK: File access

    final class File {
        let handle: FileHandle
        let size: UInt64
        init(_ url: URL) throws {
            handle = try FileHandle(forReadingFrom: url)
            size = try handle.seekToEnd()
        }
        func close() { try? handle.close() }
        func read(_ at: UInt64, _ n: Int) -> Bytes {
            guard at < size, n > 0, (try? handle.seek(toOffset: at)) != nil else { return Bytes([]) }
            return Bytes([UInt8]((try? handle.read(upToCount: min(n, Int(clamping: size - at)))) ?? Data()))
        }
    }

    struct Bytes {
        let b: [UInt8]
        init(_ b: [UInt8]) { self.b = b }
        var count: Int { b.count }
        func starts(with s: String) -> Bool { b.starts(with: s.utf8) }
        func ascii(_ at: Int, _ n: Int) -> String { at >= 0 && n >= 0 && at <= count && n <= count - at ? String(decoding: b[at..<at + n], as: UTF8.self) : "" }
        func slice(_ at: Int, _ n: Int) -> [UInt8] { at >= 0 && at <= count ? Array(b[at..<at + min(max(n, 0), count - at)]) : [] }
        func be(_ at: Int, _ n: Int) -> Int { at >= 0 && at + n <= count ? (0..<n).reduce(0) { $0 << 8 | Int(b[at + $1]) } : 0 }
        func le(_ at: Int, _ n: Int) -> Int { at >= 0 && at + n <= count ? (0..<n).reduce(0) { $0 | Int(b[at + $1]) << (8 * $1) } : 0 }
        func syncsafe(_ at: Int) -> Int { at + 4 <= count ? (0..<4).reduce(0) { $0 << 7 | Int(b[at + $1] & 0x7f) } : 0 }
    }

    /// Recognises raw MP3 and ADTS AAC by two consistent consecutive frame headers.
    private static func firstFrame(_ f: File, from: UInt64) -> AudioFormat? {
        let d = f.read(from, 64 << 10)
        func mp3Length(_ i: Int) -> Int? {
            guard i + 4 <= d.count, d.b[i] == 0xff, d.b[i + 1] & 0xe0 == 0xe0 else { return nil }
            let v = Int(d.b[i + 1] >> 3 & 3), layer = Int(d.b[i + 1] >> 1 & 3), br = Int(d.b[i + 2] >> 4), sr = Int(d.b[i + 2] >> 2 & 3)
            guard v != 1, layer == 1, br > 0, br < 15, sr < 3 else { return nil }
            let rates = v == 3 ? [32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320] : [8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160]
            let hz = [44_100, 48_000, 32_000][sr] / (v == 3 ? 1 : v == 2 ? 2 : 4)
            return (v == 3 ? 144_000 : 72_000) * rates[br - 1] / hz + Int(d.b[i + 2] >> 1 & 1)
        }
        func adtsLength(_ i: Int) -> Int? {
            guard i + 7 <= d.count, d.b[i] == 0xff, d.b[i + 1] & 0xf6 == 0xf0 else { return nil }
            let n = Int(d.b[i + 3] & 3) << 11 | Int(d.b[i + 4]) << 3 | Int(d.b[i + 5]) >> 5
            return n > 7 ? n : nil
        }
        var i = 0
        while i + 8 < d.count {
            if d.b[i] == 0xff {
                if let n = adtsLength(i), adtsLength(i + n) != nil { return .aac }
                if let n = mp3Length(i), mp3Length(i + n) != nil { return .mp3 }
            }
            i += 1
        }
        return nil
    }

    // MARK: ID3

    private static func id3Length(_ h: Bytes) -> Int { 10 + h.syncsafe(6) + (h.count > 5 && h.b[5] & 0x10 != 0 ? 10 : 0) }

    static func id3(_ raw: Bytes, _ t: inout Tags) {
        guard raw.starts(with: "ID3"), raw.count > 10 else { return }
        let major = Int(raw.b[3]), flags = raw.b[5]
        let end = min(raw.count, 10 + raw.syncsafe(6))
        var body = raw.slice(10, end - 10)
        if flags & 0x80 != 0, major < 4 { body = unsynchronised(body) }
        let d = Bytes(body)
        var at = 0
        if flags & 0x40 != 0 { at = major == 4 ? d.syncsafe(0) : 4 + d.be(0, 4) }
        let idLen = major == 2 ? 3 : 4, head = major == 2 ? 6 : 10
        while at + head < d.count, d.b[at] != 0 {
            let id = d.ascii(at, idLen)
            let n = major == 2 ? d.be(at + 3, 3) : major == 4 ? d.syncsafe(at + 4) : d.be(at + 4, 4)
            guard n > 0, at + head + n <= d.count else { break }
            var frame = d.slice(at + head, n)
            if major == 4 {
                let ff = d.b[at + 9]
                if ff & 1 != 0 { frame = Array(frame.dropFirst(4)) }
                if ff & 2 != 0 { frame = unsynchronised(frame) }
            }
            at += head + n
            switch id {
            case "TIT2", "TT2": t.title = text(frame) ?? t.title
            case "TPE1", "TP1": t.artist = text(frame) ?? t.artist
            case "TALB", "TAL": t.album = text(frame) ?? t.album
            case "TPE2", "TP2": t.albumArtist = text(frame) ?? t.albumArtist
            case "TCON", "TCO": t.genre = text(frame).map(genre) ?? t.genre
            case "TKEY", "TKE": t.key = text(frame) ?? t.key
            case "TBPM", "TBP": t.bpm = text(frame).flatMap(Double.init).flatMap { $0 > 0 ? $0 : nil } ?? t.bpm
            case "TRCK", "TRK": t.trackNumber = text(frame).flatMap(leading) ?? t.trackNumber
            case "TPOS", "TPA": t.discNumber = text(frame).flatMap(leading) ?? t.discNumber
            case "TDRC", "TYER", "TYE": t.year = text(frame).flatMap(year) ?? t.year
            case "APIC", "PIC": picture(frame, short: major == 2, &t)
            default: break
            }
        }
    }

    private static func unsynchronised(_ b: [UInt8]) -> [UInt8] {
        var o: [UInt8] = []; o.reserveCapacity(b.count)
        var i = 0
        while i < b.count { o.append(b[i]); if b[i] == 0xff, i + 1 < b.count, b[i + 1] == 0 { i += 1 }; i += 1 }
        return o
    }

    private static func decode(_ b: [UInt8], _ enc: UInt8) -> String? {
        switch enc {
        case 0: String(data: Data(b), encoding: .isoLatin1)
        case 1: String(data: Data(b), encoding: b.starts(with: [0xff, 0xfe]) || b.starts(with: [0xfe, 0xff]) ? .utf16 : .utf16LittleEndian)
        case 2: String(data: Data(b), encoding: .utf16BigEndian)
        default: String(decoding: b, as: UTF8.self)
        }
    }

    private static func text(_ f: [UInt8]) -> String? {
        guard let e = f.first else { return nil }
        // Multiple values are NUL separated; show them the way people write them.
        let s = decode(Array(f.dropFirst()), e)?.split(separator: "\0").map { clean(String($0)) }.compactMap { $0 }.joined(separator: ", ")
        return s.flatMap(clean)
    }

    private static func clean(_ s: String) -> String? {
        let c = s.trimmingCharacters(in: .whitespacesAndNewlines.union(.controlCharacters).union(.init(charactersIn: "\u{feff}")))
        return c.isEmpty ? nil : c
    }

    private static func picture(_ f: [UInt8], short: Bool, _ t: inout Tags) {
        guard f.count > 8 else { return }
        var i = 1
        if short { i += 3 } else { while i < f.count, f[i] != 0 { i += 1 }; i += 1 }
        guard i < f.count else { return }
        let kind = f[i]; i += 1
        if f[0] == 1 || f[0] == 2 { while i + 1 < f.count, f[i] != 0 || f[i + 1] != 0 { i += 2 }; i += 2 } else { while i < f.count, f[i] != 0 { i += 1 }; i += 1 }
        // Front covers win over any other picture.
        if i < f.count, t.artwork == nil || kind == 3 { t.artwork = Data(f[i...]) }
    }

    private static func id3v1(_ f: File, _ t: inout Tags) {
        guard f.size > 128 else { return }
        let d = f.read(f.size - 128, 128)
        guard d.starts(with: "TAG") else { return }
        func s(_ at: Int, _ n: Int) -> String? { decode(Array(d.slice(at, n).prefix { $0 != 0 }), 0).flatMap(clean) }
        t.title = t.title ?? s(3, 30); t.artist = t.artist ?? s(33, 30); t.album = t.album ?? s(63, 30); t.year = t.year ?? s(93, 4).flatMap(year)
        if t.trackNumber == nil, d.b[125] == 0, d.b[126] != 0 { t.trackNumber = Int(d.b[126]) }
        if t.genre == nil, Int(d.b[127]) < genres.count { t.genre = genres[Int(d.b[127])] }
    }

    private static let genres = "Blues|Classic Rock|Country|Dance|Disco|Funk|Grunge|Hip-Hop|Jazz|Metal|New Age|Oldies|Other|Pop|R&B|Rap|Reggae|Rock|Techno|Industrial|Alternative|Ska|Death Metal|Pranks|Soundtrack|Euro-Techno|Ambient|Trip-Hop|Vocal|Jazz+Funk|Fusion|Trance|Classical|Instrumental|Acid|House|Game|Sound Clip|Gospel|Noise|Alternative Rock|Bass|Soul|Punk|Space|Meditative|Instrumental Pop|Instrumental Rock|Ethnic|Gothic|Darkwave|Techno-Industrial|Electronic|Pop-Folk|Eurodance|Dream|Southern Rock|Comedy|Cult|Gangsta|Top 40|Christian Rap|Pop/Funk|Jungle|Native American|Cabaret|New Wave|Psychedelic|Rave|Showtunes|Trailer|Lo-Fi|Tribal|Acid Punk|Acid Jazz|Polka|Retro|Musical|Rock & Roll|Hard Rock".split(separator: "|").map(String.init)

    /// Old files store genres as "(17)" or "17".
    private static func genre(_ s: String) -> String {
        let n = s.trimmingCharacters(in: .init(charactersIn: "()"))
        if let i = Int(n), genres.indices.contains(i) { return genres[i] }
        if s.hasPrefix("("), let c = s.firstIndex(of: ")"), s.index(after: c) < s.endIndex { return String(s[s.index(after: c)...]) }
        return s
    }
    private static func leading(_ s: String) -> Int? { Int(s.prefix { $0.isNumber }).flatMap { $0 > 0 ? $0 : nil } }
    private static func year(_ s: String) -> Int? {
        let digits = s.split { !$0.isNumber }.first { $0.count == 4 }
        return digits.flatMap { Int(String($0)) }
    }

    // MARK: FLAC

    private static func flac(_ f: File, _ start: UInt64, _ t: inout Tags) {
        var at = start + 4
        while true {
            let h = f.read(at, 4); guard h.count == 4 else { return }
            let kind = h.b[0] & 0x7f, n = h.be(1, 3); at += 4
            if kind == 0 { let d = f.read(at, 18); t.bitDepth = (d.be(12, 2) >> 4 & 0x1f) + 1 }
            if kind == 4 { comments(f.read(at, n), &t) }
            if kind == 6 {
                let d = f.read(at, n), mime = d.be(4, 4), desc = d.be(8 + mime, 4), o = 8 + mime + 4 + desc + 16
                if mime < n, desc < n, t.artwork == nil || d.be(0, 4) == 3 { let p = d.slice(o + 4, d.be(o, 4)); if !p.isEmpty { t.artwork = Data(p) } }
            }
            at += UInt64(n)
            if h.b[0] & 0x80 != 0 { return }
        }
    }

    private static func comments(_ d: Bytes, _ t: inout Tags) {
        var at = 4 + d.le(0, 4)
        let n = d.le(at, 4); at += 4
        for _ in 0..<min(n, 4_096) {
            let len = d.le(at, 4); at += 4
            guard len >= 0, at + len <= d.count else { return }
            let s = d.ascii(at, len); at += len
            guard let eq = s.firstIndex(of: "="), let v = clean(String(s[s.index(after: eq)...])) else { continue }
            func join(_ old: String?) -> String { old.map { "\($0), \(v)" } ?? v }
            switch s[..<eq].uppercased() {
            case "TITLE": t.title = v
            case "ARTIST": t.artist = join(t.artist)
            case "ALBUM": t.album = v
            case "ALBUMARTIST", "ALBUM ARTIST": t.albumArtist = v
            case "GENRE": t.genre = join(t.genre)
            case "TRACKNUMBER": t.trackNumber = leading(v)
            case "DISCNUMBER": t.discNumber = leading(v)
            case "DATE", "YEAR": t.year = t.year ?? year(v)
            case "BPM", "TEMPO": t.bpm = Double(v)
            case "INITIALKEY", "KEY": t.key = v
            default: break
            }
        }
    }

    // MARK: Chunked formats

    private static func riff(_ f: File, _ t: inout Tags) {
        chunks(f, from: 12, little: true) { id, at, n in
            switch id {
            case "fmt ":
                let d = f.read(at, 26); t.bitDepth = d.le(14, 2)
            case "id3 ", "ID3 ": id3(f.read(at, min(n, 64 << 20)), &t)
            case "LIST":
                let d = f.read(at, min(n, 1 << 20))
                guard d.ascii(0, 4) == "INFO" else { return }
                var i = 4
                while i + 8 <= d.count {
                    let id = d.ascii(i, 4), len = d.le(i + 4, 4), b = Array(d.slice(i + 8, len).prefix { $0 != 0 })
                    if let v = (String(validatingUTF8: b.map { CChar(bitPattern: $0) } + [0]) ?? decode(b, 0)).flatMap(clean) {
                        switch id {
                        case "INAM": t.title = t.title ?? v
                        case "IART": t.artist = t.artist ?? v
                        case "IPRD": t.album = t.album ?? v
                        case "IGNR": t.genre = t.genre ?? v
                        case "ICRD": t.year = t.year ?? year(v)
                        case "ITRK", "IPRT": t.trackNumber = t.trackNumber ?? leading(v)
                        default: break
                        }
                    }
                    i += 8 + len + len % 2
                }
            default: break
            }
        }
    }

    private static func aiff(_ f: File, _ t: inout Tags) {
        chunks(f, from: 12, little: false) { id, at, n in
            switch id {
            case "COMM": t.bitDepth = f.read(at, 8).be(6, 2)
            case "ID3 ", "id3 ": id3(f.read(at, min(n, 64 << 20)), &t)
            case "NAME": t.title = t.title ?? decode(f.read(at, min(n, 4_096)).b, 0).flatMap(clean)
            case "AUTH": t.artist = t.artist ?? decode(f.read(at, min(n, 4_096)).b, 0).flatMap(clean)
            default: break
            }
        }
    }

    private static func chunks(_ f: File, from: UInt64, little: Bool, _ visit: (String, UInt64, Int) -> Void) {
        var at = from, steps = 0
        while at + 8 <= f.size, steps < 1_000 {
            let h = f.read(at, 8), n = little ? h.le(4, 4) : h.be(4, 4)
            visit(h.ascii(0, 4), at + 8, n)
            at += 8 + UInt64(n) + UInt64(n % 2); steps += 1
        }
    }

    private static func caf(_ f: File, _ t: inout Tags) {
        let d = f.read(8, 12 + 32)
        guard d.ascii(0, 4) == "desc" else { return }
        let bits = d.be(12 + 28, 4); t.bitDepth = bits > 0 ? bits : nil
    }

    // MARK: MPEG-4

    private static func atoms(_ f: File, _ range: Range<UInt64>, _ visit: (String, Range<UInt64>) -> Void) {
        var at = range.lowerBound, steps = 0
        while at + 8 <= range.upperBound, steps < 4_096 {
            let h = f.read(at, 16)
            var n = UInt64(h.be(0, 4)), head: UInt64 = 8
            if n == 1 { n = UInt64(max(h.be(8, 8), 0)); head = 16 } else if n == 0 { n = range.upperBound - at }
            guard n >= head, n <= range.upperBound - at else { return }
            visit(String(data: Data(h.slice(4, 4)), encoding: .isoLatin1) ?? "", at + head..<at + n)
            at += n; steps += 1
        }
    }

    private static func find(_ f: File, _ range: Range<UInt64>, _ path: [String], skip: [String: UInt64] = ["meta": 4]) -> Range<UInt64>? {
        guard let first = path.first else { return range }
        var hit: Range<UInt64>?
        atoms(f, range) { id, r in if id == first, hit == nil { hit = find(f, min(r.lowerBound + (skip[id] ?? 0), r.upperBound)..<r.upperBound, Array(path.dropFirst()), skip: skip) } }
        return hit
    }

    private static func mp4(_ f: File, _ t: inout Tags) {
        guard let moov = find(f, 0..<f.size, ["moov"]) else { return }
        atoms(f, moov) { id, r in
            guard id == "trak", t.format == nil, let s = find(f, r, ["mdia", "minf", "stbl", "stsd"]) else { return }
            let d = f.read(s.lowerBound, 64)
            switch d.ascii(12, 4) {
            case "alac": t.format = .alac; t.bitDepth = d.be(12 + 4 + 18, 2)
            case "mp4a": t.format = .aac
            default: break
            }
        }
        guard let ilst = find(f, moov, ["udta", "meta", "ilst"]) else { return }
        atoms(f, ilst) { id, r in
            guard let data = find(f, r, ["data"]), data.count > 8 else { return }
            let d = Bytes(f.read(data.lowerBound, min(data.count, 64 << 20)).slice(8, .max))
            let s = clean(String(decoding: d.b.prefix(8_192), as: UTF8.self))
            switch id {
            case "©nam": t.title = s
            case "©ART": t.artist = s
            case "©alb": t.album = s
            case "aART": t.albumArtist = s
            case "©gen": t.genre = s
            case "gnre": let i = d.be(0, 2) - 1; if t.genre == nil, genres.indices.contains(i) { t.genre = genres[i] }
            case "©day": t.year = s.flatMap(year)
            case "trkn": let n = d.be(2, 2); t.trackNumber = n > 0 ? n : nil
            case "disk": let n = d.be(2, 2); t.discNumber = n > 0 ? n : nil
            case "tmpo": let n = d.be(0, 2); t.bpm = n > 0 ? Double(n) : nil
            case "covr": if t.artwork == nil { t.artwork = Data(d.b) }
            default: break
            }
        }
    }
}
