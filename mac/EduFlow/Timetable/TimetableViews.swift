import AppKit
import SwiftUI

/// Stundenplan wie `/stundenplan`: Tag/Woche-Umschalter, Tageskarten
/// und Wochenmatrix (Stunden × Tage) mit Entfall- und Online-Stil.
public struct DayView: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.uberAccent) private var accent
    @State private var vm: TimetableViewModel
    /// Ein Neulade-Lauf zur Zeit (Knopf, Ziehgeste und ⌘R teilen ihn).
    @State private var refresh = RefreshGate()
    /// Trackpad-Wisch-Monitor (Issue #15): Akkumulator, Flächen und
    /// lokaler Scroll-Monitor, solange diese Ansicht sichtbar ist.
    @State private var swipeTracker: TimetableSwipeTracker
    private let onSessionExpired: () -> Void

    public init(store: TokenStore, onSessionExpired: @escaping () -> Void) {
        _vm = State(initialValue: TimetableViewModel(store: store))
        _swipeTracker = State(initialValue: TimetableSwipeTracker())
        self.onSessionExpired = onSessionExpired
    }

    public var body: some View {
        ScrollView {
            ScrollOffsetSentinel()
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top, spacing: 12) {
                    PageHead(
                        "Timetable",
                        stats: vm.weekMode ? vm.weekResponse.weekLabel : vm.dayResponse.dayLabel
                    )
                    refreshButton
                        .padding(.top, 8)
                }
                VStack(spacing: 8) {
                    HStack(spacing: 2) {
                        Button(NSLocalizedString("Day", value: "Day", comment: "UI-Literal")) {
                            vm.weekMode = false
                            Task { await vm.load(onSessionExpired: onSessionExpired) }
                        }
                        .buttonStyle(TogglePill(active: !vm.weekMode))
                        Button(NSLocalizedString("Week", value: "Week", comment: "UI-Literal")) {
                            vm.weekMode = true
                            Task { await vm.load(onSessionExpired: onSessionExpired) }
                        }
                        .buttonStyle(TogglePill(active: vm.weekMode))
                    }
                    .padding(4)
                    .background(EduFlowPalette.surface1(scheme))
                    .clipShape(.capsule)
                    .overlay {
                        Capsule().stroke(EduFlowPalette.border(scheme), lineWidth: 1)
                    }
                    HStack(spacing: 8) {
                        Button(NSLocalizedString("‹ Back", value: "‹ Back", comment: "UI-Literal")) {
                            Task { await vm.step(-1, onSessionExpired: onSessionExpired) }
                        }
                        .buttonStyle(UberButtonStyle(.smallLight))
                        .hoverLift()
                        // Heute-Affordance: weg vom Heute hebt sich der
                        // Knopf in Akzent ab, auf heute ist er gesperrt.
                        Button(NSLocalizedString("Today", value: "Today", comment: "UI-Literal")) {
                            Task { await vm.goToday(onSessionExpired: onSessionExpired) }
                        }
                        .buttonStyle(UberButtonStyle(vm.isShowingToday ? .smallLight : .smallPrimary))
                        .disabled(vm.isShowingToday)
                        .hoverLift()
                        Button(NSLocalizedString("Continue ›", value: "Continue ›", comment: "UI-Literal")) {
                            Task { await vm.step(1, onSessionExpired: onSessionExpired) }
                        }
                        .buttonStyle(UberButtonStyle(.smallLight))
                        .hoverLift()
                        Spacer()
                        // Wochenbezeichnung an den ‹ ›-Knöpfen (wie Androids
                        // DayHeadRow); die Kopfzeile zeigt sie zusätzlich.
                        if vm.weekMode, !vm.weekResponse.weekLabel.isEmpty {
                            Text(verbatim: vm.weekResponse.weekLabel)
                                .font(UberFont.text(13, weight: .semibold))
                                .foregroundStyle(EduFlowPalette.inkMuted(scheme))
                                .lineLimit(1)
                        }
                    }
                }
                .background(SwipeRectProbe { swipeTracker.headerRect = $0 })
                if let error = vm.error {
                    ErrorView(message: error.message) {
                        Task { await vm.load(onSessionExpired: onSessionExpired) }
                    }
                } else if vm.isLoading
                    && vm.dayResponse.lessons.isEmpty
                    && vm.weekResponse.days.isEmpty
                {
                    ProgressView()
                        .controlSize(.large)
                        .frame(maxWidth: .infinity)
                        .padding(48)
                } else if vm.weekMode {
                    if vm.weekResponse.days.isEmpty
                        || vm.weekResponse.days.allSatisfy({ $0.lessons.isEmpty })
                    {
                        Text("Schulfrei.")
                            .font(UberFont.text(15))
                            .foregroundStyle(EduFlowPalette.inkMuted(scheme))
                            .frame(maxWidth: .infinity)
                            .padding(48)
                            .background(SwipeRectProbe { swipeTracker.emptyRect = $0 })
                    } else {
                        weekMatrix
                    }
                } else if vm.dayResponse.lessons.isEmpty {
                    Text("Schulfrei.")
                        .font(UberFont.text(15))
                        .foregroundStyle(EduFlowPalette.inkMuted(scheme))
                        .frame(maxWidth: .infinity)
                        .padding(48)
                        .background(SwipeRectProbe { swipeTracker.emptyRect = $0 })
                } else {
                    dayList(vm.dayResponse.lessons)
                }
                if vm.cachedAt != nil {
                    OfflineNotice(savedAt: vm.cachedAt)
                } else if let info = vm.weekMode ? vm.weekResponse.cacheInfo : vm.dayResponse.cacheInfo,
                    !info.isEmpty
                {
                    Text(info)
                        .font(UberFont.text(12))
                        .foregroundStyle(EduFlowPalette.inkDim(scheme))
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(20)
            .frame(maxWidth: 1100)
            .frame(maxWidth: .infinity)
        }
        .background(EduFlowPalette.canvas(scheme))
        .navigationTitle(NSLocalizedString("Timetable", value: "Timetable", comment: "Stundenplan: Titel"))
        .task { await vm.load(onSessionExpired: onSessionExpired) }
        .refreshable { await refreshNow() }
        .onRefreshCommand { requestRefresh() }
        // Trackpad-Wische kommen als Scroll-Ereignisse (Issue #15):
        // lokaler Monitor nur, solange diese Ansicht sichtbar ist.
        .onAppear {
            MainActor.assumeIsolated { installSwipeMonitor() }
        }
        .onDisappear {
            MainActor.assumeIsolated { swipeTracker.uninstall() }
        }
    }

    // MARK: - Neuladen (Knopf wie bei Nachrichten und Schule, plus ⌘R)

    /// Derselbe Knopf wie auf Nachrichten und Schule: Symbol, Tooltip und
    /// Sperre während des Ladens.
    private var refreshButton: some View {
        IconButton(
            icon: "arrow.clockwise",
            label: NSLocalizedString("common_refresh", value: "Refresh", comment: "Aktion: neu laden"),
            disabled: refresh.isRunning || vm.isLoading
        ) {
            requestRefresh()
        }
    }

    /// Knopf, Ziehgeste und ⌘R landen hier.
    @MainActor
    private func requestRefresh() {
        Task { await refreshNow() }
    }

    /// Genau eine Anfrage gleichzeitig; `refresh: true` bleibt wie bisher
    /// (Offline-Cache unverändert).
    @MainActor
    private func refreshNow() async {
        guard !vm.isLoading else { return }
        await refresh.run {
            await vm.load(refresh: true, onSessionExpired: onSessionExpired)
        }
    }

    // MARK: - Trackpad-Wische (Issue #15: links weiter, rechts zurück)

    /// Lokalen Scroll-Monitor installieren (einmalig gesichert im
    /// Tracker). Die Lade-Sperre bleibt hier view-seitig: Der reine
    /// Akkumulator feuert die Entscheidung, genavigiert wird nur,
    /// wenn gerade kein Laden läuft — über denselben `step`-Trichter
    /// wie die ‹ ›-Knöpfe. Kein globaler Monitor (keine
    /// Accessibility-Freigabe nötig); Abbau in `onDisappear`.
    @MainActor
    private func installSwipeMonitor() {
        swipeTracker.canFire = { !vm.isLoading }
        swipeTracker.onStep = { step in
            Task { await vm.step(step, onSessionExpired: onSessionExpired) }
        }
        swipeTracker.install()
    }

    // MARK: - Tagesliste

    /// Reguläre Stunden mit Perioden-Badge; mittägliche Lernzeit läuft
    /// bewusst separat ohne Stunden-Badge, damit sie nicht wie Unterricht
    /// wirkt.
    private func dayList(_ lessons: [Lesson]) -> some View {
        let regular = lessons.filter { !$0.isLernzeit }
        let lernzeit = lessons.filter { $0.isLernzeit }
        return VStack(spacing: 8) {
            ForEach(Array(regular.enumerated()), id: \.element.uid) { index, lesson in
                HStack(spacing: 12) {
                    Text(lesson.period)
                        .font(UberFont.text(14, weight: .heavy))
                        .frame(width: 52)
                        .frame(minHeight: 66)
                        .background(EduFlowPalette.surface1(scheme))
                        .clipShape(.rect(cornerRadius: 10))
                        .overlay {
                            RoundedRectangle(cornerRadius: 10)
                                .stroke(EduFlowPalette.border(scheme), lineWidth: 1)
                        }
                    LessonCell(lesson: lesson)
                }
                .riseIn(delay: Double(min(index, 8)) * 0.05)
            }
            if !lernzeit.isEmpty {
                HStack(spacing: 8) {
                    Tag(NSLocalizedString("Lernzeit", value: "Study time", comment: "Timetable: study time"), style: .muted)
                    Spacer(minLength: 0)
                }
                .padding(.top, regular.isEmpty ? 0 : 6)
                ForEach(Array(lernzeit.enumerated()), id: \.element.uid) { index, lesson in
                    LessonCell(lesson: lesson)
                        .riseIn(delay: Double(min(regular.count + index, 8)) * 0.05)
                }
            }
        }
        // Tagesliste ist ihre eigene Wischfläche (Issue #15); die
        // Wochenmatrix unten ist ausgeschlossen (siehe dort).
        .background(SwipeRectProbe { swipeTracker.dayListRect = $0 })
    }

    // MARK: - Wochenmatrix (`.tt-matrix`)
    //
    // Ausdrücklich AUS der Wischfläche ausgeschlossen: Die waagrechte
    // ScrollView gehört ganz dem Scrollen (Akzeptanz #15). Ihr
    // Rechteck wird nur gemessen, damit der Monitor sie in Ruhe
    // lässt; gewischt wird in der Woche über Kopfbereich/Leerzustände.

    private var weekMatrix: some View {
        let days = vm.weekResponse.days
        return ScrollView(.horizontal, showsIndicators: false) {
            LazyVGrid(
                columns: [GridItem(.fixed(52), spacing: 8)] + Array(
                    repeating: GridItem(.flexible(minimum: 128), spacing: 8),
                    count: max(days.count, 1)
                ),
                spacing: 8
            ) {
                Color.clear
                    .frame(height: 10)
                ForEach(days, id: \.date) { day in
                    VStack(spacing: 0) {
                        Text(day.dayName)
                            .font(UberFont.text(14, weight: .heavy))
                            .tracking(-0.3)
                            .foregroundStyle(
                                day.isToday
                                    ? accent.resolved(scheme)
                                    : EduFlowPalette.ink(scheme)
                            )
                        Text(day.dayDate)
                            .font(UberFont.text(11, weight: .semibold))
                            .foregroundStyle(EduFlowPalette.inkMuted(scheme))
                        if day.isToday {
                            Tag("Today", style: .solid)
                                .padding(.top, 4)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                }
                ForEach(periodRows(days: days), id: \.self) { period in
                    Text(period)
                        .font(UberFont.text(14, weight: .heavy))
                        .frame(minHeight: 66)
                        .frame(maxWidth: .infinity)
                        .background(EduFlowPalette.surface1(scheme))
                        .clipShape(.rect(cornerRadius: 10))
                        .overlay {
                            RoundedRectangle(cornerRadius: 10)
                                .stroke(EduFlowPalette.border(scheme), lineWidth: 1)
                        }
                    ForEach(days, id: \.date) { day in
                        let matches = day.lessons.filter { $0.period == period || $0.rowPeriod == period }
                        if let lesson = matches.first(where: { $0.isEvent }) ?? matches.first {
                            LessonCell(lesson: lesson)
                        } else {
                            Text(verbatim: "–")
                                .font(UberFont.text(12))
                                .foregroundStyle(EduFlowPalette.inkDim(scheme))
                                .frame(maxWidth: .infinity, minHeight: 66)
                        }
                    }
                }
            }
            .padding(.vertical, 8)
        }
        .background(SwipeRectProbe { swipeTracker.matrixRect = $0 })
    }

    /// Zeilenraster wie im Web: nur aus regulären Stunden (ohne
    /// Veranstaltungen). Veranstaltungen ersetzen dadurch die betroffene
    /// Stunde in der bestehenden Zeile statt eigene Zeilen zu erzeugen.
    /// Fällt das Raster ohne Events leer aus (reine Veranstaltungs­woche),
    /// fallen wir auf alle Stunden zurück, damit nichts verloren geht.
    private func periodRows(days: [TimetableWeekDay]) -> [String] {
        func collect(skippingEvents: Bool) -> [String] {
            var seen: [String] = []
            for day in days {
                for lesson in day.lessons {
                    if skippingEvents, lesson.isEvent { continue }
                    let key = lesson.rowPeriod.isEmpty ? lesson.period : lesson.rowPeriod
                    if !key.isEmpty, !seen.contains(key) {
                        seen.append(key)
                    }
                }
            }
            return seen.sorted {
                (Int($0.prefix(while: { $0.isNumber })) ?? 99) < (Int($1.prefix(while: { $0.isNumber })) ?? 99)
            }
        }
        let regular = collect(skippingEvents: true)
        if !regular.isEmpty { return regular }
        return collect(skippingEvents: false)
    }
}

/// Hält Akkumulator, Wischflächen und den lokalen Scroll-Monitor
/// für Trackpad-Wische im Stundenplan (Issue #15). Ein lokaler
/// Monitor sieht nur Ereignisse der eigenen App (kein
/// Accessibility-Recht nötig) und läuft auf dem Haupt-Thread;
/// Installation/Abbau sind `@MainActor`-gebunden, der Handler
/// geht über `assumeIsolated` (lokale Monitore liefern auf Main).
@MainActor
private final class TimetableSwipeTracker {
    var accumulator = TimetableSwipeAccumulator()
    /// Flächen in SwiftUI-`global`-Koordinaten (von `SwipeRectProbe`).
    var headerRect: CGRect?
    var dayListRect: CGRect?
    var emptyRect: CGRect?
    /// Wochenmatrix = Ausschlussfläche (reines Scrollen dort).
    var matrixRect: CGRect?
    /// Lade-Sperre und Navigation bleiben view-seitig (siehe DayView).
    var canFire: () -> Bool = { true }
    var onStep: (Int) -> Void = { _ in }

    private var monitor: Any?
    /// Identität des Fensters dieser Ansicht (Festpinnen beim
    /// ersten Ereignis, falls beim Installieren keins Schlüssel war).
    private var windowID: ObjectIdentifier?

    /// Erlaubte Flächen abzüglich der (in Wochenansicht) Matrix.
    var swipeScope: TimetableSwipeScope {
        TimetableSwipeScope(
            includedRects: [headerRect, dayListRect, emptyRect].compactMap { $0 },
            excludedRects: matrixRect.map { [$0] } ?? []
        )
    }

    /// Einmalig installieren; erneute Aufrufe sind No-Ops. Der
    /// Handler liest nur Sendable-Werte aus dem Ereignis und geht
    /// damit auf den Haupt-Aktor (lokale Monitore laufen auf Main).
    func install() {
        guard monitor == nil else { return }
        windowID = NSApp.keyWindow.map(ObjectIdentifier.init)
        monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            guard let self else { return event }
            let eventWindowID = event.window.map(ObjectIdentifier.init)
            let location = event.locationInWindow
            let contentRect = event.window?.contentLayoutRect ?? .zero
            let deltaX = Double(event.scrollingDeltaX)
            let deltaY = Double(event.scrollingDeltaY)
            let phase: TimetableSwipePhase
            switch event.phase {
            case .began: phase = .began
            case .changed: phase = .changed
            case .ended: phase = .ended
            case .cancelled: phase = .cancelled
            default: phase = .none
            }
            let precise = event.hasPreciseScrollingDeltas
            let isMomentum = event.momentumPhase != []
            let consume = MainActor.assumeIsolated {
                self.decide(
                    windowID: eventWindowID,
                    locationInWindow: location,
                    windowContentRect: contentRect,
                    deltaX: deltaX,
                    deltaY: deltaY,
                    phase: phase,
                    precise: precise,
                    isMomentum: isMomentum
                )
            }
            return consume ? nil : event
        }
    }

    func uninstall() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
        }
        monitor = nil
        windowID = nil
        accumulator.reset()
    }

    /// Entscheidung für ein Scroll-Ereignis: `true` = schlucken
    /// (Ereignis an den ScrollView nicht weiterreichen).
    private func decide(
        windowID eventWindowID: ObjectIdentifier?,
        locationInWindow: CGPoint,
        windowContentRect: CGRect,
        deltaX: Double,
        deltaY: Double,
        phase: TimetableSwipePhase,
        precise: Bool,
        isMomentum: Bool
    ) -> Bool {
        guard let eventWindowID else { return false }
        // Nur das Fenster dieser Ansicht; erstes Ereignis pinnt es.
        if windowID == nil { windowID = eventWindowID }
        guard eventWindowID == windowID else { return false }

        let point = TimetableSwipeScope.globalPoint(
            locationInWindow: locationInWindow,
            windowContentRect: windowContentRect
        )
        switch accumulator.feed(
            deltaX: deltaX,
            deltaY: deltaY,
            phase: phase,
            precise: precise,
            isMomentum: isMomentum,
            inScope: swipeScope.contains(point)
        ) {
        case .pass:
            return false
        case .consume:
            return true
        case .fire(let step):
            if canFire() { onStep(step) }
            return true
        }
    }
}

/// Misst die `global`-Fläche seines Containers per `GeometryReader`
/// im Hintergrund und meldet sie an den Wisch-Tracker (Issue #15).
/// Beim Verlassen der Hierarchie (Moduswechsel, Zweigwechsel) meldet
/// er `nil`, damit keine veralteten Rechtecke stehen bleiben —
/// etwa das Matrix-Rechteck mitten in der Tagesansicht.
private struct SwipeRectProbe: View {
    var onRect: (CGRect?) -> Void
    @State private var lastRect: CGRect?

    var body: some View {
        GeometryReader { geo in
            Color.clear
                .onAppear { report(geo.frame(in: .global)) }
                .onChange(of: geo.frame(in: .global)) { _, new in report(new) }
        }
        .onDisappear { onRect(nil) }
    }

    private func report(_ rect: CGRect) {
        guard rect != lastRect else { return }
        lastRect = rect
        onRect(rect)
    }
}

/// Umschalter-Pille (`.view-toggle a`): aktiv in Akzent.
private struct TogglePill: ButtonStyle {
    @Environment(\.colorScheme) var scheme
    @Environment(\.uberAccent) var accent
    let active: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(UberFont.text(13, weight: .bold))
            .padding(.vertical, 8)
            .padding(.horizontal, 20)
            .background(active ? accent.resolved(scheme) : Color.clear)
            .foregroundStyle(active ? accent.resolvedInk(scheme) : EduFlowPalette.inkMuted(scheme))
            .clipShape(.capsule)
    }
}

/// Stunden-Zelle (`.tt-cell`): Entfall (rot, durchgestrichen),
/// Veranstaltung (bernstein, ersetzt die Stunde), Online (blau) und
/// Lernzeit (gedeckt, kein Unterricht) sind über Tags unterscheidbar.
/// Der Klassenraum steht unter dem Lehrernamen statt dahinter.
public struct LessonCell: View {
    @Environment(\.colorScheme) var scheme
    public let lesson: Lesson

    public init(lesson: Lesson) {
        self.lesson = lesson
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(lesson.title)
                .font(UberFont.text(13, weight: lesson.isLernzeit ? .semibold : .bold))
                .tracking(-0.2)
                .lineLimit(2)
                .strikethrough(lesson.isCancelled)
                .foregroundStyle(lesson.isLernzeit ? EduFlowPalette.inkMuted(scheme) : EduFlowPalette.ink(scheme))
            Text(lesson.time)
                .font(UberFont.text(11))
                .foregroundStyle(EduFlowPalette.inkMuted(scheme))
            if !lesson.teachers.isEmpty {
                Text(lesson.teachers)
                    .font(UberFont.text(11))
                    .foregroundStyle(EduFlowPalette.inkMuted(scheme))
                    .lineLimit(1)
            }
            if !lesson.rooms.isEmpty {
                Text(roomLine)
                    .font(UberFont.text(11))
                    .foregroundStyle(EduFlowPalette.inkMuted(scheme))
                    .lineLimit(1)
            }
            if hasStateTags {
                HStack(spacing: 6) {
                    if lesson.isCancelled {
                        Tag(NSLocalizedString("Entfall", value: "Cancellation", comment: "Timetable: cancellation"), style: .red)
                    }
                    if lesson.isEvent {
                        Tag(NSLocalizedString("Veranstaltung", value: "Event", comment: "Timetable: event"), style: .amber)
                    }
                    if lesson.isOnline {
                        Tag("Online", style: .blue)
                    }
                    if lesson.isLernzeit {
                        Tag(NSLocalizedString("Lernzeit", value: "Study time", comment: "Timetable: study time"), style: .muted)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, minHeight: 66, alignment: .leading)
        .padding(8)
        .background(cellBackground)
        .clipShape(.rect(cornerRadius: 10))
        .overlay {
            RoundedRectangle(cornerRadius: 10)
                .stroke(cellBorder, lineWidth: 1)
        }
        .opacity(lesson.isCancelled ? 0.6 : 1)
    }

    private var roomLine: String {
        String(format: NSLocalizedString("timetable_room", value: "Room %@", comment: "Stundenplan: Raumzeile"), lesson.rooms)
    }

    private var hasStateTags: Bool {
        lesson.isCancelled || lesson.isEvent || lesson.isOnline || lesson.isLernzeit
    }

    private var cellBackground: Color {
        if lesson.isLernzeit { return EduFlowPalette.surface1(scheme) }
        if lesson.isEvent { return Color(red: 1, green: 0.98, blue: 0.92) }
        return EduFlowPalette.card(scheme)
    }

    private var cellBorder: Color {
        if lesson.isEvent { return EduFlowPalette.amber }
        return EduFlowPalette.border(scheme)
    }
}

/// Kompakte Stunden-Zeile für die Übersicht (Titel + Zeit + Kennzeichen).
public struct LessonRow: View {
    @Environment(\.colorScheme) var scheme
    public let lesson: Lesson

    public init(_ lesson: Lesson) {
        self.lesson = lesson
    }

    public var body: some View {
        HStack(spacing: 12) {
            Text(lesson.period)
                .font(UberFont.text(14, weight: .heavy))
                .frame(minWidth: 44, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                Text(lesson.title)
                    .font(UberFont.text(14, weight: .bold))
                    .strikethrough(lesson.isCancelled)
                Text(verbatim: detailLine)
                    .font(UberFont.text(12))
                    .foregroundStyle(EduFlowPalette.inkMuted(scheme))
                if hasStateTags {
                    HStack(spacing: 6) {
                        if lesson.isCancelled {
                            Tag(NSLocalizedString("Entfall", value: "Cancellation", comment: "Timetable: cancellation"), style: .red)
                        }
                        if lesson.isEvent {
                            Tag(NSLocalizedString("Veranstaltung", value: "Event", comment: "Timetable: event"), style: .amber)
                        }
                        if lesson.isOnline {
                            Tag("Online", style: .blue)
                        }
                        if lesson.isLernzeit {
                            Tag(NSLocalizedString("Lernzeit", value: "Study time", comment: "Timetable: study time"), style: .muted)
                        }
                    }
                }
            }
            Spacer()
        }
        .padding(.vertical, 2)
    }

    /// Zeit · Lehrer · Raum, nur gesetzte Teile (keine leeren Trenner).
    private var detailLine: String {
        [lesson.time, lesson.teachers, lesson.rooms]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
    }

    private var hasStateTags: Bool {
        lesson.isCancelled || lesson.isEvent || lesson.isOnline || lesson.isLernzeit
    }
}
