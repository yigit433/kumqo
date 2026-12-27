import AppKit
import Combine
import KumqoCore

/// What came of a batch. A file in neither list was cut short.
struct MagicFolderResult:Sendable {
    var finished:[String]=[]
    var failures:[String:String]=[:]
    /// The app is quitting; files without a result should run next time.
    var interrupted=false
}

@MainActor protocol MagicFolderWorking:AnyObject {
    var isAvailable:Bool { get }
    var availability:AnyPublisher<Void,Never> { get }
    /// `settled` comes while the job still counts as running, so a pending quit cannot overtake it.
    func run(_ recipe:Recipe,files:[URL],into folder:URL,settled:(MagicFolderResult)->Void) async
}

/// Watches the magic folders and hands their new files to the app's one job queue.
@MainActor final class MagicFolderRunner {
    private let book:MagicFolderBook,recipes:RecipeBook,worker:MagicFolderWorking,listing:FolderListing,observer:FolderObserving,defaults:UserDefaults
    private let planner=RecipePlanner()
    private var trackers:[String:MagicFolderTracker]=[:]
    private var subscriptions=Set<AnyCancellable>()
    private var active=false,scanning=false,again=false
    private var watched:[String]=[]
    private var followUp:Task<Void,Never>?
    init(book:MagicFolderBook,recipes:RecipeBook,worker:MagicFolderWorking,listing:FolderListing=DiskFolderListing(),observer:FolderObserving=FSEventsFolderObserver(),defaults:UserDefaults = .standard) {
        self.book=book;self.recipes=recipes;self.worker=worker;self.listing=listing;self.observer=observer;self.defaults=defaults
    }

    func start() {
        guard subscriptions.isEmpty else { return }
        book.onRetry={ [weak self] id,names in
            guard let self,let tracker=self.trackers[id] else { return }
            tracker.release(names);self.book.store.saveKnown(tracker.known,for:id);self.scan()
        }
        active=defaults.bool(forKey:"enabled")
        // Published values arrive before they are stored; the main queue lets them settle.
        book.$folders.receive(on:DispatchQueue.main).sink { [weak self] _ in self?.refresh() }.store(in:&subscriptions)
        worker.availability.receive(on:DispatchQueue.main).sink { [weak self] in self?.scan() }.store(in:&subscriptions)
        NotificationCenter.default.publisher(for:UserDefaults.didChangeNotification).receive(on:DispatchQueue.main).sink { [weak self] _ in self?.readSwitch() }.store(in:&subscriptions)
        let workspace=NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didMountNotification,NSWorkspace.didWakeNotification] { workspace.publisher(for:name).receive(on:DispatchQueue.main).sink { [weak self] _ in self?.scan() }.store(in:&subscriptions) }
    }
    /// Enable Kumqo pauses every folder; files that arrive meanwhile are left alone.
    private func readSwitch() {
        let value=defaults.bool(forKey:"enabled");guard value != active else { return }
        active=value
        if !value { for folder in book.folders { book.store.saveKnown(nil,for:folder.id) };trackers=[:] }
        refresh()
    }
    private var current:[MagicFolder] { active ? book.folders.filter(\.enabled):[] }
    private func refresh() {
        let folders=current,ids=Set(folders.map(\.id)),paths=folders.map(\.path)
        trackers=trackers.filter{ids.contains($0.key)}
        if paths != watched { watched=paths;observer.observe(folders.map(\.url)) { [weak self] in self?.scan() } }
        scan()
    }
    private func scan() {
        guard !scanning else { again=true;return }
        scanning=true;followUp?.cancel();followUp=nil
        Task {
            repeat { again=false;for folder in current { await look(folder) } } while again
            scanning=false
            // Files still being written send no event when they are done, so look again.
            if trackers.values.contains(where:\.hasArrivals) { followUp=Task { [weak self] in try? await Task.sleep(nanoseconds:1_000_000_000);if !Task.isCancelled { self?.scan() } } }
        }
    }
    private func look(_ folder:MagicFolder) async {
        let listing=listing,url=folder.url
        // A slow disk or network volume must not stall the interface.
        let entries=try? await Task.detached(priority:.utility) { try FolderAccessPreferences.withAccess(to:[url]) { try listing.files(in:url) } }.value
        guard current.contains(where:{$0.id==folder.id}) else { return }
        book.updateStatus(folder.id){$0.unreachable=entries==nil}
        guard let entries else { return }
        let tracker=trackers[folder.id] ?? MagicFolderTracker(known:book.store.known(for:folder.id));trackers[folder.id]=tracker
        let recipe=recipes.all.first{$0.id==folder.recipeID},before=tracker.known
        let ready=tracker.scan(entries) { name in recipe.map{self.planner.supports($0,inputs:[url.appendingPathComponent(name)])} ?? false }
        // A folder removed or turned off meanwhile has already forgotten its files.
        func save() { if trackers[folder.id]===tracker,current.contains(where:{$0.id==folder.id}) { book.store.saveKnown(tracker.known,for:folder.id) } }
        if tracker.known != before { save() }
        guard let recipe,!ready.isEmpty,worker.isAvailable else { return }
        tracker.claim(ready);save()
        await worker.run(recipe,files:ready.map{url.appendingPathComponent($0)},into:folder.outputURL) { result in
            if result.interrupted { tracker.release(ready.filter{!result.finished.contains($0) && result.failures[$0]==nil});save() }
            guard current.contains(where:{$0.id==folder.id}) else { return }
            book.updateStatus(folder.id){$0.finished+=result.finished.count;$0.failures.merge(result.failures){_,new in new}}
        }
    }
}

extension AppState:MagicFolderWorking {
    var isAvailable:Bool { !working && termination.allowsNewWork }
    var availability:AnyPublisher<Void,Never> { $working.filter{!$0}.map{_ in}.eraseToAnyPublisher() }
}
