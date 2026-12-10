import Foundation

/// Wetter-Antwort 1:1 zum Web-Helfer (`app.py` `get_wetter_payload`).
public struct WetterToday: Decodable, Sendable {
    public var temp: Int?
    public var max: Int?
    public var min: Int?
    public var desc: String?
    public var icon: String?
    public var pop: Int?

    public init() {}
}

public struct WetterDay: Decodable, Sendable {
    public var max: Int?
    public var min: Int?
    public var desc: String?
    public var icon: String?
    public var pop: Int?
    public var label: String?

    public init() {}
}

public struct WetterHour: Decodable, Sendable {
    public var time: String?
    public var temp: Int?
    public var icon: String?
    public var desc: String?
    public var pop: Int?

    public init() {}
}

public struct WetterDetails: Decodable, Sendable {
    public var feelsLike: Int?
    public var humidity: Int?
    public var pressure: Int?
    public var windKmh: Int?
    public var windDir: String?
    public var clouds: Int?
    public var visibilityKm: Double?
    public var sunrise: String?
    public var sunset: String?

    public init() {}
}

/// One hit from the weather city search (`GET /wetter/suche`).
///
/// Source of the shape: `packages/` does not define this route. The real
/// provider (`apps/api/src/edupage/meta.ts`, `searchWetterCities`) returns
/// `{items: [{name, state, country, label, query}]}` (label joined with
/// " · ", query with ", ", each deduplicated case-insensitively), while the
/// fake provider (`apps/api/src/school/demo-school.service.ts`) returns
/// `{items: [{name, country, lat, lon}]}` without state/label/query. All
/// fields are therefore optional, and `saveQuery` rebuilds the server-side
/// query from name/state/country when `query` is missing (demo shape).
public struct WetterCitySuggestion: Decodable, Sendable, Hashable {
    public var name: String?
    public var state: String?
    public var country: String?
    public var label: String?
    public var query: String?
    public var lat: Double?
    public var lon: Double?

    public init(
        name: String? = nil,
        state: String? = nil,
        country: String? = nil,
        label: String? = nil,
        query: String? = nil,
        lat: Double? = nil,
        lon: Double? = nil
    ) {
        self.name = name
        self.state = state
        self.country = country
        self.label = label
        self.query = query
        self.lat = lat
        self.lon = lon
    }

    /// Name to show; falls back to the server query/label for hits that
    /// carry no name of their own.
    public var displayName: String {
        let value = Self.trimmed(name)
        if !value.isEmpty { return value }
        let serverQuery = Self.trimmed(query)
        if !serverQuery.isEmpty { return serverQuery }
        return Self.trimmed(label)
    }

    /// Region line (state, country); derived from `label` ("Name · Region")
    /// when the provider sends neither state nor country separately.
    public var region: String {
        let parts = Self.deduplicated([state, country])
        if !parts.isEmpty { return parts.joined(separator: ", ") }
        let labelParts = Self.deduplicated(
            (label ?? "").components(separatedBy: "·").map { $0 }
        )
        return labelParts
            .filter { $0.lowercased() != displayName.lowercased() }
            .joined(separator: ", ")
    }

    /// Value persisted as `wetter_city` when this hit is picked: the
    /// server `query` when present, otherwise name/state/country joined
    /// like the server does (deduplicated, comma-separated, max 100 chars).
    public var saveQuery: String {
        let serverQuery = Self.trimmed(query)
        let base = !serverQuery.isEmpty
            ? serverQuery
            : Self.deduplicated([name, state, country]).joined(separator: ", ")
        return String(base.prefix(100))
    }

    /// Spoken/display label for a suggestion row.
    public var suggestionLabel: String {
        let value = Self.trimmed(label)
        return value.isEmpty ? saveQuery : value
    }

    private static func trimmed(_ value: String?) -> String {
        (value ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func deduplicated(_ values: [String?]) -> [String] {
        var seen: Set<String> = []
        var result: [String] = []
        for value in values {
            let trimmed = Self.trimmed(value)
            guard !trimmed.isEmpty else { continue }
            guard seen.insert(trimmed.lowercased()).inserted else { continue }
            result.append(trimmed)
        }
        return result
    }
}

/// `GET /wetter/suche` → `{items: [...]}` (see `WetterCitySuggestion`).
public struct WetterCitySearchResponse: Decodable, Sendable {
    public var items: [WetterCitySuggestion]?

    public init() {}
}

/// `GET /wetter` → Stadt, Heute-, Morgen- und Übermorgen-Karte,
/// Stundenvorschau und Details (Schlüssel bleibt serverseitig).
public struct WetterResponse: Decodable, Sendable {
    public var city: String?
    public var today: WetterToday?
    public var tomorrow: WetterDay?
    public var day3: WetterDay?
    public var hourly: [WetterHour]?
    public var details: WetterDetails?

    public init() {}
}
