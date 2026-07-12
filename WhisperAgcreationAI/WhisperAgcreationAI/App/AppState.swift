import Foundation
import Observation
import os

@Observable
final class AppState {
    enum Mode {
        case idle
        case recordingMeeting
        case dictating
        case processing
    }

    var mode: Mode = .idle
    var audioLevel: Double = 0
    var transcript: String = ""
    var errorMessage: String?
    var infoMessage: String?
    var languageCode: String = "auto"
    var isModelLoading = false
    var recordingStartedAt: Date?

    let modelManager: ModelManager
    private let engine: TranscriptionEngine
    private let mic: MicCaptureService
    private let logger = Logger(subsystem: "com.agcreation.whisperai", category: "AppState")

    private var captureTask: Task<Void, Never>?
    private var audioBuffer: [Float] = []
    private var isTranscribing = false
    private var isModelReadyForUse = false
    private var lastTranscribedCount = 0

    var isRecording: Bool {
        mode == .recordingMeeting || mode == .dictating
    }

    init(
        modelManager: ModelManager = ModelManager(),
        engine: TranscriptionEngine = TranscriptionEngine(),
        mic: MicCaptureService = MicCaptureService()
    ) {
        self.modelManager = modelManager
        self.engine = engine
        self.mic = mic
    }

    func toggleDictation() {
        if mode == .dictating {
            stopLiveTranscription()
        } else {
            startLiveTranscription()
        }
    }

    func startLiveTranscription() {
        guard mode == .idle else { return }
        guard case let .ready(modelFolder) = modelManager.state else {
            errorMessage = String(localized: "Baixe o modelo antes de transcrever.")
            return
        }
        errorMessage = nil
        infoMessage = nil
        transcript = ""
        audioBuffer = []
        lastTranscribedCount = 0
        isModelReadyForUse = false
        mode = .dictating

        captureTask = Task {
            do {
                guard await MicCaptureService.requestPermission() else {
                    throw MicCaptureService.CaptureError.permissionDenied
                }
                // Mic starts first so the meter reacts immediately; the model loads in parallel.
                let stream = try await mic.start()
                recordingStartedAt = Date()
                loadModelInBackground(from: modelFolder)
                for await chunk in stream {
                    audioBuffer.append(contentsOf: chunk.samples)
                    audioLevel = Double(chunk.level)
                    transcribeIfNeeded()
                }
            } catch {
                logger.error("Live transcription failed: \(error.localizedDescription)")
                errorMessage = error.localizedDescription
                await cleanupCapture()
            }
        }
    }

    func stopLiveTranscription() {
        guard mode == .dictating else { return }
        mode = .processing
        Task {
            await mic.stop()
            captureTask?.cancel()
            captureTask = nil
            audioLevel = 0
            recordingStartedAt = nil
            await finalTranscription()
            mode = .idle
        }
    }

    private func loadModelInBackground(from folder: URL) {
        guard !isModelLoading, !isModelReadyForUse else { return }
        isModelLoading = true
        Task {
            do {
                try await engine.loadModel(at: folder)
                isModelReadyForUse = true
            } catch {
                logger.error("Model load failed: \(error.localizedDescription)")
                errorMessage = error.localizedDescription
                if mode == .dictating {
                    stopLiveTranscription()
                }
            }
            isModelLoading = false
        }
    }

    // Re-transcribes the accumulated buffer every ~2 s of new audio (one pass in flight).
    private func transcribeIfNeeded() {
        let twoSeconds = Int(MicCaptureService.sampleRate) * 2
        guard isModelReadyForUse, !isTranscribing,
              audioBuffer.count - lastTranscribedCount >= twoSeconds else { return }
        isTranscribing = true
        lastTranscribedCount = audioBuffer.count
        let samples = audioBuffer
        Task {
            do {
                let text = try await engine.transcribe(samples, languageCode: whisperLanguage)
                if !text.isEmpty, mode == .dictating {
                    transcript = text
                }
            } catch {
                logger.error("Streaming pass failed: \(error.localizedDescription)")
            }
            isTranscribing = false
        }
    }

    private func finalTranscription() async {
        let samples = audioBuffer
        guard samples.count > Int(MicCaptureService.sampleRate) / 2 else {
            if transcript.isEmpty {
                infoMessage = String(localized: "Gravação curta demais — fale por pelo menos 1 segundo.")
            }
            return
        }
        // Waits for a pending model load instead of failing on a quick start/stop.
        for _ in 0..<120 where !isModelReadyForUse {
            try? await Task.sleep(for: .milliseconds(500))
        }
        do {
            let text = try await engine.transcribe(samples, languageCode: whisperLanguage)
            if !text.isEmpty {
                transcript = text
            }
        } catch {
            logger.error("Final transcription failed: \(error.localizedDescription)")
            errorMessage = error.localizedDescription
        }
    }

    private func cleanupCapture() async {
        await mic.stop()
        captureTask = nil
        mode = .idle
        audioLevel = 0
        recordingStartedAt = nil
    }

    private var whisperLanguage: String? {
        languageCode == "auto" ? nil : languageCode
    }
}
