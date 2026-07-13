import AVFAudio

/// A block of 16 kHz mono Float32 samples plus a normalized level, produced by
/// both microphone and system-audio capture.
nonisolated struct AudioChunk: Sendable {
    let samples: [Float]
    let level: Float
}

/// Converts arbitrary-rate PCM buffers to 16 kHz mono Float32 and measures the
/// RMS level. Runs on an audio callback thread; not shared across services.
nonisolated final class AudioDownsampler: @unchecked Sendable {
    static let targetSampleRate: Double = 16000

    private let targetFormat: AVAudioFormat
    private var converter: AVAudioConverter?
    private var sourceFormat: AVAudioFormat?

    init() {
        targetFormat = AVAudioFormat(
            commonFormat: .pcmFormatFloat32,
            sampleRate: Self.targetSampleRate,
            channels: 1,
            interleaved: false
        )!
    }

    func downsample(_ buffer: AVAudioPCMBuffer) -> AudioChunk? {
        if converter == nil || sourceFormat != buffer.format {
            converter = AVAudioConverter(from: buffer.format, to: targetFormat)
            sourceFormat = buffer.format
        }
        guard let converter else { return nil }

        let ratio = targetFormat.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 32
        guard let output = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: capacity) else { return nil }

        let feed = Feed(buffer)
        var conversionError: NSError?
        let status = converter.convert(to: output, error: &conversionError) { _, outStatus in
            if feed.consumed {
                outStatus.pointee = .noDataNow
                return nil
            }
            feed.consumed = true
            outStatus.pointee = .haveData
            return feed.buffer
        }

        guard status != .error, conversionError == nil,
              let channel = output.floatChannelData, output.frameLength > 0
        else { return nil }

        let samples = Array(UnsafeBufferPointer(start: channel[0], count: Int(output.frameLength)))
        return AudioChunk(samples: samples, level: Self.level(of: samples))
    }

    // Single-buffer feed for AVAudioConverter's @Sendable input block.
    private final class Feed: @unchecked Sendable {
        var consumed = false
        let buffer: AVAudioPCMBuffer
        init(_ buffer: AVAudioPCMBuffer) { self.buffer = buffer }
    }

    // RMS in dBFS mapped from [-50, 0] dB to [0, 1].
    static func level(of samples: [Float]) -> Float {
        guard !samples.isEmpty else { return 0 }
        let rms = sqrt(samples.reduce(0) { $0 + $1 * $1 } / Float(samples.count))
        let db = 20 * log10(max(rms, 1e-7))
        return min(max((db + 50) / 50, 0), 1)
    }
}
