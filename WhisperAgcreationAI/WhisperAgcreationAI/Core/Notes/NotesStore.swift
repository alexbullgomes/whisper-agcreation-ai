import AppKit
import Foundation
import Observation
import os

/// Persists `.md` notes in the user-selected folder (security-scoped bookmark).
@Observable
final class NotesStore {
    enum StoreError: LocalizedError {
        case noFolderSelected

        var errorDescription: String? {
            switch self {
            case .noFolderSelected:
                String(localized: "Nenhuma pasta de notas selecionada. Escolha uma pasta no popover.")
            }
        }
    }

    private(set) var folderURL: URL?

    private let defaults: UserDefaults
    private static let bookmarkKey = "notesFolderBookmark"
    private let logger = Logger(subsystem: "com.agcreation.whisperai", category: "NotesStore")

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        restoreBookmark()
    }

    /// Test seam: uses a direct URL, bypassing bookmarks.
    init(folderURL: URL) {
        self.defaults = .standard
        self.folderURL = folderURL
    }

    var folderDisplayName: String? {
        folderURL?.lastPathComponent
    }

    func chooseFolder() {
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        panel.message = String(localized: "Escolha a pasta onde as notas .md serão salvas (compatível com Obsidian).")
        panel.prompt = String(localized: "Usar esta pasta")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let bookmark = try url.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil)
            defaults.set(bookmark, forKey: Self.bookmarkKey)
            folderURL = url
            logger.info("Notes folder set to \(url.path)")
        } catch {
            logger.error("Failed to create folder bookmark: \(error.localizedDescription)")
        }
    }

    @discardableResult
    func save(markdown: String, filename: String) throws -> URL {
        guard let folderURL else { throw StoreError.noFolderSelected }
        let scoped = folderURL.startAccessingSecurityScopedResource()
        defer {
            if scoped { folderURL.stopAccessingSecurityScopedResource() }
        }
        let fileURL = folderURL.appending(path: filename)
        do {
            try markdown.write(to: fileURL, atomically: true, encoding: .utf8)
        } catch {
            logger.error("Failed to save note: \(error.localizedDescription)")
            throw error
        }
        logger.info("Note saved: \(fileURL.lastPathComponent)")
        return fileURL
    }

    private func restoreBookmark() {
        guard let data = defaults.data(forKey: Self.bookmarkKey) else { return }
        do {
            var stale = false
            let url = try URL(resolvingBookmarkData: data, options: .withSecurityScope, relativeTo: nil, bookmarkDataIsStale: &stale)
            folderURL = url
            if stale {
                let scoped = url.startAccessingSecurityScopedResource()
                defer {
                    if scoped { url.stopAccessingSecurityScopedResource() }
                }
                if let fresh = try? url.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil) {
                    defaults.set(fresh, forKey: Self.bookmarkKey)
                }
            }
        } catch {
            logger.error("Failed to restore folder bookmark: \(error.localizedDescription)")
            defaults.removeObject(forKey: Self.bookmarkKey)
        }
    }
}
