import EduFlow
import Foundation
import SwiftUI
import Testing

/// Font-scaling tests (issue #20): pure size → text-style mapping behind
/// `UberFont.text`, no UI automation. At the default Dynamic Type size the
/// mapped font renders at exactly the requested size; other sizes scale
/// proportionally to the mapped style.
@Suite struct FontScalingTests {

    @Test("Sizes below 12 map to caption2")
    func caption2Band() {
        #expect(UberFont.relativeTextStyle(forSize: 10) == .caption2)
        #expect(UberFont.relativeTextStyle(forSize: 11) == .caption2)
        #expect(UberFont.relativeTextStyle(forSize: 11.9) == .caption2)
        #expect(UberFont.relativeTextStyle(forSize: 0) == .caption2)
        #expect(UberFont.relativeTextStyle(forSize: -4) == .caption2)
    }

    @Test("12 maps to caption")
    func captionBand() {
        #expect(UberFont.relativeTextStyle(forSize: 12) == .caption)
        #expect(UberFont.relativeTextStyle(forSize: 12.9) == .caption)
    }

    @Test("13 and 14 map to footnote")
    func footnoteBand() {
        #expect(UberFont.relativeTextStyle(forSize: 13) == .footnote)
        #expect(UberFont.relativeTextStyle(forSize: 14) == .footnote)
        #expect(UberFont.relativeTextStyle(forSize: 14.9) == .footnote)
    }

    @Test("15 maps to subheadline, 16 to callout")
    func subheadlineAndCalloutBands() {
        #expect(UberFont.relativeTextStyle(forSize: 15) == .subheadline)
        #expect(UberFont.relativeTextStyle(forSize: 15.9) == .subheadline)
        #expect(UberFont.relativeTextStyle(forSize: 16) == .callout)
        #expect(UberFont.relativeTextStyle(forSize: 16.9) == .callout)
    }

    @Test("17 and 18 map to body")
    func bodyBand() {
        #expect(UberFont.relativeTextStyle(forSize: 17) == .body)
        #expect(UberFont.relativeTextStyle(forSize: 18) == .body)
        #expect(UberFont.relativeTextStyle(forSize: 18.9) == .body)
    }

    @Test("19 and 20 map to title3")
    func title3Band() {
        #expect(UberFont.relativeTextStyle(forSize: 19) == .title3)
        #expect(UberFont.relativeTextStyle(forSize: 20) == .title3)
        #expect(UberFont.relativeTextStyle(forSize: 20.9) == .title3)
    }

    @Test("22 and 24 map to title2")
    func title2Band() {
        #expect(UberFont.relativeTextStyle(forSize: 21) == .title2)
        #expect(UberFont.relativeTextStyle(forSize: 22) == .title2)
        #expect(UberFont.relativeTextStyle(forSize: 24) == .title2)
        #expect(UberFont.relativeTextStyle(forSize: 25.9) == .title2)
    }

    @Test("26, 28 and 30 map to title")
    func titleBand() {
        #expect(UberFont.relativeTextStyle(forSize: 26) == .title)
        #expect(UberFont.relativeTextStyle(forSize: 28) == .title)
        #expect(UberFont.relativeTextStyle(forSize: 30) == .title)
        #expect(UberFont.relativeTextStyle(forSize: 31.9) == .title)
    }

    @Test("32 and above map to largeTitle")
    func largeTitleBand() {
        #expect(UberFont.relativeTextStyle(forSize: 32) == .largeTitle)
        #expect(UberFont.relativeTextStyle(forSize: 34) == .largeTitle)
        #expect(UberFont.relativeTextStyle(forSize: 44) == .largeTitle)
        #expect(UberFont.relativeTextStyle(forSize: 100) == .largeTitle)
    }

    @Test("Every size currently used in the app maps to a documented band")
    func usedSizes() {
        // Sizes passed to UberFont.text across mac/EduFlow views.
        let usedSizes: [CGFloat] = [10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 22, 24, 26, 28, 30, 34, 44]
        for size in usedSizes {
            _ = UberFont.text(size)
            _ = UberFont.text(size, weight: .bold)
        }
        #expect(UberFont.relativeTextStyle(forSize: 10) == .caption2)
        #expect(UberFont.relativeTextStyle(forSize: 44) == .largeTitle)
    }

    @Test("Mapping is monotonic in size")
    func monotonic() {
        let orderedStyles: [Font.TextStyle] = [
            .caption2, .caption, .footnote, .subheadline, .callout,
            .body, .title3, .title2, .title, .largeTitle,
        ]
        func rank(of size: CGFloat) -> Int {
            let style = UberFont.relativeTextStyle(forSize: size)
            guard let index = orderedStyles.firstIndex(of: style) else { return -1 }
            return index
        }
        var previous = -1
        for size in stride(from: CGFloat(0), through: CGFloat(60), by: 0.5) {
            let current = rank(of: size)
            #expect(current >= previous)
            #expect(current >= 0)
            previous = current
        }
        #expect(previous == orderedStyles.count - 1)
    }
}
