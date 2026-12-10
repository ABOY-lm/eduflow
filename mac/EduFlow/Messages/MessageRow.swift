import SwiftUI

/// Nachrichten-Zeile (`.msg-row`): Absender plus Datum, Betreff (fett,
/// einzeilig), Vorschau (grau, zweizeilig, nur bei Resttext), Tags und
/// Gelesen-Status (Punkt plus „Neu“-Tag bei ungelesen).
/// Ausgewählt mit Tinten-Rahmen auf Fläche 1.
struct MessageRow: View {
    @Environment(\.colorScheme) var scheme
    @State private var hovering = false
    let message: MessageDTO
    let unread: Bool
    let selected: Bool
    let action: () -> Void

    private var author: String {
        let name = message.author.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.isEmpty {
            return NSLocalizedString("common_unknown_author", value: "(unknown)", comment: "Nachrichten: unbekannter Absender")
        }
        return message.author
    }

    private var timestamp: String {
        if !message.timestamp.isEmpty {
            return message.timestamp
        }
        return message.timestampIso
    }

    private var subject: String {
        MessagePreview.subject(for: message)
    }

    private var preview: String {
        MessagePreview.preview(for: message)
    }

    /// Typ-Tag unterdrücken, wenn er den Betreff nur wiederholt.
    private var showsTypeTag: Bool {
        let label = message.typeLabel.trimmingCharacters(in: .whitespacesAndNewlines)
        if label.isEmpty {
            return false
        }
        return label.caseInsensitiveCompare(subject.trimmingCharacters(in: .whitespacesAndNewlines)) != .orderedSame
    }

    private var accessibilityText: String {
        var parts = [subject, author]
        if !timestamp.isEmpty {
            parts.append(timestamp)
        }
        if !preview.isEmpty {
            parts.append(preview)
        }
        parts.append(unread
            ? NSLocalizedString("messages_state_unread", value: "Unread", comment: "Nachrichten: Status ungelesen")
            : NSLocalizedString("messages_state_read", value: "Read", comment: "Nachrichten: Status gelesen"))
        return parts.joined(separator: ", ")
    }

    /// Vollständiger Text als Fließtext (mehrere Zeilen zu einer Zeile
    /// zusammengezogen) — das ist der Text, der links groß steht.
    private var messageText: String {
        let flat = message.text
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        if flat.isEmpty {
            return subject
        }
        return flat
    }

    var body: some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: 12) {
                Circle()
                    .fill(unread ? EduFlowPalette.blue : Color.clear)
                    .frame(width: 8, height: 8)
                    .padding(.top, 7)
                    .accessibilityHidden(true)
                // Links: die eigentliche Nachricht, groß und gut lesbar.
                VStack(alignment: .leading, spacing: 6) {
                    Text(verbatim: messageText)
                        .font(UberFont.text(15, weight: .medium))
                        .lineSpacing(3)
                        .foregroundStyle(EduFlowPalette.ink(scheme))
                        .lineLimit(3)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if unread || showsTypeTag || message.reactionCount > 0 || !message.attachments.isEmpty {
                        HStack(spacing: 6) {
                            if unread {
                                Tag(NSLocalizedString("messages_unread", value: "New", comment: "Nachrichten: Ungelesen-Tag"), style: .solid)
                            }
                            if showsTypeTag {
                                Tag(message.typeLabel, style: .muted)
                            }
                            if message.reactionCount > 0 {
                                Text(verbatim: "♥ \(message.reactionCount)")
                                    .font(UberFont.text(12, weight: .semibold))
                                    .foregroundStyle(EduFlowPalette.inkMuted(scheme))
                            }
                            if !message.attachments.isEmpty {
                                Text(verbatim: "📎 \(message.attachments.count)")
                                    .font(UberFont.text(12, weight: .semibold))
                                    .foregroundStyle(EduFlowPalette.inkMuted(scheme))
                            }
                        }
                    }
                }
                // Rechts: Titel, Absender und Datum, alles rechtsbündig.
                VStack(alignment: .trailing, spacing: 4) {
                    Text(verbatim: subject)
                        .font(UberFont.text(14, weight: .heavy))
                        .tracking(-0.2)
                        .lineLimit(2)
                        .multilineTextAlignment(.trailing)
                    Text(verbatim: author)
                        .font(UberFont.text(13, weight: .semibold))
                        .foregroundStyle(EduFlowPalette.inkMuted(scheme))
                        .lineLimit(1)
                    if !timestamp.isEmpty {
                        Text(verbatim: timestamp)
                            .font(UberFont.text(12))
                            .foregroundStyle(EduFlowPalette.inkDim(scheme))
                            .lineLimit(1)
                    }
                }
                .frame(minWidth: 150, idealWidth: 210, maxWidth: 260, alignment: .trailing)
            }
            .padding(.vertical, 12)
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                selected ? EduFlowPalette.surface1(scheme)
                    : (hovering ? EduFlowPalette.cardHover(scheme) : EduFlowPalette.card(scheme))
            )
            .clipShape(.rect(cornerRadius: 14))
            .overlay {
                RoundedRectangle(cornerRadius: 14)
                    .stroke(
                        selected ? EduFlowPalette.ink(scheme) : EduFlowPalette.border(scheme),
                        lineWidth: selected ? 1.5 : 1
                    )
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: accessibilityText))
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.15), value: hovering)
    }
}
