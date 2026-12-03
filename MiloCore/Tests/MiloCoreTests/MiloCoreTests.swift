import Foundation
import Testing
@testable import MiloCore

private let lisbon = MiloCalendar.gregorian(locale: "pt_PT", timeZone: "Europe/Lisbon")
private let newYork = MiloCalendar.gregorian(locale: "en_US", timeZone: "America/New_York")

private func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 12, _ min: Int = 0, _ cal: MiloCalendar = lisbon) -> Date {
    cal.calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
}

private func day(_ y: Int, _ m: Int, _ d: Int) -> DayKey { DayKey(year: y, month: m, day: d) }

// MARK: - Week math

@Suite struct WeekMathTests {
    @Test func portugalWeekStartsMonday() {
        // Thu 10 Dec 2026
        #expect(lisbon.weekStart(containing: day(2026, 12, 10)) == day(2026, 12, 7))
        #expect(lisbon.orderedWeekdays.first == 2)
    }

    @Test func usWeekStartsSunday() {
        #expect(newYork.weekStart(containing: day(2026, 12, 10)) == day(2026, 12, 6))
        #expect(newYork.orderedWeekdays.first == 1)
    }

    @Test func overrideWeekStart() {
        let sat = MiloCalendar.gregorian(locale: "pt_PT", timeZone: "Europe/Lisbon", weekStart: .saturday)
        #expect(sat.weekStart(containing: day(2026, 12, 10)) == day(2026, 12, 5))
    }

    @Test func weekDaysCrossMonthAndYear() {
        let days = lisbon.weekDays(containing: day(2027, 1, 1))
        #expect(days.count == 7)
        #expect(days.first == day(2026, 12, 28))
        #expect(days.last == day(2027, 1, 3))
    }

    @Test func dayArithmeticAcrossDST() {
        // Lisbon springs forward on Sun 29 Mar 2026 and falls back Sun 25 Oct 2026.
        #expect(day(2026, 3, 28).adding(days: 1, calendar: lisbon.calendar) == day(2026, 3, 29))
        #expect(day(2026, 3, 29).adding(days: 1, calendar: lisbon.calendar) == day(2026, 3, 30))
        #expect(day(2026, 10, 25).adding(days: -1, calendar: lisbon.calendar) == day(2026, 10, 24))
        #expect(day(2026, 3, 27).days(to: day(2026, 3, 31), calendar: lisbon.calendar) == 4)
    }

    @Test func monthWeeks() {
        let weeks = lisbon.weekStarts(inMonthOf: day(2026, 12, 15))
        #expect(weeks.first == day(2026, 11, 30))
        #expect(weeks.count == 5)
        #expect(lisbon.owningMonth(ofWeekStarting: day(2026, 11, 30)) == day(2026, 12, 1))
        #expect(lisbon.daysInMonth(containing: day(2028, 2, 3)) == 29)
    }

    @Test func storageRoundTrip() {
        #expect(DayKey(storageString: day(2026, 1, 5).storageString) == day(2026, 1, 5))
        #expect(DayKey(storageString: "nope") == nil)
    }
}

// MARK: - Carry-over

@Suite struct CarryOverTests {
    @Test func onlyYesterdaysUnfinishedOneOffs() {
        let today = day(2026, 12, 8)
        let a = UUID(), b = UUID(), c = UUID(), d = UUID(), e = UUID()
        let tasks = [
            CarryOverCandidate(id: a, day: day(2026, 12, 7), isDone: false),
            CarryOverCandidate(id: b, day: day(2026, 12, 7), isDone: true),
            CarryOverCandidate(id: c, day: day(2026, 12, 7), isDone: false, isRecurringInstance: true),
            CarryOverCandidate(id: d, day: day(2026, 12, 6), isDone: false),
            CarryOverCandidate(id: e, day: day(2026, 12, 7), isDone: false, wasDismissed: true),
        ]
        #expect(CarryOver.candidates(tasks, today: today, calendar: lisbon.calendar) == [a])
    }

    @Test func acrossMonthBoundary() {
        let id = UUID()
        let tasks = [CarryOverCandidate(id: id, day: day(2026, 11, 30), isDone: false)]
        #expect(CarryOver.candidates(tasks, today: day(2026, 12, 1), calendar: lisbon.calendar) == [id])
    }

    @Test func promptsOncePerDay() {
        let today = day(2026, 12, 8)
        #expect(CarryOver.shouldPrompt(candidateCount: 2, lastPromptDay: day(2026, 12, 7), today: today))
        #expect(!CarryOver.shouldPrompt(candidateCount: 2, lastPromptDay: today, today: today))
        #expect(!CarryOver.shouldPrompt(candidateCount: 0, lastPromptDay: nil, today: today))
    }
}

// MARK: - Recurrence

@Suite struct RecurrenceTests {
    let cal = lisbon.calendar

    @Test func weekdaysSkipWeekend() {
        let days = RecurrenceRule.weekdays.occurrences(from: day(2026, 12, 7), through: day(2026, 12, 13), anchor: day(2026, 12, 1), calendar: cal)
        #expect(days == [day(2026, 12, 7), day(2026, 12, 8), day(2026, 12, 9), day(2026, 12, 10), day(2026, 12, 11)])
    }

    @Test func notBeforeAnchor() {
        #expect(!RecurrenceRule.daily.occurs(on: day(2026, 12, 6), anchor: day(2026, 12, 7), calendar: cal))
        #expect(RecurrenceRule.daily.occurs(on: day(2026, 12, 7), anchor: day(2026, 12, 7), calendar: cal))
    }

    @Test func weeklyAndCustom() {
        let tuesday = 3
        #expect(RecurrenceRule.weekly(weekday: tuesday).occurrences(from: day(2026, 12, 1), through: day(2026, 12, 31), anchor: day(2026, 12, 1), calendar: cal).count == 5)
        let monWedFri = RecurrenceRule.custom(weekdays: [2, 4, 6])
        #expect(monWedFri.occurrences(from: day(2026, 12, 7), through: day(2026, 12, 13), anchor: day(2026, 1, 1), calendar: cal).count == 3)
        #expect(monWedFri.nextOccurrence(onOrAfter: day(2026, 12, 12), anchor: day(2026, 1, 1), calendar: cal) == day(2026, 12, 14))
    }

    @Test func dstWeekStillDaily() {
        let days = RecurrenceRule.daily.occurrences(from: day(2026, 3, 27), through: day(2026, 3, 31), anchor: day(2026, 3, 1), calendar: cal)
        #expect(days.count == 5)
    }

    @Test func storageRoundTrip() {
        for rule: RecurrenceRule in [.none, .daily, .weekdays, .weekly(weekday: 4), .custom(weekdays: [1, 7])] {
            #expect(RecurrenceRule(storageString: rule.storageString) == rule)
        }
        #expect(RecurrenceRule(storageString: "custom:2,3,4,5,6") == .weekdays)
        #expect(RecurrenceRule(storageString: "garbage") == .none)
    }

    @Test func seriesPlanner() {
        let a = UUID(), b = UUID(), c = UUID()
        let series = [
            SeriesPlanner.Series(id: a, rule: .daily, anchor: day(2026, 12, 1)),
            SeriesPlanner.Series(id: b, rule: .weekdays, anchor: day(2026, 12, 1)),
            SeriesPlanner.Series(id: c, rule: .daily, anchor: day(2026, 12, 1), skippedDays: [day(2026, 12, 12)]),
        ]
        let saturday = day(2026, 12, 12)
        let needed = SeriesPlanner.seriesNeedingInstances(on: saturday, series: series, existingInstances: [], calendar: cal)
        #expect(needed == [a])
        let none = SeriesPlanner.seriesNeedingInstances(on: saturday, series: series, existingInstances: [.init(seriesID: a, day: saturday)], calendar: cal)
        #expect(none.isEmpty)
    }
}

// MARK: - Streaks

@Suite struct StreakTests {
    let cal = lisbon.calendar

    @Test func streakAliveUntilDayEnds() {
        let active: Set = [day(2026, 12, 5), day(2026, 12, 6), day(2026, 12, 7)]
        #expect(Streaks.current(activeDays: active, today: day(2026, 12, 7), calendar: cal) == 3)
        #expect(Streaks.current(activeDays: active, today: day(2026, 12, 8), calendar: cal) == 3)
        #expect(Streaks.current(activeDays: active, today: day(2026, 12, 9), calendar: cal) == 0)
        #expect(Streaks.wasBroken(activeDays: active, today: day(2026, 12, 9), calendar: cal))
    }

    @Test func acrossMonthBoundary() {
        let active: Set = [day(2026, 11, 29), day(2026, 11, 30), day(2026, 12, 1), day(2026, 12, 2)]
        #expect(Streaks.current(activeDays: active, today: day(2026, 12, 2), calendar: cal) == 4)
    }

    @Test func acrossDST() {
        let active: Set = [day(2026, 3, 28), day(2026, 3, 29), day(2026, 3, 30), day(2026, 10, 24), day(2026, 10, 25), day(2026, 10, 26)]
        #expect(Streaks.current(activeDays: active, today: day(2026, 3, 30), calendar: cal) == 3)
        #expect(Streaks.current(activeDays: active, today: day(2026, 10, 26), calendar: cal) == 3)
        let ny = newYork.calendar // US DST: 8 Mar / 1 Nov 2026
        let usActive: Set = [day(2026, 3, 7), day(2026, 3, 8), day(2026, 3, 9)]
        #expect(Streaks.current(activeDays: usActive, today: day(2026, 3, 9), calendar: ny) == 3)
    }

    @Test func longestAndComeback() {
        let active: Set = [day(2026, 12, 1), day(2026, 12, 2), day(2026, 12, 3), day(2026, 12, 8)]
        #expect(Streaks.longest(activeDays: active, calendar: cal) == 3)
        #expect(Streaks.isComeback(activeDays: active, today: day(2026, 12, 8), calendar: cal))
        #expect(!Streaks.isComeback(activeDays: active, today: day(2026, 12, 3), calendar: cal))
    }

    @Test func sproutStages() {
        #expect([0, 1, 2, 3, 6, 7, 29, 30].map(Streaks.sproutStage) == [0, 1, 1, 2, 2, 3, 3, 4])
    }
}

// MARK: - Rollups

@Suite struct RollupTests {
    @Test func priorityProgress() {
        let p = Rollups.priority(linkedDone: [true, true, false, false], manualDone: false)
        #expect(p.fraction == 0.5)
        #expect(!p.isComplete)
        #expect(Rollups.priority(linkedDone: [], manualDone: true).isComplete)
        #expect(Rollups.priority(linkedDone: [], manualDone: false).fraction == 0)
    }

    @Test func goalAveragesPriorities() {
        let a = PriorityProgress(linkedTotal: 2, linkedDone: 2, manualDone: false)
        let b = PriorityProgress(linkedTotal: 4, linkedDone: 0, manualDone: false)
        #expect(Rollups.goal(priorities: [a, b], manualDone: false) == 0.5)
        #expect(Rollups.goal(priorities: [], manualDone: true) == 1)
        #expect(Rollups.allComplete([a]))
        #expect(!Rollups.allComplete([a, b]))
        #expect(Rollups.canAddPriority(currentCount: 4))
        #expect(!Rollups.canAddPriority(currentCount: 5))
    }
}

// MARK: - Schedules

@Suite struct ScheduleTests {
    let cal = lisbon.calendar
    let study = BlockWindow(weekdays: RecurrenceRule.workweek, start: ClockTime(hour: 9, minute: 0), end: ClockTime(hour: 12, minute: 0))

    @Test func activeUntil() {
        // Mon 7 Dec 2026, 10:30
        #expect(study.status(at: date(2026, 12, 7, 10, 30), calendar: cal) == .active(until: date(2026, 12, 7, 12, 0)))
    }

    @Test func startsIn() {
        #expect(study.status(at: date(2026, 12, 7, 7, 0), calendar: cal) == .upcoming(startsAt: date(2026, 12, 7, 9, 0)))
        // Friday afternoon -> Monday morning
        #expect(study.status(at: date(2026, 12, 11, 15, 0), calendar: cal) == .upcoming(startsAt: date(2026, 12, 14, 9, 0)))
        #expect(RelativeSpan.from(date(2026, 12, 7, 7, 0), to: date(2026, 12, 7, 9, 0)) == RelativeSpan(value: 2, unit: .hours))
        #expect(RelativeSpan.from(date(2026, 12, 7, 8, 15), to: date(2026, 12, 7, 9, 0)) == RelativeSpan(value: 45, unit: .minutes))
        #expect(RelativeSpan.from(date(2026, 12, 11, 15, 0), to: date(2026, 12, 14, 9, 0)) == RelativeSpan(value: 3, unit: .days))
    }

    @Test func crossesMidnight() {
        let windDown = BlockWindow(weekdays: [6], start: ClockTime(hour: 22, minute: 30), end: ClockTime(hour: 7, minute: 0))
        #expect(windDown.crossesMidnight)
        #expect(windDown.durationMinutes == 510)
        // Friday 23:00 and Saturday 06:00 are inside the Friday window
        #expect(windDown.status(at: date(2026, 12, 11, 23, 0), calendar: cal) == .active(until: date(2026, 12, 12, 7, 0)))
        #expect(windDown.status(at: date(2026, 12, 12, 6, 0), calendar: cal) == .active(until: date(2026, 12, 12, 7, 0)))
        // Saturday 23:00 is not (window only starts Fridays)
        #expect(windDown.status(at: date(2026, 12, 12, 23, 0), calendar: cal) == .upcoming(startsAt: date(2026, 12, 18, 22, 30)))
    }

    @Test func minimumDurationAndEmpty() {
        #expect(!BlockWindow(weekdays: [2], start: ClockTime(hour: 9, minute: 0), end: ClockTime(hour: 9, minute: 10)).meetsMinimumDuration)
        #expect(study.meetsMinimumDuration)
        #expect(BlockWindow(weekdays: [], start: ClockTime(hour: 9, minute: 0), end: ClockTime(hour: 10, minute: 0)).status(at: Date(), calendar: cal) == .off)
    }

    @Test func durationText() {
        #expect(DurationText.short(minutes: 25) == "25m")
        #expect(DurationText.short(minutes: 60) == "1h")
        #expect(DurationText.short(minutes: 90) == "1h 30m")
        #expect(DurationText.clock(seconds: 42 * 60 + 18) == "42:18")
        #expect(DurationText.clock(seconds: 3725) == "1:02:05")
    }
}

// MARK: - Milestones

@Suite struct MilestoneTests {
    @Test func firstSessionUnlocksFirstStep() {
        let new = MilestoneEvaluator.newlyUnlocked(MilestoneStats(completedSessions: 1, totalFocusMinutes: 25), alreadyUnlocked: [])
        #expect(new == [.firstStep])
    }

    @Test func progressIsCapped() {
        let p = MilestoneEvaluator.progress(for: .steady, stats: MilestoneStats(currentStreak: 3))
        #expect(p.current == 3 && p.target == 7 && !p.isUnlocked)
        let q = MilestoneEvaluator.progress(for: .tenHours, stats: MilestoneStats(totalFocusMinutes: 50 * 60))
        #expect(q.current == 10 && q.isUnlocked)
    }

    @Test func manyTriggers() {
        let s = MilestoneStats(completedSessions: 30, currentStreak: 2, longestStreak: 8, longestSessionMinutes: 95, totalFocusMinutes: 3001,
                               hardModeSessions: 5, hadSessionBefore9: true, hadSessionAfter22: true, hadWeekWithAllPrioritiesDone: true,
                               hadMonthlyGoalDone: true, hadCleanSweepDay: true, hadComeback: true)
        #expect(Set(MilestoneEvaluator.newlyUnlocked(s, alreadyUnlocked: [.firstStep])) == Set(MilestoneID.allCases).subtracting([.firstStep]))
    }

    @Test func earlyAndLate() {
        #expect(MilestoneEvaluator.isEarly(date(2026, 12, 7, 8, 59), calendar: lisbon.calendar))
        #expect(!MilestoneEvaluator.isEarly(date(2026, 12, 7, 9, 0), calendar: lisbon.calendar))
        #expect(MilestoneEvaluator.isLate(date(2026, 12, 7, 22, 5), calendar: lisbon.calendar))
    }
}

// MARK: - Quick add

@Suite struct QuickAddTests {
    let cal = lisbon.calendar
    let monday = day(2026, 12, 7)

    @Test func tomorrowAndDuration() {
        let r = QuickAddParser.parse("Call grandma tomorrow 20m", today: monday, calendar: cal)
        #expect(r.title == "Call grandma")
        #expect(r.day == .tomorrow)
        #expect(r.durationMinutes == 20)
    }

    @Test func tonight() {
        let r = QuickAddParser.parse("Read 30 min tonight", today: monday, calendar: cal)
        #expect(r.title == "Read")
        #expect(r.day == .today)
        #expect(r.timeOfDay == .evening)
        #expect(r.durationMinutes == 30)
    }

    @Test func weekdayName() {
        let r = QuickAddParser.parse("Dentist on thu", today: monday, calendar: cal)
        #expect(r.title == "Dentist")
        #expect(r.resolvedDay(today: monday, calendar: cal) == day(2026, 12, 10))
        let m = QuickAddParser.parse("Gym mon", today: monday, calendar: cal)
        #expect(m.day == .today)
    }

    @Test func hours() {
        #expect(QuickAddParser.parse("Deep work 1h", today: monday, calendar: cal).durationMinutes == 60)
        #expect(QuickAddParser.parse("Deep work 1.5h", today: monday, calendar: cal).durationMinutes == 90)
        #expect(QuickAddParser.parse("Deep work 1h30", today: monday, calendar: cal).durationMinutes == 90)
        #expect(QuickAddParser.parse("Deep work 1h 15m", today: monday, calendar: cal).durationMinutes == 75)
        #expect(QuickAddParser.parse("Deep work for 2 hours", today: monday, calendar: cal).durationMinutes == 120)
    }

    @Test func recurrence() {
        let r = QuickAddParser.parse("Stretch every day 10m", today: monday, calendar: cal)
        #expect(r.title == "Stretch")
        #expect(r.recurrence == .daily)
        #expect(QuickAddParser.parse("Water plants every mon and thu", today: monday, calendar: cal).recurrence == .custom(weekdays: [2, 5]))
        #expect(QuickAddParser.parse("Standup weekdays", today: monday, calendar: cal).recurrence == .weekdays)
        let w = QuickAddParser.parse("Review every friday", today: monday, calendar: cal)
        #expect(w.recurrence == .weekly(weekday: 6))
        #expect(w.title == "Review")
    }

    @Test func timeOfDay() {
        let r = QuickAddParser.parse("Journal this morning", today: monday, calendar: cal)
        #expect(r.title == "Journal")
        #expect(r.timeOfDay == .morning)
    }

    @Test func plainTextUntouched() {
        let r = QuickAddParser.parse("Buy 2 lemons", today: monday, calendar: cal)
        #expect(r.title == "Buy 2 lemons")
        #expect(r.durationMinutes == nil)
        #expect(r.day == nil)
    }
}

// MARK: - Reveal maths

@Suite struct RevealTests {
    @Test func honestNumbers() {
        #expect(RevealMath.daysPerYear(hoursPerDay: 4) == 61)
        #expect(RevealMath.daysPerYear(hoursPerDay: 1) == 15)
        #expect(RevealMath.daysPerYear(hoursPerDay: 8) == 122)
        #expect(RevealMath.shareOfWakingHours(hoursPerDay: 4) == 0.25)
        #expect(RevealMath.hoursReclaimed() == 365)
        #expect(RevealMath.daysReclaimed() == 15)
        let roll = RevealMath.rollSequence(endingAt: 61)
        #expect(roll.last == 61 && roll.count == 14)
        #expect(RevealMath.rollSequence(endingAt: 3).first == 0)
    }
}

// MARK: - Session clock

@Suite struct SessionClockTests {
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func remainingFromDates() {
        let c = SessionClock(start: t0, minutes: 50)
        #expect(c.remaining(at: t0.addingTimeInterval(600)) == 2400)
        #expect(c.isFinished(at: t0.addingTimeInterval(3000)))
        #expect(c.progress(at: t0.addingTimeInterval(1500)) == 0.5)
    }

    @Test func pauseFreezesAndResumeShifts() {
        var c = SessionClock(start: t0, minutes: 30)
        c.pause(at: t0.addingTimeInterval(600))
        #expect(c.remaining(at: t0.addingTimeInterval(5000)) == 1200)
        #expect(!c.isFinished(at: t0.addingTimeInterval(5000)))
        c.resume(at: t0.addingTimeInterval(900))
        #expect(c.plannedEnd == t0.addingTimeInterval(1800 + 300))
        #expect(c.elapsedFocus(at: t0.addingTimeInterval(1200)) == 900)
        #expect(c.pauseCount == 1)
    }

    @Test func extend() {
        var c = SessionClock(start: t0, minutes: 25)
        c.extend(minutes: 5)
        #expect(c.remaining(at: t0) == 1800)
        #expect(c.extendedMinutes == 5)
    }

    @Test func dial() {
        #expect(FocusRules.snap(52) == 50)
        #expect(FocusRules.snap(1) == 5)
        #expect(FocusRules.snap(500) == 180)
        #expect(FocusRules.clampForBlocking(10, blocking: true) == 15)
        #expect(FocusRules.clampForBlocking(10, blocking: false) == 10)
        // From 55 dragging slightly past 12 o'clock continues into the next hour.
        #expect(FocusRules.minutes(forAngle: 0.1, previous: 55) == 60)
        // From 60 dragging back to 11 o'clock.
        #expect(FocusRules.minutes(forAngle: 2 * .pi * 55 / 60, previous: 60) == 55)
        #expect(FocusRules.minutes(forAngle: .pi, previous: 25) == 30)
    }
}

// MARK: - Shared state

@Suite struct SharedStateTests {
    @Test func roundTripThroughDefaults() throws {
        let defaults = try #require(UserDefaults(suiteName: "milo.tests.\(UUID().uuidString)"))
        let store = SharedStore(defaults: defaults)
        let clock = SessionClock(start: Date(), minutes: 25)
        store.updateState { s in
            s.session = .init(modeName: "Quick Sprint", modeEmoji: "⚡️", linkedTaskTitle: "Chapter 4", clock: clock, hardMode: true, blocksApps: true)
            s.pendingCompletions = [UUID()]
        }
        let loaded = store.loadState()
        #expect(loaded.session?.modeName == "Quick Sprint")
        #expect(loaded.pendingCompletions.count == 1)
        #expect(loaded.isHardModeActive(at: Date(), calendar: lisbon.calendar))

        var snap = WidgetSnapshot(day: day(2026, 12, 7), tasks: [
            .init(id: UUID(), title: "Evening walk", emoji: "🚶", colorKey: .mint, durationMinutes: 20, timeOfDay: .evening, isDone: false),
            .init(id: UUID(), title: "Stretch", emoji: "🧘", colorKey: .lime, durationMinutes: 10, timeOfDay: .morning, isDone: false),
        ], generatedAt: Date(timeIntervalSince1970: 1_800_000_000)) // whole seconds: JSON date round-trips can lose the last ulp
        #expect(snap.nextTask?.title == "Stretch")
        snap.markDone(snap.tasks[1].id)
        #expect(snap.nextTask?.title == "Evening walk")
        store.saveSnapshot(snap)
        #expect(store.loadSnapshot() == snap)
    }

    @Test func emergencyUnlockPerWeek() {
        var s = SharedState()
        let now = date(2026, 12, 9)
        #expect(s.canUseEmergencyUnlock(now: now, calendar: lisbon))
        s.emergencyUnlocks.append(date(2026, 12, 7))
        #expect(!s.canUseEmergencyUnlock(now: now, calendar: lisbon))
        #expect(s.canUseEmergencyUnlock(now: date(2026, 12, 14), calendar: lisbon))
    }

    @Test func activeBlocks() {
        let id = UUID()
        let s = SharedState(blocks: [.init(id: id, name: "Study", emoji: "📚", window: BlockWindow(weekdays: [2], start: ClockTime(hour: 9, minute: 0), end: ClockTime(hour: 12, minute: 0)), hardMode: false, enabled: true)])
        #expect(s.activeBlocks(at: date(2026, 12, 7, 10), calendar: lisbon.calendar).map(\.0.id) == [id])
        #expect(s.activeBlocks(at: date(2026, 12, 8, 10), calendar: lisbon.calendar).isEmpty)
        #expect(ScreenTimeNames.blockID(fromActivity: ScreenTimeNames.blockActivity(id)) == id)
    }
}

// MARK: - Goal hours

@Suite struct GoalHoursTests {
    let finance = UUID(), study = UUID(), goalMoney = UUID(), goalOther = UUID()

    @Test func minutesRollUpPerPriority() {
        let sessions = [
            AttributedFocus(seconds: 25 * 60, day: day(2026, 12, 2), priorityID: finance),
            AttributedFocus(seconds: 50 * 60, day: day(2026, 12, 3), priorityID: finance),
            AttributedFocus(seconds: 30 * 60, day: day(2026, 12, 3), priorityID: study),
            AttributedFocus(seconds: 10 * 60, day: day(2026, 12, 3)),
        ]
        let m = GoalHours.minutesByPriority(sessions)
        #expect(m[finance] == 75)
        #expect(m[study] == 30)
        #expect(m.count == 2)
    }

    @Test func goalUsesCurrentPriorityLinkThenRecordedGoal() {
        let sessions = [
            // Priority linked to a goal after the session ran: still counts toward the goal.
            AttributedFocus(seconds: 60 * 60, day: day(2026, 12, 2), priorityID: finance),
            // Focus straight on a goal.
            AttributedFocus(seconds: 30 * 60, day: day(2026, 12, 2), goalID: goalMoney),
            // Recorded goal, but the priority now feeds another goal: the current link wins.
            AttributedFocus(seconds: 15 * 60, day: day(2026, 12, 2), priorityID: study, goalID: goalMoney),
            AttributedFocus(seconds: 20 * 60, day: day(2026, 12, 2)),
        ]
        let links = [finance: goalMoney, study: goalOther]
        let g = GoalHours.minutesByGoal(sessions, priorityGoal: links)
        #expect(g[goalMoney] == 90)
        #expect(g[goalOther] == 15)
        #expect(GoalHours.otherMinutes(sessions, goals: [goalMoney], priorityGoal: links) == 35)
    }

    @Test func filterAndTargets() {
        let sessions = [
            AttributedFocus(seconds: 600, day: day(2026, 11, 30), goalID: goalMoney),
            AttributedFocus(seconds: 600, day: day(2026, 12, 1), goalID: goalMoney),
        ]
        #expect(GoalHours.filter(sessions, from: day(2026, 12, 1), through: day(2026, 12, 31)).count == 1)
        #expect(GoalHours.fraction(minutes: 300, targetMinutes: 600) == 0.5)
        #expect(GoalHours.fraction(minutes: 900, targetMinutes: 600) == 1)
        #expect(GoalHours.fraction(minutes: 10, targetMinutes: nil) == nil)
        #expect(GoalHours.fraction(minutes: 10, targetMinutes: 0) == nil)
    }
}
