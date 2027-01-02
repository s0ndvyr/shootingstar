import Darwin
import StarThemes
import UIKit

/// Walks through the app by itself and measures how evenly the main thread keeps up, so "feels slow" becomes a number that two
/// builds can be compared by. It sees late frames caused by the app's own work. Work left to the graphics chip shows up only in Instruments.
@MainActor
final class Smoothness: NSObject {
    struct Phase: Codable { var name: String, seconds: Double, frames: Int, late: Double, worst: Double, main: Double, process: Double }
    struct Report: Codable { var device: String, system: String, hertz: Int, songs: Int, build: String, memory: [Int], phases: [Phase] }

    /// The figures in words, for a person to read and pass on.
    static func text(_ r: Report) -> String {
        let rows = r.phases.map { p in p.name.padding(toLength: max(32, p.name.count), withPad: " ", startingAt: 0) + String(format: "%4.0f frames/s   longest wait %4.0f ms   app's own work %3.0f%%", Double(p.frames) / max(p.seconds, 0.001), p.worst, p.main / max(p.seconds, 0.001) / 10) }
        return (["Shooting Star \(r.build), \(r.device), \(r.system)", "Screen: up to \(r.hertz) frames/s. Songs: \(r.songs). Low Power Mode: \(ProcessInfo.processInfo.isLowPowerModeEnabled ? "on" : "off"). Memory in MB: \(r.memory.map(String.init).joined(separator: ", "))", ""] + rows).joined(separator: "\n")
    }

    private(set) static var running = false
    private let app: AppModel
    private var link: CADisplayLink?
    private var times: [Double] = []
    private var step: ((Double) -> Void)?
    private var phases: [Phase] = [], memory: [Int] = []
    private var progress: ((Report) -> Void)?
    private init(_ a: AppModel) { app = a }

    /// `progress` gets what is known so far after every step, so a walk that is cut short still tells something.
    static func run(_ app: AppModel, worlds: [WorldID] = WorldID.allCases, progress: ((Report) -> Void)? = nil) async -> Report {
        running = true; defer { running = false }
        let s = Smoothness(app); s.progress = progress
        return await s.run(worlds)
    }

    /// One activity over and over, for a profiler to watch and to compare what each kind of drawing costs.
    static func repeating(_ what: String, _ app: AppModel) async {
        let s = Smoothness(app), l = CADisplayLink(target: s, selector: #selector(frame)); l.add(to: .main, forMode: .common); defer { l.invalidate() }
        if !Lab.off.contains("visits") { for p in Section.allCases.filter({ !Lab.off.contains($0.rawValue) }) + [.home] { app.go(p); try? await Task.sleep(for: .seconds(0.9)) } }
        StartupLog.note("repeat: \(what)")
        switch what {
        case "scroll": app.go(.library); app.open(.songs); try? await Task.sleep(for: .seconds(2)); for _ in 0..<3 { await s.scroll(what, 4) }
        case "pages": for _ in 0..<3 { for p in [Section.library, .studio, .record, .worlds, .home] { await s.measure(what, 0.8) { app.go(p) } } }
        case "player": for i in 0..<10 { await s.measure(what, 0.9) { app.withWorldAnimation { app.playerShown = i % 2 == 0 } } }
        default: for w in WorldID.allCases { await s.measure(what, 1) { app.enter(w) } }
        }
        let p = s.phases, n = Double(p.count), t = p.reduce(0) { $0 + $1.seconds }
        func middle(_ f: (Phase) -> Double) -> Double { p.map(f).sorted()[p.count / 2] }
        StartupLog.note(String(format: "lab %@ without [%@]: main %.0f ms, app %.0f ms a step, %.1f frames/s, longest %.0f ms", what, Lab.off.sorted().joined(separator: ","), middle { $0.main }, middle { $0.process }, Double(p.reduce(0) { $0 + $1.frames }) / t, middle { $0.worst }))
        _ = n
    }

    @objc private func frame(_ l: CADisplayLink) { times.append(l.timestamp); step?(l.timestamp) }

    private static func clock(_ c: clockid_t) -> Double { var t = timespec(); clock_gettime(c, &t); return Double(t.tv_sec) + Double(t.tv_nsec) / 1e9 }
    private static var footprint: Int { info { $0.phys_footprint } }
    private static var peak: Int { info { UInt64(max(0, $0.ledger_phys_footprint_peak)) } }
    private static func info(_ f: (task_vm_info_data_t) -> UInt64) -> Int {
        var i = task_vm_info_data_t(), n = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let r = withUnsafeMutablePointer(to: &i) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(n)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &n) } }
        return r == KERN_SUCCESS ? Int(f(i) >> 20) : 0
    }

    private func measure(_ name: String, _ seconds: Double, _ body: () -> Void = {}) async {
        times.removeAll(keepingCapacity: true)
        let w = CACurrentMediaTime(), m = Self.clock(CLOCK_THREAD_CPUTIME_ID), p = Self.clock(CLOCK_PROCESS_CPUTIME_ID)
        body()
        try? await Task.sleep(for: .seconds(seconds))
        let hz = Double(UIScreen.main.maximumFramesPerSecond)
        // On a slow machine a step may still be at work. It is given time, or its cost would be booked on the next one.
        for _ in 0..<40 where step == nil && (times.count < 4 || times.last! - times[times.count - 4] > 6 / hz || CACurrentMediaTime() - times.last! > 3 / hz) { try? await Task.sleep(for: .milliseconds(50)) }
        let span = CACurrentMediaTime() - w
        let gaps = zip(([w] + times), times + [CACurrentMediaTime()]).map { $1 - $0 }
        phases.append(Phase(name: name, seconds: span, frames: times.count, late: gaps.reduce(0) { $0 + max(0, $1 - 1.5 / hz) } * 1000, worst: (gaps.max() ?? 0) * 1000,
                            main: (Self.clock(CLOCK_THREAD_CPUTIME_ID) - m) * 1000, process: (Self.clock(CLOCK_PROCESS_CPUTIME_ID) - p) * 1000))
        progress?(report)
    }

    private func run(_ worlds: [WorldID]) async -> Report {
        let before = (app.settings.world, app.section, app.stacks, app.playerShown)
        let l = CADisplayLink(target: self, selector: #selector(frame)); let top = Float(UIScreen.main.maximumFramesPerSecond)
        l.preferredFrameRateRange = CAFrameRateRange(minimum: min(60, top), maximum: top, preferred: top); l.add(to: .main, forMode: .common); link = l
        defer { l.invalidate(); link = nil }
        app.playerShown = false; app.stacks = [:]; app.section = .home
        // Every page once, so they all exist as they do after a minute of use.
        for s in Section.allCases + [.home] { app.go(s); try? await Task.sleep(for: .seconds(0.9)) }
        memory.append(Self.footprint)
        for w in [before.0, .liminal] where worlds.contains(w) || w == before.0 {
            app.settings.world = w; try? await Task.sleep(for: .seconds(1.6))
            await pages(w.rawValue)
        }
        for round in 1...2 {
            for w in worlds {
                await measure("switch \(w.rawValue)", 1) { app.enter(w) }
                if round == 1 { await measure("idle \(w.rawValue)", 1) }
            }
            memory.append(Self.footprint)
        }
        memory.append(Self.peak)
        app.settings.world = before.0; app.stacks = before.2; app.section = before.1; app.playerShown = before.3
        return report
    }

    private var report: Report {
        var u = utsname(); uname(&u)
        let i = Bundle.main.infoDictionary
        return Report(device: withUnsafeBytes(of: u.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }, system: ProcessInfo.processInfo.operatingSystemVersionString, hertz: UIScreen.main.maximumFramesPerSecond,
                      songs: app.library.snapshot.songs.count, build: "\(i?["CFBundleShortVersionString"] ?? "?") (\(i?["CFBundleVersion"] ?? "?"))", memory: memory, phases: phases)
    }

    private func pages(_ w: String) async {
        for s in [Section.library, .studio, .record, .worlds, .home] { await measure("page \(s.rawValue) \(w)", 0.8) { app.go(s) } }
        app.go(.library); try? await Task.sleep(for: .seconds(0.9))
        await measure("open songs \(w)", 0.9) { app.open(.songs) }
        await scroll("scroll songs \(w)", 3)
        await measure("close songs \(w)", 0.8) { app.back() }
        app.go(.home); try? await Task.sleep(for: .seconds(0.9))
        await scroll("scroll home \(w)", 3)
        if app.player.current != nil {
            await measure("open player \(w)", 0.9) { app.withWorldAnimation { app.playerShown = true } }
            await measure("player \(w)", 1.5)
            await measure("close player \(w)", 0.9) { app.withWorldAnimation { app.playerShown = false } }
        }
    }

    /// Moves the tallest list on screen down and up at the speed of a brisk flick.
    private func scroll(_ name: String, _ seconds: Double) async {
        guard let v = list() else { return }
        let low = -v.adjustedContentInset.top, span = max(1, v.contentSize.height - v.bounds.height + v.adjustedContentInset.bottom - low)
        var t0: Double?
        step = { t in
            let d = (t - (t0 ?? t)) * 2200; if t0 == nil { t0 = t }
            let k = d.truncatingRemainder(dividingBy: 2 * span)
            v.contentOffset.y = low + (k < span ? k : 2 * span - k)
        }
        await measure(name, seconds)
        step = nil; v.setContentOffset(CGPoint(x: v.contentOffset.x, y: low), animated: false)
    }
    private func list() -> UIScrollView? {
        guard let w = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first else { return nil }
        var best: UIScrollView?
        func visit(_ v: UIView) {
            if v.alpha < 0.01 || v.isHidden || v.layer.opacity < 0.01 { return }
            if let s = v as? UIScrollView, s.bounds.height > 300, w.bounds.intersects(s.convert(s.bounds, to: w)), s.contentSize.height > (best?.contentSize.height ?? s.bounds.height) { best = s }
            v.subviews.forEach(visit)
        }
        visit(w); return best
    }
}
