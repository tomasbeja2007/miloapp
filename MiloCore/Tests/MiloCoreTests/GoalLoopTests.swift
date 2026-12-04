import Foundation
import Testing
@testable import MiloCore

private let cal = MiloCalendar.gregorian(locale: "pt_PT", timeZone: "Europe/Lisbon").calendar

private func at(_ y: Int, _ m: Int, _ d: Int, _ h: Int, _ min: Int = 0) -> Date {
    cal.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
}

private func key(_ y: Int, _ m: Int, _ d: Int) -> DayKey { DayKey(year: y, month: m, day: d) }

@Suite struct PhaseOneFixTests {
    @Test func firstTaskUnlocksFirstStep() {
        let new = MilestoneEvaluator.newlyUnlocked(MilestoneStats(completedTasks: 1), alreadyUnlocked: [])
        #expect(new.contains(.firstStep))
        #expect(MilestoneEvaluator.progress(for: .firstStep, stats: MilestoneStats()).current == 0)
    }

    @Test func comebackAnywhereInHistory() {
        let days: Set<DayKey> = [key(2026, 11, 1), key(2026, 11, 2), key(2026, 11, 7), key(2026, 11, 8)]
        #expect(Streaks.hadComeback(activeDays: days, calendar: cal))
        #expect(!Streaks.hadComeback(activeDays: [key(2026, 11, 1), key(2026, 11, 3)], calendar: cal))
        #expect(!Streaks.hadComeback(activeDays: [key(2026, 11, 1)], calendar: cal))
    }

    @Test func chartScale() {
        #expect(FocusChartScale.maximum(for: [0, 0, 0]) == 60)
        #expect(FocusChartScale.maximum(for: [10, 0]) == 60)
        #expect(FocusChartScale.maximum(for: [10, 95]) == 95)
        #expect(FocusChartScale.maximum(for: []) == 60)
    }
}

@Suite struct TimeSlotTests {
    @Test func futureSectionStartsOnTheHour() {
        let t = TimeSlots.defaultTime(for: .afternoon, on: key(2026, 12, 7), now: at(2026, 12, 7, 9, 10), calendar: cal)
        #expect(t == at(2026, 12, 7, 14))
    }

    @Test func pastSectionStartRoundsToNextHalfHour() {
        #expect(TimeSlots.defaultTime(for: .morning, on: key(2026, 12, 7), now: at(2026, 12, 7, 10, 10), calendar: cal) == at(2026, 12, 7, 10, 30))
        #expect(TimeSlots.defaultTime(for: .morning, on: key(2026, 12, 7), now: at(2026, 12, 7, 10, 40), calendar: cal) == at(2026, 12, 7, 11))
    }

    @Test func otherDayUsesSectionStart() {
        let t = TimeSlots.defaultTime(for: .evening, on: key(2026, 12, 8), now: at(2026, 12, 7, 22), calendar: cal)
        #expect(t == at(2026, 12, 8, 19))
    }

    @Test func lateNightStaysOnTheSameDay() {
        let t = TimeSlots.defaultTime(for: .evening, on: key(2026, 12, 7), now: at(2026, 12, 7, 23, 45), calendar: cal)
        #expect(t == at(2026, 12, 7, 23, 30))
    }

    @Test func sectionAndMove() {
        #expect(TimeSlots.section(for: at(2026, 12, 7, 14, 30), calendar: cal) == .afternoon)
        #expect(TimeSlots.move(at(2026, 12, 7, 14, 30), to: key(2026, 12, 9), calendar: cal) == at(2026, 12, 9, 14, 30))
    }
}

@Suite struct WeeklyTargetTests {
    @Test func smallerTargets() {
        #expect(WeeklyTarget.smaller(than: 300) == 180)
        #expect(WeeklyTarget.smaller(than: 60) == 30)
        #expect(WeeklyTarget.smaller(than: 120) == 60)
        #expect(WeeklyTarget.smaller(than: 600) == 360)
        for t in WeeklyTarget.options { #expect(WeeklyTarget.smaller(than: t) < t) }
    }

    @Test func fractionAndHalf() {
        #expect(WeeklyTarget.fraction(minutes: 150, target: 300) == 0.5)
        #expect(WeeklyTarget.fraction(minutes: 400, target: 300) == 1)
        #expect(WeeklyTarget.isUnderHalf(minutes: 149, target: 300))
        #expect(!WeeklyTarget.isUnderHalf(minutes: 150, target: 300))
    }
}

@Suite struct WeeklyReviewRuleTests {
    typealias P = WeeklyReviewRules.PriorityWeek

    @Test func firstWeekHasNothingToLookBackOn() {
        #expect(!WeeklyReviewRules.hasLookBack(priorities: [], focusMinutes: 0))
        #expect(WeeklyReviewRules.hasLookBack(priorities: [], focusMinutes: 25))
    }

    @Test func finishedTasksNeverFallShort() {
        let done = P(minutes: 0, target: 300, tasksTotal: 2, tasksDone: 2, manualDone: false)
        let short = P(minutes: 60, target: 300, tasksTotal: 2, tasksDone: 1, manualDone: false)
        let noTarget = P(minutes: 0, target: nil, tasksTotal: 2, tasksDone: 0, manualDone: false)
        #expect(!WeeklyReviewRules.shouldAskWhatGotInTheWay([done, noTarget]))
        #expect(WeeklyReviewRules.shouldAskWhatGotInTheWay([done, short]))
    }

    @Test func suggestionFollowsTheAnswer() {
        let low = [P(minutes: 60, target: 300, tasksTotal: 1, tasksDone: 0, manualDone: false)]
        let fine = [P(minutes: 200, target: 300, tasksTotal: 1, tasksDone: 0, manualDone: false)]
        #expect(WeeklyReviewRules.suggestion(priorities: fine, blockers: [.tooMuchPlanned]) == .none)
        #expect(WeeklyReviewRules.suggestion(priorities: low, blockers: [.tooMuchPlanned]) == .smallerTargets)
        #expect(WeeklyReviewRules.suggestion(priorities: low, blockers: []) == .smallerTargets)
        #expect(WeeklyReviewRules.suggestion(priorities: low, blockers: [.avoided]) == .smallerFirstStep)
        #expect(WeeklyReviewRules.suggestion(priorities: low, blockers: [.unexpected]) == .none)
        #expect(WeeklyReviewRules.overallFraction([P(minutes: 0, target: nil, tasksTotal: 0, tasksDone: 0, manualDone: false)]) == nil)
    }
}

@Suite struct MiloLineTests {
    let now = at(2026, 12, 7, 14)
    func task(_ title: String, done: Bool = false, linked: Bool = true, at time: Date? = nil) -> MiloLine.Task {
        MiloLine.Task(id: UUID(), title: title, isDone: done, isLinked: linked, scheduledTime: time)
    }

    @Test func emptyDay() { #expect(MiloLine.pick(tasks: [], now: now) == .nothingPlanned) }

    @Test func upNextBeatsOverdue() {
        let soon = task("Budget", at: at(2026, 12, 7, 14, 20))
        let late = task("Email", at: at(2026, 12, 7, 11))
        #expect(MiloLine.pick(tasks: [late, soon], now: now) == .upNext(id: soon.id, title: "Budget"))
    }

    @Test func overdueLinkedTask() {
        let late = task("Email", at: at(2026, 12, 7, 11))
        let unlinked = task("Laundry", linked: false, at: at(2026, 12, 7, 14, 10))
        #expect(MiloLine.pick(tasks: [late, unlinked], now: now) == .stillOpen(id: late.id, title: "Email"))
    }

    @Test func allDoneAndNothingToSay() {
        #expect(MiloLine.pick(tasks: [task("A", done: true)], now: now) == .allDone)
        #expect(MiloLine.pick(tasks: [task("A"), task("B", at: at(2026, 12, 7, 18))], now: now) == nil)
    }
}

@Suite struct StreakHoldTests {
    @Test func holdLastsTheRescueDayThenNeedsTheTaskDone() {
        let yesterday = key(2026, 12, 6)
        #expect(StreakHolds.heldDays(holds: [yesterday: false], today: key(2026, 12, 7), calendar: cal) == [yesterday])
        #expect(StreakHolds.heldDays(holds: [yesterday: false], today: key(2026, 12, 8), calendar: cal).isEmpty)
        #expect(StreakHolds.heldDays(holds: [yesterday: true], today: key(2026, 12, 20), calendar: cal) == [yesterday])
    }
}
