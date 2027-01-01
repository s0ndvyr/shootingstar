import Foundation

/// Maps the audio player's ever-increasing clock to a position in the source file.
///
/// Everything handed to the player is recorded as a segment, so seeks, loops and edits stay
/// sample-accurate no matter what playback rate is applied further down the graph.
public struct PlaybackTimeline: Equatable, Sendable {
    public struct Segment: Equatable, Sendable {
        public var clock: Int64
        public var source: Int64
        public var length: Int64
    }

    public private(set) var segments: [Segment] = []
    public private(set) var end: Int64 = 0

    public init() {}

    public mutating func append(source: Int64, length: Int64) {
        guard length > 0 else { return }
        segments.append(.init(clock: end, source: source, length: length))
        end += length
    }

    public func position(atClock c: Int64) -> Int64 {
        guard let first = segments.first else { return 0 }
        if c <= first.clock { return first.source }
        var lo = 0, hi = segments.count - 1
        while lo < hi { let m = (lo + hi + 1) / 2; if segments[m].clock <= c { lo = m } else { hi = m - 1 } }
        let s = segments[lo]
        return s.source + min(c - s.clock, s.length)
    }

    public func remaining(atClock c: Int64) -> Int64 { max(0, end - c) }

    /// What to schedule to start at `from` and repeat `loop`, covering at least `horizon` frames.
    /// Starting beyond the loop's end plays straight through to the end of the file.
    public static func plan(from: Int64, loop: Range<Int64>?, total: Int64, horizon: Int64) -> [(source: Int64, length: Int64)] {
        let from = min(max(from, 0), total)
        guard let loop, loop.count >= 64, loop.upperBound <= total, from < loop.upperBound else {
            return from < total ? [(from, total - from)] : []
        }
        var out = [(source: from, length: loop.upperBound - from)]
        var covered = out[0].length
        while covered < horizon || out.count < 3 {
            out.append((loop.lowerBound, Int64(loop.count))); covered += Int64(loop.count)
        }
        return out
    }
}
