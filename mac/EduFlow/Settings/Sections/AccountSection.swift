import SwiftUI

/// Display values for the account card, resolved from `GET /me` with the
/// values saved at login (TokenStore) as fallback.
///
/// The API returns exactly `{subdomain, username}` for `/me`
/// (`AuthService.current` selects only those two columns) — there is no
/// school-name field, so the connected school is shown via its subdomain,
/// mirroring the Android profile card (`settings_connected_format`).
public struct AccountProfileDisplay: Equatable, Sendable {
    public var username: String
    public var school: String
    public var initials: String

    public init(username: String, school: String) {
        self.username = username
        self.school = school
        self.initials = Self.initials(for: username)
    }

    /// First non-blank value wins, per field: fresh `/me` data, then the
    /// login-saved TokenStore values. Blank stays blank here — the view
    /// maps that to its placeholder text.
    public static func resolve(
        me: MeInfo?,
        storedUsername: String,
        storedSubdomain: String
    ) -> AccountProfileDisplay {
        let username = firstNonBlank([me?.username, storedUsername]) ?? ""
        let school = firstNonBlank([me?.subdomain, storedSubdomain]) ?? ""
        return AccountProfileDisplay(username: username, school: school)
    }

    private static func firstNonBlank(_ values: [String?]) -> String? {
        for value in values {
            let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !trimmed.isEmpty { return trimmed }
        }
        return nil
    }

    private static func initials(for name: String) -> String {
        let parts = name.split { $0.isWhitespace }
        let letters = parts.prefix(2).compactMap { $0.first }
            .map { String($0).uppercased() }
        return letters.isEmpty ? "–" : letters.joined()
    }
}

/// Settings section: account (user name and connected school from `/me`).
///
/// Loads `GET /me` when settings open. If the call fails, the card keeps
/// showing the login-saved values from TokenStore (or placeholders) —
/// never an error dead end. A session-expired failure is still handled
/// by `SettingsViewModel.load`, which runs alongside this section.
struct AccountSection: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(TokenStore.self) private var store
    @State private var me: MeInfo?
    @State private var loadFailed = false

    private var display: AccountProfileDisplay {
        AccountProfileDisplay.resolve(
            me: me,
            storedUsername: store.username,
            storedSubdomain: store.subdomain
        )
    }

    private var connectedLine: String {
        let school = display.school.isEmpty
            ? NSLocalizedString("School", value: "School", comment: "Einstellungen: Schule")
            : display.school
        return String(
            format: NSLocalizedString("account_school_connected", value: "%@ · connected", comment: "Einstellungen: verbundene Schule"),
            school
        )
    }

    var body: some View {
        UberCard {
            VStack(alignment: .leading, spacing: 10) {
                Text(NSLocalizedString("Account", value: "Account", comment: "Einstellungen: Konto"))
                    .font(UberFont.text(19, weight: .heavy))
                    .tracking(-0.4)
                HStack(spacing: 12) {
                    Text(verbatim: display.initials)
                        .font(UberFont.text(16, weight: .heavy))
                        .frame(width: 42, height: 42)
                        .background(EduFlowPalette.surface2(scheme))
                        .foregroundStyle(EduFlowPalette.ink(scheme))
                        .clipShape(.circle)
                        .overlay(Circle().stroke(EduFlowPalette.border(scheme), lineWidth: 1))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: display.username.isEmpty ? "–" : display.username)
                            .font(UberFont.text(15, weight: .semibold))
                        Text(verbatim: connectedLine)
                            .font(UberFont.text(13))
                            .foregroundStyle(EduFlowPalette.inkMuted(scheme))
                    }
                }
                if loadFailed, me == nil, display.username.isEmpty, display.school.isEmpty {
                    Text(NSLocalizedString("account_unavailable", value: "Account information is unavailable right now.", comment: "Einstellungen: Kontoinformation nicht verfügbar"))
                        .font(UberFont.text(13))
                        .foregroundStyle(EduFlowPalette.inkMuted(scheme))
                }
            }
        }
        .task { await load() }
    }

    private func load() async {
        do {
            me = try await AuthRepository(client: store.makeClient()).me()
            loadFailed = false
        } catch is CancellationError {
            // View disappeared while loading — no error state.
        } catch {
            // Graceful fallback: keep showing the login-saved values
            // (TokenStore) or placeholders instead of failing the card.
            loadFailed = true
        }
    }
}
