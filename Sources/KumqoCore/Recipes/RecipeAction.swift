import Foundation

/// The behavior behind one recipe step.
public protocol RecipeAction {
    /// The normalized extension this action produces from `ext`, or nil when it cannot take that format.
    func outputExtension(for ext:String)->String?
    /// The work for this file, or nil when the file already satisfies the step.
    func request(for input:URL) throws -> ConversionRequest?
}

public protocol RecipeActionMaking {
    func action(for step:RecipeStep)->RecipeAction
}

public final class RecipeActionFactory:RecipeActionMaking {
    private let formatOptions:[String:OperationOptions]
    /// `formatOptions` holds the user's saved conversion defaults by output format.
    public init(formatOptions:[String:OperationOptions]=[:]) { self.formatOptions=formatOptions }
    public func action(for step:RecipeStep)->RecipeAction {
        switch step {
        case .crop(let width,let height): return CropAction(width:width,height:height)
        case .resize(let maxEdge): return ResizeAction(maxEdge:maxEdge)
        case .convert(let format): return ConvertAction(format:format,options:formatOptions[format] ?? .init())
        case .limitSize(let bytes): return LimitSizeAction(bytes:bytes)
        case .removeMetadata: return RemoveMetadataAction()
        }
    }
}

private func supports(_ tool:ToolKind,_ ext:String)->Bool { FeatureCatalog.singleTools[ext]?.contains(tool) == true }

final class CropAction:RecipeAction {
    private let width:Int,height:Int
    init(width:Int,height:Int) { self.width=width;self.height=height }
    func outputExtension(for ext:String)->String? { supports(.cropImage,ext) ? ext:nil }
    func request(for input:URL) throws -> ConversionRequest? {
        guard width>0,height>0 else { throw KumqoError.invalidInput("Choose a crop rectangle.") }
        let image=try ImageEngine.load(input)
        let ratio=Double(width)/Double(height),w=Double(image.width),h=Double(image.height)
        let cropWidth=max(1,min(w,(h*ratio).rounded())),cropHeight=max(1,min(h,(w/ratio).rounded()))
        guard cropWidth<w || cropHeight<h else { return nil }
        var options=OperationOptions();options.quality=0.95
        options.crop=EditRect(x:((w-cropWidth)/2).rounded(.down),y:((h-cropHeight)/2).rounded(.down),width:cropWidth,height:cropHeight)
        return ConversionRequest(inputs:[input],operation:.tool(.cropImage),options:options)
    }
}

final class ResizeAction:RecipeAction {
    private let maxEdge:Int
    init(maxEdge:Int) { self.maxEdge=maxEdge }
    func outputExtension(for ext:String)->String? { supports(.editImage,ext) ? ext:nil }
    func request(for input:URL) throws -> ConversionRequest? {
        let image=try ImageEngine.load(input)
        guard max(image.width,image.height)>maxEdge else { return nil }
        // Later steps may encode again, so this one stays close to the source.
        var options=OperationOptions();options.quality=0.95
        if image.width>=image.height { options.width=maxEdge } else { options.height=maxEdge }
        return ConversionRequest(inputs:[input],operation:.tool(.editImage),options:options)
    }
}

final class ConvertAction:RecipeAction {
    private let format:String,options:OperationOptions
    init(format:String,options:OperationOptions) { self.format=format;self.options=options }
    func outputExtension(for ext:String)->String? { ext==format || FeatureCatalog.conversionMatrix[ext]?.contains(format) == true ? format:nil }
    func request(for input:URL) throws -> ConversionRequest? {
        FeatureCatalog.normalizedExtension(input)==format ? nil:ConversionRequest(inputs:[input],operation:.convert(format),options:options)
    }
}

final class LimitSizeAction:RecipeAction {
    private let bytes:Int64
    init(bytes:Int64) { self.bytes=bytes }
    /// Formats Compress saves as another one (ImageEngine.compress, MediaEngine.compress).
    private static let replacements=["tiff":"jpg","wav":"m4a","flac":"m4a"]
    func outputExtension(for ext:String)->String? { supports(.compress,ext) ? Self.replacements[ext] ?? ext:nil }
    func request(for input:URL) throws -> ConversionRequest? {
        let size=(try FileManager.default.attributesOfItem(atPath:input.resolvingSymlinksInPath().path)[.size] as? NSNumber)?.int64Value ?? 0
        guard size>bytes else { return nil }
        var options=OperationOptions();options.targetBytes=bytes
        return ConversionRequest(inputs:[input],operation:.tool(.compress),options:options)
    }
}

final class RemoveMetadataAction:RecipeAction {
    func outputExtension(for ext:String)->String? { supports(.removeMetadata,ext) ? ext:nil }
    func request(for input:URL) throws -> ConversionRequest? {
        var options=OperationOptions();options.metadataRemoveAll=true
        return ConversionRequest(inputs:[input],operation:.tool(.removeMetadata),options:options)
    }
}
