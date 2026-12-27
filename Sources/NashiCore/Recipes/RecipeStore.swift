import Foundation

/// Persistence of the user's own recipes; built-in ones live in code.
public protocol RecipeStoring:AnyObject {
    func load()->[Recipe]
    func save(_ recipes:[Recipe])
}

public final class UserDefaultsRecipeStore:RecipeStoring {
    private static let key="recipes"
    private let defaults:UserDefaults
    public init(defaults:UserDefaults = .standard) { self.defaults=defaults }
    /// One unreadable recipe must not hide the others.
    private struct Entry:Decodable { let recipe:Recipe?;init(from decoder:Decoder) throws { recipe=try? Recipe(from:decoder) } }
    public func load()->[Recipe] {
        guard let data=defaults.data(forKey:Self.key),let entries=try? JSONDecoder().decode([Entry].self,from:data) else { return [] }
        return entries.compactMap(\.recipe).filter{!$0.isBuiltIn}
    }
    public func save(_ recipes:[Recipe]) { if let data=try? JSONEncoder().encode(recipes) { defaults.set(data,forKey:Self.key) } }
}
