//
//  WeekConsistencyCalculator.swift
//  simply-track
//

import Foundation

/// How a finished day compares with its limit.
enum DayStatus: Equatable {
    case onTarget
    case over
    case notLogged
}

/// How the week stands against its target. There is no "below" state: being under the weekly
/// target mid-week is never a warning.
enum WeekState: Equatable {
    case fine
    case headingOver
    case above
}

struct WeekConsistency: Equatable {
    /// Seven entries, Sunday first. nil for today and the days after it: today is not judged until it's over.
    let dayStatuses: [DayStatus?]
    /// Completed days that were logged and stayed within their limit.
    let onTargetDays: Int
    /// Completed days with at least one entry.
    let loggedCompletedDays: Int
    /// Completed days (Sunday = 0) with nothing logged.
    let notLoggedDays: [Int]
    let weekState: WeekState
    /// Where the week ends if today ends at least at its limit and every later day follows the plan.
    let projection: Double
    /// What fits each day for today and the rest of the week, against the week's bonus-adjusted target.
    let fitPerDay: Double
    /// Today's daily target plus today's burn bonus.
    let todayLimit: Double
    /// False when a target is zero or negative. There is nothing to judge against, so the UI stays quiet.
    let hasTargets: Bool

    /// `fitPerDay` rounded to the nearest 10 for copy, never below zero.
    var fitPerDayRounded: Int { Int((max(0, fitPerDay) / 10).rounded()) * 10 }
}

enum WeekConsistencyCalculator {
    /// Share of the week's target the projection may exceed before the week counts as heading over.
    static let projectionBand = 0.05

    /// - Parameters:
    ///   - dayTotals: seven totals, Sunday first. Days that haven't happened yet (and unlogged days) count as 0.
    ///   - loggedDays: indexes of days with at least one entry.
    ///   - todayIndex: Sunday = 0 … Saturday = 6.
    ///   - dailyTarget: the base daily target, without burn bonus.
    ///   - weeklyTarget: the base weekly target. It isn't forced to 7 × the daily target.
    ///   - dayBonuses: the burn bonus earned on each day, Sunday first. Missing entries count as 0.
    ///   - firstTrackedIndex: the day this device started using Pasa, if it was this week. Earlier days
    ///     with nothing logged aren't counted as missed.
    static func summarize(
        dayTotals: [Double],
        loggedDays: Set<Int>,
        todayIndex: Int,
        dailyTarget: Double,
        weeklyTarget: Double,
        dayBonuses: [Double],
        firstTrackedIndex: Int = 0
    ) -> WeekConsistency {
        let today = min(max(todayIndex, 0), 6)
        let daysAfterToday = 6 - today

        func total(_ index: Int) -> Double { dayTotals.indices.contains(index) ? dayTotals[index] : 0 }
        func bonus(_ index: Int) -> Double { dayBonuses.indices.contains(index) ? max(0, dayBonuses[index]) : 0 }

        func isBeforeFirstUse(_ index: Int) -> Bool { index < firstTrackedIndex && !loggedDays.contains(index) }

        let todayLimit = dailyTarget + bonus(today)
        let pastTotal = (0..<today).reduce(0) { $0 + total($1) }
        let todayTotal = total(today)
        let weekBonus = (0...today).reduce(0) { $0 + bonus($1) }
        let adjustedWeeklyTarget = weeklyTarget + weekBonus
        let fitPerDay = (adjustedWeeklyTarget - pastTotal) / Double(daysAfterToday + 1)

        guard dailyTarget > 0, weeklyTarget > 0 else {
            let logged = (0..<today).filter { loggedDays.contains($0) }.count
            return WeekConsistency(
                dayStatuses: (0..<7).map { _ in nil },
                onTargetDays: 0,
                loggedCompletedDays: logged,
                notLoggedDays: (0..<today).filter { !loggedDays.contains($0) && !isBeforeFirstUse($0) },
                weekState: .fine,
                projection: pastTotal + todayTotal,
                fitPerDay: fitPerDay,
                todayLimit: todayLimit,
                hasTargets: false
            )
        }

        var statuses: [DayStatus?] = []
        var onTarget = 0
        var notLogged: [Int] = []
        for index in 0..<7 {
            guard index < today, !isBeforeFirstUse(index) else {
                statuses.append(nil)
                continue
            }
            if !loggedDays.contains(index) {
                statuses.append(.notLogged)
                notLogged.append(index)
            } else if total(index) <= dailyTarget + bonus(index) {
                statuses.append(.onTarget)
                onTarget += 1
            } else {
                statuses.append(.over)
            }
        }

        // Future days are planned at the daily target, or at the weekly share when that is tighter,
        // so following your own targets never raises a warning on its own.
        let planPerDay = min(dailyTarget, weeklyTarget / 7)
        let projection = pastTotal + max(todayTotal, todayLimit) + Double(daysAfterToday) * planPerDay
        let weekTotal = pastTotal + todayTotal

        let weekState: WeekState
        if weekTotal > adjustedWeeklyTarget {
            weekState = .above
        } else if projection > adjustedWeeklyTarget + projectionBand * adjustedWeeklyTarget {
            weekState = .headingOver
        } else {
            weekState = .fine
        }

        return WeekConsistency(
            dayStatuses: statuses,
            onTargetDays: onTarget,
            loggedCompletedDays: onTarget + statuses.compactMap { $0 }.filter { $0 == .over }.count,
            notLoggedDays: notLogged,
            weekState: weekState,
            projection: projection,
            fitPerDay: fitPerDay,
            todayLimit: todayLimit,
            hasTargets: true
        )
    }
}
