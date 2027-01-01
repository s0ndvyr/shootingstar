import AVFoundation

/// Streams a file as float stereo or mono at any sample rate, without loading it whole.
final class AudioReader {
    let format: AVAudioFormat
    let frames: Int
    private let file: AVAudioFile, converter: AVAudioConverter?, input: AVAudioPCMBuffer
    private var ended = false

    init(_ url: URL, sampleRate: Double? = nil, channels: AVAudioChannelCount? = nil) throws {
        file = try PlaybackEngine.open(url)
        let f = file.processingFormat
        format = AVAudioFormat(standardFormatWithSampleRate: sampleRate ?? f.sampleRate, channels: channels ?? f.channelCount)!
        converter = format == f ? nil : AVAudioConverter(from: f, to: format)
        if format != f, converter == nil { throw Problem("This audio format can’t be converted.") }
        converter?.sampleRateConverterQuality = AVAudioQuality.max.rawValue
        input = AVAudioPCMBuffer(pcmFormat: f, frameCapacity: 32_768)!
        frames = Int((Double(file.length) * format.sampleRate / f.sampleRate).rounded())
    }

    /// The next block, or nil at the end.
    func next(_ capacity: AVAudioFrameCount = 32_768) throws -> AVAudioPCMBuffer? {
        guard !ended else { return nil }
        guard let converter else {
            guard file.framePosition < file.length else { ended = true; return nil }
            let b = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity)!
            try file.read(into: b, frameCount: capacity)
            if b.frameLength == 0 { ended = true; return nil }
            return b
        }
        let b = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity)!
        var failure: Error?, nsError: NSError?
        let status = converter.convert(to: b, error: &nsError) { [file, input] _, state in
            if file.framePosition >= file.length { state.pointee = .endOfStream; return nil }
            do { try file.read(into: input) } catch { failure = error; state.pointee = .endOfStream; return nil }
            state.pointee = input.frameLength > 0 ? .haveData : .endOfStream
            return input.frameLength > 0 ? input : nil
        }
        if let e = failure ?? nsError { throw e }
        if status == .endOfStream || status == .error { ended = true }
        return b.frameLength > 0 ? b : nil
    }
}
