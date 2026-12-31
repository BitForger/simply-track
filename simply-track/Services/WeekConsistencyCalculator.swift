import Foundation

enum DayStatus: Equatable {
    case onTarget
    case over
    case notLogged
}

enum WeekState: Equatable {
    case fine
    case headingOver
    case above
}

struct WeekConsistency: Equatable {
    let dayStatuses: [DayStatus?]
    let onTargetDays: Int
    let loggedCompletedDays: Int
    let notLoggedDays: [Int]
    let weekState: WeekState
    let projection: Double
    let fitPerDay: Double
    let todayLimit: Double
    let hasTargets: Bool

    var fitPerDayRounded: Int { Int((max(0, fitPerDay) / 10).rounded()) * 10 }
}

enum WeekConsistencyCalculator {
    static let projectionBand = 0.05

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
