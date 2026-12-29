import Foundation
import HealthKit

struct HealthBodyValues: Equatable {
    var sex: BiologicalSex?
    var age: Int?
    var heightCm: Double?
    var weightKg: Double?

    var isEmpty: Bool { self == HealthBodyValues() }

    init(sex: BiologicalSex? = nil, age: Int? = nil, heightCm: Double? = nil, weightKg: Double? = nil) {
        self.sex = sex
        self.age = age
        self.heightCm = heightCm
        self.weightKg = weightKg
    }

    init(sex: HKBiologicalSex?, birthday: DateComponents?, heightCm: Double?, weightKg: Double?, now: Date = .now) {
        switch sex {
        case .female: self.sex = .female
        case .male: self.sex = .male
        default: self.sex = nil
        }
        let calendar = Calendar(identifier: .gregorian)
        if let birthday, let date = calendar.date(from: birthday),
           let years = calendar.dateComponents([.year], from: date, to: now).year, (13...100).contains(years) {
            age = years
        }
        self.heightCm = heightCm.flatMap { BodyUnits.metricHeightRange.contains(Int($0.rounded())) ? $0.rounded() : nil }
        self.weightKg = weightKg.flatMap { BodyUnits.metricWeightRange.contains(Int($0.rounded())) ? ($0 * 10).rounded() / 10 : nil }
    }
}

final class HealthBodyReader {
    nonisolated deinit {}

    private let store = HKHealthStore()

    func read() async throws -> HealthBodyValues {
        try await store.requestAuthorization(toShare: [], read: [
            HKCharacteristicType(.biologicalSex),
            HKCharacteristicType(.dateOfBirth),
            HKQuantityType(.height),
            HKQuantityType(.bodyMass)
        ])
        return HealthBodyValues(
            sex: try? store.biologicalSex().biologicalSex,
            birthday: try? store.dateOfBirthComponents(),
            heightCm: try? await latest(.height, unit: .meterUnit(with: .centi)),
            weightKg: try? await latest(.bodyMass, unit: .gramUnit(with: .kilo))
        )
    }

    func readLeanBodyMassKg() async throws -> Double? {
        try await store.requestAuthorization(toShare: [], read: [HKQuantityType(.leanBodyMass)])
        return try await latest(.leanBodyMass, unit: .gramUnit(with: .kilo))
    }

    private func latest(_ identifier: HKQuantityTypeIdentifier, unit: HKUnit) async throws -> Double? {
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: HKQuantityType(identifier))],
            sortDescriptors: [SortDescriptor(\.startDate, order: .reverse)],
            limit: 1
        )
        return try await descriptor.result(for: store).first?.quantity.doubleValue(for: unit)
    }
}
