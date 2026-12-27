import Foundation

/// Answers which files a recipe can take, without reading them.
public final class RecipePlanner {
    private let factory:RecipeActionMaking
    public init(factory:RecipeActionMaking=RecipeActionFactory()) { self.factory=factory }
    /// Every step must accept what the previous one produces.
    public func outputExtension(of recipe:Recipe,for ext:String)->String? {
        guard !recipe.steps.isEmpty else { return nil }
        return recipe.steps.reduce(Optional(FeatureCatalog.normalizedExtension(ext))) { current,step in current.flatMap(factory.action(for:step).outputExtension) }
    }
    public func supports(_ recipe:Recipe,inputs:[URL])->Bool {
        !inputs.isEmpty && inputs.allSatisfy{$0.isFileURL && outputExtension(of:recipe,for:$0.pathExtension) != nil}
    }
    public func supportedFormats(_ recipe:Recipe)->[String] {
        FeatureCatalog.formatGroups.flatMap(\.1).filter{outputExtension(of:recipe,for:$0) != nil}
    }
}

public protocol RecipeRunning {
    /// `label` ends up in the output name: "photo - <label>.webp".
    func run(_ recipe:Recipe,inputs:[URL],label:String,outputDirectory:URL?,token:CancellationToken,progress:@escaping ProgressHandler) throws -> [URL]
}

/// Runs the steps in a private folder and publishes only the last result, all files or none.
public final class RecipeRunner:RecipeRunning {
    private let factory:RecipeActionMaking
    private let planner:RecipePlanner
    public init(factory:RecipeActionMaking=RecipeActionFactory()) { self.factory=factory;planner=RecipePlanner(factory:factory) }

    public func run(_ recipe:Recipe,inputs:[URL],label:String,outputDirectory:URL?=nil,token:CancellationToken = .init(),progress:@escaping ProgressHandler={_,_ in}) throws -> [URL] {
        guard !inputs.isEmpty else { throw NashiError.invalidInput("Choose at least one file.") }
        guard planner.supports(recipe,inputs:inputs) else { throw NashiError.unsupported("This recipe does not work with the selected files.") }
        for url in inputs where !FileManager.default.fileExists(atPath:url.path) { throw NashiError.invalidInput("File not found: \(url.lastPathComponent)") }
        let workspace=try OutputFiles.temporaryDirectory();defer { try? FileManager.default.removeItem(at:workspace) }
        let transaction=ExportTransaction();defer { transaction.cleanUp() }
        let suffix=Self.suffix(label),actions=recipe.steps.map(factory.action),total=Double(inputs.count*actions.count)
        for (index,input) in inputs.enumerated() {
            var files=[input]
            for (step,action) in actions.enumerated() {
                let folder=workspace.appendingPathComponent("\(index)-\(step)",isDirectory:true)
                let from=Double(index*actions.count+step)/total*0.98,to=Double(index*actions.count+step+1)/total*0.98
                files=try files.enumerated().flatMap { position,file -> [URL] in
                    try token.check()
                    guard var request=try action.request(for:file) else { return [file] }
                    // One folder per file keeps outputs of equal names apart and in order.
                    request.options.outputDirectory=folder.appendingPathComponent("\(position)",isDirectory:true)
                    return try ConversionEngine.run(request,token:token) { value,text in
                        // ConversionEngine reports its own finish; the recipe is only done after publishing.
                        guard value<1 else { return }
                        progress(OperationProgress.map(value,from:from,to:to),inputs.count>1 ? "File \(index+1) of \(inputs.count) · \(text)":text)
                    }
                }
            }
            let area=try transaction.makeArea(destination:outputDirectory ?? input.deletingLastPathComponent())
            var outputs:[URL]=[]
            for file in files {
                try token.check()
                let output=OutputFiles.unique(for:input,extension:file.pathExtension,suffix:suffix,directory:area.directory)
                try FileManager.default.copyItem(at:file.resolvingSymlinksInPath(),to:output);outputs.append(output)
            }
            try transaction.record(outputs,in:area)
        }
        progress(0.98,"Saving your files…")
        let outputs=try transaction.publish(token:token)
        progress(1,"Done")
        return outputs
    }

    /// A recipe name is free text; keep it from acting as a path or filling the whole file name.
    static func suffix(_ label:String)->String {
        let clean=label.components(separatedBy:CharacterSet(charactersIn:"/:\\").union(.controlCharacters).union(.newlines)).joined(separator:" ").trimmingCharacters(in:.whitespaces)
        return " - "+(clean.isEmpty ? "Recipe":String(clean.prefix(40)))
    }
}
