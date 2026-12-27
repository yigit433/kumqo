import Foundation

/// A folder whose new files run through one recipe on their own.
public struct MagicFolder:Codable,Hashable,Identifiable,Sendable {
    public var id:String
    public var path:String
    public var recipeID:String
    public var enabled:Bool
    public init(id:String=UUID().uuidString,path:String,recipeID:String,enabled:Bool=true) { self.id=id;self.path=path;self.recipeID=recipeID;self.enabled=enabled }
    public var url:URL { URL(fileURLWithPath:path,isDirectory:true) }
    /// Results go one level down. Only the folder's own files are watched, so a result never starts another run.
    public var outputURL:URL { url.appendingPathComponent("Kumqo",isDirectory:true) }
}

/// A file as the watcher last knew it.
public struct KnownFile:Codable,Hashable,Sendable {
    public let name:String
    public let identity:UInt64
    public init(name:String,identity:UInt64) { self.name=name;self.identity=identity }
    var ext:String { (name as NSString).pathExtension.lowercased() }
}

/// Persistence of the folders and of the files each one has already dealt with.
public protocol MagicFolderStoring:AnyObject {
    func load()->[MagicFolder]
    func save(_ folders:[MagicFolder])
    /// Nil until the folder has been read once.
    func known(for id:String)->Set<KnownFile>?
    func saveKnown(_ files:Set<KnownFile>?,for id:String)
}

public final class UserDefaultsMagicFolderStore:MagicFolderStoring {
    private static let key="magicFolders"
    private let defaults:UserDefaults
    public init(defaults:UserDefaults = .standard) { self.defaults=defaults }
    private func filesKey(_ id:String)->String { "magicFolderFiles."+id }
    public func load()->[MagicFolder] { defaults.data(forKey:Self.key).flatMap{try? JSONDecoder().decode([MagicFolder].self,from:$0)} ?? [] }
    public func save(_ folders:[MagicFolder]) { if let data=try? JSONEncoder().encode(folders) { defaults.set(data,forKey:Self.key) } }
    public func known(for id:String)->Set<KnownFile>? { defaults.data(forKey:filesKey(id)).flatMap{try? JSONDecoder().decode(Set<KnownFile>.self,from:$0)} }
    public func saveKnown(_ files:Set<KnownFile>?,for id:String) {
        guard let files,let data=try? JSONEncoder().encode(files) else { defaults.removeObject(forKey:filesKey(id));return }
        defaults.set(data,forKey:filesKey(id))
    }
}
