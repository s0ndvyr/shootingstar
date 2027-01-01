import AVFoundation

/// The app's claim on the device's audio hardware.
@MainActor
final class AudioSession {
    enum Event { case interrupted, resumable, outputLost, servicesReset, routeChanged }
    var onEvent: ((Event) -> Void)?
    private var tokens: [NSObjectProtocol] = []
    private let session = AVAudioSession.sharedInstance()

    init() {
        let c = NotificationCenter.default
        tokens.append(c.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] n in
            let type = (n.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt).flatMap(AVAudioSession.InterruptionType.init)
            let options = AVAudioSession.InterruptionOptions(rawValue: n.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0)
            MainActor.assumeIsolated {
                if type == .began { self?.onEvent?(.interrupted) } else if options.contains(.shouldResume) { self?.onEvent?(.resumable) }
            }
        })
        tokens.append(c.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] n in
            let why = (n.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt).flatMap(AVAudioSession.RouteChangeReason.init)
            MainActor.assumeIsolated { self?.onEvent?(why == .oldDeviceUnavailable ? .outputLost : .routeChanged) }
        })
        tokens.append(c.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.onEvent?(.servicesReset) }
        })
    }

    func usePlayback() throws {
        if session.category != .playback { try session.setCategory(.playback, mode: .default, policy: .longFormAudio) }
        try session.setActive(true)
    }

    func useRecording() throws {
        try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetoothA2DP])
        try session.setActive(true)
    }

    func release() { try? session.setActive(false, options: .notifyOthersOnDeactivation) }

    var outputName: String { session.currentRoute.outputs.first?.portName ?? "iPhone" }
    var inputs: [AVAudioSessionPortDescription] { session.availableInputs ?? [] }
    var input: AVAudioSessionPortDescription? { session.preferredInput ?? session.currentRoute.inputs.first }
    func select(_ i: AVAudioSessionPortDescription) { try? session.setPreferredInput(i) }
}
