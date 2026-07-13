import KeyboardShortcuts
import SwiftUI

struct SettingsView: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        @Bindable var appState = appState
        @Bindable var modelManager = appState.modelManager
        Form {
            Section(String(localized: "Notas")) {
                LabeledContent(String(localized: "Pasta de notas")) {
                    HStack {
                        Text(appState.notesStore.folderURL?.path ?? String(localized: "Nenhuma pasta escolhida"))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Button(String(localized: "Alterar…")) {
                            appState.notesStore.chooseFolder()
                        }
                    }
                }
            }

            Section(String(localized: "Modelo de transcrição")) {
                Picker(String(localized: "Modelo"), selection: $modelManager.selectedVariant) {
                    ForEach(ModelManager.availableVariants) { variant in
                        Text("\(variant.displayName) (\(variant.approximateSize))").tag(variant)
                    }
                }
                .onChange(of: modelManager.selectedVariant) {
                    appState.modelVariantChanged()
                }
                modelStatusRow
                Picker(String(localized: "Idioma da fala"), selection: $appState.languageCode) {
                    Text(String(localized: "Automático")).tag("auto")
                    Text(String(localized: "Português")).tag("pt")
                    Text(String(localized: "Inglês")).tag("en")
                }
            }

            Section(String(localized: "Atalhos globais")) {
                KeyboardShortcuts.Recorder(String(localized: "Ditado (cola no app ativo)"), name: .toggleDictation)
                KeyboardShortcuts.Recorder(String(localized: "Nota rápida"), name: .toggleQuickNote)
            }

            Section(String(localized: "Geral")) {
                Toggle(String(localized: "Iniciar com o login"), isOn: $appState.launchAtLogin)
                Toggle(String(localized: "Sons de feedback"), isOn: $appState.soundFeedbackEnabled)
            }
        }
        .formStyle(.grouped)
        .frame(width: 440)
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private var modelStatusRow: some View {
        switch appState.modelManager.state {
        case .ready:
            LabeledContent(String(localized: "Status"), value: String(localized: "Instalado"))
        case let .downloading(progress):
            LabeledContent(String(localized: "Status")) {
                ProgressView(value: progress)
                    .frame(width: 160)
            }
        case .notDownloaded, .failed:
            LabeledContent(String(localized: "Status")) {
                Button(String(localized: "Baixar (\(appState.modelManager.approximateSize))")) {
                    Task { await appState.modelManager.download() }
                }
            }
        }
    }
}

#Preview {
    SettingsView()
        .environment(AppState())
}
