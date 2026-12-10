import EduFlow
import Foundation
import Testing

/// Headless tests for attachment filename sanitization and save-target logic
/// (pure Foundation behavior, no `NSSavePanel` / `NSWorkspace` UI).
struct AttachmentTests {

    // MARK: - Sanitization

    @Test("Kept in sync with the pinned repository cases")
    func pinnedCases() {
        #expect(MessagesRepository.safeFilename("../geheim.txt", index: 0) == ".._geheim.txt")
        #expect(MessagesRepository.safeFilename("   ", index: 2) == "Datei 3")
        #expect(MessagesRepository.safeFilename(".", index: 0) == "Datei 1")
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
        #expect(AttachmentFile.sanitizedFilename("", index: 0) == "Datei 1")
        #expect(AttachmentFile.sanitizedFilename("   ", index: 2) == "Datei 3")
        #expect(AttachmentFile.sanitizedFilename(".", index: 0) == "Datei 1")
        #expect(AttachmentFile.sanitizedFilename("..", index: 1) == "Datei 2")
        #expect(AttachmentFile.sanitizedFilename("...", index: 0) == "Datei 1")
        #expect(AttachmentFile.sanitizedFilename("/", index: 0) == "Datei 1")
        #expect(AttachmentFile.sanitizedFilename("///", index: 4) == "Datei 5")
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

    @Test("A missing temp file throws and leaves no partial target")
    func saveFailureLeavesNoPartialTarget() throws {
        let dir = try makeScratchDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let temp = dir.appendingPathComponent("does-not-exist", isDirectory: false)
        let target = dir.appendingPathComponent("report.pdf", isDirectory: false)

        #expect(throws: (any Error).self) {
            try AttachmentFile.saveDownloadedFile(at: temp, to: target)
        }
        #expect(!FileManager.default.fileExists(atPath: target.path))
    }

    // MARK: - Temp cleanup after opening

    @Test("Unchanged temp file is removed, replaced one is kept")
    func removeIfUnchanged() throws {
        let dir = try makeScratchDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("opened.pdf", isDirectory: false)
        try Data("x".utf8).write(to: file)
        let captured = try #require(AttachmentFile.modificationDate(of: file))

        // Touched after capture: must survive.
        try FileManager.default.setAttributes(
            [.modificationDate: captured.addingTimeInterval(60)], ofItemAtPath: file.path)
        #expect(AttachmentFile.removeIfUnchanged(file, modifiedAt: captured) == false)
        #expect(FileManager.default.fileExists(atPath: file.path))

        // Unchanged since capture: removed.
        let recaptured = try #require(AttachmentFile.modificationDate(of: file))
        #expect(AttachmentFile.removeIfUnchanged(file, modifiedAt: recaptured) == true)
        #expect(!FileManager.default.fileExists(atPath: file.path))

        // Already gone: nothing removed, no crash.
        #expect(AttachmentFile.removeIfUnchanged(file, modifiedAt: recaptured) == false)
    }

    @Test("Scheduled cleanup removes the temp file after the delay")
    func scheduledCleanup() async throws {
        let dir = try makeScratchDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("opened.pdf", isDirectory: false)
        try Data("x".utf8).write(to: file)

        AttachmentFile.scheduleTemporaryCleanup(of: file, delay: .milliseconds(100))
        try? await Task.sleep(for: .milliseconds(700))

        #expect(!FileManager.default.fileExists(atPath: file.path))
    }
}
