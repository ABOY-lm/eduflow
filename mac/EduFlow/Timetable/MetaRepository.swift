import Foundation

/// Wetter-Repository (Paket D, nur gegen Paket 0).
///
/// Essensplan (Paket D): ENTFÄLLT im NestJS-Stand. Das Backend stellt keine
/// Essens-Route bereit (kein `/essen` in `SchoolController`/`openapi.json`,
/// keine Essens-UI im Web); daher gibt es bewusst kein Essens-Repository,
/// keinen Wochenplan mit Preisen/Quelle/PDF-Link und keinen
/// Essen-heute-Pager in der Übersicht. Sollte das Backend je eine
/// Essens-Route liefern, hier ein Repository mit Upstream-Fehler plus
/// Cache-Fallback ergänzen (kein erfundenes Format, kein Backend-Eingriff).
public struct MetaRepository: Sendable {
    public let client: APIClient

    public init(client: APIClient) {
        self.client = client
    }

    /// Wetter (Stadt aus den Einstellungen; Koordinaten optional wie
    /// im Backend; ohne Ort clientseitig Validierung).
    public func wetter(city: String, lat: Double? = nil, lon: Double? = nil) async throws -> CachedWeather {
        var items: [URLQueryItem] = []
        if let lat, let lon {
            items.append(URLQueryItem(name: "lat", value: String(lat)))
            items.append(URLQueryItem(name: "lon", value: String(lon)))
        } else {
            let trimmed = city.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else {
                throw APIError(
                    code: ErrorCodes.validation,
                    message: NSLocalizedString("overview_city_missing", value: "Please enter a city in settings.", comment: "Übersicht: Stadt fehlt")
                )
            }
            items.append(URLQueryItem(name: "city", value: trimmed))
        }
        let payload = try await client.getCached(
            APIClient.Paths.wetter, query: items, as: WetterResponse.self
        )
        return CachedWeather(
            response: try APIClient.decode(WetterResponse.self, from: payload.data),
            savedAt: payload.savedAt
        )
    }

    /// Maximum length of a city-search query (server-side slice, as in
    /// Android's `take(100)`).
    public static let maxSearchQueryLength = 100

    /// Search query as sent to the server: trimmed, at most 100 chars.
    public static func normalizedSearchQuery(_ raw: String) -> String {
        String(
            raw.trimmingCharacters(in: .whitespacesAndNewlines)
                .prefix(maxSearchQueryLength)
        )
    }

    /// Weather city search (`GET /wetter/suche?q=`, at least 2 chars).
    ///
    /// Live search (no cache fallback): suggestions must reflect the
    /// current input. Shorter queries return `[]` without a request, like
    /// the server. Cancellation propagates through `APIClient`.
    public func searchCities(query: String) async throws -> [WetterCitySuggestion] {
        let trimmed = Self.normalizedSearchQuery(query)
        guard trimmed.count >= 2 else { return [] }
        let data = try await client.get(
            APIClient.Paths.wetterSuche,
            query: [URLQueryItem(name: "q", value: trimmed)]
        )
        let response = try APIClient.decode(WetterCitySearchResponse.self, from: data)
        return (response.items ?? []).filter { !$0.saveQuery.isEmpty }
    }

    /// Wetter plus Zeitpunkt (nil = frisch vom Server).
    public struct CachedWeather: Sendable {
        public let response: WetterResponse
        public let savedAt: Date?

        public var city: String? { response.city }
        public var today: WetterToday? { response.today }
        public var tomorrow: WetterDay? { response.tomorrow }
        public var day3: WetterDay? { response.day3 }
        public var hourly: [WetterHour]? { response.hourly }
        public var details: WetterDetails? { response.details }
        public var isFromCache: Bool { savedAt != nil }
    }
}
