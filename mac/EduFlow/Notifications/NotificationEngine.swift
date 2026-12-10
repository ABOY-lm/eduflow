import Foundation

/// Poller der Hinweise (kein UI, keine Verdrahtung — das ist Welle 2).
///
/// Holt je Kategorie die neuesten Einträge über den bestehenden
/// `APIClient` (Repository-Schicht), vergleicht die Kennungen mit der
/// gespeicherten Baseline und meldet **pro neuem Eintrag genau einen**
/// lokalen Hinweis. Ein Lauf je Kategorie ist best effort: fällt eine
/// Route aus, melden die anderen weiter und die Baseline dieser
/// Kategorie bleibt unangetastet (sonst käme beim nächsten Lauf alles
/// als „neu“).
public struct NotificationEngine: Sendable {
    /// Wie Android: die neuesten 30 Einträge je Kategorie.
    public static let pageSize = 30

    private let client: APIClient
    private let deliverer: NotificationDelivering
    private let baseline: NotificationBaselineStore
    private let categories: NotificationCategories

    /// - Parameters:
    ///   - categories: Welche Kategorien melden dürfen (Standard: alle).
    ///     Eine abgeschaltete Kategorie schreibt ihre Baseline trotzdem
    ///     fort — beim Wiedereinschalten kommt dann kein Schwall alter
    ///     Einträge.
    public init(
        client: APIClient,
        deliverer: NotificationDelivering = SystemNotificationDeliverer(),
        baseline: NotificationBaselineStore = NotificationBaselineStore(),
        categories: NotificationCategories = .all
    ) {
        self.client = client
        self.deliverer = deliverer
        self.baseline = baseline
        self.categories = categories
    }

    // MARK: - Freigabe

    /// Status ohne Nachfrage (z.B. für eine spätere Einstellungsseite).
    public func authorizationStatus() async -> NotificationAuthorization {
        await deliverer.authorizationStatus()
    }

    /// Einmalige Anfrage beim Benutzer; meldet, ob Hinweise erlaubt sind.
    @discardableResult
    public func requestAuthorization() async -> Bool {
        await deliverer.requestAuthorization()
    }

    // MARK: - Pollen

    /// Einen Lauf ausführen und die eingereihten Hinweise zurückgeben
    /// (leer heißt: nichts Neues, erster Lauf oder keine Freigabe).
    @discardableResult
    public func poll() async -> [NotificationPayload] {
        let allowed = await deliverer.authorizationStatus().allowsDelivery
        var posted: [NotificationPayload] = []
        posted.append(contentsOf: await pollMessages(allowed: allowed))
        posted.append(contentsOf: await pollHomework(allowed: allowed))
        posted.append(contentsOf: await pollGrades(allowed: allowed))
        return posted
    }

    // MARK: - Kategorien

    private func pollMessages(allowed: Bool) async -> [NotificationPayload] {
        guard
            let page = try? await MessagesRepository(client: client)
                .list(limit: Self.pageSize)
        else { return [] }
        let items = page.items.filter { $0.id > 0 }
        let known = baseline.messageIDs()
        var payloads: [NotificationPayload] = []
        if allowed, categories.contains(.messages), let known {
            for item in items where !known.contains(item.id) {
                payloads.append(messagePayload(item))
            }
        }
        baseline.saveMessageIDs(items.map(\.id))
        for payload in payloads {
            await deliverer.deliver(payload)
        }
        return payloads
    }

    private func pollHomework(allowed: Bool) async -> [NotificationPayload] {
        guard
            let page = try? await HomeworkRepository(client: client)
                .list(limit: Self.pageSize)
        else { return [] }
        let items = page.items.filter { $0.id > 0 }
        let known = baseline.homeworkIDs()
        var payloads: [NotificationPayload] = []
        if allowed, categories.contains(.homework), let known {
            for item in items where !known.contains(item.id) {
                payloads.append(homeworkPayload(item))
            }
        }
        baseline.saveHomeworkIDs(items.map(\.id))
        for payload in payloads {
            await deliverer.deliver(payload)
        }
        return payloads
    }

    private func pollGrades(allowed: Bool) async -> [NotificationPayload] {
        guard
            let page = try? await GradesRepository(client: client)
                .list(limit: Self.pageSize)
        else { return [] }
        // Noten-IDs sind je nach Quelle Zahlen oder Zeichenketten; die
        // rohe Kennung ist die stabile Form. Ohne Kennung lässt sich
        // nichts vergleichen, solche Einträge fallen raus.
        let items = page.items.filter { !($0.id?.raw ?? "").isEmpty }
        let known = baseline.gradeIDs()
        var payloads: [NotificationPayload] = []
        if allowed, categories.contains(.grades), let known {
            for item in items where !known.contains(item.id?.raw ?? "") {
                payloads.append(gradePayload(item))
            }
        }
        baseline.saveGradeIDs(items.compactMap { $0.id?.raw })
        for payload in payloads {
            await deliverer.deliver(payload)
        }
        return payloads
    }

    // MARK: - Texte

    private func messagePayload(_ item: MessageDTO) -> NotificationPayload {
        let title = item.author.trimmingCharacters(in: .whitespacesAndNewlines)
        return NotificationPayload(
            id: "de.eduflow.notification.message.\(item.id)",
            title: title.isEmpty ? NotificationStrings.newMessageTitle : title,
            body: Self.messageLine(item.text),
            category: .messages,
            itemID: String(item.id)
        )
    }

    private func homeworkPayload(_ item: HomeworkDTO) -> NotificationPayload {
        var body = item.title.trimmingCharacters(in: .whitespacesAndNewlines)
        if body.isEmpty {
            body = item.subject.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if body.isEmpty {
            body = item.typeLabel.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return NotificationPayload(
            id: "de.eduflow.notification.homework.\(item.id)",
            title: NotificationStrings.newHomeworkTitle,
            body: body,
            category: .homework,
            itemID: String(item.id)
        )
    }

    private func gradePayload(_ item: GradeDTO) -> NotificationPayload {
        let subject = (item.subject ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let grade = (item.gradeDisplay ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        var body = grade
        if !subject.isEmpty {
            body = grade.isEmpty ? subject : "\(subject): \(grade)"
        }
        if body.isEmpty {
            body = (item.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return NotificationPayload(
            id: "de.eduflow.notification.grade.\(item.id?.raw ?? "")",
            title: NotificationStrings.newGradeTitle,
            body: body,
            category: .grades,
            itemID: item.id?.raw ?? ""
        )
    }

    /// Erste Zeile des Nachrichtentexts, gekürzt wie unter Android
    /// (120 Zeichen); ohne Text bleibt ein neutraler Satz.
    static func messageLine(_ text: String) -> String {
        let first = text.split(separator: "\n", omittingEmptySubsequences: false)
            .first.map(String.init) ?? ""
        let clean = first.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return NotificationStrings.newMessageFallback }
        return clean.count > 120 ? String(clean.prefix(120)) : clean
    }
}
