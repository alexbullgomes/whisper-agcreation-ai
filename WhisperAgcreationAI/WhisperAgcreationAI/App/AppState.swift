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

    /// What happens with the transcript when a recording finishes.
    enum FinishAction {
        case showInPanel
        case injectIntoActiveApp
        case saveAsNote
    }

    var mode: Mode = .idle
    var audioLevel: Double = 0
    var transcript: String = ""
    var errorMessage: String?
    var infoMessage: String?
    var languageCode: String = "auto" {
        didSet { UserDefaults.standard.set(languageCode, forKey: "languageCode") }
    }
    var soundFeedbackEnabled = true {
        didSet { UserDefaults.standard.set(soundFeedbackEnabled, forKey: "soundFeedbackEnabled") }
    }
    var isModelLoading = false
    var recordingStartedAt: Date?
    var needsAccessibilityHelp = false
    var needsScreenCaptureHelp = false

    let modelManager: ModelManager
    let notesStore: NotesStore
    let engine: TranscriptionEngine
    let mic: MicCaptureService
    let systemAudio: SystemAudioService
    private var hotkeyManager: HotkeyManager?
    let logger = Logger(subsystem: "com.agcreation.whisperai", category: "AppState")

    private var captureTask: Task<Void, Never>?
    var modelUnloadTask: Task<Void, Never>?
    private var audioBuffer: [Float] = []
    private var isTranscribing = false
    var isModelReadyForUse = false
    private var lastTranscribedCount = 0
    private(set) var finishAction: FinishAction = .showInPanel
    private(set) var lastRecordingDuration: Duration = .zero

    // Meeting mode (Fase 4) — see AppState+Meeting.swift.
    var meetingTasks: [Task<Void, Never>] = []
    var micRaw: [Float] = []
    var systemRaw: [Float] = []
    var meetingSegments: [(start: TimeInterval, text: String)] = []
    var meetingWindowOffset: TimeInterval = 0
    var meetingUsesSystemAudio = false
    var isMeetingTranscribing = false

    var isRecording: Bool {
        mode == .recordingMeeting || mode == .dictating
    }

    var isQuickNoteActive: Bool {
        mode == .dictating && finishAction == .saveAsNote
    }

    // Every recording flow shows the floating live-transcript pill (§6).
    var showsPill: Bool {
        isRecording || mode == .processing
    }

    init(
        modelManager: ModelManager = ModelManager(),
        notesStore: NotesStore = NotesStore(),
        engine: TranscriptionEngine = TranscriptionEngine(),
        mic: MicCaptureService = MicCaptureService(),
        systemAudio: SystemAudioService = SystemAudioService()
    ) {
        self.modelManager = modelManager
        self.notesStore = notesStore
        self.engine = engine
        self.mic = mic
        self.systemAudio = systemAudio
        self.languageCode = UserDefaults.standard.string(forKey: "languageCode") ?? "auto"
        self.soundFeedbackEnabled = UserDefaults.standard.object(forKey: "soundFeedbackEnabled") as? Bool ?? true
        self.hotkeyManager = HotkeyManager(
            onToggleDictation: { [weak self] in self?.toggleDictationFromHotkey() },
            onToggleQuickNote: { [weak self] in self?.toggleQuickNote() },
            onCancelRecording: { [weak self] in self?.cancelRecording() }
        )
    }

    // MARK: - Entry points

    /// Popover button: transcript stays in the panel.
    func toggleDictation() {
        toggle(finishAction: .showInPanel)
    }

    /// Global hotkey (⌘M): on finish, pastes the text into the frontmost app.
    func toggleDictationFromHotkey() {
        toggle(finishAction: .injectIntoActiveApp)
    }

    /// Nota button or ⌥⇧N: on finish, saves a .md note in the chosen folder.
    func toggleQuickNote() {
        if notesStore.folderURL == nil, mode == .idle {
            notesStore.chooseFolder()
            guard notesStore.folderURL != nil else {
                errorMessage = String(localized: "Escolha uma pasta para salvar as notas.")
                return
            }
        }
        toggle(finishAction: .saveAsNote)
    }

    /// Esc while recording: stops without pasting or saving anything.
    func cancelRecording() {
        guard mode == .dictating else { return }
        finishAction = .showInPanel
        stopLiveTranscription()
    }

    private func toggle(finishAction: FinishAction) {
        if mode == .dictating {
            stopLiveTranscription()
        } else {
            startLiveTranscription(finishAction: finishAction)
        }
    }

    // MARK: - Recording pipeline

    private func startLiveTranscription(finishAction: FinishAction) {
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
        self.finishAction = finishAction
        cancelScheduledModelUnload()
        mode = .dictating
        hotkeyManager?.setRecordingActive(true)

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
        hotkeyManager?.setRecordingActive(false)
        lastRecordingDuration = .seconds(recordingStartedAt.map { Date().timeIntervalSince($0) } ?? 0)
        Task {
            await mic.stop()
            captureTask?.cancel()
            captureTask = nil
            audioLevel = 0
            recordingStartedAt = nil
            await finalTranscription()
            finishRecording()
            mode = .idle
            scheduleModelUnload()
        }
    }

    func loadModelInBackground(from folder: URL) {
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
                } else if mode == .recordingMeeting {
                    await stopMeeting()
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

    private func cleanupCapture() async {
        await mic.stop()
        captureTask = nil
        hotkeyManager?.setRecordingActive(false)
        mode = .idle
        audioLevel = 0
        recordingStartedAt = nil
        finishAction = .showInPanel
        scheduleModelUnload()
    }

    var whisperLanguage: String? {
        languageCode == "auto" ? nil : languageCode
    }
}
