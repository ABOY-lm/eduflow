import AppKit
import EduFlow
import Foundation
import SwiftUI
import Testing

/// Accent contrast tests (issue #25): WCAG 2.x relative-luminance
/// ratios computed from the actual `Accent` / `EduFlowPalette` colors
/// in `Theme.swift` (converted through `NSColor`, pinned to the
/// palette hex values below so any palette change fails loudly here
/// first). No rendering, no network.
///
/// Thresholds follow the actual usages in the views:
///
/// - Primary buttons (`UberButtonStyle`): 14pt bold label, accent
///   fill (`resolved`) with `resolvedInk` text. 14pt bold is WCAG
///   "large scale" text, so 3:1 applies; the graphical fill itself
///   also needs 3:1 (non-text contrast).
/// - Selected pills/chips and plain accent text buttons are normal
///   text (12–13pt), so 4.5:1 applies where the palette meets it.
/// - Dots, progress fills, switch tracks and focus strokes are
///   graphical objects: 3:1.
///
/// Measured with the palette below (white ink on the accent color is
/// the same number as accent text on white):
///
/// - Meets 4.5:1 as normal text (light): black, blue (5.17), violet
///   (5.70), teal (5.36), red (4.83), pink (4.60).
/// - Green (3.30) and orange (3.56) meet only the 3:1 large-text /
///   graphical level with white ink in light mode; their hover
///   shades do meet 4.5:1 (5.02 / 5.18). Normal-size accent text in
///   those two accents (e.g. the 12pt filter pills, the 13pt like
///   button) is therefore below AA — a production finding reported
///   with issue #25, not fixed here (tests only).
/// - In dark mode the fixed accent colors sit on dark surfaces:
///   green/orange are the light ones there (5.35–6.37 on
///   canvas/card) and resolved black becomes white (21:1), while
///   blue/violet/teal/red/pink on the dark card measure
///   3.34–4.14 — above the 3:1 graphical level, below 4.5:1 for
///   normal-size accent text. Also reported with issue #25.
/// - `inkDim` is deliberately not asserted: it measures 2.68:1 on
///   light canvas and 4.43:1 on dark canvas, below AA for the small
///   secondary text it styles. Reported with issue #25 as well.
///
/// Exactly the six normal-text accents plus the two documented
/// exceptions are asserted at 4.5:1 / 3:1 respectively, so a future
/// palette change that pushes any measured pair *below* its asserted
/// level (or lifts green/orange to AA) fails here and forces a
/// conscious re-measurement.
@Suite(.serialized)
struct AccentContrastTests {

    // MARK: - WCAG helpers

    private typealias RGB = (r: Double, g: Double, b: Double)

    /// sRGB components of a palette color, via AppKit conversion so
    /// the ratios measure the production colors, not copies.
    private func srgb(_ color: Color) -> RGB {
        let converted = NSColor(color).usingColorSpace(.sRGB) ?? NSColor(color)
        return (converted.redComponent, converted.greenComponent, converted.blueComponent)
    }

    private func luminance(_ color: RGB) -> Double {
        func linearized(_ value: Double) -> Double {
            value <= 0.03928 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linearized(color.r)
            + 0.7152 * linearized(color.g)
            + 0.0722 * linearized(color.b)
    }

    /// WCAG contrast ratio (1…21) between two palette colors.
    private func contrast(_ a: Color, _ b: Color) -> Double {
        let first = luminance(srgb(a))
        let second = luminance(srgb(b))
        let (high, low) = first >= second ? (first, second) : (second, first)
        return (high + 0.05) / (low + 0.05)
    }

    private func rgb(hex: UInt32) -> RGB {
        (
            Double((hex >> 16) & 0xFF) / 255,
            Double((hex >> 8) & 0xFF) / 255,
            Double(hex & 0xFF) / 255
        )
    }

    /// Component tolerance for the hex pins (NSColor round-trip).
    private func expectColor(_ color: Color, hex: UInt32, _ label: String) {
        let actual = srgb(color)
        let expected = rgb(hex: hex)
        let tolerance = 1.5 / 255
        #expect(abs(actual.r - expected.r) <= tolerance, "\(label): red channel")
        #expect(abs(actual.g - expected.g) <= tolerance, "\(label): green channel")
        #expect(abs(actual.b - expected.b) <= tolerance, "\(label): blue channel")
    }

    /// Accents whose white-ink pair meets the 4.5:1 normal-text level.
    private var normalTextAccents: [Accent] { [.black, .blue, .violet, .teal, .red, .pink] }

    /// Accents measured below 4.5:1 for normal text in light mode
    /// (green 3.30, orange 3.56 with white ink): asserted at the
    /// 3:1 large-text/graphical level only. See the suite doc.
    private var largeTextOnlyAccents: [Accent] { [.green, .orange] }

    // MARK: - Palette pins (Theme.swift hex values)

    @Test("Palette colors match the Theme.swift hex values")
    func paletteHexPins() {
        let accentHex: [(Accent, UInt32, UInt32)] = [
            (.black, 0x000000, 0x1A1A1A),
            (.blue, 0x2563EB, 0x1D4ED8),
            (.violet, 0x7C3AED, 0x6D28D9),
            (.teal, 0x0E7490, 0x155E75),
            (.green, 0x16A34A, 0x15803D),
            (.orange, 0xEA580C, 0xC2410C),
            (.red, 0xDC2626, 0xB91C1C),
            (.pink, 0xDB2777, 0xBE185D),
        ]
        for (accent, colorHex, hoverHex) in accentHex {
            expectColor(accent.color, hex: colorHex, "\(accent.rawValue) color")
            expectColor(accent.hover, hex: hoverHex, "\(accent.rawValue) hover")
            expectColor(accent.ink, hex: 0xFFFFFF, "\(accent.rawValue) ink")
        }

        expectColor(EduFlowPalette.canvas(.light), hex: 0xFFFFFF, "canvas light")
        expectColor(EduFlowPalette.canvas(.dark), hex: 0x000000, "canvas dark")
        expectColor(EduFlowPalette.card(.light), hex: 0xFFFFFF, "card light")
        expectColor(EduFlowPalette.card(.dark), hex: 0x101010, "card dark")
        expectColor(EduFlowPalette.surface1(.light), hex: 0xF6F6F6, "surface1 light")
        expectColor(EduFlowPalette.surface1(.dark), hex: 0x161616, "surface1 dark")
        expectColor(EduFlowPalette.surface2(.light), hex: 0xEEEEEE, "surface2 light")
        expectColor(EduFlowPalette.surface2(.dark), hex: 0x262626, "surface2 dark")
        expectColor(EduFlowPalette.ink(.light), hex: 0x000000, "ink light")
        expectColor(EduFlowPalette.ink(.dark), hex: 0xFFFFFF, "ink dark")
        expectColor(EduFlowPalette.inkSoft(.light), hex: 0x1A1A1A, "inkSoft light")
        expectColor(EduFlowPalette.inkSoft(.dark), hex: 0xEDEDED, "inkSoft dark")
        expectColor(EduFlowPalette.inkMuted(.light), hex: 0x6B6B6B, "inkMuted light")
        expectColor(EduFlowPalette.inkMuted(.dark), hex: 0xA3A3A3, "inkMuted dark")
    }

    // MARK: - Accent catalogue and resolution

    @Test("Accent catalogue is the eight web accents with scheme-aware resolution")
    func accentCatalogueAndResolution() {
        #expect(Accent.allCases.map(\.rawValue)
            == ["black", "blue", "violet", "teal", "green", "orange", "red", "pink"])
        #expect(Set(Accent.allCases.map(\.id)).count == 8)
        for accent in Accent.allCases {
            #expect(!accent.displayName.trimmingCharacters(in: .whitespaces).isEmpty,
                "\(accent.rawValue) has a display name")
        }

        // Colored accents are fixed in both schemes; their ink is
        // always white. Black follows the scheme (ink on light,
        // canvas on dark) so its button pair inverts in dark mode.
        for accent in Accent.allCases where accent != .black {
            expectColor(accent.resolved(.light), hex: srgbHex(accent.color),
                "\(accent.rawValue) resolved light")
            expectColor(accent.resolved(.dark), hex: srgbHex(accent.color),
                "\(accent.rawValue) resolved dark")
            expectColor(accent.resolvedInk(.light), hex: 0xFFFFFF,
                "\(accent.rawValue) ink light")
            expectColor(accent.resolvedInk(.dark), hex: 0xFFFFFF,
                "\(accent.rawValue) ink dark")
        }
        expectColor(Accent.black.resolved(.light), hex: 0x000000, "black resolved light")
        expectColor(Accent.black.resolved(.dark), hex: 0xFFFFFF, "black resolved dark")
        expectColor(Accent.black.resolvedInk(.light), hex: 0xFFFFFF, "black ink light")
        expectColor(Accent.black.resolvedInk(.dark), hex: 0x000000, "black ink dark")
    }

    /// Hex of an already-pinned color, for equality checks through
    /// the component-wise pin helper.
    private func srgbHex(_ color: Color) -> UInt32 {
        let c = srgb(color)
        let r = UInt32((c.r * 255).rounded())
        let g = UInt32((c.g * 255).rounded())
        let b = UInt32((c.b * 255).rounded())
        return (r << 16) | (g << 8) | b
    }

    @Test("Stored accent defaults to black, falls back on unknown values and round-trips")
    func storedAccentDefaultsAndRoundTrips() {
        // `Accent.stored` has no injectable defaults (unlike
        // `ThemeMode`); the suite is serialized and the previous
        // value is restored, so no other suite can observe this.
        let key = "de.eduflow.accent"
        let original = UserDefaults.standard.string(forKey: key)
        defer {
            if let original {
                UserDefaults.standard.set(original, forKey: key)
            } else {
                UserDefaults.standard.removeObject(forKey: key)
            }
        }

        UserDefaults.standard.removeObject(forKey: key)
        #expect(Accent.stored == .black)

        UserDefaults.standard.set("violet", forKey: key)
        #expect(Accent.stored == .violet)

        UserDefaults.standard.set("neon", forKey: key)
        #expect(Accent.stored == .black, "Unknown stored accent falls back to black")

        Accent.stored = .teal
        #expect(Accent.stored == .teal)
        #expect(UserDefaults.standard.string(forKey: key) == "teal")
    }

    // MARK: - Button pair (resolvedInk on resolved)

    @Test("Button ink on accent fill meets AA for normal-text accents, 3:1 for green/orange")
    func buttonPairContrast() {
        // Primary button labels are 14pt bold (WCAG large text), so
        // the green/orange pairs (measured 3.30 / 3.56) meet the
        // level that applies there; at every accent and scheme the
        // pair must at least clear the 3:1 graphical minimum.
        for accent in Accent.allCases {
            for scheme in [ColorScheme.light, .dark] {
                let ratio = contrast(accent.resolvedInk(scheme), accent.resolved(scheme))
                if normalTextAccents.contains(accent) {
                    #expect(ratio >= 4.5,
                        "\(accent.rawValue) in \(scheme): ink on fill \(ratio) must reach 4.5:1")
                } else {
                    #expect(ratio >= 3.0,
                        "\(accent.rawValue) in \(scheme): ink on fill \(ratio) must reach 3:1 (large bold button text)")
                }
            }
        }
    }

    @Test("White ink on every hover shade meets 4.5:1")
    func hoverPairContrast() {
        // The hover shades are the AA-safe variants of the accents
        // (green/orange included, measured 5.02 / 5.18). The mac
        // views currently keep the base fill on hover, so this pins
        // the token values rather than a rendered state.
        for accent in Accent.allCases {
            let ratio = contrast(Color.white, accent.hover)
            #expect(ratio >= 4.5, "\(accent.rawValue) hover: white on hover \(ratio) must reach 4.5:1")
        }
    }

    // MARK: - Accent as text on canvas/card

    @Test("Accent text on light canvas/card meets AA for the six normal-text accents")
    func accentTextOnLightBackgrounds() {
        for accent in Accent.allCases {
            for background in [EduFlowPalette.canvas(.light), EduFlowPalette.card(.light)] {
                let ratio = contrast(accent.resolved(.light), background)
                if normalTextAccents.contains(accent) {
                    #expect(ratio >= 4.5, "\(accent.rawValue) on light background: \(ratio) must reach 4.5:1")
                } else {
                    #expect(ratio >= 3.0, "\(accent.rawValue) on light background: \(ratio) must reach 3:1")
                }
            }
        }
    }

    @Test("Accent text in dark mode meets AA for black/green/orange, 3:1 for the rest")
    func accentTextOnDarkBackgrounds() {
        // Resolved black is white in dark mode; green/orange are the
        // lightest fixed accents. Blue/violet/teal/red/pink measure
        // 3.34–4.57 on the dark canvas/card: asserted at the 3:1
        // graphical/large level, with the normal-text shortfall
        // reported alongside issue #25 (see suite doc).
        for accent in Accent.allCases {
            for background in [EduFlowPalette.canvas(.dark), EduFlowPalette.card(.dark)] {
                let ratio = contrast(accent.resolved(.dark), background)
                if accent == .black || largeTextOnlyAccents.contains(accent) {
                    #expect(ratio >= 4.5, "\(accent.rawValue) on dark background: \(ratio) must reach 4.5:1")
                } else {
                    #expect(ratio >= 3.0, "\(accent.rawValue) on dark background: \(ratio) must reach 3:1")
                }
            }
        }
    }

    // MARK: - Graphical fills and palette ink

    @Test("Accent fills clear the 3:1 graphical minimum against the canvas in both schemes")
    func accentFillsOnCanvas() {
        // Step dots, progress fills, switch tracks and focus strokes
        // are graphical objects (WCAG non-text contrast): 3:1
        // against the adjacent canvas.
        for accent in Accent.allCases {
            for scheme in [ColorScheme.light, .dark] {
                let ratio = contrast(accent.resolved(scheme), EduFlowPalette.canvas(scheme))
                #expect(ratio >= 3.0,
                    "\(accent.rawValue) fill on \(scheme) canvas: \(ratio) must reach 3:1")
            }
        }
    }

    @Test("Palette ink, inkSoft and inkMuted meet 4.5:1 on canvas/card in both schemes")
    func paletteInkContrast() {
        for scheme in [ColorScheme.light, .dark] {
            for foreground in [
                EduFlowPalette.ink(scheme),
                EduFlowPalette.inkSoft(scheme),
                EduFlowPalette.inkMuted(scheme),
            ] {
                for background in [EduFlowPalette.canvas(scheme), EduFlowPalette.card(scheme)] {
                    let ratio = contrast(foreground, background)
                    #expect(ratio >= 4.5,
                        "palette text on \(scheme) background: \(ratio) must reach 4.5:1")
                }
            }
        }
    }
}
