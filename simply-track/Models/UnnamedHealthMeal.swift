enum UnnamedHealthMeal {
    static let name = "Health Entry"
    static let amount = "Imported"

    static func matches(name: String, amount: String) -> Bool {
        name == Self.name && amount == Self.amount
    }
}
