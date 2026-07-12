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
        guard let whisperKit else { throw EngineError.modelNotLoaded }
        guard samples.count >= WhisperKit.sampleRate else { return "" }

        var options = DecodingOptions()
        options.task = .transcribe
        options.language = languageCode
        options.temperature = 0
        options.chunkingStrategy = .vad

        let results = try await whisperKit.transcribe(audioArray: samples, decodeOptions: options)
        return results.map(\.text)
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
