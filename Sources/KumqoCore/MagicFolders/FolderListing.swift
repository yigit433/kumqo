import Foundation

public struct FolderEntry:Hashable,Sendable {
    public let name:String
    public let identity:UInt64
    public let size:Int64
    public let modified:Date
    public init(name:String,identity:UInt64,size:Int64,modified:Date) { self.name=name;self.identity=identity;self.size=size;self.modified=modified }
}

public protocol FolderListing:Sendable {
    /// Throws when the folder cannot be read; an unreachable folder must not look like an empty one.
    func files(in folder:URL) throws -> [FolderEntry]
}

/// The visible regular files directly inside a folder. Subfolders, packages, links and hidden files stay out.
public struct DiskFolderListing:FolderListing {
    public init() {}
    public func files(in folder:URL) throws -> [FolderEntry] {
        try FileManager.default.contentsOfDirectory(atPath:folder.path).filter{!$0.hasPrefix(".")}.compactMap { name in
            // Gone since the listing: the next one leaves it out.
            guard let values=try? FileManager.default.attributesOfItem(atPath:folder.appendingPathComponent(name).path),values[.type] as? FileAttributeType == .typeRegular else { return nil }
            return FolderEntry(name:name,identity:(values[.systemFileNumber] as? NSNumber)?.uint64Value ?? 0,size:(values[.size] as? NSNumber)?.int64Value ?? 0,modified:values[.modificationDate] as? Date ?? .distantPast)
        }
    }
}
