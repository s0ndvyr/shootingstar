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
    private let controller: UIDocumentPickerViewController
    private var answer: ((Answer) -> Void)?

    private init(_ types: [UTType], several: Bool, inPlace: Bool, _ f: @escaping (Answer) -> Void) {
        controller = UIDocumentPickerViewController(forOpeningContentTypes: types, asCopy: !inPlace)
        answer = f; super.init()
        controller.allowsMultipleSelection = several; controller.shouldShowFileExtensions = true; controller.delegate = self
    }

    static func choose(_ types: [UTType], several: Bool = false, inPlace: Bool = false, _ f: @escaping (Answer) -> Void) {
        guard open == nil else { return }
        let p = FilePicker(types, several: several, inPlace: inPlace, f); open = p
        Task { await p.run(); open = nil }
    }

    /// Returns once no picker is on screen, so that something else can be shown.
    static func closed() async { while open != nil { try? await Task.sleep(for: .milliseconds(50)) } }

    private static var top: UIViewController? {
        var v = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first?.rootViewController
        while let n = v?.presentedViewController, !n.isBeingDismissed { v = n }
        return v
    }
    private var showing: Bool { controller.presentingViewController != nil || controller.viewIfLoaded?.window != nil }

    private func run() async {
        // A menu that is still closing can swallow the first attempt.
        for _ in 0..<5 where !showing { Self.top?.present(controller, animated: true); try? await Task.sleep(for: .milliseconds(400)) }
        StartupLog.note("files: picker \(showing ? "opened" : "could not be opened")")
        while showing { try? await Task.sleep(for: .milliseconds(50)) }
        // The answer normally comes before the picker has left the screen; give a slow one time.
        for _ in 0..<40 where answer != nil { try? await Task.sleep(for: .milliseconds(50)) }
        finish(.silence)
    }

    private func finish(_ a: Answer) {
        guard let f = answer else { return }
        answer = nil
        switch a { case .files(let u): StartupLog.note("files: picker answered, \(u.count) chosen"); case .cancelled: StartupLog.note("files: picker cancelled"); case .silence: StartupLog.note("files: picker closed WITHOUT an answer") }
        f(a)
    }

    func documentPicker(_ c: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) { finish(urls.isEmpty ? .silence : .files(urls)) }
    func documentPickerWasCancelled(_ c: UIDocumentPickerViewController) { finish(.cancelled) }

    static let silence = "Files closed without handing anything over. Try again, or hold the song in Files, tap Share and choose Shooting Star."
    static let folderSilence = "Files would not hand over that folder, which can happen when an app was signed again. Choose Import Music instead, open the folder there, tap one song, then Select All and Open."
}
