//
//  CalorieSummaryCalculator.swift
//  simply-track
//
//  Created by Noah on 8/27/26.
//

import Foundation

struct CalorieSummaryCalculator {
    static func dailyTotal(from entries: [FoodEntry], on day: Date, calendar: Calendar = .current) -> Double {
        entries
            .filter { calendar.isDate($0.consumedAt, inSameDayAs: day) }
            .reduce(0) { $0 + $1.calories }
    }

    static func weekRange(for date: Date, calendar: Calendar = .gregorianSundayStart) -> DateInterval {
        let start = calendar.startOfWeekSunday(for: date)
        let end = calendar.date(byAdding: .day, value: 7, to: start) ?? date
        return DateInterval(start: start, end: end)
    }

    static func isInWeek(_ date: Date, around referenceDate: Date, calendar: Calendar = .gregorianSundayStart) -> Bool {
        let range = weekRange(for: referenceDate, calendar: calendar)
        return range.start <= date && date < range.end
    }

    static func weeklyTotal(from entries: [FoodEntry], around date: Date, calendar: Calendar = .gregorianSundayStart) -> Double {
        return entries
            .filter { isInWeek($0.consumedAt, around: date, calendar: calendar) }
            .reduce(0) { $0 + $1.calories }
    }

    static func remainingWeeklyCalories(total: Double, target: Double) -> Double {
        max(0, target - total)
    }

    /// The day's limit: the target plus the goal's share of active calories when Adjusted max is on.
    static func dailyLimit(target: Double, goal: NutritionGoal, activeCalories: Double, includesActiveCalories: Bool) -> Double {
        includesActiveCalories ? target + activeCalories * goal.burnMultiplier : target
    }

    /// What's left of today's limit after a meal. Nil when there's no calorie value or limit to compare with,
    /// or when the meal isn't on today's date. Negative means over.
    static func remainingAfterMeal(
        calories: Double?,
        consumedAt: Date,
        now: Date,
        todayTotal: Double,
        dailyLimit: Double?,
        calendar: Calendar = .current
    ) -> Double? {
        guard let calories, let dailyLimit, dailyLimit > 0,
              calendar.isDate(consumedAt, inSameDayAs: now) else { return nil }
        return dailyLimit - todayTotal - calories
    }
}
