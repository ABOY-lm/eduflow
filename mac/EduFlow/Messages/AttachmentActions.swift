import AppKit
import Foundation

/// Pure attachment file handling (headless-testable): filename sanitization,
/// save-target resolution and moving a downloaded temp file to its chosen
/// destination. AppKit touchpoints (`NSWorkspace.open`) are thin wrappers at
/// the bottom; `NSSavePanel` presentation lives in the view.
public enum AttachmentFile {

    // MARK: - Filename sanitization

    /// Fallback for names that are empty or only dots/underscores after
    /// cleaning. Kept identical to the pre-existing
    /// `MessagesRepository.safeFilename` fallback (pinned by MessageTests).
    public static func fallbackName(index: Int) -> String {
        "Datei \(index + 1)"
    }

    /// Sanitizes an attachment name for use as a single file name: path
    /// separators (`/`, `\`, `:`) become `_` so traversal sequences collapse
    /// into one harmless component, control characters are dropped, and the
    /// result is trimmed and capped at 120 characters (extension preserved).
    /// Empty or dot-only results fall back to `fallbackName(index:)`.
    public static func sanitizedFilename(_ name: String, index: Int) -> String {
        var clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        for separator in ["/", "\\", ":"] {
            clean = clean.replacingOccurrences(of: separator, with: "_")
        }
        var scalars = String.UnicodeScalarView()
        for scalar in clean.unicodeScalars
        where !CharacterSet.controlCharacters.contains(scalar) {
            scalars.append(scalar)
        }
        clean = String(scalars).trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.isEmpty || clean.allSatisfy({ $0 == "." || $0 == "_" }) {
            return fallbackName(index: index)
        }
        if clean.count > 120 {
            clean = truncated(clean, index: index)
        }
        return clean
    }

    private static func truncated(_ clean: String, index: Int) -> String {
        let maxLength = 120
        let ext = (clean as NSString).pathExtension
        guard !ext.isEmpty, ext.count <= 16 else {
            let prefix = String(clean.prefix(maxLength))
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if prefix.isEmpty || prefix.allSatisfy({ $0 == "." || $0 == "_" }) {
                return fallbackName(index: index)
            }
            return prefix
        }
        let suffix = "." + ext
        let budget = maxLength - suffix.count
        let base = String(clean.dropLast(suffix.count).prefix(budget))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if base.isEmpty || base.allSatisfy({ $0 == "." || $0 == "_" }) {
            return fallbackName(index: index)
        }
        return base + suffix
    }

    // MARK: - Save targets

    /// Save URL inside `directory` using the sanitized suggested name.
    public static func saveTarget(in directory: URL, suggestedName: String, index: Int) -> URL {
        directory.appendingPathComponent(
            sanitizedFilename(suggestedName, index: index), isDirectory: false)
    }

    /// Re-derives a safe save URL from a panel-returned URL: the directory is
    /// standardized and the final component is sanitized again, so a name
    /// edited in the panel can never escape the chosen folder or traverse.
    public static func saveTarget(fromPanelURL panelURL: URL, index: Int) -> URL {
        let directory = panelURL.deletingLastPathComponent().standardizedFileURL
        return saveTarget(in: directory, suggestedName: panelURL.lastPathComponent, index: index)
    }

    /// User's Downloads directory (default for the save panel, like Android).
    public static func downloadsDirectory() -> URL? {
        FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
    }

    // MARK: - Moving the downloaded temp file

    /// Moves a downloaded temp file to its chosen destination, replacing an
    /// existing file there (the save panel already asked about overwriting).
    /// The temp file is always removed afterwards — on success by the move,
    /// on failure by the `defer` — so no temp file is left behind. A partial
    /// destination from a failed move is removed before rethrowing.
    public static func saveDownloadedFile(at tempURL: URL, to targetURL: URL) throws {
        defer { try? FileManager.default.removeItem(at: tempURL) }
        guard tempURL != targetURL else { return }
        if FileManager.default.fileExists(atPath: targetURL.path) {
            try FileManager.default.removeItem(at: targetURL)
        }
        do {
            try FileManager.default.moveItem(at: tempURL, to: targetURL)
        } catch {
            try? FileManager.default.removeItem(at: targetURL)
            throw error
        }
    }

    // MARK: - Temp cleanup after opening

    /// Content modification date of a file, if readable. Deliberately stats
    /// the file fresh: `URL.resourceValues` caches per URL instance and would
    /// hide a replacement of the file behind the same URL.
    public static func modificationDate(of url: URL) -> Date? {
        try? FileManager.default.attributesOfItem(atPath: url.path)[.modificationDate] as? Date
    }

    /// Removes `url` only if it still carries the captured modification date
    /// (i.e. it was not replaced by a newer download of the same name in the
    /// meantime). Returns whether the file is gone afterwards.
    @discardableResult
    public static func removeIfUnchanged(_ url: URL, modifiedAt: Date) -> Bool {
        guard let current = modificationDate(of: url), current == modifiedAt else {
            return false
        }
        try? FileManager.default.removeItem(at: url)
        return !FileManager.default.fileExists(atPath: url.path)
    }

    /// Schedules removal of a handed-off temp file after a grace delay, so
    /// the receiving app has time to read it. Files replaced by a newer
    /// download in the meantime are left alone (see `removeIfUnchanged`).
    public static func scheduleTemporaryCleanup(
        of url: URL, delay: Duration = .seconds(30)
    ) {
        guard let modifiedAt = modificationDate(of: url) else {
            try? FileManager.default.removeItem(at: url)
            return
        }
        Task {
            try? await Task.sleep(for: delay)
            _ = removeIfUnchanged(url, modifiedAt: modifiedAt)
        }
    }

    // MARK: - AppKit hand-off

    /// Hands the file to the app registered for its type. Returns whether
    /// LaunchServices accepted the request.
    @MainActor
    public static func openWithDefaultApp(_ url: URL) -> Bool {
        NSWorkspace.shared.open(url)
    }
}
