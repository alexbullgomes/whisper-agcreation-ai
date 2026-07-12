import AVFAudio
import os

actor MicCaptureService {
    struct Chunk: Sendable {
        let samples: [Float]
        let level: Float
    }

    enum CaptureError: LocalizedError {
        case permissionDenied
        case formatUnavailable

        var errorDescription: String? {
            switch self {
            case .permissionDenied:
                String(localized: "Permissão de microfone negada. Habilite em Ajustes do Sistema → Privacidade → Microfone.")
            case .formatUnavailable:
                String(localized: "Não foi possível configurar o formato de áudio do microfone.")
            }
        }
    }

    static let sampleRate: Double = 16000

    private let engine = AVAudioEngine()
    private var continuation: AsyncStream<Chunk>.Continuation?
    private let logger = Logger(subsystem: "com.agcreation.whisperai", category: "MicCaptureService")

    static func requestPermission() async -> Bool {
        await AVAudioApplication.requestRecordPermission()
    }

    func start() throws -> AsyncStream<Chunk> {
        stop()

        let input = engine.inputNode
        let inputFormat = input.outputFormat(forBus: 0)
        guard
            let targetFormat = AVAudioFormat(
                commonFormat: .pcmFormatFloat32,
                sampleRate: Self.sampleRate,
                channels: 1,
                interleaved: false
            ),
            let converter = AVAudioConverter(from: inputFormat, to: targetFormat)
        else {
            throw CaptureError.formatUnavailable
        }

        let (stream, continuation) = AsyncStream.makeStream(of: Chunk.self)
        self.continuation = continuation
        let processor = TapProcessor(converter: converter, targetFormat: targetFormat, continuation: continuation)

        input.installTap(onBus: 0, bufferSize: 4096, format: inputFormat) { buffer, _ in
            processor.process(buffer)
        }
        engine.prepare()
        do {
            try engine.start()
        } catch {
            input.removeTap(onBus: 0)
            self.continuation = nil
            logger.error("Audio engine failed to start: \(error.localizedDescription)")
            throw error
        }
        logger.info("Mic capture started (\(inputFormat.sampleRate) Hz → \(Self.sampleRate) Hz)")
        return stream
    }

    func stop() {
        guard continuation != nil else { return }
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        continuation?.finish()
        continuation = nil
        logger.info("Mic capture stopped")
    }
}

// Runs only on the audio render thread after init; converter is not shared elsewhere.
private nonisolated final class TapProcessor: @unchecked Sendable {
    private let converter: AVAudioConverter
    private let targetFormat: AVAudioFormat
    private let continuation: AsyncStream<MicCaptureService.Chunk>.Continuation

    init(converter: AVAudioConverter, targetFormat: AVAudioFormat, continuation: AsyncStream<MicCaptureService.Chunk>.Continuation) {
        self.converter = converter
        self.targetFormat = targetFormat
        self.continuation = continuation
    }

    // Single-buffer feed for AVAudioConverter's @Sendable input block.
    private final class Feed: @unchecked Sendable {
        var consumed = false
        let buffer: AVAudioPCMBuffer
        init(_ buffer: AVAudioPCMBuffer) { self.buffer = buffer }
    }

    func process(_ buffer: AVAudioPCMBuffer) {
        let ratio = targetFormat.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 32
        guard let output = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: capacity) else { return }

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
        else { return }

        let samples = Array(UnsafeBufferPointer(start: channel[0], count: Int(output.frameLength)))
        continuation.yield(MicCaptureService.Chunk(samples: samples, level: Self.normalizedLevel(of: samples)))
    }

    // RMS in dBFS mapped from [-50, 0] dB to [0, 1].
    private static func normalizedLevel(of samples: [Float]) -> Float {
        let rms = sqrt(samples.reduce(0) { $0 + $1 * $1 } / Float(samples.count))
        let db = 20 * log10(max(rms, 1e-7))
        return min(max((db + 50) / 50, 0), 1)
    }
}
