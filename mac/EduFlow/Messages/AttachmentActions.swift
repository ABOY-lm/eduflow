import AppKit
import Darwin
import Foundation

/// Pure attachment file handling (headless-testable): filename sanitization,
/// save-target resolution and moving a downloaded temp file to its chosen
/// destination. AppKit touchpoints (`NSWorkspace.open`) are thin wrappers at
/// the bottom; `NSSavePanel` presentation lives in the view.
public enum AttachmentFile {

    // MARK: - Filename sanitization

    /// Fallback for names that are empty or only dots/underscores after
    /// cleaning. Localized like the view fallback
    /// `ThreadDetail.attachmentName` (`messages_file_fallback`, pinned by
    /// AttachmentTests / MessageTests).
    public static func fallbackName(index: Int) -> String {
        String(
            format: NSLocalizedString(
                "messages_file_fallback", value: "File %d",
                comment: "Messages: attachment filename fallback"
            ),
            index + 1
        )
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

    /// Re-derives the save URL from a panel-returned URL: the directory is
    /// standardized and the final component is sanitized again. Consent
    /// model, honestly: the panel is the consent point — the user chose this
    /// directory there and was shown the sanitized suggested name. If the
    /// user edits the name into something sanitization changes, the derived
    /// target still stays inside the panel's chosen directory under the
    /// sanitized final component (it can never escape it), and the displayed
    /// (sanitized) name before saving is the name actually written. When the
    /// sanitized name equals the panel name, the target is the panel URL
    /// itself and the panel's overwrite prompt covers it directly.
    public static func saveTarget(fromPanelURL panelURL: URL, index: Int) -> URL {
        let directory = panelURL.deletingLastPathComponent().standardizedFileURL
        return saveTarget(in: directory, suggestedName: panelURL.lastPathComponent, index: index)
    }

    /// User's Downloads directory (default for the save panel, like Android).
    public static func downloadsDirectory() -> URL? {
        FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
    }

    // MARK: - Moving the downloaded temp file

    /// Failures of `saveDownloadedFile` that callers may want to tell apart.
    public enum SaveError: Error, Equatable, Sendable {
        /// Destination exists but is not a regular file (e.g. a directory).
        case destinationNotRegularFile
        /// The atomic rename of the staging file into place failed (POSIX errno).
        case renameFailed(Int32)
    }

    /// Saves a downloaded temp file to its chosen destination WITHOUT ever
    /// destroying data on failure:
    ///
    /// - If source and destination are the same file (`standardizedFileURL`
    ///   comparison, checked before anything else), this is a successful
    ///   no-op and nothing is touched.
    /// - The temp source is first copied to a uniquely named staging file in
    ///   the TARGET directory, then `rename(2)` atomically moves the staging
    ///   file over the target (same directory, so same volume; `rename`
    ///   atomically replaces an existing regular file). The destination is
    ///   never deleted before its replacement is complete.
    /// - If the target exists and is not a regular file (directory, device,
    ///   …), the save fails before touching anything.
    /// - On ANY failure only the staging file is removed: a pre-existing
    ///   destination keeps its contents and the temp source is preserved, so
    ///   the caller can retry. On success the temp source is removed (no
    ///   temp file is left behind after saving).
    ///
    /// The save panel is the consent point for overwriting (see
    /// `saveTarget(fromPanelURL:index:)`); this function only guarantees the
    /// write itself is non-destructive until the rename commits.
    public static func saveDownloadedFile(at tempURL: URL, to targetURL: URL) throws {
        let source = tempURL.standardizedFileURL
        let target = targetURL.standardizedFileURL
        guard source != target else { return }

        let fileManager = FileManager.default
        if fileManager.fileExists(atPath: target.path) {
            let type = try? fileManager.attributesOfItem(atPath: target.path)[.type] as? FileAttributeType
            guard type == .typeRegular else {
                throw SaveError.destinationNotRegularFile
            }
        }

        let directory = target.deletingLastPathComponent()
        let staging = directory.appendingPathComponent(
            ".eduflow-staging-\(UUID().uuidString)", isDirectory: false)
        do {
            try fileManager.copyItem(at: source, to: staging)
        } catch {
            try? fileManager.removeItem(at: staging)
            throw error
        }
        guard Darwin.rename(staging.path, target.path) == 0 else {
            let code = errno
            try? fileManager.removeItem(at: staging)
            throw SaveError.renameFailed(code)
        }
        try? fileManager.removeItem(at: source)
    }

    // MARK: - Temp cleanup

    /// Best-effort removal of a downloaded temp file; returns whether the
    /// file is gone afterwards (already-gone counts as removed). Used when a
    /// download is superseded by a newer one or the view disappears. Files
    /// handed to another app via Open are NOT removed on a timer — a slow or
    /// lazy reader may not have read them yet; they stay for the rest of the
    /// session and the system temp cleanup is the backstop.
    @discardableResult
    public static func removeFileIfPresent(_ url: URL) -> Bool {
        try? FileManager.default.removeItem(at: url)
        return !FileManager.default.fileExists(atPath: url.path)
    }

    // MARK: - AppKit hand-off

    /// Hands the file to the app registered for its type. Returns whether
    /// LaunchServices accepted the request.
    @MainActor
    public static func openWithDefaultApp(_ url: URL) -> Bool {
        NSWorkspace.shared.open(url)
    }
}
