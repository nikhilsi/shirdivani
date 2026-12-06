import SwiftUI

/// Parayan (spec 3.5): pick a schedule and a start day, then read a day at a time. In the list style of the voice
/// picker. The words are drafts for Nikhil's OK (docs/app-text-for-review.md, Parayan).
///
/// - With no parayan running, it offers the three schedules and a start day. Thursday to Thursday starts on a
///   Thursday, so it offers Thursdays only.
/// - With one running, it shows today (the first day not done) with its readings, each opening in the reader with
///   the parayan's own place, and Mark read. Below are all the days with their dates, counted from the start as a
///   guide only.
/// - Today's readings play from the parayan's place and stop at the end of the day; the day is done when its last
///   reading plays to the end (PlaybackService).
/// - One parayan runs at a time. Stop forgets it; when every day is done it offers another.
struct ParayanView: View {
    let dataService: DataService
    @Bindable var settings: AppSettings
    let playback: PlaybackService
    let theme: AppTheme

    @State private var schedule: ParayanSchedule = ParayanView.firstSchedule
    @State private var startDay = ParayanView.today
    @State private var thursday = ParayanLogic.defaultThursday(from: ParayanView.today) ?? ParayanView.today
    @State private var confirmingMarkRead = false
    @State private var confirmingStop = false
    @State private var confirmingUndo = false

    private var order: [String] { dataService.index?.chapters.map(\.key) ?? [] }

    var body: some View {
        List {
            if let parayan = settings.parayan {
                running(parayan, days: ParayanLogic.days(parayan.schedule, order: order))
            } else {
                chooser
            }
        }
        .scrollContentBackground(.hidden)
        .background(theme.backgroundColor)
        .navigationTitle("Parayan")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(theme.backgroundColor, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
    }

    /// Today. Test aid for debug builds: "-SVToday 2026-12-03" fixes it (at noon), for the UI tests (#719).
    static var today: Date {
        #if DEBUG
        if let day = UserDefaults.standard.string(forKey: "SVToday"), let date = ParayanLogic.date(ofDay: 1, start: day) {
            return date
        }
        #endif
        return Date()
    }

    /// The schedule chosen when the screen opens: Saptah. Test aid for debug builds: "-SVSchedule thursday".
    private static var firstSchedule: ParayanSchedule {
        #if DEBUG
        if let s = UserDefaults.standard.string(forKey: "SVSchedule").flatMap(ParayanSchedule.init) { return s }
        #endif
        return .saptah
    }

    // MARK: Words

    static func name(_ schedule: ParayanSchedule) -> String {
        switch schedule {
        case .saptah: String(localized: "Saptah, 7 days")
        case .thursday: String(localized: "Thursday to Thursday, 8 days")
        case .daily: String(localized: "A chapter a day, 48 days")
        }
    }

    /// The name without its length, where the day count follows: "Saptah · Day 3 of 7".
    static func shortName(_ schedule: ParayanSchedule) -> String {
        switch schedule {
        case .saptah: String(localized: "Saptah")
        case .thursday: String(localized: "Thursday to Thursday")
        case .daily: String(localized: "A chapter a day")
        }
    }

    static func description(_ schedule: ParayanSchedule) -> String {
        switch schedule {
        case .saptah:
            String(localized: "The book in seven days, starting on any day. The days follow the Sansthan's Hindi edition.")
        case .thursday:
            String(localized: "Starts on a Thursday, Baba's day. The same seven days, then the Epilogue again on day 8.")
        case .daily:
            String(localized: "One reading a day. Devotees call it the 51-day parayan. This English book joins three pairs of chapters, so it takes 48 days.")
        }
    }

    private nonisolated static func longDate(_ date: Date) -> String {
        date.formatted(.dateTime.weekday(.wide).month(.abbreviated).day())
    }

    private nonisolated static func shortDate(_ date: Date) -> String {
        date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
    }

    // MARK: Choosing a schedule

    @ViewBuilder
    private var chooser: some View {
        Section {
            ForEach(ParayanSchedule.allCases) { s in
                Button { schedule = s } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(verbatim: Self.name(s))
                                .font(.headline)
                                .foregroundStyle(theme.primaryTextColor)
                            Text(verbatim: Self.description(s))
                                .font(.caption)
                                .foregroundStyle(theme.secondaryTextColor)
                        }
                        Spacer(minLength: 8)
                        Image(systemName: "checkmark")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(theme.accentColor)
                            .opacity(schedule == s ? 1 : 0)
                            .accessibilityHidden(true)
                    }
                    .contentShape(Rectangle())
                }
                .accessibilityAddTraits(schedule == s ? .isSelected : [])
                .accessibilityIdentifier("parayan.schedule.\(s.rawValue)")     // test names for the UI tests (#719)
                .listRowBackground(theme.cardBackgroundColor)
            }
        } header: {
            // The theme's secondary color: the system's gray is 3.3 to 3.4:1 on the light themes' page (#719).
            Text("Schedule").foregroundStyle(theme.secondaryTextColor)
        }

        Section {
            if schedule == .thursday {
                Picker("Start day", selection: $thursday) {
                    ForEach(ParayanLogic.thursdays(from: Self.today), id: \.self) { day in
                        Text(verbatim: Self.longDate(day)).tag(day)
                    }
                }
                .foregroundStyle(theme.primaryTextColor)
                .listRowBackground(theme.cardBackgroundColor)
            } else {
                DatePicker("Start day", selection: $startDay, displayedComponents: .date)
                    .foregroundStyle(theme.primaryTextColor)
                    .listRowBackground(theme.cardBackgroundColor)
            }
        } footer: {
            Text("The dates are a guide. If you miss a day, the next day waits for you.")
                .foregroundStyle(theme.secondaryTextColor)
        }

        Section {
            Button {
                settings.startParayan(schedule, start: schedule == .thursday ? thursday : startDay)
            } label: {
                Text("Start")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .foregroundStyle(theme.accentColor)
            .accessibilityIdentifier("parayan.start")
            .listRowBackground(theme.cardBackgroundColor)
        }
    }

    // MARK: A parayan running

    @ViewBuilder
    private func running(_ parayan: Parayan, days: [ParayanDay]) -> some View {
        let today = ParayanLogic.today(parayan, days: days)
        Section {
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: Self.name(parayan.schedule))
                    .font(.system(.title3, design: .serif).weight(.semibold))
                    .foregroundStyle(theme.primaryTextColor)
                    .accessibilityAddTraits(.isHeader)
                if let start = ParayanLogic.date(ofDay: 1, start: parayan.start) {
                    Text("Started \(Self.longDate(start))")
                        .font(.subheadline)
                        .foregroundStyle(theme.secondaryTextColor)
                }
                Text(today.map { String(localized: "Day \($0.number) of \(days.count)") } ?? String(localized: "All \(days.count) days are read."))
                    .font(.subheadline)
                    .foregroundStyle(theme.secondaryTextColor)
            }
            .padding(.vertical, 4)
            .accessibilityElement(children: .combine)
            .listRowBackground(theme.cardBackgroundColor)
        }

        if let today {
            todaySection(parayan, today: today)
        } else {
            Section {
                Button {
                    playback.detach(fromParayan: parayan.id)
                    settings.stopParayan()
                } label: {
                    Text("Start another parayan")
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .foregroundStyle(theme.accentColor)
                .accessibilityIdentifier("parayan.another")
                .listRowBackground(theme.cardBackgroundColor)
            }
        }

        Section {
            ForEach(days) { day in
                dayRow(day, parayan: parayan, isToday: day.number == today?.number)
                    .listRowBackground(theme.cardBackgroundColor)
                if day.number == ParayanLogic.lastDayDone(parayan, days: days)?.number {
                    undoRow(day, parayan: parayan)
                }
            }
        } header: {
            Text("Days").foregroundStyle(theme.secondaryTextColor)
        }

        if today != nil {
            Section {
                Button(role: .destructive) { confirmingStop = true } label: {
                    Text("Stop this parayan")
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .accessibilityIdentifier("parayan.stop")
                .listRowBackground(theme.cardBackgroundColor)
            } footer: {
                Text("One parayan runs at a time.").foregroundStyle(theme.secondaryTextColor)
            }
            .confirmationDialog("Stop this parayan?", isPresented: $confirmingStop, titleVisibility: .visible) {
                Button("Stop parayan", role: .destructive) {
                    playback.detach(fromParayan: parayan.id)
                    settings.stopParayan()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("The days you have read and your place in it are forgotten.")
            }
        }
    }

    /// Today: its date, its readings (the one holding the parayan's place first, as Continue), and Mark read.
    @ViewBuilder
    private func todaySection(_ parayan: Parayan, today: ParayanDay) -> some View {
        let place = ParayanLogic.todaysPlace(settings.place(for: .parayan(parayan.id)), today: today)
        Section {
            if let place, let summary = dataService.summary(key: place.chapter) {
                NavigationLink(value: Route.parayanChapter(place.chapter, parayan: parayan.id)) {
                    HStack(spacing: 12) {
                        Image(systemName: "play.circle")
                            .font(.title2)
                            .foregroundStyle(theme.accentColor)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Continue")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(theme.accentColor)
                            Text(verbatim: summary.chapterLine)
                                .font(.headline)
                                .foregroundStyle(theme.primaryTextColor)
                            Text(verbatim: placeWords(place) ?? summary.title)
                                .font(.footnote)
                                .foregroundStyle(theme.secondaryTextColor)
                                .lineLimit(1)
                        }
                    }
                    .padding(.vertical, 2)
                    .accessibilityElement(children: .combine)
                }
                .accessibilityIdentifier("parayan.continue")
                .listRowBackground(theme.cardBackgroundColor)
            }
            ForEach(today.keys, id: \.self) { key in
                if let summary = dataService.summary(key: key) {
                    NavigationLink(value: Route.parayanChapter(key, parayan: parayan.id)) {
                        VStack(alignment: .leading, spacing: 2) {
                            // The Epilogue's line and title are the same word: once is enough.
                            if summary.chapterLine != summary.title {
                                Text(verbatim: summary.chapterLine)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(theme.accentColor)
                            }
                            Text(verbatim: summary.title)
                                .font(.headline)
                                .foregroundStyle(theme.primaryTextColor)
                        }
                        .accessibilityElement(children: .combine)
                    }
                    .accessibilityIdentifier("parayan.today.\(key)")
                    .listRowBackground(theme.cardBackgroundColor)
                }
            }
            Button { confirmingMarkRead = true } label: {
                Label("Mark read", systemImage: "checkmark.circle")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .foregroundStyle(theme.accentColor)
            .accessibilityIdentifier("parayan.markRead")
            .listRowBackground(theme.cardBackgroundColor)
            .confirmationDialog("Mark Day \(today.number) read?", isPresented: $confirmingMarkRead, titleVisibility: .visible) {
                Button("Mark read") {
                    playback.detach(fromParayan: parayan.id)
                    settings.markParayanDayRead(days: ParayanLogic.days(parayan.schedule, order: order))
                }
                Button("Cancel", role: .cancel) {}
            }
        } header: {
            Text(todayHeader(parayan, today: today)).foregroundStyle(theme.secondaryTextColor)
        } footer: {
            Text("Play reads today's chapters and stops at the end of the day. If you read without listening, tap Mark read.")
                .foregroundStyle(theme.secondaryTextColor)
        }
    }

    /// "Today: Day 3 · Tuesday, Dec 1" when the day's date is today; otherwise the day and its own date, such as
    /// "Day 8 · Thursday, Dec 3", for a slipped day, a future start or a day reached early (parayan review finding 5).
    private func todayHeader(_ parayan: Parayan, today: ParayanDay) -> String {
        guard let date = ParayanLogic.date(ofDay: today.number, start: parayan.start) else {
            return String(localized: "Day \(today.number)")
        }
        if ParayanLogic.isOnItsDate(day: today.number, start: parayan.start, now: Self.today) {
            return String(localized: "Today: Day \(today.number) · \(Self.longDate(date))")
        }
        return String(localized: "Day \(today.number) · \(Self.longDate(date))")
    }

    private func dayRow(_ day: ParayanDay, parayan: Parayan, isToday: Bool) -> some View {
        let done = day.number <= parayan.daysDone
        let date = ParayanLogic.date(ofDay: day.number, start: parayan.start).map(Self.shortDate)
        return HStack(spacing: 12) {
            Image(systemName: done ? "checkmark.circle.fill" : (isToday ? "circle.inset.filled" : "circle"))
                .font(.title3)
                .foregroundStyle(done || isToday ? theme.accentColor : theme.secondaryTextColor)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(date.map { String(localized: "Day \(day.number) · \($0)") } ?? String(localized: "Day \(day.number)"))
                    .font(.subheadline.weight(isToday ? .semibold : .regular))
                    .foregroundStyle(theme.primaryTextColor)
                Text(verbatim: ParayanLogic.chaptersLine(day.keys))
                    .font(.footnote)
                    .foregroundStyle(theme.secondaryTextColor)
            }
            Spacer(minLength: 4)
            if isToday {
                Text("Today")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(theme.accentColor)
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
        .accessibilityValue(done ? String(localized: "Read") : "")
        .accessibilityIdentifier("parayan.day.\(day.number)")
    }

    /// Undo under the most recent day done, by play or by Mark read (Nikhil, Dec 1: parayan review finding 3). It
    /// asks first; today goes back to that day, and the parayan's place stays as it is. A play of the parayan
    /// loaded now stops writing its place, as after Mark read, since its day isn't today any more.
    private func undoRow(_ day: ParayanDay, parayan: Parayan) -> some View {
        Button { confirmingUndo = true } label: {
            Label("Mark Day \(day.number) unread", systemImage: "arrow.uturn.backward")
                .font(.subheadline)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        }
        .foregroundStyle(theme.accentColor)
        .accessibilityIdentifier("parayan.unread")
        .listRowBackground(theme.cardBackgroundColor)
        .confirmationDialog("Mark Day \(day.number) unread?", isPresented: $confirmingUndo, titleVisibility: .visible) {
            Button("Mark unread") {
                playback.detach(fromParayan: parayan.id)
                settings.undoParayanDay()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Day \(day.number) becomes today again.")
        }
    }

    /// The first words of the sentence where the parayan's reading stopped.
    private func placeWords(_ place: ContinuePlace) -> String? {
        dataService.chapter(key: place.chapter)?.units.first { $0.id == place.unit }
            .flatMap(ReaderLogic.continueWords)
    }
}
