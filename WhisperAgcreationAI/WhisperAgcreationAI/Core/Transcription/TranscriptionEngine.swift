import Foundation
import WhisperKit
import os

actor TranscriptionEngine {
    enum EngineError: LocalizedError, Equatable {
        case modelNotLoaded

        var errorDescription: String? {
            switch self {
            case .modelNotLoaded:
                String(localized: "O modelo ainda não foi carregado.")
            }
        }
    }

    private var whisperKit: WhisperKit?
    private let logger = Logger(subsystem: "com.agcreation.whisperai", category: "TranscriptionEngine")

    var isLoaded: Bool { whisperKit != nil }

    func loadModel(at folder: URL) async throws {
        guard whisperKit == nil else { return }
        logger.info("Loading model from \(folder.path)")
        let config = WhisperKitConfig(
            modelFolder: folder.path,
            verbose: false,
            logLevel: .error,
            load: true,
            download: false
        )
        whisperKit = try await WhisperKit(config)
        logger.info("Model loaded")
    }

    func unloadModel() async {
        await whisperKit?.unloadModels()
        whisperKit = nil
        logger.info("Model unloaded")
    }

    /// Transcribes 16 kHz mono Float32 samples. `languageCode` nil = auto-detect.
    func transcribe(_ samples: [Float], languageCode: String?) async throws -> String {
        let results = try await run(samples, languageCode: languageCode)
        return results.map(\.text)
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    struct Segment: Sendable, Equatable {
        let start: TimeInterval
        let text: String
    }

    /// Like `transcribe`, but keeps per-segment start times for timestamped notes.
    func transcribeWithSegments(_ samples: [Float], languageCode: String?) async throws -> [Segment] {
        let results = try await run(samples, languageCode: languageCode)
        return results.flatMap(\.segments).compactMap { segment in
            let text = Self.stripSpecialTokens(segment.text)
            guard !text.isEmpty else { return nil }
            return Segment(start: TimeInterval(segment.start), text: text)
        }
    }

    private func run(_ samples: [Float], languageCode: String?) async throws -> [TranscriptionResult] {
        guard let whisperKit else { throw EngineError.modelNotLoaded }
        guard samples.count >= WhisperKit.sampleRate else { return [] }

        var options = DecodingOptions()
        options.task = .transcribe
        options.language = languageCode
        options.temperature = 0
        options.chunkingStrategy = .vad

        return try await whisperKit.transcribe(audioArray: samples, decodeOptions: options)
    }

    // Segment text may carry markers like <|0.00|> or <|pt|>.
    private static func stripSpecialTokens(_ text: String) -> String {
        text.replacing(/<\|[^|]*\|>/, with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
