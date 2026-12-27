import Foundation

/// One ingredient of a dish. A copy: changing the food it came from doesn't change the dish.
struct DishIngredient: Codable, Hashable, Identifiable {
    var id = UUID()
    var name: String
    /// Free text like every amount in Pasa ("1 cup"). Can be empty.
    var amountDescription: String
    /// Calories in one `amountDescription`. Zero is fine: water, salt.
    var calories: Double
    /// How many times the amount goes in, so two cups of a food saved as "1 cup" need no retyping.
    var quantity: Double = 1

    var totalCalories: Double { calories * quantity }
}

/// How a dish's ingredients are stored. The version lets a later format be recognized instead of misread.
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

    /// Nil when the data can't be read, which must never be treated as "no ingredients".
    static func decode(_ data: Data) -> [DishIngredient]? {
        let decoder = JSONDecoder()
        guard let header = try? decoder.decode(Header.self, from: data), header.version == currentVersion else { return nil }
        return try? decoder.decode(Stored.self, from: data).ingredients
    }
}
