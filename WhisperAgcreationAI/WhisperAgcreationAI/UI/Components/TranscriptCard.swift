import AppKit
import SwiftUI

struct TranscriptCard: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 8) {
                header
                ScrollView {
                    Text(bodyText)
                        .font(.callout)
                        .foregroundStyle(appState.transcript.isEmpty ? .secondary : .primary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                }
                .frame(maxHeight: 120)
            }
        }
    }

    private var header: some View {
        HStack {
            if appState.mode == .dictating, let start = appState.recordingStartedAt {
                TimelineView(.periodic(from: start, by: 1)) { context in
                    Text(elapsedText(since: start, now: context.date))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.red)
                }
            } else {
                Text(String(localized: "Transcrição"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if !appState.transcript.isEmpty {
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(appState.transcript, forType: .string)
                } label: {
                    Label(String(localized: "Copiar"), systemImage: "doc.on.doc")
                        .font(.caption)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
            }
        }
    }

    private var bodyText: String {
        if !appState.transcript.isEmpty {
            appState.transcript
        } else if appState.mode == .processing {
            String(localized: "Transcrevendo…")
        } else if appState.isModelLoading {
            String(localized: "Carregando modelo (a 1ª vez pode levar alguns minutos)…")
        } else {
            String(localized: "Ouvindo… fale à vontade.")
        }
    }

    private func elapsedText(since start: Date, now: Date) -> String {
        let seconds = Int(now.timeIntervalSince(start))
        return String(localized: "● Gravando \(String(format: "%d:%02d", seconds / 60, seconds % 60))")
    }
}

#Preview {
    TranscriptCard()
        .environment(AppState())
        .padding()
}
