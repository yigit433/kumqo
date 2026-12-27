import Foundation
import NashiCore

/// The recipes the wheel, Home and Settings share: the built-in ones followed by the user's own.
@MainActor final class RecipeBook:ObservableObject {
    static let shared=RecipeBook(store:UserDefaultsRecipeStore())
    /// The UI audit and tests pass their own suite, so they never touch the user's recipes.
    static func book(for defaults:UserDefaults)->RecipeBook { defaults === UserDefaults.standard ? shared:RecipeBook(store:UserDefaultsRecipeStore(defaults:defaults)) }
    private let store:RecipeStoring
    private let planner=RecipePlanner()
    @Published private(set) var custom:[Recipe] { didSet { store.save(custom) } }
    init(store:RecipeStoring) { self.store=store;custom=store.load() }
    var all:[Recipe] { Recipe.builtIns+custom }
    func recipes(for inputs:[URL])->[Recipe] { all.filter{planner.supports($0,inputs:inputs)} }
    func supportedFormats(_ recipe:Recipe)->[String] { planner.supportedFormats(recipe) }
    func add(_ recipe:Recipe) { custom.append(recipe) }
    func update(_ recipe:Recipe) { if let index=custom.firstIndex(where:{$0.id==recipe.id}) { custom[index]=recipe } }
    func remove(_ id:String) { custom.removeAll{$0.id==id} }
}

extension Recipe {
    /// Built-in names are UI copy; the user's own names stay exactly as typed.
    var displayName:String { isBuiltIn ? L10n.text(name):name }
}
