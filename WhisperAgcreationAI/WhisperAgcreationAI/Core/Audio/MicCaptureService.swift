import AVFAudio
import os

actor MicCaptureService {
    typealias Chunk = AudioChunk

    enum CaptureError: LocalizedError {
        case permissionDenied

        var errorDescription: String? {
            switch self {
            case .permissionDenied:
                String(localized: "Permissão de microfone negada. Habilite em Ajustes do Sistema → Privacidade → Microfone.")
            }
        }
    }

    static let sampleRate: Double = 16000

    private let engine = AVAudioEngine()
    private var continuation: AsyncStream<AudioChunk>.Continuation?
    private let logger = Logger(subsystem: "com.agcreation.whisperai", category: "MicCaptureService")

    static func requestPermission() async -> Bool {
        await AVAudioApplication.requestRecordPermission()
    }

    func start() throws -> AsyncStream<AudioChunk> {
        stop()

        let input = engine.inputNode
        let inputFormat = input.outputFormat(forBus: 0)

        let (stream, continuation) = AsyncStream.makeStream(of: AudioChunk.self)
        self.continuation = continuation
        let downsampler = AudioDownsampler()

        input.installTap(onBus: 0, bufferSize: 4096, format: inputFormat) { buffer, _ in
            if let chunk = downsampler.downsample(buffer) {
                continuation.yield(chunk)
            }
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
