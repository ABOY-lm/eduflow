import EduFlow
import Foundation
import Testing

/// Issue #14: overall grade average (offline, pure logic, no network).
///
/// The overall average follows the visible grades (selected half-year
/// plus search — the same set as the subject cards below it) and counts
/// only classic grades from 1 to 6, weighted, rounded to two decimals.
/// A missing, zero or negative weight counts once.
struct GradesAverageTests {

    private func grade(
        _ num: Double?,
        classic: Bool? = true,
        weight: Double? = nil,
        subject: String = "Mathe",
        iso: String? = nil
    ) -> GradeDTO {
        var item = GradeDTO()
        item.gradeNum = num
        item.isClassic = classic
        item.weight = weight
        item.subject = subject
        item.dateIso = iso
        return item
    }

    @MainActor
    private func viewModel(_ items: [GradeDTO]) -> GradesViewModel {
        let vm = GradesViewModel(store: TokenStore())
        vm.items = items
        return vm
    }

    @Test("Weighted overall average matches the manual calculation")
    @MainActor
    func weightedOverallMatchesManualCalculation() {
        // Counted: 1×2 + 3×1 + 2×1 + 5×2 = 17 over weights 2+1+1+2 = 6
        // → 17/6 = 2.8333… → 2.83. Everything else must be ignored.
        let items = [
            grade(1.0, weight: 2.0),
            grade(3.0, weight: 1.0),
            grade(2.0, weight: 1.0, subject: "Deutsch"),
            grade(5.0, weight: 2.0, subject: "Deutsch"),
            grade(1.0, classic: false, weight: 10.0),
            grade(0.5, weight: 5.0),
            grade(7.0, weight: 1.0),
            grade(nil, classic: false, weight: 1.0),
        ]
        let vm = viewModel(items)
        #expect(vm.overallAverage == 2.83)
        #expect(vm.overallEligibleCount == 4)
        #expect(GradesAverage.display(vm.overallAverage) == "2,83")
        #expect(GradesAverage.of(items) == 2.83)
    }

    @Test("Only grades from 1 to 6 count, boundaries included")
    @MainActor
    func onlyGradesOneToSixCount() {
        let vm = viewModel([
            grade(1.0, weight: 1.0),
            grade(6.0, weight: 1.0),
            grade(0.99, weight: 3.0),
            grade(6.01, weight: 3.0),
            grade(0.0, weight: 1.0),
        ])
        #expect(vm.overallAverage == 3.5)
        #expect(vm.overallEligibleCount == 2)
    }

    @Test("Non-classic and unmarked grades are excluded")
    @MainActor
    func nonClassicGradesExcluded() {
        let vm = viewModel([
            grade(4.0, weight: 1.0),
            grade(1.0, classic: false, weight: 1.0),
            grade(2.0, classic: nil, weight: 1.0),
        ])
        #expect(vm.overallAverage == 4.0)
        #expect(vm.overallEligibleCount == 1)
    }

    @Test("Unweighted grades count once (nil, zero and negative weight)")
    @MainActor
    func unweightedGradesCountOnce() {
        let vm = viewModel([
            grade(2.0, weight: nil),
            grade(4.0, weight: 0.0),
            grade(3.0, weight: -2.0),
        ])
        // (2 + 4 + 3) / 3 = 3.0
        #expect(vm.overallAverage == 3.0)
        #expect(vm.overallEligibleCount == 3)
    }

    @Test("Empty list gives no average")
    @MainActor
    func emptyGivesNoAverage() {
        let vm = viewModel([])
        #expect(vm.overallAverage == nil)
        #expect(vm.overallEligibleCount == 0)
        #expect(GradesAverage.display(vm.overallAverage) == "–")
    }

    @Test("No eligible grades gives no average")
    @MainActor
    func noEligibleGradesGivesNoAverage() {
        let vm = viewModel([
            grade(2.0, classic: false, weight: 1.0),
            grade(9.0, weight: 1.0),
            grade(nil, weight: 1.0),
        ])
        #expect(vm.overallAverage == nil)
        #expect(vm.overallEligibleCount == 0)
    }

    @Test("Average rounds to two decimals and displays with two decimals")
    @MainActor
    func roundsToTwoDecimals() {
        let vm = viewModel([
            grade(1.0, weight: 1.0),
            grade(2.0, weight: 1.0),
            grade(2.0, weight: 1.0),
        ])
        // 5/3 = 1.666… → 1.67, shown as "1,67" like the subject averages.
        #expect(vm.overallAverage == 1.67)
        #expect(GradesAverage.display(vm.overallAverage) == "1,67")
        #expect(GradesAverage.display(2.5) == "2,50")
        #expect(GradesAverage.display(3.0) == "3,00")
        #expect(GradesAverage.display(nil) == "–")
    }

    @Test("Overall average follows the visible half-year and search")
    @MainActor
    func overallFollowsVisibleScope() {
        let vm = viewModel([
            grade(2.0, weight: 1.0, subject: "Mathe", iso: "2025-11-03"),
            grade(4.0, weight: 1.0, subject: "Mathe", iso: "2026-03-02"),
            grade(5.0, weight: 1.0, subject: "Deutsch", iso: "2025-11-04"),
        ])
        // All: (2 + 4 + 5) / 3 = 3.67
        #expect(vm.overallAverage == 3.67)
        #expect(vm.overallEligibleCount == 3)

        // First half-year only: (2 + 5) / 2 = 3.5
        vm.tab = .half(yearStart: 2025, half: 1)
        #expect(vm.overallAverage == 3.5)
        #expect(vm.overallEligibleCount == 2)

        // Search narrows the visible set; the tab average stays tab-wide.
        vm.tab = .all
        vm.search = "Mathe"
        #expect(vm.overallAverage == 3.0)
        #expect(vm.overallEligibleCount == 2)
        #expect(vm.tabAverage == 3.67)

        // Half-year plus search: only the Mathe grade from that half.
        vm.tab = .half(yearStart: 2025, half: 1)
        #expect(vm.overallAverage == 2.0)
        #expect(vm.overallEligibleCount == 1)
    }
}
