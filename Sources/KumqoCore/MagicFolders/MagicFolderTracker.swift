import Foundation

/// Decides which files of one folder are new and completely written. Holds no timers and reads no disk.
public final class MagicFolderTracker {
    private struct Arrival { var entry:FolderEntry;var since:Date }
    /// Nil until the first look, which only takes stock: files already in the folder are never processed.
    public private(set) var known:Set<KnownFile>?
    private var arrivals:[String:Arrival]=[:]
    private let settle:TimeInterval
    /// A file counts as written once its size and date hold still for `settle` seconds.
    public init(known:Set<KnownFile>?,settle:TimeInterval=2) { self.known=known;self.settle=settle }
    /// Something arrived that has not been claimed yet, so another look is due.
    public var hasArrivals:Bool { !arrivals.isEmpty }

    /// Returns the new files ready to run, oldest first. They keep coming back until claimed.
    public func scan(_ entries:[FolderEntry],now:Date=Date(),accepts:(String)->Bool)->[String] {
        guard let known else { self.known=Set(entries.map{KnownFile(name:$0.name,identity:$0.identity)});arrivals=[:];return [] }
        let names=Set(known.map(\.name)),identities=Dictionary(known.map{($0.identity,$0.ext)},uniquingKeysWith:{first,_ in first})
        var current=Set<KnownFile>(),next:[String:Arrival]=[:]
        for entry in entries {
            let file=KnownFile(name:entry.name,identity:entry.identity)
            // An editor that saves over a file keeps its name; a rename keeps its identity. Neither is a new file.
            // A browser renames photo.png.crdownload to photo.png when done, so a new extension does count as new.
            // Files the recipe cannot take are settled right away.
            if names.contains(entry.name) || identities[entry.identity]==file.ext || !accepts(entry.name) { current.insert(file);continue }
            if let seen=arrivals[entry.name],seen.entry==entry { next[entry.name]=seen } else { next[entry.name]=Arrival(entry:entry,since:now) }
        }
        self.known=current;arrivals=next
        return next.values.filter{$0.entry.size>0 && now.timeIntervalSince($0.since)>=settle}.sorted{($0.since,$0.entry.name)<($1.since,$1.entry.name)}.map(\.entry.name)
    }
    /// Marks files as dealt with before they run, so one that fails or crashes the app is not run again and again.
    public func claim(_ names:[String]) {
        for name in names { if let arrival=arrivals.removeValue(forKey:name) { known?.insert(KnownFile(name:name,identity:arrival.entry.identity)) } }
    }
    /// Lets files run again: a retry, or work cut short because the app quit.
    public func release(_ names:[String]) { let names=Set(names);known=known?.filter{!names.contains($0.name)} }
}
