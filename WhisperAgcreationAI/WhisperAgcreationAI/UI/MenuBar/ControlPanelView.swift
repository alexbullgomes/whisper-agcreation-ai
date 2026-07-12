import SwiftUI

struct ControlPanelView: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        GlassEffectContainer(spacing: 12) {
            VStack(spacing: 12) {
                meetingCard
                modeButtons
                if appState.mode == .dictating || appState.mode == .processing || !appState.transcript.isEmpty {
                    transcriptCard
                }
                AudioLevelBar(level: appState.audioLevel)
                statusCard
                if let error = appState.errorMessage {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(.red)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                settingsPill
            }
        }
        .padding(12)
        .frame(width: 360)
    }

    private var meetingCard: some View {
        GlassCard {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(localized: "Gravar Reunião"))
                        .font(.headline)
                    Text(appState.meetingElapsed.formatted(.time(pattern: .minuteSecond)))
                        .font(.title3.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Spacer()
                GlassButton(
                    shape: .circle,
                    systemImage: appState.mode == .recordingMeeting ? "stop.fill" : "record.circle",
                    tint: .red
                ) {
                    // Fase 4 — captura de reunião (mic + sistema); por ora só demonstra o estado
                    appState.mode = appState.mode == .recordingMeeting ? .idle : .recordingMeeting
                }
            }
        }
    }

    private var modeButtons: some View {
        HStack(spacing: 12) {
            modeButton(
                systemImage: appState.mode == .dictating ? "stop.fill" : "mic.fill",
                title: String(localized: "Ditado"),
                hotkey: "⌥ Espaço",
                isActive: appState.mode == .dictating
            ) {
                appState.toggleDictation()
            }
            modeButton(
                systemImage: "note.text",
                title: String(localized: "Nota"),
                hotkey: "⌥⇧ N",
                isActive: false
            ) {
                appState.errorMessage = String(localized: "Nota rápida chega na Fase 3.")
            }
        }
    }

    private func modeButton(
        systemImage: String,
        title: String,
        hotkey: String,
        isActive: Bool,
        action: @escaping () -> Void
    ) -> some View {
        VStack(spacing: 6) {
            GlassButton(
                shape: .circle,
                systemImage: systemImage,
                tint: isActive ? .red : nil,
                action: action
            )
            Text(title)
                .font(.caption)
            Text(hotkey)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    private var transcriptCard: some View {
        GlassCard {
            ScrollView {
                Text(transcriptText)
                    .font(.callout)
                    .foregroundStyle(appState.transcript.isEmpty ? .secondary : .primary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
            }
            .frame(maxHeight: 120)
        }
    }

    private var transcriptText: String {
        if !appState.transcript.isEmpty {
            appState.transcript
        } else if appState.mode == .processing {
            String(localized: "Transcrevendo…")
        } else {
            String(localized: "Ouvindo…")
        }
    }

    private var statusCard: some View {
        GlassCard {
            switch appState.modelManager.state {
            case .notDownloaded, .failed:
                VStack(alignment: .leading, spacing: 8) {
                    Text(String(localized: "Modelo de transcrição não instalado"))
                        .font(.callout.weight(.medium))
                    GlassButton(
                        shape: .pill,
                        systemImage: "arrow.down.circle.fill",
                        title: String(localized: "Baixar modelo (\(appState.modelManager.approximateSize))")
                    ) {
                        Task { await appState.modelManager.download() }
                    }
                }
            case let .downloading(progress):
                VStack(alignment: .leading, spacing: 6) {
                    Text(String(localized: "Baixando modelo…"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    ProgressView(value: progress)
                    Text(progress.formatted(.percent.precision(.fractionLength(0))))
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            case .ready:
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(String(localized: "Modelo"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(appState.modelManager.displayName)
                            .font(.callout.weight(.medium))
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(String(localized: "Idioma"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(languageName)
                            .font(.callout.weight(.medium))
                    }
                }
            }
        }
    }

    private var languageName: String {
        switch appState.languageCode {
        case "pt": String(localized: "Português")
        case "en": String(localized: "Inglês")
        default: String(localized: "Automático")
        }
    }

    private var settingsPill: some View {
        GlassButton(
            shape: .pill,
            systemImage: "gearshape.fill",
            title: String(localized: "Configurações")
        ) {
            // Fase 5 — SettingsView (roadmap §12)
        }
    }
}

#Preview {
    ControlPanelView()
        .environment(AppState())
}
