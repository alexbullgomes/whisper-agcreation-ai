import XCTest
@testable import WhisperAgcreationAI

final class NotesStoreTests: XCTestCase {
    private var referenceDate: Date {
        var components = DateComponents()
        (components.year, components.month, components.day) = (2026, 7, 11)
        (components.hour, components.minute) = (14, 32)
        return Calendar.current.date(from: components)!
    }

    func testFilenameFollowsSpec() {
        XCTAssertEqual(
            MarkdownFormatter.filename(date: referenceDate, type: .nota),
            "2026-07-11-1432-nota.md"
        )
        XCTAssertEqual(
            MarkdownFormatter.filename(date: referenceDate, type: .reuniao),
            "2026-07-11-1432-reuniao.md"
        )
    }

    func testDocumentFrontmatterAndTitle() {
        let doc = MarkdownFormatter.document(
            type: .nota,
            date: referenceDate,
            duration: .seconds(65),
            model: "large-v3-turbo",
            transcript: "Texto de teste."
        )
        XCTAssertTrue(doc.hasPrefix("---\n"))
        XCTAssertTrue(doc.contains("data: 2026-07-11 14:32"))
        XCTAssertTrue(doc.contains("tipo: nota"))
        XCTAssertTrue(doc.contains("duracao: 1m05s"))
        XCTAssertTrue(doc.contains("modelo: large-v3-turbo"))
        XCTAssertTrue(doc.contains("tags: []"))
        XCTAssertTrue(doc.contains("# Nota — 11 jul 2026"))
        XCTAssertTrue(doc.contains("Texto de teste."))
    }

    func testTimestampBlocksAndHMS() {
        XCTAssertEqual(MarkdownFormatter.hms(12), "00:00:12")
        XCTAssertEqual(MarkdownFormatter.hms(3723.9), "01:02:03")
        let blocks = MarkdownFormatter.timestampBlocks([(0, "Olá."), (12.4, "Tudo bem?")])
        XCTAssertEqual(blocks, "**[00:00:00]** Olá.\n\n**[00:00:12]** Tudo bem?")
    }

    func testArquivoFilename() {
        XCTAssertEqual(
            MarkdownFormatter.filename(date: referenceDate, type: .arquivo),
            "2026-07-11-1432-arquivo.md"
        )
    }

    func testDurationFormatting() {
        XCTAssertEqual(MarkdownFormatter.durationString(.seconds(14)), "0m14s")
        XCTAssertEqual(MarkdownFormatter.durationString(.seconds(32 * 60 + 14)), "32m14s")
        XCTAssertEqual(MarkdownFormatter.durationString(.seconds(3600 + 2 * 60 + 3)), "1h02m03s")
    }

    @MainActor
    func testSaveWritesFileToFolder() throws {
        let folder = FileManager.default.temporaryDirectory
            .appending(path: "NotesStoreTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }

        let store = NotesStore(folderURL: folder)
        let url = try store.save(markdown: "# Olá\n", filename: "2026-07-11-1432-nota.md")

        XCTAssertEqual(url.lastPathComponent, "2026-07-11-1432-nota.md")
        XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), "# Olá\n")
    }

    @MainActor
    func testSaveWithoutFolderThrows() {
        let store = NotesStore(defaults: UserDefaults(suiteName: "NotesStoreTests-empty")!)
        XCTAssertThrowsError(try store.save(markdown: "x", filename: "x.md")) { error in
            XCTAssertTrue(error is NotesStore.StoreError)
        }
    }
}
