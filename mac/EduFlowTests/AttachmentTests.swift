import EduFlow
import Foundation
import Testing

/// Headless tests for attachment filename sanitization and save-target logic
/// (pure Foundation behavior, no `NSSavePanel` / `NSWorkspace` UI).
struct AttachmentTests {

    /// Numbered fallback name as the (localized) implementation produces
    /// it: the expectation follows the bundle locale ("File …" in English,
    /// "Datei …" in German), so the pin stays valid on any test host.
    private func expectedFallback(index: Int) -> String {
        String(
            format: NSLocalizedString(
                "messages_file_fallback", value: "File %d",
                comment: "Messages: attachment filename fallback"
            ),
            index + 1
        )
    }

    // MARK: - Sanitization

    @Test("Kept in sync with the pinned repository cases")
    func pinnedCases() {
        #expect(MessagesRepository.safeFilename("../geheim.txt", index: 0) == ".._geheim.txt")
        #expect(MessagesRepository.safeFilename("   ", index: 2) == expectedFallback(index: 2))
        #expect(MessagesRepository.safeFilename(".", index: 0) == expectedFallback(index: 0))
        #expect(AttachmentFile.sanitizedFilename("../geheim.txt", index: 0) == ".._geheim.txt")
        #expect(AttachmentFile.sanitizedFilename("Packliste.pdf", index: 0) == "Packliste.pdf")
    }

    @Test("Path separators and traversal collapse into one component")
    func separatorsBecomeUnderscores() {
        #expect(AttachmentFile.sanitizedFilename("../../etc/passwd", index: 0) == ".._.._etc_passwd")
        #expect(AttachmentFile.sanitizedFilename("/etc/passwd", index: 0) == "_etc_passwd")
        #expect(AttachmentFile.sanitizedFilename("a/b/c.txt", index: 0) == "a_b_c.txt")
        #expect(AttachmentFile.sanitizedFilename("a\\b\\c.pdf", index: 0) == "a_b_c.pdf")
        #expect(AttachmentFile.sanitizedFilename("a:b.pdf", index: 0) == "a_b.pdf")
        #expect(AttachmentFile.sanitizedFilename("C:\\Users\\x\\file.txt", index: 0) == "C__Users_x_file.txt")
    }

    @Test("Empty or dot-only names fall back to the numbered name")
    func fallbacks() {
        #expect(AttachmentFile.sanitizedFilename("", index: 0) == expectedFallback(index: 0))
        #expect(AttachmentFile.sanitizedFilename("   ", index: 2) == expectedFallback(index: 2))
        #expect(AttachmentFile.sanitizedFilename(".", index: 0) == expectedFallback(index: 0))
        #expect(AttachmentFile.sanitizedFilename("..", index: 1) == expectedFallback(index: 1))
        #expect(AttachmentFile.sanitizedFilename("...", index: 0) == expectedFallback(index: 0))
        #expect(AttachmentFile.sanitizedFilename("/", index: 0) == expectedFallback(index: 0))
        #expect(AttachmentFile.sanitizedFilename("///", index: 4) == expectedFallback(index: 4))
    }

    @Test("Control characters are dropped, surrounding space is trimmed")
    func controlsAndTrimming() {
        #expect(AttachmentFile.sanitizedFilename("a\nb.txt", index: 0) == "ab.txt")
        #expect(AttachmentFile.sanitizedFilename("  report.pdf  ", index: 0) == "report.pdf")
    }

    @Test("Long names are capped at 120 characters keeping the extension")
    func longNames() {
        let long = String(repeating: "a", count: 200) + ".pdf"
        let clean = AttachmentFile.sanitizedFilename(long, index: 0)
        #expect(clean.count == 120)
        #expect(clean.hasSuffix(".pdf"))

        let bare = String(repeating: "b", count: 150)
        let cleanBare = AttachmentFile.sanitizedFilename(bare, index: 0)
        #expect(cleanBare.count == 120)
        #expect(cleanBare == String(repeating: "b", count: 120))
    }

    @Test("Sanitizing twice is a no-op")
    func idempotent() {
        for sample in ["../geheim.txt", "Packliste.pdf", "   ", "a/b.txt", "."] {
            let once = AttachmentFile.sanitizedFilename(sample, index: 1)
            #expect(AttachmentFile.sanitizedFilename(once, index: 1) == once)
        }
    }

    // MARK: - Save targets

    @Test("Save target stays inside the chosen directory with a safe name")
    func saveTargetInDirectory() {
        let dir = URL(fileURLWithPath: "/tmp/chosen")
        let target = AttachmentFile.saveTarget(in: dir, suggestedName: "../evil.txt", index: 0)
        #expect(target.lastPathComponent == ".._evil.txt")
        // Directory URLs may differ by a trailing slash; compare paths.
        let parent = target.deletingLastPathComponent().path
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        #expect(parent == "tmp/chosen")
        #expect(!target.lastPathComponent.contains("/"))
    }

    @Test("Panel URL is re-derived with a sanitized final component")
    func saveTargetFromPanelURL() {
        let dir = URL(fileURLWithPath: "/tmp/chosen")
        let panelURL = dir.appendingPathComponent("a/b:evil.txt", isDirectory: false)
        let target = AttachmentFile.saveTarget(fromPanelURL: panelURL, index: 0)
        #expect(target.lastPathComponent == "b_evil.txt")
        #expect(!target.path.contains("/../"))
        #expect(target.deletingLastPathComponent() == dir.appendingPathComponent("a").standardizedFileURL
            || target.deletingLastPathComponent() == dir.standardizedFileURL
            || target.deletingLastPathComponent().path.hasPrefix(dir.path))
    }

    // MARK: - Saving the downloaded temp file

    private func makeScratchDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("AttachmentTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    @Test("Saving writes the contents to the target and removes the temp file")
    func saveMovesAndCleansTemp() throws {
        let dir = try makeScratchDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let temp = dir.appendingPathComponent("UUID-temp", isDirectory: false)
        let target = dir.appendingPathComponent("Packliste.pdf", isDirectory: false)
        try Data("datei-inhalt".utf8).write(to: temp)

        try AttachmentFile.saveDownloadedFile(at: temp, to: target)

        #expect((try? Data(contentsOf: target)) == Data("datei-inhalt".utf8))
        #expect(!FileManager.default.fileExists(atPath: temp.path))
        // No staging file is left behind in the target directory.
        #expect((try? FileManager.default.contentsOfDirectory(atPath: dir.path)) == ["Packliste.pdf"])
    }

    @Test("Saving replaces an existing destination file")
    func saveReplacesExistingTarget() throws {
        let dir = try makeScratchDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let temp = dir.appendingPathComponent("UUID-temp", isDirectory: false)
        let target = dir.appendingPathComponent("report.pdf", isDirectory: false)
        try Data("neu".utf8).write(to: temp)
        try Data("alt".utf8).write(to: target)

        try AttachmentFile.saveDownloadedFile(at: temp, to: target)

        #expect((try? Data(contentsOf: target)) == Data("neu".utf8))
        #expect(!FileManager.default.fileExists(atPath: temp.path))
    }

    @Test("A failed save preserves the existing destination and leaves no staging file")
    func saveFailurePreservesDestination() throws {
        let dir = try makeScratchDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        // Source is missing, so staging the copy must fail.
        let temp = dir.appendingPathComponent("does-not-exist", isDirectory: false)
        let target = dir.appendingPathComponent("report.pdf", isDirectory: false)
        try Data("alt".utf8).write(to: target)

        #expect(throws: (any Error).self) {
            try AttachmentFile.saveDownloadedFile(at: temp, to: target)
        }
        // Pre-existing destination is untouched; only the staging file is gone.
        #expect((try? Data(contentsOf: target)) == Data("alt".utf8))
        #expect((try? FileManager.default.contentsOfDirectory(atPath: dir.path)) == ["report.pdf"])
    }

    @Test("Saving onto the source itself is a no-op success that keeps the file")
    func saveOntoSourceIsNoOp() throws {
        let dir = try makeScratchDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("report.pdf", isDirectory: false)
        try Data("inhalt".utf8).write(to: file)

        // Identical URL, and a differently-spelled URL standardizing to it.
        try AttachmentFile.saveDownloadedFile(at: file, to: file)
        let viaDotDot = dir.appendingPathComponent("nested/../report.pdf", isDirectory: false)
        try AttachmentFile.saveDownloadedFile(at: file, to: viaDotDot)

        #expect(FileManager.default.fileExists(atPath: file.path))
        #expect((try? Data(contentsOf: file)) == Data("inhalt".utf8))
    }

    @Test("A directory as target fails without touching it or the temp source")
    func saveToDirectoryTargetFailsUntouched() throws {
        let dir = try makeScratchDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let temp = dir.appendingPathComponent("UUID-temp", isDirectory: false)
        let targetDir = dir.appendingPathComponent("report.pdf", isDirectory: true)
        try Data("temp-inhalt".utf8).write(to: temp)
        try FileManager.default.createDirectory(at: targetDir, withIntermediateDirectories: true)

        #expect(throws: AttachmentFile.SaveError.destinationNotRegularFile) {
            try AttachmentFile.saveDownloadedFile(at: temp, to: targetDir)
        }
        // Temp source preserved for a retry; directory untouched and empty.
        #expect((try? Data(contentsOf: temp)) == Data("temp-inhalt".utf8))
        #expect((try? FileManager.default.contentsOfDirectory(atPath: targetDir.path)) == [])
    }

    // MARK: - Temp cleanup (supersede / disappear; never timed after Open)

    @Test("removeFileIfPresent removes an existing temp file")
    func removeFileIfPresentRemoves() throws {
        let dir = try makeScratchDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("opened.pdf", isDirectory: false)
        try Data("x".utf8).write(to: file)

        #expect(AttachmentFile.removeFileIfPresent(file) == true)
        #expect(!FileManager.default.fileExists(atPath: file.path))
    }

    @Test("removeFileIfPresent tolerates an already-gone file")
    func removeFileIfPresentMissing() throws {
        let dir = try makeScratchDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("gone.pdf", isDirectory: false)

        #expect(AttachmentFile.removeFileIfPresent(file) == true)
        #expect(!FileManager.default.fileExists(atPath: file.path))
    }
}
