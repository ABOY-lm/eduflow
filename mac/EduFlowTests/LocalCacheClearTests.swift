import EduFlow
import Foundation
import Testing

/// Leeren des lokalen Caches und Anzeige von Anzahl/Größe (Issue #18):
/// Einstellungen → „Cache leeren" muss auch die lokalen Einträge
/// entfernen, nicht nur den Server-Cache. Offline, eigenes
/// Temporärverzeichnis pro Test.
@Suite(.serialized)
struct LocalCacheClearTests {

    /// Eigener Cache pro Test, damit die Läufe sich nicht beeinflussen.
    private func makeCache() -> (LocalCache, URL) {
        let directory = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("eduflow-cache-clear-\(UUID().uuidString)", isDirectory: true)
        return (LocalCache.isolated(directory), directory)
    }

    private func cleanUp(_ directory: URL) {
        try? FileManager.default.removeItem(at: directory)
    }

    private func fill(_ cache: LocalCache, keys: [String]) {
        for (index, key) in keys.enumerated() {
            cache.store(
                Data("payload-\(key)-\(index)".utf8), for: key
            )
        }
    }

    @Test("Anzahl und Größe nach dem Speichern")
    func statisticsAfterStore() {
        let (cache, directory) = makeCache()
        defer { cleanUp(directory) }
        fill(cache, keys: ["homework", "messages"])

        #expect(cache.count == 2)
        #expect(cache.statistics.count == 2)
        #expect(cache.sizeInBytes > 0)
        #expect(cache.statistics.sizeInBytes == cache.sizeInBytes)
        #expect(cache.load("homework") != nil)
        #expect(cache.load("messages") != nil)
    }

    @Test("clearAll entfernt alles und meldet Anzahl und Bytes")
    func clearAllRemovesEverything() {
        let (cache, directory) = makeCache()
        defer { cleanUp(directory) }
        fill(cache, keys: ["homework", "messages", "grades"])
        let sizeBefore = cache.sizeInBytes
        #expect(cache.count == 3)
        #expect(sizeBefore > 0)

        let result = cache.clearAll()

        #expect(result.removedCount == 3)
        #expect(result.removedBytes == sizeBefore)
        #expect(result.remaining.count == 0)
        #expect(result.remaining.sizeInBytes == 0)
        // Nach dem Leeren ist der Cache leer: keine Offline-Anzeige mehr.
        #expect(cache.count == 0)
        #expect(cache.sizeInBytes == 0)
        #expect(cache.load("homework") == nil)
        #expect(cache.load("messages") == nil)
        #expect(cache.load("grades") == nil)
    }

    @Test("clearAll auf leerem Cache entfernt nichts")
    func clearAllOnEmptyCache() {
        let (cache, directory) = makeCache()
        defer { cleanUp(directory) }

        let result = cache.clearAll()

        #expect(result.removedCount == 0)
        #expect(result.removedBytes == 0)
        #expect(result.remaining.count == 0)
        #expect(result.remaining.sizeInBytes == 0)
        // Zweites Leeren bleibt 0 (kein Fehler, kein Zählen ins Leere).
        #expect(cache.clear() == 0)
    }

    @Test("clear() bleibt die Anzahl-Meldung")
    func clearStillReturnsCount() {
        let (cache, directory) = makeCache()
        defer { cleanUp(directory) }
        fill(cache, keys: ["homework", "grades"])

        #expect(cache.clear() == 2)
        #expect(cache.count == 0)
        #expect(cache.clear() == 0)
    }

    @Test("Einstellungen zeigen den lokalen Stand und aktualisieren nach dem Leeren")
    @MainActor
    func viewModelShowsAndRefreshesLocalCacheInfo() {
        let (cache, directory) = makeCache()
        defer { cleanUp(directory) }
        fill(cache, keys: ["homework", "messages"])

        let vm = SettingsViewModel(store: TokenStore(), localCache: cache)
        #expect(vm.localCacheCount == 2)
        #expect(vm.localCacheSizeInBytes > 0)
        #expect(vm.localCacheSummary.contains("2"))

        _ = cache.clearAll()
        vm.refreshLocalCacheInfo()

        #expect(vm.localCacheCount == 0)
        #expect(vm.localCacheSizeInBytes == 0)
        #expect(vm.localCacheSummary.contains("0"))
    }
}
