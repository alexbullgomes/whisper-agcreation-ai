import AppKit
import SwiftUI

struct RecordingPillView: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 12) {
                statusLabel
                Spacer()
                AudioLevelBar(level: appState.audioLevel)
                    .frame(width: 140)
            }
            Text(transcriptTail)
                .font(.callout)
                .foregroundStyle(appState.transcript.isEmpty ? .secondary : .primary)
                .lineLimit(3, reservesSpace: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(footerHint)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(14)
        .frame(width: 420)
        .glassEffect(.regular, in: .rect(cornerRadius: 22))
    }

    @ViewBuilder
    private var statusLabel: some View {
        if appState.mode == .processing {
            Text(String(localized: "Transcrevendo…"))
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
        } else if let start = appState.recordingStartedAt {
            TimelineView(.periodic(from: start, by: 1)) { context in
                let seconds = Int(context.date.timeIntervalSince(start))
                Text(String(localized: "● Gravando \(String(format: "%d:%02d", seconds / 60, seconds % 60))"))
                    .font(.caption.monospacedDigit().weight(.medium))
                    .foregroundStyle(.red)
            }
        } else {
            Text(String(localized: "● Gravando"))
                .font(.caption.weight(.medium))
                .foregroundStyle(.red)
        }
    }

    private var footerHint: String {
        if appState.mode == .recordingMeeting {
            String(localized: "Pare pelo botão do painel")
        } else if appState.finishAction == .saveAsNote {
            String(localized: "Esc cancela · ⌥⇧N salva a nota")
        } else {
            String(localized: "Esc cancela · ⌘M transcreve e cola")
        }
    }

    private var transcriptTail: String {
        if !appState.transcript.isEmpty {
            String(appState.transcript.suffix(200))
        } else if appState.isModelLoading {
            String(localized: "Carregando modelo…")
        } else {
            String(localized: "Ouvindo… fale à vontade.")
        }
    }
}

/// Floating, non-activating panel shown while dictating so the live transcript
/// is visible without stealing focus from the app that will receive the paste.
@MainActor
final class RecordingPillWindow {
    private let appState: AppState
    private var panel: NSPanel?

    init(appState: AppState) {
        self.appState = appState
        observeMode()
    }

    private func observeMode() {
        withObservationTracking {
            _ = appState.showsPill
        } onChange: { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                self.refresh()
                self.observeMode()
            }
        }
        refresh()
    }

    private func refresh() {
        if appState.showsPill {
            show()
        } else {
            panel?.orderOut(nil)
        }
    }

    private func show() {
        if panel == nil {
            panel = makePanel()
        }
        guard let panel else { return }
        if let screen = NSScreen.main {
            let size = panel.frame.size
            let x = screen.visibleFrame.midX - size.width / 2
            let y = screen.visibleFrame.maxY - size.height - 16
            panel.setFrameOrigin(NSPoint(x: x, y: y))
        }
        panel.orderFrontRegardless()
    }

    private func makePanel() -> NSPanel {
        let hosting = NSHostingView(rootView: RecordingPillView().environment(appState))
        hosting.frame.size = hosting.fittingSize
        let panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: hosting.fittingSize),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isFloatingPanel = true
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.isMovableByWindowBackground = true
        panel.contentView = hosting
        return panel
    }
}
