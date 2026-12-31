import XCTest
@testable import KumqoCore

final class WebPhotoSourceTests:XCTestCase {
    private let page=URL(string:"https://site.example/post/1")!
    private func html(_ text:String)->WebMediaInfo? { PagePhotos.parse(Data(text.utf8),page:page) }

    func testSharedPhotoKeepsItsTitleAndSite() throws {
        let info=try XCTUnwrap(html(#"<head><meta content="/a.jpg?x=1&amp;y=2" name="og:image" property="og:image"/><meta property="og:title" content="A &quot;red&quot; door"><meta property='og:site_name' content='Example'>"#))
        XCTAssertEqual(info.url.absoluteString,"https://site.example/a.jpg?x=1&y=2");XCTAssertEqual(info.title,"A \"red\" door");XCTAssertEqual(info.site,"Example")
        XCTAssertTrue(info.direct);XCTAssertEqual(info.modes,[.original])
    }
    func testSeveralSharedPhotosOpenASelectionInOrder() throws {
        let info=try XCTUnwrap(html(#"<meta property="og:image" content="https://i.example/1.jpg"><meta property="og:image" content="https://i.example/2.jpg"><meta property="og:image" content="https://i.example/1.jpg">"#))
        XCTAssertEqual(info.photos.map(\.url.lastPathComponent),["1.jpg","2.jpg"]);XCTAssertEqual(info.url,page)
    }
    func testVideoCoversAndUnsafeAddressesAreNotPhotos() {
        XCTAssertNil(html(#"<meta property="og:type" content="video.other"><meta property="og:image" content="https://i.example/1.jpg">"#))
        XCTAssertNil(html(#"<meta property="og:video" content="https://i.example/1.mp4"><meta property="og:image" content="https://i.example/1.jpg">"#))
        XCTAssertNil(html(#"<meta property="og:image" content="file:///etc/passwd">"#));XCTAssertNil(html("<p>None</p>"))
    }
    func testBlueskyPostsAndQuotesListTheirPhotos() throws {
        let images=["images":[["fullsize":"https://cdn.bsky.app/a"],["fullsize":"https://cdn.bsky.app/b"]]]
        for embed:[String:Any] in [images,["media":images]] {
            let data=try JSONSerialization.data(withJSONObject:["thread":["post":["embed":embed,"record":["text":"Hello"]]]])
            let info=try XCTUnwrap(BlueskyPhotos.parse(data,page:page));XCTAssertEqual(info.photos.count,2);XCTAssertEqual(info.title,"Hello")
        }
        XCTAssertNil(BlueskyPhotos.parse(try JSONSerialization.data(withJSONObject:["thread":["post":["embed":["$type":"video"]]]]),page:page))
        XCTAssertTrue(BlueskyPhotos().handles(URL(string:"https://bsky.app/profile/a.example/post/3abc")!));XCTAssertFalse(BlueskyPhotos().handles(URL(string:"https://bsky.app/profile/a.example")!))
    }
    func testOnlyAPageWithoutVideoIsReadForPhotos() {
        XCTAssertTrue(WebDownloadEngine.holdsNoVideo("ERROR: [Pinterest] 1: No video formats found!"));XCTAssertTrue(WebDownloadEngine.holdsNoVideo("ERROR: Unsupported URL: <link>"))
        XCTAssertFalse(WebDownloadEngine.holdsNoVideo("ERROR: [youtube] x: Private video. Sign in"));XCTAssertFalse(WebDownloadEngine.holdsNoVideo("ERROR: Video unavailable"))
    }
    func testPinterestOriginalKeepsThePath() {
        XCTAssertEqual(PagePhotos.pinterestOriginal(URL(string:"https://i.pinimg.com/736x/a7/66/x.jpg")!)?.absoluteString,"https://i.pinimg.com/originals/a7/66/x.jpg")
        XCTAssertNil(PagePhotos.pinterestOriginal(URL(string:"https://i.example/736x/a.jpg")!))
    }
    func testFormatsFollowTheModeAndReachYtDlp() throws {
        func info(_ kind:WebMediaKind,_ duration:Double?)->WebMediaInfo { .init(url:page,title:"T",kind:kind,site:"S",duration:duration,heights:[],direct:false,filename:nil,byteCount:nil) }
        XCTAssertEqual(info(.video,30).formats(.video),["mov","mkv","webm","gif"]);XCTAssertFalse(info(.video,600).formats(.video).contains("gif"))
        XCTAssertEqual(info(.image,nil).formats(.original),["jpg","png","webp","heic"])
        for (format,expected) in [(nil,"mp3"),("wav","wav")] as [(String?,String)] {
            let args=try WebDownloadEngine.downloadArguments(info(.audio,30),mode:.audio,format:format,maximumHeight:nil,directory:URL(fileURLWithPath:"/tmp/stage"))
            XCTAssertEqual(args[try XCTUnwrap(args.firstIndex(of:"--audio-format"))+1],expected)
        }
    }
    func testPortraitVideoIsLimitedByItsShorterSide() throws {
        let data=Data(#"{"title":"Reel","formats":[{"width":576,"height":1024},{"width":1080,"height":1920}]}"#.utf8)
        let info=try WebDownloadEngine.parseMetadata(data,url:page);XCTAssertTrue(info.portrait);XCTAssertEqual(info.heights,[576,1080])
        let args=try WebDownloadEngine.downloadArguments(info,mode:.video,maximumHeight:720,directory:URL(fileURLWithPath:"/tmp/stage"))
        XCTAssertTrue(args[try XCTUnwrap(args.firstIndex(of:"--format"))+1].contains("[width<=?720]"))
    }
    func testOptInLiveLinksSaveInEveryChosenFormat() async throws {
        guard let list=ProcessInfo.processInfo.environment["KUMQO_TEST_LINKS"] else { throw XCTSkip("Live public link check is opt-in") }
        // "link mode format", one per line; "-" keeps the default format.
        for line in list.split(separator:"\n") {
            let parts=line.split(separator:" ").map(String.init),mode=try XCTUnwrap(WebDownloadMode(rawValue:parts[1])),format=parts[2]=="-" ? nil:parts[2]
            let folder=FileManager.default.temporaryDirectory.appendingPathComponent("Kumqo-Link-\(UUID().uuidString)")
            defer { try? FileManager.default.removeItem(at:folder) }
            do {
                let info=try await WebDownloadEngine.inspect(try WebDownloadEngine.link(parts[0]))
                let files=try await WebDownloadEngine.download(info,mode:mode,format:format,maximumHeight:mode == .video ? 720:nil,destination:folder,progress:{_,_ in})
                print("LINK",info.site,"|",info.title.prefix(50),"|",info.photos.count,"photos |",files.map { "\($0.deletingLastPathComponent().lastPathComponent)/\($0.lastPathComponent) \((try? Data(contentsOf:$0).count) ?? 0)" })
                XCTAssertFalse(files.isEmpty);if let format { XCTAssertEqual(Set(files.map { $0.pathExtension.lowercased() }),[format]) }
                for file in files { if info.kind == .image { _=try ImageEngine.load(file) } else { _=try MediaEngine.inspect(file) } }
            } catch { print("LINK FAIL",line,error.localizedDescription);XCTFail("\(line): \(error.localizedDescription)") }
        }
    }
}
