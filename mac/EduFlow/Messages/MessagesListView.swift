import SwiftUI

/// Nachrichten als einspaltige Liste (kompakt, 400px): Suche plus
/// Typfilter oben, darunter die Liste. Antippen öffnet den Thread
/// als eigene Ansicht mit Zurück-Button.
public struct MessagesView: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.uberAccent) private var accent
    @State private var vm: MessagesViewModel
    /// Nur die Eingabe; das Suchfeld selbst ist von uns gezeichnet
    /// (`UberSearchField`, kein `NSSearchField`).
    @State private var searchText = ""
    /// Absender-Auswahl aufgeklappt.
    @State private var senderMenuOpen = false
    private let onThread: (MessageHeader) -> Void
    private let onCompose: () -> Void
    private let onSessionExpired: () -> Void

    public init(
        store: TokenStore,
        onThread: @escaping (MessageHeader) -> Void,
        onCompose: @escaping () -> Void,
        onSessionExpired: @escaping () -> Void
    ) {
        _vm = State(initialValue: MessagesViewModel(store: store))
        self.onThread = onThread
        self.onCompose = onCompose
        self.onSessionExpired = onSessionExpired
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            PageHead(
                "Messages",
                stats: vm.visibleItems.isEmpty ? nil : messageStats
            )
            searchbar
            if let marked = vm.markedMessage {
                Notice(marked)
            }
            if let error = vm.error, vm.visibleItems.isEmpty {
                ErrorView(message: error.message) {
                    Task { await vm.load(onSessionExpired: onSessionExpired) }
                }
            } else {
                listPane
            }
        }
        .padding(20)
        .background(EduFlowPalette.canvas(scheme))
        .navigationTitle(NSLocalizedString("messages_nav_list", value: "Messages", comment: "Nachrichten: Titel"))
        .task { await vm.load(onSessionExpired: onSessionExpired) }
        // Live-Suche: erst ab drei Buchstaben, dann entprellt nach 300 ms
        // nachladen (Tippen soll nicht bei jedem Zeichen einen Request auslösen).
        .onChange(of: searchText) { _, newValue in
            Task { await vm.searchLive(newValue, onSessionExpired: onSessionExpired) }
        }
    }

    /// Kopf-Statistik: Gesamtzahl plus Ungelesene (lokal getrackt).
    private var messageStats: String {
        let total = String(format: NSLocalizedString("messages_count", value: "%d messages", comment: "Nachrichten: Anzahl"), vm.visibleItems.count)
        guard vm.unreadCount > 0 else {
            return total
        }
        return total + " · " + String(format: NSLocalizedString("messages_unread_count", value: "%d unread", comment: "Nachrichten: Anzahl ungelesen"), vm.unreadCount)
    }

    // MARK: - Suchleiste (`.searchbar`, eigenes Suchfeld + eigene Knöpfe)

    private var searchbar: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                // Selbst gezeichnetes Suchfeld: Lupe, Kreuz und Fokus-Ring
                // kommen aus `UberSearchField`, damit die Leiste in allen
                // Ansichten genau so aussieht wie im Web.
                UberSearchField(
                    text: $searchText,
                    prompt: NSLocalizedString("messages_search_placeholder", value: "Search messages and senders", comment: "Nachrichten: Suche Platzhalter")
                )
                .frame(maxWidth: 320)
                // Absender-Filter als eigene Pille, kein System-Menü.
                senderFilter
            }
            .padding(.vertical, 6)
            .padding(.horizontal, 8)
            .background(EduFlowPalette.card(scheme))
            .clipShape(.capsule)
            .overlay {
                Capsule().stroke(EduFlowPalette.borderStrong(scheme), lineWidth: 1)
            }
            HStack(spacing: 8) {
                IconButton(
                    icon: "arrow.clockwise",
                    label: NSLocalizedString("messages_action_reload", value: "Reload", comment: "Nachrichten: neu laden")
                ) {
                    Task { await vm.load(refresh: true, onSessionExpired: onSessionExpired) }
                }
                IconButton(
                    icon: "envelope.open",
                    label: NSLocalizedString("messages_action_mark_read", value: "Mark all as read", comment: "Nachrichten: alle als gelesen")
                ) {
                    Task { await vm.markAllRead(onSessionExpired: onSessionExpired) }
                }
                Spacer()
                // Typfilter als eigene Pillenleiste (wie Android), damit
                // keine native Menü-Optik durchschimmert.
                typePills
                Spacer()
                IconButton(
                    icon: "plus",
                    label: NSLocalizedString("messages_nav_compose", value: "New message", comment: "Nachrichten: Verfassen-Titel"),
                    action: onCompose
                )
            }
            // Local toggles (like Android's chips, but combinable here
            // instead of mutually exclusive): no reload, `visibleItems`
            // in the view model applies them together with the sender
            // filter on the already loaded list.
            HStack(spacing: 8) {
                filterTogglePill(
                    title: NSLocalizedString("messages_filter_unread", value: "Unread", comment: "Nachrichten: Filter ungelesen"),
                    isOn: vm.unreadOnly
                ) {
                    vm.unreadOnly.toggle()
                }
                filterTogglePill(
                    title: NSLocalizedString("messages_filter_files", value: "With files", comment: "Nachrichten: Filter mit Dateien"),
                    isOn: vm.withFilesOnly
                ) {
                    vm.withFilesOnly.toggle()
                }
                Spacer()
            }
        }
    }

    /// Toggle pill for the local unread / with-files filters. Styled
    /// like the selected type pill (accent fill) when on, surface fill
    /// with a border when off.
    private func filterTogglePill(title: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(UberFont.text(12, weight: .semibold))
                .foregroundStyle(isOn ? accent.resolvedInk(scheme) : EduFlowPalette.inkMuted(scheme))
                .padding(.vertical, 5)
                .padding(.horizontal, 10)
                .background(isOn ? accent.resolved(scheme) : EduFlowPalette.surface2(scheme))
                .clipShape(.capsule)
                .overlay {
                    Capsule().stroke(isOn ? Color.clear : EduFlowPalette.border(scheme), lineWidth: 1)
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(isOn ? [.isSelected] : [])
    }

    /// Empty-list text (Android wording for the specific kinds). The
    /// decision lives in `MessagesViewModel.emptyStateKind`: specific
    /// claims only when no more pages are unloaded, generic otherwise
    /// (with the load-more button below offering the next page).
    private var listEmptyText: String {
        switch vm.emptyStateKind {
        case .allRead:
            return NSLocalizedString("messages_empty_unread", value: "All read. Well done.", comment: "Nachrichten: leer, alles gelesen")
        case .noMessagesWithFiles:
            return NSLocalizedString("messages_empty_files", value: "No messages with files.", comment: "Nachrichten: leer, keine Dateien")
        case .generic:
            return NSLocalizedString("messages_empty", value: "No messages.", comment: "Nachrichten: leer")
        }
    }

    /// Shared load-more action for the non-empty list and for a filtered
    /// list that is empty on the loaded page(s) only.
    private var loadMoreButton: some View {
        PillButton(vm.isLoadingMore ? NSLocalizedString("common_loading", value: "Loading …", comment: "Laden läuft") : String(format: NSLocalizedString("messages_load_more", value: "Load more (%d/%d)", comment: "Nachrichten: mehr laden"), vm.visibleItems.count, vm.total), style: .smallLight) {
            Task { await vm.loadMore(onSessionExpired: onSessionExpired) }
        }
        .disabled(vm.isLoadingMore)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }

    /// Absender einschränken. Eigene Pille mit eigenem Popover — bewusst
    /// kein `Menu`: dessen Label setzt die Schrift selbst und wird im Dark
    /// Mode schwarz. Die Auswahl hier nutzt dieselben Farben wie die Seite.
    private var senderFilter: some View {
        Button { senderMenuOpen = true } label: {
            HStack(spacing: 6) {
                Image(systemName: "person")
                    .font(.system(size: 12, weight: .semibold))
                Text(senderLabel)
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.system(size: 9, weight: .bold))
            }
            .font(UberFont.text(13, weight: .semibold))
            .foregroundStyle(vm.sender.isEmpty ? EduFlowPalette.inkMuted(scheme) : accent.resolvedInk(scheme))
            .padding(.vertical, 7)
            .padding(.horizontal, 12)
            .background(vm.sender.isEmpty ? EduFlowPalette.surface2(scheme) : accent.resolved(scheme))
            .clipShape(.capsule)
            .overlay {
                Capsule().stroke(vm.sender.isEmpty ? EduFlowPalette.border(scheme) : .clear, lineWidth: 1)
            }
        }
        .buttonStyle(.plain)
        .fixedSize()
        .help(NSLocalizedString("messages_sender_filter", value: "Filter by sender", comment: "Nachrichten: Absenderfilter"))
        .popover(isPresented: $senderMenuOpen, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: 6) {
                Text(NSLocalizedString("messages_sender_filter", value: "Filter by sender", comment: "Nachrichten: Absenderfilter"))
                    .font(UberFont.text(12, weight: .bold))
                    .foregroundStyle(EduFlowPalette.inkMuted(scheme))
                    .padding(.bottom, 2)
                senderOption("", NSLocalizedString("messages_sender_all", value: "All senders", comment: "Nachrichten: alle Absender"))
                ForEach(vm.senders, id: \.self) { sender in
                    senderOption(sender, sender)
                }
                if vm.senders.isEmpty {
                    Text(NSLocalizedString("messages_sender_none", value: "No sender loaded yet.", comment: "Nachrichten: keine Absender"))
                        .font(UberFont.text(12))
                        .foregroundStyle(EduFlowPalette.inkDim(scheme))
                }
            }
            .padding(12)
            .frame(width: 220, alignment: .leading)
            .background(EduFlowPalette.card(scheme))
        }
    }

    private var senderLabel: String {
        vm.sender.isEmpty
            ? NSLocalizedString("messages_sender_all", value: "All senders", comment: "Nachrichten: alle Absender")
            : vm.sender
    }

    private func senderOption(_ value: String, _ title: String) -> some View {
        let selected = vm.sender == value
        return Button {
            vm.sender = value
            senderMenuOpen = false
            Task { await vm.load(onSessionExpired: onSessionExpired) }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: selected ? "checkmark" : "person")
                    .font(.system(size: 11, weight: .bold))
                    .frame(width: 14)
                Text(title)
                    .font(UberFont.text(13, weight: .semibold))
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .foregroundStyle(selected ? accent.resolvedInk(scheme) : EduFlowPalette.ink(scheme))
            .padding(.vertical, 6)
            .padding(.horizontal, 9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(selected ? accent.resolved(scheme) : Color.clear)
            .clipShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }

    private var typePills: some View {
        HStack(spacing: 4) {
            ForEach(MessageTypes.all, id: \.self) { type in
                let selected = vm.type == type
                Button {
                    vm.type = type
                    Task { await vm.load(onSessionExpired: onSessionExpired) }
                } label: {
                    Text(MessageTypes.label(type))
                        .font(UberFont.text(12, weight: .semibold))
                        // Auf der ausgewählten Pille die zur Akzentfarbe
                        // passende Schrift (bei schwarzem Akzent im Dark Mode
                        // dunkel auf hellem Grund), sonst die gedämpfte Tinte.
                        .foregroundStyle(selected ? accent.resolvedInk(scheme) : EduFlowPalette.inkMuted(scheme))
                        .padding(.vertical, 5)
                        .padding(.horizontal, 10)
                        .background(selected ? accent.resolved(scheme) : Color.clear)
                        .clipShape(.capsule)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(MessageTypes.label(type))
                .accessibilityAddTraits(selected ? [.isSelected] : [])
            }
        }
        .padding(.vertical, 2)
        .padding(.horizontal, 4)
        .background(EduFlowPalette.surface2(scheme))
        .overlay {
            Capsule().stroke(EduFlowPalette.border(scheme), lineWidth: 1)
        }
        .clipShape(.capsule)
    }

    // MARK: - Liste (`.mail-list-pane`)

    private var listPane: some View {
        ScrollView {
            ScrollOffsetSentinel()
            LazyVStack(spacing: 8) {
                // Offline-Hinweis über der Liste: die Nachrichten selbst
                // bleiben sichtbar, nur ihre Herkunft wird benannt.
                if vm.cachedAt != nil {
                    OfflineNotice(savedAt: vm.cachedAt)
                        .padding(.horizontal, 6)
                        .padding(.top, 6)
                }
                if vm.isLoading && vm.visibleItems.isEmpty {
                    ProgressView()
                        .controlSize(.large)
                        .frame(maxWidth: .infinity)
                        .padding(48)
                } else if vm.visibleItems.isEmpty {
                    Text(listEmptyText)
                        .font(UberFont.text(15))
                        .foregroundStyle(EduFlowPalette.inkMuted(scheme))
                        .frame(maxWidth: .infinity)
                        .padding(48)
                    // The filter may only empty the loaded page(s):
                    // keep the next page reachable instead of dead-ending.
                    if vm.canLoadMore {
                        loadMoreButton
                    }
                } else {
                    ForEach(Array(vm.visibleItems.enumerated()), id: \.element.id) { index, message in
                        MessageRow(
                            message: message,
                            unread: vm.isUnread(message),
                            selected: false
                        ) {
                            vm.markSeen(message.id)
                            onThread(message.header)
                        }
                        .riseIn(delay: Double(min(index, 8)) * 0.06)
                    }
                    if vm.canLoadMore {
                        loadMoreButton
                    }
                }
            }
            .padding(2)
        }
        .refreshable {
            await vm.load(refresh: true, onSessionExpired: onSessionExpired)
        }
        .onRefreshCommand {
            Task { await vm.load(refresh: true, onSessionExpired: onSessionExpired) }
        }
    }
}

/// Icon-Aktionen nutzen die gemeinsame Schnittstelle aus Paket 1
/// (`IconButton` in `Views/CommonViews.swift`: Kreis-Hover, Fokus-Ring,
/// VoiceOver-Name, Tooltip) — keine eigene Button-API.
