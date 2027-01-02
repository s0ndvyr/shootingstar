import OSLog
import UIKit
import UniformTypeIdentifiers

/// The Files picker, asking for copies.
///
/// SwiftUI's own importer asks to open files in place. The system then checks this app's bundle identifier against the one it was signed
/// with, and if somebody signed it again under another one, the picker closes and nothing is called. Copies arrive inside the app's own
/// folder and need no such permission. Folders cannot be copied that way, so they still open in place. This class also notices a picker
/// that closes without an answer, so choosing something can never end in silence.
@MainActor
final class FilePicker: NSObject, UIDocumentPickerDelegate {
    enum Answer { case files([URL]), cancelled, silence }

    private static var open: FilePicker?
    /// The last one stays alive, so that an answer arriving after the picker has gone still counts.
    private static var last: FilePicker?
    private let controller: UIDocumentPickerViewController
    private let answer: (Answer) -> Void
    private var answered = false

    private init(_ types: [UTType], several: Bool, inPlace: Bool, _ f: @escaping (Answer) -> Void) {
        controller = UIDocumentPickerViewController(forOpeningContentTypes: types, asCopy: !inPlace)
        answer = f; super.init()
        controller.allowsMultipleSelection = several; controller.shouldShowFileExtensions = true; controller.delegate = self
    }

    static func choose(_ types: [UTType], several: Bool = false, inPlace: Bool = false, _ f: @escaping (Answer) -> Void) {
        guard open == nil else { return }
        let p = FilePicker(types, several: several, inPlace: inPlace, f); open = p; last = p
        Task { await p.run(); open = nil }
    }

    /// Returns once no picker is on screen, so that something else can be shown.
    static func closed() async { while open != nil { try? await Task.sleep(for: .milliseconds(50)) } }

    /// Whatever is in front, once it is able to present: a menu or sheet on its way out would make iOS drop the request.
    private static func host() async -> UIViewController? {
        var front: UIViewController?
        for _ in 0..<60 {
            let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            front = (scenes.compactMap(\.keyWindow).first ?? scenes.flatMap(\.windows).first { !$0.isHidden })?.rootViewController
            while let n = front?.presentedViewController, !n.isBeingDismissed { front = n }
            if let front, front.viewIfLoaded?.window != nil, front.presentedViewController == nil, !front.isBeingPresented { return front }
            try? await Task.sleep(for: .milliseconds(50))
        }
        return front
    }
    private var showing: Bool { controller.presentingViewController != nil || controller.viewIfLoaded?.window != nil }

    private func run() async {
        // iOS runs the picker as a program of its own, which can take seconds to start. Asking again too soon only disturbs it.
        for attempt in 1...3 where !showing && !answered {
            guard let h = await Self.host() else { continue }
            if attempt > 1 { StartupLog.note("files: picker asked for again, \(type(of: h)), busy \(h.presentedViewController != nil)") }
            h.present(controller, animated: true)
            for _ in 0..<100 where !showing { try? await Task.sleep(for: .milliseconds(50)) }
        }
        StartupLog.note("files: picker \(showing ? "opened" : "could not be opened")")
        let watch = Task { await refused() }
        while showing { try? await Task.sleep(for: .milliseconds(50)) }
        watch.cancel()
        if refusal { finish(.silence); return }
        // The answer normally comes before the picker has left the screen; give a slow one time.
        for _ in 0..<40 where !answered { try? await Task.sleep(for: .milliseconds(50)) }
        if !answered { finish(.silence) }
    }

    private var refusal = false
    /// When iOS will not let the app have what was chosen, the picker keeps a spinner turning for ever and calls nobody. The only trace is a
    /// line in this app's own log, so that is watched, and the picker closed.
    private func refused() async {
        let begin = Date.now
        while showing, !answered, !Task.isCancelled {
            try? await Task.sleep(for: .seconds(2))
            if await Self.handedOverNothing(since: begin), showing, !answered {
                StartupLog.note("files: iOS refused the hand-over"); refusal = true
                controller.dismiss(animated: true); return
            }
        }
    }
    nonisolated private static func handedOverNothing(since d: Date) async -> Bool {
        guard let s = try? OSLogStore(scope: .currentProcessIdentifier),
              let e = try? s.getEntries(at: s.position(date: d), matching: NSPredicate(format: "subsystem == 'com.apple.DocumentManager' AND composedMessage CONTAINS 'with an empty array of items'")) else { return false }
        return e.contains { $0.date >= d }
    }

    /// Every hand-over is passed on, also one that comes late or in several parts: a chosen song must never be dropped here.
    private func finish(_ a: Answer) {
        switch a {
        case .files(let u): answered = true; StartupLog.note("files: picker answered, \(u.count) chosen")
        case .cancelled: answered = true; StartupLog.note("files: picker cancelled")
        case .silence: StartupLog.note("files: picker closed WITHOUT an answer")
        }
        answer(a)
    }

    func documentPicker(_ c: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) { finish(urls.isEmpty ? .silence : .files(urls)) }
    func documentPickerWasCancelled(_ c: UIDocumentPickerViewController) { finish(.cancelled) }

    static let silence = "Files closed without handing anything over. Try again, or hold the song in Files, tap Share and choose Shooting Star."
    static let folderSilence = "Files would not hand over that folder. Try once more. If it happens again, which it can when an app was signed again, choose Import Music instead, open the folder there, tap one song, then Select All and Open."
}
