import Darwin
import os
import StarGuard
import UIKit

/// A trace of the last launches, so a launch that fails on a phone can be explained without a computer.
///
/// Each step is written before it begins, straight to a file, so the last line names the step that failed. The file is in the
/// app's folder in Files. It holds no song names and nothing personal, and it never leaves the phone by itself.
enum StartupLog {
    enum Step: String {
        case fonts, folders, artwork, library, sound, recorder, stems, settings
        case screen = "first screen", shown = "first screen shown", songs = "reading the library", recovery, profile = "sound settings", session = "last session", running
    }

    static let url = URL.documentsDirectory.appending(path: "Startup Log.txt")
    nonisolated(unsafe) private static var file: Int32 = -1
    private static let began = ContinuousClock.now
    private static let logger = Logger(subsystem: "app.shootingstar.music", category: "startup")
    private static let separator = "=== "

    /// Called once, before anything else.
    static func begin() {
        _ = began
        let old = ((try? String(contentsOf: url, encoding: .utf8)) ?? "").components(separatedBy: "\n" + separator).suffix(9).joined(separator: "\n" + separator)
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? old.write(to: url, atomically: true, encoding: .utf8)
        file = open(url.path, O_WRONLY | O_APPEND | O_CREAT, 0o644)
        var u = utsname(); uname(&u)
        let model = withUnsafeBytes(of: u.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }, i = Bundle.main.infoDictionary
        #if DEBUG
        let kind = "debug"
        #else
        let kind = "release"
        #endif
        write("\n\(separator)\(Date().formatted(.iso8601)) Shooting Star \(i?["CFBundleShortVersionString"] ?? "?") (\(i?["CFBundleVersion"] ?? "?")) \(kind), \(model), \(ProcessInfo.processInfo.operatingSystemVersionString), main stack \(stack.size >> 10) KB")
        StarTraceCrashes(file)
        NSSetUncaughtExceptionHandler { StartupLog.note("EXCEPTION \($0.name.rawValue): \($0.reason ?? "")") }
    }

    static func enter(_ s: Step) { note(s.rawValue) }

    static func note(_ s: String) {
        let t = (ContinuousClock.now - began) / .seconds(1)
        write(String(format: "  %7.3f  ", t) + s)
        logger.notice("\(s, privacy: .public)")
    }

    private static func write(_ s: String) {
        guard file >= 0 else { return }
        let d = Array((s + "\n").utf8); _ = d.withUnsafeBytes { Darwin.write(file, $0.baseAddress, $0.count) }
    }

    /// Notes how deep the main thread's stack has been, each time that grows, for the first minutes of a launch.
    /// An iPhone gives it 1 MB where a simulator gives 8, so this is the number that tells them apart.
    @MainActor static func watch() async {
        var deepest = 0
        for _ in 0..<150 {
            let s = stack
            if s.peak > deepest { deepest = s.peak; note("main stack peak \(s.peak >> 10) of \(s.size >> 10) KB") }
            try? await Task.sleep(for: .seconds(2))
            if Task.isCancelled { return }
        }
    }

    /// Main thread only. Memory the stack has reached stays resident, so the lowest resident page marks the deepest point.
    static var stack: (size: Int, peak: Int) {
        let me = pthread_self(), top = UInt(bitPattern: pthread_get_stackaddr_np(me)), size = UInt(pthread_get_stacksize_np(me)), page = UInt(getpagesize())
        var a = (top - size + page - 1) / page * page
        while a < top {
            var seen: CChar = 0
            if mincore(UnsafeMutableRawPointer(bitPattern: a), Int(page), &seen) == 0, seen & CChar(MINCORE_INCORE) != 0 { break }
            a += page
        }
        return (Int(size), Int(top - a))
    }
}
