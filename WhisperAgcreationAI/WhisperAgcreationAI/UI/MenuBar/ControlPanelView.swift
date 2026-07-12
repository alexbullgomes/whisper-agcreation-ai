import SwiftUI

struct ControlPanelView: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        GlassEffectContainer(spacing: 12) {
            VStack(spacing: 12) {
                meetingCard
                modeButtons
                AudioLevelBar(level: appState.audioLevel)
                statusCard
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
                    appState.mode = appState.mode == .recordingMeeting ? .idle : .recordingMeeting
                }
            }
        }
    }

    private var modeButtons: some View {
        HStack(spacing: 12) {
            modeButton(
                systemImage: "mic.fill",
                title: String(localized: "Ditado"),
                hotkey: "⌥ Espaço",
                isActive: appState.mode == .dictating
            ) {
                appState.mode = appState.mode == .dictating ? .idle : .dictating
            }
            modeButton(
                systemImage: "note.text",
                title: String(localized: "Nota"),
                hotkey: "⌥⇧ N",
                isActive: appState.mode == .processing
            ) {
                appState.mode = appState.mode == .processing ? .idle : .processing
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

    private var statusCard: some View {
        GlassCard {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(localized: "Modelo"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(appState.modelName)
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
            // Phase 5 — SettingsView (roadmap §12)
        }
    }
}

#Preview {
    ControlPanelView()
        .environment(AppState())
}
