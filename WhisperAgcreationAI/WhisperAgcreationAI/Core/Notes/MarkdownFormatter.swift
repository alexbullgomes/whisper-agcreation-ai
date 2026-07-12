import Foundation

nonisolated enum NoteType: String {
    case reuniao, nota, ditado, arquivo

    var title: String {
        switch self {
        case .reuniao: "Reunião"
        case .nota: "Nota"
        case .ditado: "Ditado"
        case .arquivo: "Transcrição"
        }
    }
}

/// Builds the `.md` files described in CLAUDE.md §7.
nonisolated enum MarkdownFormatter {
    static func filename(date: Date, type: NoteType) -> String {
        "\(string(from: date, format: "yyyy-MM-dd-HHmm"))-\(type.rawValue).md"
    }

    static func document(
        type: NoteType,
        date: Date,
        duration: Duration,
        model: String,
        transcript: String
    ) -> String {
        """
        ---
        data: \(string(from: date, format: "yyyy-MM-dd HH:mm"))
        tipo: \(type.rawValue)
        duracao: \(durationString(duration))
        modelo: \(model)
        tags: []
        ---

        # \(type.title) — \(string(from: date, format: "d MMM yyyy").replacingOccurrences(of: ".", with: ""))

        \(transcript)

        """
    }

    /// `**[HH:MM:SS]** texto` blocks (§7), one per speech segment.
    static func timestampBlocks(_ segments: [(start: TimeInterval, text: String)]) -> String {
        segments
            .map { "**[\(hms($0.start))]** \($0.text)" }
            .joined(separator: "\n\n")
    }

    static func hms(_ time: TimeInterval) -> String {
        let total = max(0, Int(time))
        return String(format: "%02d:%02d:%02d", total / 3600, total / 60 % 60, total % 60)
    }

    static func durationString(_ duration: Duration) -> String {
        let total = Int(duration.components.seconds)
        let (hours, minutes, seconds) = (total / 3600, total / 60 % 60, total % 60)
        let core = "\(minutes)m\(String(format: "%02d", seconds))s"
        return hours > 0 ? "\(hours)h\(String(format: "%02d", minutes))m\(String(format: "%02d", seconds))s" : core
    }

    private static func string(from date: Date, format: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "pt_BR")
        formatter.dateFormat = format
        return formatter.string(from: date)
    }
}
