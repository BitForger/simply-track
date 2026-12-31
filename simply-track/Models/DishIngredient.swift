import Foundation

struct DishIngredient: Codable, Hashable, Identifiable {
    var id = UUID()
    var name: String
    var amountDescription: String
    var calories: Double
    var quantity: Double = 1

    var totalCalories: Double { calories * quantity }
}

enum DishIngredients {
    static let currentVersion = 1

    private struct Header: Decodable {
        let version: Int
    }

    private struct Stored: Codable {
        let version: Int
        let ingredients: [DishIngredient]
    }

    static func encode(_ ingredients: [DishIngredient]) throws -> Data {
        try JSONEncoder().encode(Stored(version: currentVersion, ingredients: ingredients))
    }

    static func decode(_ data: Data) -> [DishIngredient]? {
        let decoder = JSONDecoder()
        guard let header = try? decoder.decode(Header.self, from: data), header.version == currentVersion else { return nil }
        return try? decoder.decode(Stored.self, from: data).ingredients
    }
}
