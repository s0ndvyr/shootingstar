import AVFoundation
import Observation
import StarLibrary

/// Microphone recording. Every take is journaled before the first sample, so a crash loses nothing.
@MainActor @Observable
final class Recorder: NSObject, AVAudioRecorderDelegate {
    enum Phase: Equatable { case idle, recording, paused, saving }
    private(set) var phase = Phase.idle
    private(set) var elapsed = 0.0
    private(set) var level: Float = 0
    private(set) var peak: Float = 0
    /// Recent loudness, newest last, for the live waveform.
    private(set) var history: [Float] = []
    private(set) var denied = false
    var problem: String?
    var name = ""
    var folder: UUID?

    @ObservationIgnored private var recorder: AVAudioRecorder?
    @ObservationIgnored private var journal: RecordingSession?
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private let library: Library
    @ObservationIgnored private let session: AudioSession

    init(library: Library, session: AudioSession) { self.library = library; self.session = session }

    static func defaultName(_ d: Date = Date()) -> String { "Recording " + d.formatted(.dateTime.month(.abbreviated).day().hour().minute()) }
    nonisolated static func settings(rate: Double, channels: Int) -> [String: Any] {
        [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: rate, AVNumberOfChannelsKey: channels, AVLinearPCMBitDepthKey: 24, AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false]
    }

    func start() async {
        guard phase == .idle else { return }
        guard await AVAudioApplication.requestRecordPermission() else { denied = true; return }
        denied = false
        do {
            guard Paths.freeSpace == 0 || Paths.freeSpace > 100_000_000 else { throw Problem("There isn’t enough free space to record.") }
            try session.useRecording()
            let n = name.trimmingCharacters(in: .whitespaces)
            let j = RecordingSession(fileName: UUID().uuidString + ".caf", name: n.isEmpty ? Self.defaultName() : n, folderID: folder)
            try await library.store.begin(j)
            let s = AVAudioSession.sharedInstance()
            let r = try AVAudioRecorder(url: library.paths.recordings.appending(path: j.fileName), settings: Self.settings(rate: s.sampleRate > 0 ? s.sampleRate : 48_000, channels: max(1, min(2, s.inputNumberOfChannels))))
            r.isMeteringEnabled = true; r.delegate = self
            guard r.record() else { try? await library.store.endRecording(j.id); throw Problem("The microphone could not be started.") }
            recorder = r; journal = j; phase = .recording; elapsed = 0; history = []; peak = 0
            timer = .scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.meter() } }
        } catch { problem = error.localizedDescription; try? session.usePlayback() }
    }

    private func meter() {
        guard let r = recorder else { return }
        if phase == .recording, !r.isRecording { phase = .paused }
        guard phase == .recording else { level = 0; return }
        r.updateMeters()
        func lin(_ dB: Float) -> Float { max(0, min(1, (dB + 54) / 54)) }
        level = lin(r.averagePower(forChannel: 0)); peak = max(peak * 0.985, lin(r.peakPower(forChannel: 0)))
        elapsed = r.currentTime
        history.append(level); if history.count > 600 { history.removeFirst(history.count - 600) }
    }

    func pause() { guard phase == .recording else { return }; recorder?.pause(); phase = .paused; level = 0 }
    func resume() {
        guard phase == .paused, let r = recorder else { return }
        do { try session.useRecording(); guard r.record() else { throw Problem("Recording could not continue.") }; phase = .recording } catch { problem = error.localizedDescription }
    }

    /// Calls and alarms pause a take; they never end it.
    func interrupted() { pause() }

    func finish() async -> UUID? {
        guard let r = recorder, let j = journal else { return nil }
        phase = .saving; timer?.invalidate(); timer = nil
        r.stop(); recorder = nil
        defer { phase = .idle; journal = nil; name = ""; elapsed = 0; history = []; level = 0 }
        try? session.usePlayback()
        do {
            let n = name.trimmingCharacters(in: .whitespaces)
            let id = try await Importer.adopt(recording: library.paths.recordings.appending(path: j.fileName), name: n.isEmpty ? j.name : n, folder: folder, at: j.startedAt, paths: library.paths, store: library.store)
            try await library.store.endRecording(j.id)
            await library.refresh()
            return id
        } catch { problem = "The recording was kept but could not be added: \(error.localizedDescription)"; return nil }
    }

    func discard() async {
        timer?.invalidate(); timer = nil
        recorder?.stop(); recorder?.deleteRecording(); recorder = nil
        if let j = journal { try? await library.store.endRecording(j.id) }
        journal = nil; phase = .idle; elapsed = 0; history = []; level = 0
        try? session.usePlayback()
    }

    nonisolated func audioRecorderEncodeErrorDidOccur(_ recorder: AVAudioRecorder, error: Error?) {
        Task { @MainActor in self.problem = error?.localizedDescription ?? "Recording stopped unexpectedly."; self.pause() }
    }
}
