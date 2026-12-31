import Foundation
import HealthKit

struct HealthChanges<Payload> {
    var added: [Payload] = []
    var deletedSampleIDs: Set<String> = []
    var anchor: Data?

    static func read(
        _ type: HKQuantityType,
        since anchor: Data?,
        from store: HKHealthStore,
        payload: (HKQuantitySample) -> Payload
    ) async throws -> Self {
        let start = try anchor.flatMap { try NSKeyedUnarchiver.unarchivedObject(ofClass: HKQueryAnchor.self, from: $0) }
        let descriptor = HKAnchoredObjectQueryDescriptor(predicates: [.quantitySample(type: type)], anchor: start)
        let result = try await descriptor.result(for: store)
        return Self(
            added: result.addedSamples.map(payload),
            deletedSampleIDs: Set(result.deletedObjects.map(\.uuid.uuidString)),
            anchor: try NSKeyedArchiver.archivedData(withRootObject: result.newAnchor, requiringSecureCoding: true)
        )
    }
}

enum HealthDeletions {
    static func candidates(
        among entries: [(id: UUID, sampleID: String?)],
        deletedSampleIDs: Set<String>,
        hasEarlierAnchor: Bool
    ) -> Set<UUID> {
        guard hasEarlierAnchor, !deletedSampleIDs.isEmpty else { return [] }
        let matched = entries.filter { $0.sampleID != nil }
        let doomed = matched.filter { deletedSampleIDs.contains($0.sampleID ?? "") }
        if doomed.count > 3, doomed.count * 2 > matched.count { return [] }
        return Set(doomed.map(\.id))
    }
}

struct HealthAnchorStore {
    enum Kind: String {
        case meals, water
    }

    var directory = URL.applicationSupportDirectory

    private func url(_ kind: Kind) -> URL {
        directory.appendingPathComponent("health-anchor-\(kind.rawValue)")
    }

    func load(_ kind: Kind) -> Data? {
        try? Data(contentsOf: url(kind))
    }

    func save(_ anchor: Data?, for kind: Kind) {
        guard let anchor else { return }
        var url = url(kind)
        do {
            try anchor.write(to: url, options: .atomic)
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try url.setResourceValues(values)
        } catch {
            print("Warning: Could not save the Health anchor: \(error)")
        }
    }
}

struct DeletedEntryIDs {
    private static let limit = 1_000

    private let defaults: UserDefaults?
    private let key: String
    private var ids: [String]
    private var lookup: Set<UUID>

    init(key: String? = nil, defaults: UserDefaults = .standard) {
        self.key = key ?? ""
        self.defaults = key == nil ? nil : defaults
        ids = key.flatMap { defaults.stringArray(forKey: $0) } ?? []
        lookup = Set(ids.compactMap(UUID.init(uuidString:)))
    }

    mutating func insert(_ new: some Sequence<UUID>) {
        let added = new.filter { lookup.insert($0).inserted }
        guard !added.isEmpty else { return }
        ids = (ids + added.map(\.uuidString)).suffix(Self.limit)
        defaults?.set(ids, forKey: key)
    }

    func contains(_ id: UUID) -> Bool { lookup.contains(id) }
}
