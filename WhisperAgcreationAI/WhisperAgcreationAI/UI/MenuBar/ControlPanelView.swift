import AppKit
import SwiftUI

struct ControlPanelView: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        GlassEffectContainer(spacing: 12) {
            VStack(spacing: 12) {
                meetingCard
                modeButtons
                fileTranscriptionPill
                if appState.mode == .dictating || appState.mode == .processing || !appState.transcript.isEmpty {
                    TranscriptCard()
                }
                AudioLevelBar(level: appState.audioLevel)
                statusCard
                messages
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
                    meetingTimer
                }
                Spacer()
                GlassButton(
                    shape: .circle,
                    systemImage: appState.mode == .recordingMeeting ? "stop.fill" : "record.circle",
                    tint: .red
                ) {
                    appState.toggleMeeting()
                }
                .disabled(appState.mode == .dictating || appState.mode == .processing)
            }
        }
    }

    @ViewBuilder
    private var meetingTimer: some View {
        if appState.mode == .recordingMeeting, let start = appState.recordingStartedAt {
            TimelineView(.periodic(from: start, by: 1)) { context in
                let seconds = Int(context.date.timeIntervalSince(start))
                Text(String(format: "%d:%02d", seconds / 60, seconds % 60))
                    .font(.title3.monospacedDigit())
                    .foregroundStyle(.red)
            }
        } else {
            Text(Duration.zero.formatted(.time(pattern: .minuteSecond)))
                .font(.title3.monospacedDigit())
                .foregroundStyle(.secondary)
        }
    }

    private var modeButtons: some View {
        HStack(spacing: 12) {
            modeButton(
                systemImage: appState.mode == .dictating ? "stop.fill" : "mic.fill",
                title: String(localized: "Ditado"),
                hotkey: "⌘M · Esc para",
                isActive: appState.mode == .dictating
            ) {
                appState.toggleDictation()
            }
            modeButton(
                systemImage: appState.isQuickNoteActive ? "stop.fill" : "note.text",
                title: String(localized: "Nota"),
                hotkey: "⌥⇧N · Esc para",
                isActive: appState.isQuickNoteActive
            ) {
                appState.toggleQuickNote()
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

    private var fileTranscriptionPill: some View {
        GlassButton(
            shape: .pill,
            systemImage: "waveform.circle",
            title: String(localized: "Transcrever arquivo…")
        ) {
            appState.transcribeMediaFile()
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
                VStack(spacing: 10) {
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
                    HStack {
                        Text(String(localized: "Pasta de notas"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        if let folder = appState.notesStore.folderDisplayName {
                            Button(folder) { appState.notesStore.chooseFolder() }
                                .buttonStyle(.plain)
                                .font(.callout.weight(.medium))
                        } else {
                            GlassButton(
                                shape: .pill,
                                systemImage: "folder.badge.plus",
                                title: String(localized: "Escolher pasta…")
                            ) {
                                appState.notesStore.chooseFolder()
                            }
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var messages: some View {
        if let error = appState.errorMessage {
            Text(error)
                .font(.caption)
                .foregroundStyle(.red)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        if appState.needsAccessibilityHelp {
            accessibilityHelp
        }
        if let info = appState.infoMessage {
            Text(info)
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var accessibilityHelp: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(String(localized: "Se o app não aparecer na lista, clique em “+” no painel e adicione-o pelo caminho copiado abaixo."))
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack(spacing: 8) {
                GlassButton(
                    shape: .pill,
                    systemImage: "accessibility",
                    title: String(localized: "Abrir Ajustes")
                ) {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                        NSWorkspace.shared.open(url)
                    }
                }
                GlassButton(
                    shape: .pill,
                    systemImage: "doc.on.doc",
                    title: String(localized: "Copiar caminho do app")
                ) {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(Bundle.main.bundlePath, forType: .string)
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
            appState.infoMessage = String(localized: "Ajustes (pasta de notas, modelo, atalhos, idioma) chegam na Fase 5.")
        }
    }
}

#Preview {
    ControlPanelView()
        .environment(AppState())
}
