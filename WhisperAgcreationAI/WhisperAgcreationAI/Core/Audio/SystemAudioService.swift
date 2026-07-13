import AVFAudio
import ScreenCaptureKit
import os

/// Captures the Mac's system audio (all app output — Zoom/Meet/browser) via
/// ScreenCaptureKit, downsampled to 16 kHz mono. Mirrors `MicCaptureService`.
actor SystemAudioService {
    typealias Chunk = AudioChunk

    enum CaptureError: LocalizedError {
        case permissionDenied
        case noDisplay

        var errorDescription: String? {
            switch self {
            case .permissionDenied:
                String(localized: "Permissão de Gravação de Tela e Áudio negada. Habilite em Ajustes do Sistema → Privacidade e Segurança → Gravação de Tela e Áudio do Sistema e reabra o app.")
            case .noDisplay:
                String(localized: "Nenhuma tela disponível para capturar o áudio do sistema.")
            }
        }
    }

    private var stream: SCStream?
    private var output: StreamOutput?
    private let logger = Logger(subsystem: "com.agcreation.whisperai", category: "SystemAudioService")

    /// Triggers the "Screen & System Audio Recording" TCC prompt on first use;
    /// false means not (yet) granted — macOS requires an app relaunch after granting.
    static func requestPermission() async -> Bool {
        if CGPreflightScreenCaptureAccess() {
            return true
        }
        return CGRequestScreenCaptureAccess()
    }

    func start() async throws -> AsyncStream<AudioChunk> {
        await stop()

        let content: SCShareableContent
        do {
            content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
        } catch {
            logger.error("SCShareableContent failed: \(error.localizedDescription)")
            throw CaptureError.permissionDenied
        }
        guard let display = content.displays.first else { throw CaptureError.noDisplay }

        let ownApp = content.applications.first { $0.bundleIdentifier == Bundle.main.bundleIdentifier }
        let filter = SCContentFilter(
            display: display,
            excludingApplications: ownApp.map { [$0] } ?? [],
            exceptingWindows: []
        )

        let config = SCStreamConfiguration()
        config.capturesAudio = true
        config.excludesCurrentProcessAudio = true
        config.sampleRate = 48000
        config.channelCount = 1
        // SCStream requires a video config even for audio-only capture; keep it tiny.
        config.width = 2
        config.height = 2
        config.minimumFrameInterval = CMTime(value: 1, timescale: 1)
        config.queueDepth = 6

        let (stream, continuation) = AsyncStream.makeStream(of: AudioChunk.self)
        let output = StreamOutput(continuation: continuation)
        let scStream = SCStream(filter: filter, configuration: config, delegate: output)
        do {
            try scStream.addStreamOutput(output, type: .audio, sampleHandlerQueue: DispatchQueue(label: "com.agcreation.whisperai.sysaudio"))
            try await scStream.startCapture()
        } catch {
            logger.error("System audio capture failed to start: \(error.localizedDescription)")
            continuation.finish()
            throw error
        }
        self.stream = scStream
        self.output = output
        logger.info("System audio capture started")
        return stream
    }

    func stop() async {
        guard let stream else { return }
        try? await stream.stopCapture()
        output?.finish()
        self.stream = nil
        self.output = nil
        logger.info("System audio capture stopped")
    }
}

// Receives CMSampleBuffers on a capture queue and forwards 16 kHz chunks.
private nonisolated final class StreamOutput: NSObject, SCStreamOutput, SCStreamDelegate, @unchecked Sendable {
    private let continuation: AsyncStream<AudioChunk>.Continuation
    private let downsampler = AudioDownsampler()
    private let logger = Logger(subsystem: "com.agcreation.whisperai", category: "SystemAudioService")

    init(continuation: AsyncStream<AudioChunk>.Continuation) {
        self.continuation = continuation
    }

    func finish() {
        continuation.finish()
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .audio, sampleBuffer.isValid,
              let pcm = Self.pcmBuffer(from: sampleBuffer),
              let chunk = downsampler.downsample(pcm)
        else { return }
        continuation.yield(chunk)
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        logger.error("System audio stream stopped: \(error.localizedDescription)")
        continuation.finish()
    }

    private static func pcmBuffer(from sampleBuffer: CMSampleBuffer) -> AVAudioPCMBuffer? {
        guard let formatDesc = CMSampleBufferGetFormatDescription(sampleBuffer),
              var asbd = CMAudioFormatDescriptionGetStreamBasicDescription(formatDesc)?.pointee,
              let format = AVAudioFormat(streamDescription: &asbd)
        else { return nil }

        let frameCount = AVAudioFrameCount(CMSampleBufferGetNumSamples(sampleBuffer))
        guard frameCount > 0, let pcm = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount) else { return nil }
        pcm.frameLength = frameCount

        let status = CMSampleBufferCopyPCMDataIntoAudioBufferList(
            sampleBuffer,
            at: 0,
            frameCount: Int32(frameCount),
            into: pcm.mutableAudioBufferList
        )
        return status == noErr ? pcm : nil
    }
}
