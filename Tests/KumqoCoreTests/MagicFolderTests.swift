import XCTest
@testable import KumqoCore

final class MagicFolderTests:XCTestCase {
    private let start=Date(timeIntervalSince1970:1_000)
    private func entry(_ name:String,_ identity:UInt64,size:Int64=10,modified:TimeInterval=0)->FolderEntry { FolderEntry(name:name,identity:identity,size:size,modified:Date(timeIntervalSince1970:modified)) }
    private func scan(_ tracker:MagicFolderTracker,_ entries:[FolderEntry],at seconds:TimeInterval)->[String] { tracker.scan(entries,now:start.addingTimeInterval(seconds)){$0.hasSuffix(".png")} }

    func testFilesAlreadyThereAreLeftAloneAndNewOnesRunOnce() {
        let tracker=MagicFolderTracker(known:nil),old=entry("old.png",1),new=entry("new.png",2)
        XCTAssertEqual(scan(tracker,[old],at:0),[])
        XCTAssertEqual(scan(tracker,[old,new],at:1),[]);XCTAssertTrue(tracker.hasArrivals)
        XCTAssertEqual(scan(tracker,[old,new],at:2),[],"Two quick looks do not prove the file is complete")
        XCTAssertEqual(scan(tracker,[old,new],at:3),["new.png"])
        XCTAssertEqual(scan(tracker,[old,new],at:4),["new.png"],"Stays ready while another job is running")
        tracker.claim(["new.png"]);XCTAssertFalse(tracker.hasArrivals)
        XCTAssertEqual(scan(tracker,[old,new],at:9),[])
    }
    func testAFileStillBeingWrittenWaits() {
        let tracker=MagicFolderTracker(known:[])
        XCTAssertEqual(scan(tracker,[entry("a.png",1,size:0)],at:0),[]);XCTAssertEqual(scan(tracker,[entry("a.png",1,size:0)],at:9),[],"Browsers reserve the name with an empty file")
        XCTAssertEqual(scan(tracker,[entry("a.png",1,size:5)],at:10),[]);XCTAssertEqual(scan(tracker,[entry("a.png",1,size:9)],at:12),[])
        XCTAssertEqual(scan(tracker,[entry("a.png",1,size:9)],at:14),["a.png"])
    }
    func testRenamesAndSavesAreNotNewButFinishedDownloadsAre() {
        let tracker=MagicFolderTracker(known:[KnownFile(name:"a.png",identity:1),KnownFile(name:"b.png",identity:2)])
        let after=[entry("renamed.png",1),entry("b.png",20),entry("c.png.crdownload",3)]
        XCTAssertEqual(scan(tracker,after,at:0),[]);XCTAssertFalse(tracker.hasArrivals)
        let done=[entry("renamed.png",1),entry("b.png",20),entry("c.png",3)]
        XCTAssertEqual(scan(tracker,done,at:1),[]);XCTAssertEqual(scan(tracker,done,at:3),["c.png"])
    }
    func testANameCanArriveAgainAfterItLeft() {
        let tracker=MagicFolderTracker(known:[KnownFile(name:"a.png",identity:1)])
        XCTAssertEqual(scan(tracker,[],at:0),[])
        XCTAssertEqual(scan(tracker,[entry("a.png",7)],at:1),[]);XCTAssertEqual(scan(tracker,[entry("a.png",7)],at:3),["a.png"])
    }
    func testReleasedFilesRunAgain() {
        let tracker=MagicFolderTracker(known:[KnownFile(name:"a.png",identity:1)]);tracker.release(["a.png"])
        XCTAssertEqual(scan(tracker,[entry("a.png",1)],at:0),[]);XCTAssertEqual(scan(tracker,[entry("a.png",1)],at:2),["a.png"])
    }
    func testListingSkipsFoldersLinksAndHiddenFilesAndReportsAMissingFolder() throws {
        let manager=FileManager.default,folder=manager.temporaryDirectory.appendingPathComponent("KumqoMagic-\(UUID().uuidString)");defer { try? manager.removeItem(at:folder) }
        try manager.createDirectory(at:folder.appendingPathComponent("Kumqo"),withIntermediateDirectories:true)
        for name in ["a.png",".hidden.png","Kumqo/result.png"] { try Data("x".utf8).write(to:folder.appendingPathComponent(name)) }
        try manager.createSymbolicLink(at:folder.appendingPathComponent("link.png"),withDestinationURL:folder.appendingPathComponent("a.png"))
        XCTAssertEqual(try DiskFolderListing().files(in:folder).map(\.name),["a.png"])
        XCTAssertThrowsError(try DiskFolderListing().files(in:folder.appendingPathComponent("gone")))
    }
    func testObserverReportsANewFile() throws {
        let manager=FileManager.default,folder=manager.temporaryDirectory.appendingPathComponent("KumqoMagic-\(UUID().uuidString)");defer { try? manager.removeItem(at:folder) }
        try manager.createDirectory(at:folder,withIntermediateDirectories:true)
        let changed=expectation(description:"change");changed.assertForOverFulfill=false
        let observer=FSEventsFolderObserver();observer.observe([folder]){changed.fulfill()};defer { observer.stop() }
        DispatchQueue.main.asyncAfter(deadline:.now()+0.3) { try? Data("x".utf8).write(to:folder.appendingPathComponent("a.png")) }
        wait(for:[changed],timeout:10)
    }
    func testStoreKeepsFoldersAndTheirFiles() throws {
        let suite="KumqoMagic-\(UUID().uuidString)",defaults=try XCTUnwrap(UserDefaults(suiteName:suite));defer { defaults.removePersistentDomain(forName:suite) }
        let store=UserDefaultsMagicFolderStore(defaults:defaults),folder=MagicFolder(path:"/tmp/in",recipeID:"builtin.web")
        XCTAssertNil(store.known(for:folder.id))
        store.save([folder]);store.saveKnown([KnownFile(name:"a.png",identity:3)],for:folder.id)
        let again=UserDefaultsMagicFolderStore(defaults:defaults)
        XCTAssertEqual(again.load(),[folder]);XCTAssertEqual(again.known(for:folder.id),[KnownFile(name:"a.png",identity:3)])
        store.saveKnown(nil,for:folder.id);XCTAssertNil(again.known(for:folder.id))
    }
}
