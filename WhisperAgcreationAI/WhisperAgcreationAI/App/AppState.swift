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
    var meetingElapsed: Duration = .zero
    var transcript: String = ""
    var errorMessage: String?
    var languageCode: String = "auto"

    let modelManager: ModelManager
    private let engine: TranscriptionEngine
    private let mic: MicCaptureService
    private let logger = Logger(subsystem: "com.agcreation.whisperai", category: "AppState")

    private var captureTask: Task<Void, Never>?
    private var audioBuffer: [Float] = []
    private var isTranscribing = false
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
        transcript = ""
        audioBuffer = []
        lastTranscribedCount = 0
        mode = .dictating

        captureTask = Task {
            do {
                guard await MicCaptureService.requestPermission() else {
                    throw MicCaptureService.CaptureError.permissionDenied
                }
                try await engine.loadModel(at: modelFolder)
                let stream = try await mic.start()
                for await chunk in stream {
                    audioBuffer.append(contentsOf: chunk.samples)
                    audioLevel = Double(chunk.level)
                    transcribeIfNeeded()
                }
            } catch {
                logger.error("Live transcription failed: \(error.localizedDescription)")
                errorMessage = error.localizedDescription
                await mic.stop()
                mode = .idle
                audioLevel = 0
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
            await finalTranscription()
            mode = .idle
        }
    }

    // Re-transcribes the accumulated buffer every ~2 s of new audio (one pass in flight).
    private func transcribeIfNeeded() {
        let twoSeconds = Int(MicCaptureService.sampleRate) * 2
        guard !isTranscribing, audioBuffer.count - lastTranscribedCount >= twoSeconds else { return }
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
        guard samples.count > Int(MicCaptureService.sampleRate) / 2 else { return }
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

    private var whisperLanguage: String? {
        languageCode == "auto" ? nil : languageCode
    }
}
