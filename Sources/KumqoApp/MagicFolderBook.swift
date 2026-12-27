import Foundation
import KumqoCore

/// The magic folders Settings edits and the runner works through.
@MainActor final class MagicFolderBook:ObservableObject {
    /// What happened in a folder since the app started.
    struct Status:Equatable {
        var finished=0
        var failures:[String:String]=[:]
        var unreachable=false
    }
    static let shared=MagicFolderBook(store:UserDefaultsMagicFolderStore())
    /// The UI audit and tests pass their own suite, so they never touch the user's folders.
    static func book(for defaults:UserDefaults)->MagicFolderBook { defaults === UserDefaults.standard ? shared:MagicFolderBook(store:UserDefaultsMagicFolderStore(defaults:defaults)) }
    let store:MagicFolderStoring
    @Published private(set) var folders:[MagicFolder] { didSet { store.save(folders) } }
    @Published private(set) var status:[String:Status]=[:]
    /// The runner sets this; Settings asks for another try through `retry`.
    var onRetry:((String,[String])->Void)?
    init(store:MagicFolderStoring) { self.store=store;folders=store.load() }

    /// False when the folder is already on the list.
    @discardableResult func add(_ url:URL,recipeID:String)->Bool {
        let path=url.standardizedFileURL.resolvingSymlinksInPath().path
        guard !folders.contains(where:{$0.path==path}) else { return false }
        folders.append(MagicFolder(path:path,recipeID:recipeID));return true
    }
    func setRecipe(_ recipeID:String,for id:String) { change(id){$0.recipeID=recipeID} }
    /// Turned off, a folder forgets its files: what arrives meanwhile is left alone, as when it was first added.
    func setEnabled(_ enabled:Bool,for id:String) { if !enabled { store.saveKnown(nil,for:id);status[id]=nil };change(id){$0.enabled=enabled} }
    func remove(_ id:String) { folders.removeAll{$0.id==id};store.saveKnown(nil,for:id);status[id]=nil }
    func updateStatus(_ id:String,_ edit:(inout Status)->Void) { var value=status[id] ?? .init();edit(&value);if status[id] != value { status[id]=value } }
    func retry(_ id:String) {
        let names=Array((status[id]?.failures ?? [:]).keys)
        updateStatus(id){$0.failures=[:]};onRetry?(id,names)
    }
    private func change(_ id:String,_ edit:(inout MagicFolder)->Void) { if let index=folders.firstIndex(where:{$0.id==id}) { edit(&folders[index]) } }
}
