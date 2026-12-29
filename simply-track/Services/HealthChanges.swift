import Foundation
import HealthKit

/// What Apple Health added and deleted since the last look, on this device or through Health's own iCloud sync.
struct HealthChanges<Payload> {
    var added: [Payload] = []
    /// The sample IDs Health reports as deleted.
    var deletedSampleIDs: Set<String> = []
    /// Where the next look starts. Save it only after the changes are in the store.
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

/// Which local entries a set of changes removes.
enum HealthDeletions {
    /// - Parameters:
    ///   - entries: every local entry's ID and the Health sample it was last matched with.
    ///   - hasEarlierAnchor: false on the first look, where Health also lists deletions from before Pasa followed
    ///     them. Those entries were kept until now, so they stay.
    ///
    /// Health losing most of its data at once isn't someone deleting meals: it's Health data being erased, or
    /// Health's iCloud sync being switched off with "Delete from iPhone". Pasa keeps its own copy then.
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

/// Remembers how far Pasa has read Health's changes. The file is left out of backups: an anchor belongs to one
/// device's Health data, and a restored phone must read its history afresh.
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

/// IDs of Pasa's own entries deleted here, so a sample that is still in Health can't bring one back, even after
/// a relaunch. The newest thousand are kept.
struct DeletedEntryIDs {
    private static let limit = 1_000

    private let defaults: UserDefaults?
    private let key: String
    private var ids: [String]
    private var lookup: Set<UUID>

    /// Without a key the IDs last as long as this value.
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
