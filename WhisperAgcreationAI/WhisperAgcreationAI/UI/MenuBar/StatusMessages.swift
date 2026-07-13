import AppKit
import SwiftUI

/// Error/info feedback plus step-by-step help for permissions that debug
/// builds often fail to register automatically.
struct StatusMessages: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        if let error = appState.errorMessage {
            Text(error)
                .font(.caption)
                .foregroundStyle(.red)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        if appState.needsAccessibilityHelp {
            PermissionHelp(
                settingsAnchor: "Privacy_Accessibility",
                hint: String(localized: "Se o app não aparecer na lista de Acessibilidade, clique em “+” e adicione-o pelo caminho copiado abaixo.")
            )
        }
        if appState.needsScreenCaptureHelp {
            PermissionHelp(
                settingsAnchor: "Privacy_ScreenCapture",
                hint: String(localized: "Em Gravação de Tela e Áudio do Sistema, clique em “+”, adicione o app pelo caminho copiado abaixo e reabra o app.")
            )
        }
        if let info = appState.infoMessage {
            Text(info)
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct PermissionHelp: View {
    let settingsAnchor: String
    let hint: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(hint)
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack(spacing: 8) {
                GlassButton(
                    shape: .pill,
                    systemImage: "gearshape",
                    title: String(localized: "Abrir Ajustes")
                ) {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(settingsAnchor)") {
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
}
