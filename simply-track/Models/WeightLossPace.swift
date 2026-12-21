//
//  WeightLossPace.swift
//  simply-track
//
//  Created by Noah on 8/27/26.
//

import Foundation

enum WeightLossPace: String, CaseIterable, Identifiable {
    case halfPoundPerWeek
    case onePoundPerWeek
    case oneAndHalfPoundsPerWeek
    case twoPoundsPerWeek

    var id: String { rawValue }

    /// "Moderate (0.5 kg a week)" or "Moderate (1 lb a week)". The deficits are the same either way.
    func title(for units: BodyUnits) -> String {
        switch self {
        case .halfPoundPerWeek: return units == .us ? "Light (0.5 lb a week)" : "Light (0.25 kg a week)"
        case .onePoundPerWeek: return units == .us ? "Moderate (1 lb a week)" : "Moderate (0.5 kg a week)"
        case .oneAndHalfPoundsPerWeek: return units == .us ? "Strong (1.5 lb a week)" : "Strong (0.75 kg a week)"
        case .twoPoundsPerWeek: return units == .us ? "Aggressive (2 lb a week)" : "Aggressive (1 kg a week)"
        }
    }

    var dailyCalorieDeficit: Double {
        switch self {
        case .halfPoundPerWeek: return 250
        case .onePoundPerWeek: return 500
        case .oneAndHalfPoundsPerWeek: return 750
        case .twoPoundsPerWeek: return 1000
        }
    }
}
