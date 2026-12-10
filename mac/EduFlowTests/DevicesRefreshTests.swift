import EduFlow
import Foundation
import Testing

/// Geräte-Tests (Issue 19, offline, reine Logik ohne Netz).
///
/// Prüfen die Zuordnung der eigenen Sitzung: Server-Flag `current`
/// (Fake-Anbieter) und SHA-256-Abgleich der `id` mit dem eigenen Token
/// (echter Anbieter schickt kein Flag, aber `id` ist in beiden Fällen
/// der Hash des Zugriffs-Tokens). Dazu das Refresh-Gate (Knopf,
/// Ziehgeste und ⌘R teilen sich genau einen Lauf).
@Suite
struct DevicesRefreshTests {

    private func device(id: String, current: Bool? = nil) -> DeviceInfo {
        var info = DeviceInfo()
        info.id = id
        info.short = "…abcdef"
        info.device = "Mac"
        info.created = "2026-01-01"
        info.expires = "2026-02-01"
        info.current = current
        return info
    }

    @Test("Token-Hash ist SHA-256-Hex wie serverseitig")
    func tokenHashIsServerSha256() {
        #expect(DevicesCurrentMarker.tokenHash("") == "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
        #expect(DevicesCurrentMarker.tokenHash("abc") == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
    }

    @Test("DeviceInfo ohne current-Feld bleibt tolerierbar (opaque Form)")
    func deviceInfoWithoutCurrentDecodes() throws {
        let info = try APIClient.decode(
            DeviceInfo.self,
            from: Data(#"{"id":"h","short":"…abc","device":"Mac","created":"c","expires":"e"}"#.utf8)
        )
        #expect(info.current == nil)
    }

    @Test("DeviceInfo mit current-Feld wird gelesen (Fake-Form)")
    func deviceInfoWithCurrentDecodes() throws {
        let info = try APIClient.decode(
            DeviceInfo.self,
            from: Data(#"{"id":"h","device":"Mac","created":"c","expires":"e","current":true,"revoked":false}"#.utf8)
        )
        #expect(info.current == true)
    }

    @Test("Server-Flag markiert die eigene Sitzung auch ohne Token")
    func serverFlagMarksCurrent() {
        let other = device(id: DevicesCurrentMarker.tokenHash("other"), current: false)
        let mine = device(id: "server-id", current: true)
        #expect(DevicesCurrentMarker.isCurrent(mine, token: ""))
        #expect(!DevicesCurrentMarker.isCurrent(other, token: ""))
        #expect(DevicesCurrentMarker.currentID(in: [other, mine], token: "") == "server-id")
        #expect(!DevicesCurrentMarker.showsUndeterminedNotice(in: [other, mine], token: ""))
    }

    @Test("Hash der eigenen Sitzung markiert ohne Server-Flag (opaque Form)")
    func hashMarksCurrentSession() {
        let token = "current-token"
        let mine = device(id: DevicesCurrentMarker.tokenHash(token))
        let other = device(id: DevicesCurrentMarker.tokenHash("other-token"))
        #expect(DevicesCurrentMarker.isCurrent(mine, token: token))
        #expect(!DevicesCurrentMarker.isCurrent(other, token: token))
        #expect(DevicesCurrentMarker.currentID(in: [other, mine], token: token) == mine.id)
        #expect(!DevicesCurrentMarker.showsUndeterminedNotice(in: [other, mine], token: token))
    }

    @Test("ID-Vergleich verzeiht Großschreibung")
    func hashMatchIsCaseInsensitive() {
        let token = "current-token"
        let mine = device(id: DevicesCurrentMarker.tokenHash(token).uppercased())
        #expect(DevicesCurrentMarker.isCurrent(mine, token: token))
    }

    @Test("Ohne Treffer bleibt die Sitzung unbestimmt und der Hinweis sichtbar")
    func undeterminedShowsNotice() {
        let token = "current-token"
        let devices = [
            device(id: DevicesCurrentMarker.tokenHash("other-1"), current: false),
            device(id: DevicesCurrentMarker.tokenHash("other-2")),
        ]
        #expect(DevicesCurrentMarker.currentID(in: devices, token: token) == nil)
        #expect(DevicesCurrentMarker.showsUndeterminedNotice(in: devices, token: token))
        // Leere Liste braucht keinen Hinweis zur Markierung.
        #expect(!DevicesCurrentMarker.showsUndeterminedNotice(in: [], token: token))
        // Leeres Token kann nie per Hash treffen.
        #expect(DevicesCurrentMarker.currentID(in: devices, token: "") == nil)
    }

    @Test("Refresh-Gate lässt nur einen Lauf gleichzeitig zu")
    @MainActor
    func refreshGateRunsOnceAtATime() async {
        let gate = RefreshGate()
        let probe = GateProbe()
        async let first = gate.run {
            probe.started = true
            await withCheckedContinuation { probe.continuation = $0 }
        }
        while !probe.started {
            await Task.yield()
        }
        #expect(gate.isRunning)
        let second = await gate.run { probe.started = false }
        #expect(second == false)
        probe.continuation?.resume()
        _ = await first
        #expect(!gate.isRunning)
        // Nach dem Lauf ist das Gate wieder frei.
        let third = await gate.run { }
        #expect(third == true)
    }
}

/// Haltepunkt für den Gate-Test (nur auf dem Haupt-Darsteller berührt).
@MainActor
private final class GateProbe {
    var started = false
    var continuation: CheckedContinuation<Void, Never>?
}
