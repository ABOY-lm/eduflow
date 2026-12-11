import SwiftUI

/// Verfassen-Ansicht (Paket B): Empfängersuche, Mehrfachauswahl, Senden.
public struct ComposeView: View {
    @Environment(\.colorScheme) private var scheme
    @State private var vm: ComposeViewModel
    private let onSent: () -> Void
    private let onSessionExpired: () -> Void

    public init(
        store: TokenStore,
        onSent: @escaping () -> Void,
        onSessionExpired: @escaping () -> Void
    ) {
        _vm = State(initialValue: ComposeViewModel(store: store))
        self.onSent = onSent
        self.onSessionExpired = onSessionExpired
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                PageHead("New message")
                UberCard {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(String(format: NSLocalizedString("messages_recipients_chosen", value: "Recipients (%d selected)", comment: "Nachrichten: Empfängerzahl"), vm.selected.count))
                            .font(UberFont.text(12, weight: .bold))
                            .foregroundStyle(EduFlowPalette.inkMuted(scheme))
                        UberSearchField(
                            text: $vm.search,
                            prompt: NSLocalizedString("Search", value: "Search", comment: "Nachrichten: Empfängersuche Platzhalter")
                        )
                        if vm.recipientsCachedAt != nil {
                            OfflineNotice(savedAt: vm.recipientsCachedAt)
                        }
                        if vm.isLoading {
                            ProgressView()
                                .frame(maxWidth: .infinity)
                        } else {
                            ForEach(vm.filtered, id: \.id) { recipient in
                                UberCheckRow(isOn: vm.selected.contains(recipient.id)) {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(recipient.name)
                                                .font(UberFont.text(14, weight: .medium))
                                            if !recipient.detail.isEmpty {
                                                Text(recipient.detail)
                                                    .font(UberFont.text(12))
                                                    .foregroundStyle(EduFlowPalette.inkMuted(scheme))
                                            }
                                        }
                                        Spacer()
                                        // `kind` ist ein stabiler API-Wert ("teacher"/"student"), kein Text – der
                                            // Klartext kommt aus dem Katalog, sonst stünde hier das deutsche
                                            // "Lehrer" unübersetzt in einer englischen Oberfläche.
                                            Text(NSLocalizedString(recipient.kind == "teacher" ? "messages_role_teacher" : "messages_role_student",
                                                                  value: recipient.kind == "teacher" ? "Teacher" : "Student",
                                                                  comment: "Messages: recipient role"))
                                            .font(UberFont.text(12))
                                            .foregroundStyle(EduFlowPalette.inkMuted(scheme))
                                    }
                                } action: {
                                    vm.toggle(recipient.id)
                                }
                            }
                            if vm.canLoadMoreRecipients {
                                PillButton(vm.isLoadingMoreRecipients ? NSLocalizedString("common_loading", value: "Loading …", comment: "Laden läuft") : String(format: NSLocalizedString("messages_load_more", value: "Load more (%d/%d)", comment: "Nachrichten: mehr laden"), vm.recipients.count, vm.recipientTotal), style: .smallLight) {
                                    Task { await vm.loadMoreRecipients(onSessionExpired: onSessionExpired) }
                                }
                                .disabled(vm.isLoadingMoreRecipients)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                            }
                        }
                    }
                }
                UberCard {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Text")
                            .font(UberFont.text(12, weight: .bold))
                            .foregroundStyle(EduFlowPalette.inkMuted(scheme))
                        TextEditor(text: $vm.body)
                            .font(UberFont.text(14))
                            .frame(minHeight: 120)
                        HStack {
                            Spacer()
                            Text(verbatim: "\(vm.bodyUTF16Count)/\(ComposeViewModel.bodyMaxLength)")
                                .font(UberFont.text(12))
                                .foregroundStyle(vm.isBodyOverLimit ? EduFlowPalette.red : EduFlowPalette.inkMuted(scheme))
                        }
                        if vm.isBodyOverLimit {
                            Text(NSLocalizedString("compose_body_too_long", value: "Message is too long (maximum 5,000 characters).", comment: "Messages: compose body too long"))
                                .font(UberFont.text(12))
                                .foregroundStyle(EduFlowPalette.red)
                        }
                    }
                }
                if let error = vm.error {
                    Notice(error.message)
                }
                PillButton(vm.isSending ? NSLocalizedString("Sendet …", value: "Sending …", comment: "Messages: sending") : NSLocalizedString("Senden", value: "Send", comment: "Messages: send action")) {
                    Task {
                        if await vm.send(onSessionExpired: onSessionExpired) {
                            onSent()
                        }
                    }
                }
                .disabled(!vm.canSend)
            }
            .padding(20)
            .frame(maxWidth: 800)
            .frame(maxWidth: .infinity)
        }
        .background(EduFlowPalette.canvas(scheme))
        .navigationTitle(NSLocalizedString("New message", value: "New message", comment: "Nachrichten: Verfassen-Titel"))
        .task { await vm.load(onSessionExpired: onSessionExpired) }
    }
}
