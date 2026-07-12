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
    var needsAccessibilityHelp = false

    let modelManager: ModelManager
    private let engine: TranscriptionEngine
    private let mic: MicCaptureService
    private var hotkeyManager: HotkeyManager?
    private let logger = Logger(subsystem: "com.agcreation.whisperai", category: "AppState")

    private var captureTask: Task<Void, Never>?
    private var audioBuffer: [Float] = []
    private var isTranscribing = false
    private var isModelReadyForUse = false
    private var lastTranscribedCount = 0
    private var injectOnFinish = false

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
        self.hotkeyManager = HotkeyManager(
            onToggleDictation: { [weak self] in self?.toggleDictationFromHotkey() },
            onCancelDictation: { [weak self] in self?.cancelDictation() }
        )
    }

    // MARK: - Entry points

    /// Popover button: transcript stays in the panel.
    func toggleDictation() {
        if mode == .dictating {
            stopLiveTranscription()
        } else {
            startLiveTranscription(injectOnFinish: false)
        }
    }

    /// Global hotkey (⌘M): on finish, pastes the text into the frontmost app.
    func toggleDictationFromHotkey() {
        if mode == .dictating {
            stopLiveTranscription()
        } else {
            startLiveTranscription(injectOnFinish: true)
        }
    }

    /// Esc while dictating: stops without pasting anywhere.
    func cancelDictation() {
        guard mode == .dictating else { return }
        injectOnFinish = false
        stopLiveTranscription()
    }

    // MARK: - Recording pipeline

    private func startLiveTranscription(injectOnFinish: Bool) {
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
        self.injectOnFinish = injectOnFinish
        mode = .dictating
        hotkeyManager?.setDictationActive(true)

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
        hotkeyManager?.setDictationActive(false)
        Task {
            await mic.stop()
            captureTask?.cancel()
            captureTask = nil
            audioLevel = 0
            recordingStartedAt = nil
            await finalTranscription()
            if injectOnFinish {
                injectOnFinish = false
                deliverTranscriptToActiveApp()
            }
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

    // First partial after ~1 s of speech, then every ~2 s (one pass in flight).
    private func transcribeIfNeeded() {
        let sampleRate = Int(MicCaptureService.sampleRate)
        let threshold = transcript.isEmpty ? sampleRate : sampleRate * 2
        guard isModelReadyForUse, !isTranscribing,
              audioBuffer.count - lastTranscribedCount >= threshold else { return }
        isTranscribing = true
        lastTranscribedCount = audioBuffer.count
        let samples = audioBuffer
        Task {
            let started = Date()
            do {
                let text = try await engine.transcribe(samples, languageCode: whisperLanguage)
                logger.info("Streaming pass: \(samples.count / sampleRate)s audio in \(Date().timeIntervalSince(started), format: .fixed(precision: 2))s, \(text.count) chars")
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

    private func deliverTranscriptToActiveApp() {
        guard !transcript.isEmpty else { return }
        if TextInjector.inject(transcript) {
            infoMessage = String(localized: "Texto colado no app ativo.")
            needsAccessibilityHelp = false
        } else {
            TextInjector.requestAccessibilityPermission()
            errorMessage = String(localized: "Sem permissão de Acessibilidade — o texto ficou no clipboard (⌘V para colar).")
            needsAccessibilityHelp = true
        }
    }

    private func cleanupCapture() async {
        await mic.stop()
        captureTask = nil
        hotkeyManager?.setDictationActive(false)
        mode = .idle
        audioLevel = 0
        recordingStartedAt = nil
        injectOnFinish = false
    }

    private var whisperLanguage: String? {
        languageCode == "auto" ? nil : languageCode
    }
}
