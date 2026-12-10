import AppKit
import SwiftUI

/// Detail-Ansicht (`.mail-detail`): Kopf mit Likes-Umschalter, Meta,
/// Text, Dateien, Antworten und Antwort-Editor.
public struct ThreadDetail: View {
    @Environment(\.colorScheme) var scheme
    @Environment(\.uberAccent) var accent
    @State private var showLikes = false
    /// Index, whose downloaded temp file (`vm.downloadedFile`) is actionable.
    @State private var downloadedIndex: Int?
    /// Index currently being saved (copy to the chosen location runs async).
    @State private var busyIndex: Int?
    /// Per-attachment outcome shown under its row (saved/opened/failed).
    @State private var statuses: [Int: AttachmentStatus] = [:]
    let message: MessageHeader
    @Bindable var vm: ThreadViewModel
    let onSessionExpired: () -> Void

    public init(message: MessageHeader, vm: ThreadViewModel, onSessionExpired: @escaping () -> Void) {
        self.message = message
        self.vm = vm
        self.onSessionExpired = onSessionExpired
    }

    /// Leerer Autor → lokalisiert „(unbekannt)“, nie hartcodiert.
    static func authorName(_ author: String) -> String {
        if author.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return NSLocalizedString("common_unknown_author", value: "(unknown)", comment: "Nachrichten: unbekannter Absender")
        }
        return author
    }

    /// Leerer Dateiname → nummerierter Fallback, nie leer anzeigen.
    static func attachmentName(_ name: String, index: Int) -> String {
        if name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return String(format: NSLocalizedString("messages_file_fallback", value: "File %d", comment: "Nachrichten: Dateiname-Fallback"), index + 1)
        }
        return name
    }

    /// Outcome of one attachment action, shown under that attachment's row.
    private enum AttachmentStatus {
        case saved(String)
        case opened(String)
        case failed(String)

        var message: String {
            switch self {
            case .saved(let name): return "Saved \(name)"
            case .opened(let name): return "Opened \(name)"
            case .failed(let text): return text
            }
        }

        var isFailure: Bool {
            if case .failed = self { return true }
            return false
        }
    }

    /// Any attachment action (download via the view model or saving) running;
    /// serializes actions so the view model's single download slot stays safe.
    private var isAttachmentBusy: Bool {
        busyIndex != nil || vm.downloadingIndex != nil
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Button("♥ \(vm.thread.summary.likes)") {
                    showLikes.toggle()
                }
                .font(UberFont.text(13, weight: .bold))
                .padding(.vertical, 10)
                .padding(.horizontal, 18)
                .background(showLikes ? accent.resolved(scheme) : EduFlowPalette.card(scheme))
                .foregroundStyle(showLikes ? accent.resolvedInk(scheme) : EduFlowPalette.ink(scheme))
                .clipShape(.capsule)
                .overlay {
                    if !showLikes {
                        Capsule().stroke(EduFlowPalette.borderStrong(scheme), lineWidth: 1)
                    }
                }
                .buttonStyle(.plain)
                if vm.thread.cached {
                    Text("Cached")
                        .font(UberFont.text(12))
                        .foregroundStyle(EduFlowPalette.inkMuted(scheme))
                }
                Spacer()
            }
            if showLikes {
                likesList
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        Text(verbatim: ThreadDetail.authorName(message.author))
                            .font(UberFont.text(15, weight: .bold))
                        Spacer()
                        Text(message.timestamp)
                            .font(UberFont.text(13))
                            .foregroundStyle(EduFlowPalette.inkMuted(scheme))
                    }
                    Text(message.text)
                        .font(UberFont.text(15))
                        .lineSpacing(4)
                        .textSelection(.enabled)
                }
            }
            if !message.attachmentNames.isEmpty {
                Text("Files")
                    .font(UberFont.text(14, weight: .heavy))
                VStack(spacing: 8) {
                    ForEach(message.attachmentNames.indices, id: \.self) { index in
                        let displayName = ThreadDetail.attachmentName(message.attachmentNames[index], index: index)
                        let isDownloaded = downloadedIndex == index && vm.downloadedFile != nil
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 10) {
                                Text(verbatim: displayName)
                                    .font(UberFont.text(14, weight: .semibold))
                                Spacer()
                                if vm.downloadingIndex == index {
                                    ProgressView()
                                        .controlSize(.small)
                                    Text("Downloading …")
                                        .font(UberFont.text(12))
                                        .foregroundStyle(EduFlowPalette.inkMuted(scheme))
                                } else if !isDownloaded {
                                    Button("Load") {
                                        loadAttachment(index: index, displayName: displayName)
                                    }
                                    .buttonStyle(UberButtonStyle(.smallLight))
                                    .hoverLift()
                                    .disabled(isAttachmentBusy)
                                    .accessibilityLabel(Text("Load attachment \(displayName)"))
                                }
                            }
                            if isDownloaded, let file = vm.downloadedFile {
                                HStack(spacing: 8) {
                                    if busyIndex == index {
                                        ProgressView()
                                            .controlSize(.small)
                                        Text("Saving …")
                                            .font(UberFont.text(12))
                                            .foregroundStyle(EduFlowPalette.inkMuted(scheme))
                                    } else {
                                        Button("Open") {
                                            openLoadedAttachment(index: index, displayName: displayName)
                                        }
                                        .buttonStyle(UberButtonStyle(.smallLight))
                                        .hoverLift()
                                        .disabled(isAttachmentBusy)
                                        .accessibilityLabel(Text("Open attachment \(displayName)"))
                                        Button("Save…") {
                                            saveLoadedAttachment(index: index, displayName: displayName)
                                        }
                                        .buttonStyle(UberButtonStyle(.smallLight))
                                        .hoverLift()
                                        .disabled(isAttachmentBusy)
                                        .accessibilityLabel(Text("Save attachment \(displayName)"))
                                        ShareLink(NSLocalizedString("Share downloaded file", value: "Share downloaded file", comment: "UI-Literal"), item: file)
                                            .font(UberFont.text(12, weight: .semibold))
                                            .disabled(isAttachmentBusy)
                                    }
                                }
                            }
                            if let status = statuses[index] {
                                Text(verbatim: status.message)
                                    .font(UberFont.text(12))
                                    .foregroundStyle(status.isFailure ? EduFlowPalette.red : EduFlowPalette.inkMuted(scheme))
                            }
                        }
                        .padding(.vertical, 10)
                        .padding(.horizontal, 14)
                        .background(EduFlowPalette.card(scheme))
                        .clipShape(.rect(cornerRadius: 12))
                        .overlay {
                            RoundedRectangle(cornerRadius: 12)
                                .stroke(EduFlowPalette.border(scheme), lineWidth: 1)
                        }
                    }
                }
            }
            if !vm.thread.replies.isEmpty {
                Text(String(format: NSLocalizedString("messages_replies_count", value: "Replies (%d)", comment: "Nachrichten: Antwortanzahl"), vm.thread.summary.replies))
                    .font(UberFont.text(14, weight: .heavy))
                VStack(spacing: 8) {
                    ForEach(vm.thread.replies.indices, id: \.self) { index in
                        let reply = vm.thread.replies[index]
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(reply.name ?? "?")
                                    .font(UberFont.text(13, weight: .bold))
                                Spacer()
                                Text(reply.date ?? "")
                                    .font(UberFont.text(12))
                                    .foregroundStyle(EduFlowPalette.inkMuted(scheme))
                            }
                            Text(reply.text ?? "")
                                .font(UberFont.text(14))
                        }
                        .padding(.vertical, 10)
                        .padding(.horizontal, 14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(EduFlowPalette.card(scheme))
                        .clipShape(.rect(cornerRadius: 12))
                        .overlay {
                            RoundedRectangle(cornerRadius: 12)
                                .stroke(EduFlowPalette.border(scheme), lineWidth: 1)
                        }
                    }
                }
            }
            Text("Write a reply")
                .font(UberFont.text(14, weight: .heavy))
            TextEditor(text: $vm.replyText)
                .font(UberFont.text(14))
                .frame(minHeight: 60)
                .padding(8)
                .background(EduFlowPalette.card(scheme))
                .clipShape(.rect(cornerRadius: 12))
                .overlay {
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(EduFlowPalette.borderStrong(scheme), lineWidth: 1)
                }
            PillButton(vm.isReplying ? "Sending …" : "Replies") {
                Task { await vm.sendReply(id: message.id, onSessionExpired: onSessionExpired) }
            }
            .disabled(vm.isReplying || vm.replyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            if let error = vm.error {
                Text(error.message)
                    .font(UberFont.text(14))
                    .foregroundStyle(EduFlowPalette.red)
            }
        }
        .padding(.vertical, 22)
        .padding(.horizontal, 22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(EduFlowPalette.card(scheme))
        .clipShape(.rect(cornerRadius: 14))
        .overlay {
            RoundedRectangle(cornerRadius: 14)
                .stroke(EduFlowPalette.border(scheme), lineWidth: 1)
        }
    }

    /// Downloads the attachment to a temp file via the view model (which uses
    /// the short-lived download token, never the bearer token in a URL).
    /// A failure becomes a message on this attachment's row instead of the
    /// thread-wide error, so several files can report independently.
    private func loadAttachment(index: Int, displayName: String) {
        guard !isAttachmentBusy else { return }
        statuses[index] = nil
        downloadedIndex = nil
        Task {
            await vm.download(
                eventId: message.id,
                index: index,
                filename: displayName,
                onSessionExpired: onSessionExpired
            )
            if vm.downloadedFile != nil, vm.error == nil {
                downloadedIndex = index
            } else if let error = vm.error {
                statuses[index] = .failed("Couldn't download \(displayName): \(error.message)")
                vm.error = nil
            }
            // Neither file nor error: the session expired and login takes over.
        }
    }

    /// Hands the downloaded temp file to its default app, then schedules its
    /// removal once the receiving app had a chance to read it.
    private func openLoadedAttachment(index: Int, displayName: String) {
        guard downloadedIndex == index, let file = vm.downloadedFile else { return }
        statuses[index] = nil
        if AttachmentFile.openWithDefaultApp(file) {
            statuses[index] = .opened(file.lastPathComponent)
            AttachmentFile.scheduleTemporaryCleanup(of: file)
        } else {
            statuses[index] = .failed("Couldn't open \(displayName).")
            try? FileManager.default.removeItem(at: file)
        }
        vm.downloadedFile = nil
        downloadedIndex = nil
    }

    /// Lets the user pick the destination with `NSSavePanel` (defaulting to
    /// Downloads and the sanitized attachment name), then moves the temp
    /// file there — the move also removes the temp file. Cancelling the
    /// panel keeps the downloaded file and its actions available.
    private func saveLoadedAttachment(index: Int, displayName: String) {
        guard downloadedIndex == index, let temp = vm.downloadedFile, !isAttachmentBusy else { return }
        let suggested = AttachmentFile.sanitizedFilename(displayName, index: index)
        guard let panelURL = presentSavePanel(suggestedName: suggested) else { return }
        let target = AttachmentFile.saveTarget(fromPanelURL: panelURL, index: index)
        statuses[index] = nil
        busyIndex = index
        Task {
            let result = await Task.detached(priority: .userInitiated) {
                try AttachmentFile.saveDownloadedFile(at: temp, to: target)
            }.result
            switch result {
            case .success:
                statuses[index] = .saved(target.lastPathComponent)
            case .failure:
                statuses[index] = .failed("Couldn't save \(target.lastPathComponent).")
            }
            vm.downloadedFile = nil
            downloadedIndex = nil
            busyIndex = nil
        }
    }

    /// Save panel defaulting to Downloads with the sanitized attachment name.
    private func presentSavePanel(suggestedName: String) -> URL? {
        let panel = NSSavePanel()
        panel.title = "Save Attachment"
        panel.prompt = "Save"
        panel.nameFieldStringValue = suggestedName
        panel.directoryURL = AttachmentFile.downloadsDirectory()
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK else { return nil }
        return panel.url
    }

    private var likesList: some View {
        VStack(alignment: .leading, spacing: 6) {
            if vm.thread.likes.isEmpty {
                Text("No likes.")
                    .font(UberFont.text(14))
                    .foregroundStyle(EduFlowPalette.inkMuted(scheme))
            } else {
                ForEach(vm.thread.likes.indices, id: \.self) { index in
                    HStack {
                        Text(vm.thread.likes[index].name ?? "?")
                            .font(UberFont.text(14, weight: .semibold))
                        Spacer()
                        Text(vm.thread.likes[index].date ?? "")
                            .font(UberFont.text(12))
                            .foregroundStyle(EduFlowPalette.inkMuted(scheme))
                    }
                }
            }
        }
    }
}

/// Thread als eigene Ansicht (Route `.thread`, nutzt das Detail).
public struct ThreadView: View {
    @Environment(\.colorScheme) private var scheme
    @State private var vm: ThreadViewModel
    private let message: MessageHeader
    private let onBack: () -> Void
    private let onSessionExpired: () -> Void

    public init(
        store: TokenStore,
        message: MessageHeader,
        onBack: @escaping () -> Void,
        onSessionExpired: @escaping () -> Void
    ) {
        self.message = message
        self.onBack = onBack
        self.onSessionExpired = onSessionExpired
        _vm = State(initialValue: ThreadViewModel(store: store))
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Button(NSLocalizedString("‹ Back", value: "‹ Back", comment: "UI-Literal")) { onBack() }
                    .font(UberFont.text(13, weight: .bold))
                    .foregroundStyle(EduFlowPalette.inkMuted(scheme))
                    .buttonStyle(.plain)
                // Offline-Hinweis, wenn der Thread aus dem lokalen Cache
                // kommt (Likes und Antworten bleiben lesbar).
                if vm.threadCachedAt != nil {
                    OfflineNotice(savedAt: vm.threadCachedAt)
                }
                ThreadDetail(message: message, vm: vm, onSessionExpired: onSessionExpired)
            }
            .padding(20)
        }
        .background(EduFlowPalette.canvas(scheme))
        .navigationTitle(NSLocalizedString("messages_nav_thread", value: "Thread", comment: "Nachrichten: Thread-Titel"))
        .task { await vm.load(id: message.id, onSessionExpired: onSessionExpired) }
        .refreshable { await vm.load(id: message.id, refresh: true, onSessionExpired: onSessionExpired) }
    }
}
