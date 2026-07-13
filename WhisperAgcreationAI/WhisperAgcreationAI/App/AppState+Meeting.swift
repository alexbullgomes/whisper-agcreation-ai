import AppKit
import Foundation
import os

// Fase 4 Etapas B+C — meeting mode: mic + system audio mixed, transcribed in
// disjoint windows with absolute timestamps, saved as a .md note on stop.
extension AppState {
    // Short first window for fast feedback, then longer ones for efficiency.
    private var windowSamples: Int {
        Int(MicCaptureService.sampleRate) * (meetingSegments.isEmpty ? 5 : 12)
    }

    func toggleMeeting() {
        if mode == .recordingMeeting {
            Task { await stopMeeting() }
        } else {
            startMeeting()
        }
    }

    private func startMeeting() {
        guard mode == .idle else { return }
        guard case let .ready(modelFolder) = modelManager.state else {
            errorMessage = String(localized: "Baixe o modelo antes de gravar.")
            return
        }
        if notesStore.folderURL == nil {
            notesStore.chooseFolder()
            guard notesStore.folderURL != nil else {
                errorMessage = String(localized: "Escolha uma pasta para salvar a reunião.")
                return
            }
        }

        errorMessage = nil
        infoMessage = nil
        transcript = ""
        micRaw = []
        systemRaw = []
        meetingSegments = []
        meetingWindowOffset = 0
        isMeetingTranscribing = false
        meetingUsesSystemAudio = false
        needsScreenCaptureHelp = false
        isModelReadyForUse = false
        isInMeetingFlow = true
        mode = .recordingMeeting
        recordingStartedAt = Date()

        // Capture starts immediately; the model loads in parallel (as in dictation).
        loadModelInBackground(from: modelFolder)
        Task {
            await startCapture()
        }
    }

    private func startCapture() async {
        // System audio first so its stream is aligned with the mic from the start.
        if await SystemAudioService.requestPermission() {
            do {
                let systemStream = try await systemAudio.start()
                meetingUsesSystemAudio = true
                let task = Task {
                    for await chunk in systemStream {
                        systemRaw.append(contentsOf: chunk.samples)
                    }
                }
                meetingTasks.append(task)
            } catch {
                logger.error("Meeting system audio failed: \(error.localizedDescription)")
                infoMessage = String(localized: "Falha no áudio do sistema — gravando só o microfone.")
            }
        } else {
            infoMessage = String(localized: "Sem permissão de áudio do sistema — gravando só o microfone. Após habilitar, reabra o app.")
            needsScreenCaptureHelp = true
        }

        let micTask = Task {
            do {
                guard await MicCaptureService.requestPermission() else {
                    throw MicCaptureService.CaptureError.permissionDenied
                }
                let stream = try await mic.start()
                for await chunk in stream {
                    micRaw.append(contentsOf: chunk.samples)
                    audioLevel = max(audioLevel * 0.6, Double(chunk.level))
                    scheduleWindowIfReady()
                }
            } catch {
                logger.error("Meeting mic failed: \(error.localizedDescription)")
                errorMessage = error.localizedDescription
                await stopMeeting()
            }
        }
        meetingTasks.append(micTask)
    }

    func stopMeeting() async {
        guard mode == .recordingMeeting else { return }
        mode = .processing
        let startDate = recordingStartedAt ?? Date()
        let duration = Duration.seconds(Date().timeIntervalSince(startDate))

        meetingTasks.forEach { $0.cancel() }
        meetingTasks = []
        await mic.stop()
        await systemAudio.stop()
        audioLevel = 0
        recordingStartedAt = nil

        while isMeetingTranscribing {
            try? await Task.sleep(for: .milliseconds(200))
        }
        // Waits for a pending model load so a quick start/stop still transcribes.
        for _ in 0..<120 where !isModelReadyForUse {
            try? await Task.sleep(for: .milliseconds(500))
        }
        // Final window: whatever is left, no minimum.
        if let mixed = takeWindow(minSamples: 1) {
            await processWindow(mixed.samples, offset: mixed.offset)
        }
        saveMeeting(startDate: startDate, duration: duration)
        isInMeetingFlow = false
        mode = .idle
    }

    // MARK: - Windowing

    private func scheduleWindowIfReady() {
        // Never consume a window before the model can transcribe it.
        guard isModelReadyForUse, !isMeetingTranscribing,
              let window = takeWindow(minSamples: windowSamples) else { return }
        isMeetingTranscribing = true
        Task {
            await processWindow(window.samples, offset: window.offset)
            isMeetingTranscribing = false
            scheduleWindowIfReady()
        }
    }

    /// Removes and returns the next aligned window (mixed mic+system), or nil if
    /// fewer than `minSamples` are available.
    private func takeWindow(minSamples: Int) -> (samples: [Float], offset: TimeInterval)? {
        let available = meetingUsesSystemAudio ? min(micRaw.count, systemRaw.count) : micRaw.count
        guard available >= minSamples, available > 0 else { return nil }

        let micWindow = Array(micRaw.prefix(available))
        micRaw.removeFirst(available)
        let mixed: [Float]
        if meetingUsesSystemAudio {
            let systemWindow = Array(systemRaw.prefix(available))
            systemRaw.removeFirst(available)
            mixed = AudioMixer.mix(micWindow, systemWindow)
        } else {
            mixed = micWindow
        }
        let offset = meetingWindowOffset
        meetingWindowOffset += Double(available) / MicCaptureService.sampleRate
        return (mixed, offset)
    }

    private func processWindow(_ samples: [Float], offset: TimeInterval) async {
        do {
            let segments = try await engine.transcribeWithSegments(samples, languageCode: whisperLanguage)
            for segment in segments {
                meetingSegments.append((start: offset + segment.start, text: segment.text))
            }
            if !meetingSegments.isEmpty {
                transcript = meetingSegments.map(\.text).joined(separator: " ")
            }
        } catch {
            logger.error("Meeting window failed: \(error.localizedDescription)")
        }
    }

    private func saveMeeting(startDate: Date, duration: Duration) {
        guard !meetingSegments.isEmpty else {
            infoMessage = String(localized: "Reunião sem fala detectada — nada salvo.")
            return
        }
        let body = """
        ## Transcrição

        \(MarkdownFormatter.timestampBlocks(meetingSegments))
        """
        let document = MarkdownFormatter.document(
            type: .reuniao,
            date: startDate,
            duration: duration,
            model: modelManager.displayName,
            transcript: body
        )
        let filename = MarkdownFormatter.filename(date: startDate, type: .reuniao)
        do {
            try notesStore.save(markdown: document, filename: filename)
            infoMessage = String(localized: "Reunião salva: \(filename)")
            NSSound(named: "Glass")?.play()
        } catch {
            logger.error("Meeting save failed: \(error.localizedDescription)")
            errorMessage = error.localizedDescription
        }
    }
}
