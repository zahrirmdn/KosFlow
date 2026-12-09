import Foundation
import SwiftData

@Model
final class CachedSnapshot {
    @Attribute(.unique) var key: String
    var payload: Data
    var updatedAt: Date

    init(key: String, payload: Data, updatedAt: Date = Date()) {
        self.key = key
        self.payload = payload
        self.updatedAt = updatedAt
    }
}

@MainActor
final class OfflineCacheStore {
    static let shared = OfflineCacheStore()

    let container: ModelContainer
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    private init() {
        let schema = Schema([CachedSnapshot.self])
        do {
            let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)
            self.container = try ModelContainer(for: schema, configurations: [config])
        } catch {
            // Fallback to in-memory store if disk migration fails
            let fallbackConfig = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
            self.container = (try? ModelContainer(for: schema, configurations: [fallbackConfig]))
                ?? {
                    fatalError("Unable to initialize SwiftData ModelContainer: \(error)")
                }()
        }
    }

    func save<T: Encodable>(_ value: T, forKey key: String) {
        guard let data = try? encoder.encode(value) else { return }
        let context = container.mainContext
        let descriptor = FetchDescriptor<CachedSnapshot>(
            predicate: #Predicate { $0.key == key }
        )

        do {
            if let existing = try context.fetch(descriptor).first {
                existing.payload = data
                existing.updatedAt = Date()
            } else {
                context.insert(CachedSnapshot(key: key, payload: data, updatedAt: Date()))
            }
            try context.save()
        } catch {
            // Cache write failures should remain non-fatal to primary UI flow
        }
    }

    func load<T: Decodable>(_ type: T.Type, forKey key: String) -> T? {
        let context = container.mainContext
        let descriptor = FetchDescriptor<CachedSnapshot>(
            predicate: #Predicate { $0.key == key }
        )

        guard let snapshot = try? context.fetch(descriptor).first else {
            return nil
        }
        return try? decoder.decode(T.self, from: snapshot.payload)
    }

    func updatedAt(forKey key: String) -> Date? {
        let context = container.mainContext
        let descriptor = FetchDescriptor<CachedSnapshot>(
            predicate: #Predicate { $0.key == key }
        )
        return try? context.fetch(descriptor).first?.updatedAt
    }

    func clearAll() {
        let context = container.mainContext
        do {
            try context.delete(model: CachedSnapshot.self)
            try context.save()
        } catch {
            // Non-fatal cleanup
        }
    }
}
