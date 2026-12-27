import XCTest
import CoreGraphics
import ImageIO
@testable import KumqoCore

final class RecipeTests:XCTestCase {
    private var folder:URL!
    override func setUpWithError() throws { folder=FileManager.default.temporaryDirectory.appendingPathComponent("KumqoRecipe-\(UUID().uuidString)");try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true) }
    override func tearDown() { try? FileManager.default.removeItem(at:folder) }

    /// Seeded noise, so encoded sizes follow the pixel count.
    private func image(_ name:String,_ width:Int,_ height:Int,gps:Bool=false) throws -> URL {
        var state:UInt64=7,bytes=[UInt8](repeating:255,count:width*height*4)
        for pixel in 0..<(width*height) { for channel in 0..<3 { state=state &* 6364136223846793005 &+ 1442695040888963407;bytes[pixel*4+channel]=UInt8(truncatingIfNeeded:state>>56) } }
        let context=try XCTUnwrap(CGContext(data:&bytes,width:width,height:height,bitsPerComponent:8,bytesPerRow:width*4,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue))
        let url=folder.appendingPathComponent(name)
        let properties:[CFString:Any]=gps ? [kCGImagePropertyGPSDictionary:[kCGImagePropertyGPSLatitude:41.01,kCGImagePropertyGPSLatitudeRef:"N",kCGImagePropertyGPSLongitude:28.97,kCGImagePropertyGPSLongitudeRef:"E"]]:[:]
        try ImageEngine.write(try XCTUnwrap(context.makeImage()),to:url,quality:0.9,metadata:properties as CFDictionary)
        return url
    }
    private func bytes(_ url:URL) throws -> Int64 { try XCTUnwrap(FileManager.default.attributesOfItem(atPath:url.path)[.size] as? NSNumber).int64Value }
    private func hasGPS(_ url:URL)->Bool {
        guard let source=CGImageSourceCreateWithURL(url as CFURL,nil),let values=CGImageSourceCopyPropertiesAtIndex(source,0,nil) as? [CFString:Any] else { return false }
        return values[kCGImagePropertyGPSDictionary] != nil
    }
    private var names:[String] { ((try? FileManager.default.contentsOfDirectory(atPath:folder.path)) ?? []).sorted() }

    func testPlannerFollowsTheFormatFromStepToStep() {
        let planner=RecipePlanner()
        let web=Recipe.builtIns[0],email=Recipe.builtIns[1],privacy=Recipe.builtIns[2]
        XCTAssertEqual(planner.outputExtension(of:web,for:"JPEG"),"webp")
        XCTAssertNil(planner.outputExtension(of:web,for:"mp4"))
        XCTAssertEqual(planner.outputExtension(of:email,for:"mp4"),"mp4")
        XCTAssertEqual(planner.outputExtension(of:email,for:"wav"),"m4a")
        XCTAssertEqual(planner.outputExtension(of:privacy,for:"pdf"),"pdf")
        XCTAssertNil(planner.outputExtension(of:Recipe(name:"Order",steps:[.convert(format:"pdf"),.crop(width:1,height:1)]),for:"png"))
        XCTAssertNil(planner.outputExtension(of:Recipe(name:"Empty",steps:[]),for:"png"))
        XCTAssertFalse(planner.supports(web,inputs:[URL(fileURLWithPath:"/a.jpg"),URL(fileURLWithPath:"/b.zip")]))
        XCTAssertFalse(planner.supports(web,inputs:[]))
    }
    func testChainWritesOneFinishedFileAndKeepsTheOriginal() throws {
        let input=try image("photo.png",900,600),before=try Data(contentsOf:input)
        let recipe=Recipe(name:"Square",steps:[.crop(width:1,height:1),.resize(maxEdge:300),.convert(format:"jpg"),.limitSize(bytes:20_000)])
        var last=0.0,ordered=true;let lock=NSLock()
        // Carrying metadata into another format needs ExifTool; the chain itself does not.
        var plain=OperationOptions();plain.preserveMetadata=false
        let outputs=try RecipeRunner(factory:RecipeActionFactory(formatOptions:["jpg":plain])).run(recipe,inputs:[input],label:"Kare/Küçük") { value,_ in lock.lock();defer{lock.unlock()};if value>=0 { if value<last { ordered=false };last=value } }
        XCTAssertEqual(outputs.map(\.lastPathComponent),["photo - Kare Küçük.jpg"])
        let result=try ImageEngine.load(outputs[0])
        XCTAssertEqual(result.width,result.height);XCTAssertLessThanOrEqual(result.width,300)
        XCTAssertLessThanOrEqual(try bytes(outputs[0]),20_000)
        XCTAssertEqual(try Data(contentsOf:input),before)
        XCTAssertEqual(names,["photo - Kare Küçük.jpg","photo.png"].sorted(),"No intermediate files stay behind")
        XCTAssertTrue(ordered);XCTAssertEqual(last,1)
    }
    func testSatisfiedStepsLeaveTheContentUntouchedAndNamesStayUnique() throws {
        let input=try image("small.jpg",80,60)
        let recipe=Recipe(name:"Fits",steps:[.resize(maxEdge:1000),.limitSize(bytes:5_000_000),.convert(format:"jpg")])
        let first=try RecipeRunner().run(recipe,inputs:[input],label:"Fits"),second=try RecipeRunner().run(recipe,inputs:[input],label:"Fits")
        XCTAssertEqual(try Data(contentsOf:first[0]),try Data(contentsOf:input))
        XCTAssertEqual(second[0].lastPathComponent,"small - Fits 2.jpg")
    }
    func testPortraitCropAndResizeUseTheLongEdge() throws {
        let input=try image("tall.png",200,500)
        let output=try RecipeRunner().run(Recipe(name:"T",steps:[.crop(width:9,height:16),.resize(maxEdge:160)]),inputs:[input],label:"T")
        let result=try ImageEngine.load(output[0]);XCTAssertEqual(result.width,90);XCTAssertEqual(result.height,160)
    }
    private final class FailingFactory:RecipeActionMaking {
        private final class Failure:RecipeAction {
            func outputExtension(for ext:String)->String? { ext }
            func request(for input:URL) throws -> ConversionRequest? { if input.lastPathComponent.hasPrefix("b") { throw KumqoError.failed("Broken") };return nil }
        }
        func action(for step:RecipeStep)->RecipeAction { Failure() }
    }
    func testAFailedFileOrCancelPublishesNothing() throws {
        let inputs=[try image("a.png",20,20),try image("b.png",20,20)],recipe=Recipe(name:"X",steps:[.removeMetadata])
        XCTAssertThrowsError(try RecipeRunner(factory:FailingFactory()).run(recipe,inputs:inputs,label:"X"))
        XCTAssertEqual(names,["a.png","b.png"])
        let token=CancellationToken();token.cancel()
        XCTAssertThrowsError(try RecipeRunner().run(Recipe(name:"X",steps:[.convert(format:"jpg")]),inputs:inputs,label:"X",token:token))
        XCTAssertEqual(names,["a.png","b.png"])
    }
    func testUnsupportedSelectionIsRefused() throws {
        let text=folder.appendingPathComponent("note.txt");try Data("x".utf8).write(to:text)
        XCTAssertThrowsError(try RecipeRunner().run(Recipe.builtIns[0],inputs:[text],label:"X"))
    }
    func testReadyForWebRemovesLocationAndMeetsTheLimit() throws {
        guard (try? Dependencies.executable("ffmpeg")) != nil,(try? Dependencies.executable("exiftool")) != nil else { throw XCTSkip("Needs FFmpeg and ExifTool") }
        let input=try image("trip.jpg",2400,1600,gps:true);XCTAssertTrue(hasGPS(input))
        let output=try RecipeRunner().run(Recipe.builtIns[0],inputs:[input],label:"Web")
        XCTAssertEqual(output[0].pathExtension,"webp");XCTAssertFalse(hasGPS(output[0]))
        XCTAssertLessThanOrEqual(try bytes(output[0]),500_000)
        let result=try ImageEngine.load(output[0]);XCTAssertLessThanOrEqual(max(result.width,result.height),1920)
    }
    func testCleanPrivateDataRemovesLocation() throws {
        guard (try? Dependencies.executable("exiftool")) != nil else { throw XCTSkip("Needs ExifTool") }
        let input=try image("home.jpg",300,200,gps:true)
        let output=try RecipeRunner().run(Recipe.builtIns[2],inputs:[input],label:"Clean")
        XCTAssertFalse(hasGPS(output[0]));XCTAssertTrue(hasGPS(input),"The original keeps its data")
    }
    func testStoreKeepsReadableRecipesWhenOneIsBroken() throws {
        let suite="Kumqo.RecipeTests."+UUID().uuidString,defaults=try XCTUnwrap(UserDefaults(suiteName:suite));defer { defaults.removePersistentDomain(forName:suite) }
        let store=UserDefaultsRecipeStore(defaults:defaults),recipe=Recipe(name:"Mine",steps:[.crop(width:4,height:5),.convert(format:"png"),.limitSize(bytes:9),.resize(maxEdge:7),.removeMetadata])
        XCTAssertEqual(store.load(),[]);store.save([recipe]);XCTAssertEqual(store.load(),[recipe])
        var items=try XCTUnwrap(JSONSerialization.jsonObject(with:XCTUnwrap(defaults.data(forKey:"recipes"))) as? [Any]);items.insert(["id":"x","name":"Future","steps":[["teleport":[:]]]],at:0)
        defaults.set(try JSONSerialization.data(withJSONObject:items),forKey:"recipes")
        XCTAssertEqual(store.load(),[recipe])
    }
    func testBuiltInNamesAreTranslated() {
        for recipe in Recipe.builtIns { for language in ["tr","fr"] { XCTAssertNotEqual(AppLocalization.text(recipe.name,language:language),recipe.name) } }
    }
}
