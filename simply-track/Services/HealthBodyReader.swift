import Foundation
import HealthKit

/// Age, sex, height and weight as Apple Health has them. Nil where it has nothing, or Pasa may not read it:
/// HealthKit never says which.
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

    /// Leaves out anything Pasa's own pickers don't offer.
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
        // One decimal, so a weight in pounds doesn't come back a pound off.
        self.weightKg = weightKg.flatMap { BodyUnits.metricWeightRange.contains(Int($0.rounded())) ? ($0 * 10).rounded() / 10 : nil }
    }
}

/// Reads the body details once, when the user asks. Pasa never writes them and never reads them otherwise.
final class HealthBodyReader {
    // See "Main-actor classes" in AGENTS.md.
    nonisolated deinit {}

    private let store = HKHealthStore()

    /// Raises the Health sheet the first time. Call only from a button.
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
            heightCm: await latest(.height, unit: .meterUnit(with: .centi)),
            weightKg: await latest(.bodyMass, unit: .gramUnit(with: .kilo))
        )
    }

    private func latest(_ identifier: HKQuantityTypeIdentifier, unit: HKUnit) async -> Double? {
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: HKQuantityType(identifier))],
            sortDescriptors: [SortDescriptor(\.startDate, order: .reverse)],
            limit: 1
        )
        return try? await descriptor.result(for: store).first?.quantity.doubleValue(for: unit)
    }
}
