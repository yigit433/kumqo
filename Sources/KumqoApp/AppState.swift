import AppKit
import SwiftUI
import KumqoCore

struct JobRecord:Codable,Identifiable {
    var id=UUID()
    var title:String
    var inputs:[String]
    var outputs:[String]
    var date=Date()
}

@MainActor final class AppState:NSObject,ObservableObject {
    // Cleared here rather than in a later Home update, which would also drop the error of the action that changed the selection.
    @Published var inputs:[URL]=[] { didSet { if !working { outputs=[];error=nil } } }
    @Published var working=false
    @Published var progress=0.0
    @Published var progressIsDeterminate=false
    private var acceptsProgress=false
    @Published var progressLabel=""
    @Published var error:String?
    @Published var outputs:[URL]=[]
    @Published var activeTool:ToolKind?
    @Published var activeInputs:[URL]=[]
    @Published var history:[JobRecord]=[]
    @Published var libraryVisible=false
    @Published var libraryQuery=""
    @Published var selectedHistoryID:UUID?
    @Published var libraryFocusRequest=0
    let filePreview=FilePreview()
    let recipes:RecipeBook
    var filteredHistory:[JobRecord] {history.filter{libraryQuery.isEmpty || AppLocalization.matches(([$0.title,AppLocalization.text($0.title,language:historyDefaults.string(forKey:"appLanguage") ?? "en")]+$0.outputs.map{URL(fileURLWithPath:$0).lastPathComponent}).joined(separator:" "),query:libraryQuery,language:historyDefaults.string(forKey:"appLanguage") ?? "en")}}
    func preview(_ job:JobRecord) {filePreview.show(job.outputs.map{URL(fileURLWithPath:$0)}.filter{FileManager.default.fileExists(atPath:$0.path)})}
    func navigateLibrary(_ direction:Int) {let rows=filteredHistory;guard !rows.isEmpty else{return};let old=rows.firstIndex{$0.id==selectedHistoryID};selectedHistoryID=rows[min(rows.count-1,max(0,(old ?? (direction>0 ? -1:1))+direction))].id}
    func pasteContent(_ pasteboard:NSPasteboard = .general) {
        guard !working else{return}
        activeTool=nil;activeInputs=[]
        do {let result=try ClipboardImport.read(pasteboard)
            if let link=result.link {onWebDownload?(link,.video);return}
            inputs=result.urls;outputs=[];error=nil;libraryVisible=false
            history.insert(JobRecord(title:result.label,inputs:[],outputs:result.urls.map(\.path)),at:0);history=Array(history.prefix(50))
            if let data=try? JSONEncoder().encode(history) {historyDefaults.set(data,forKey:"history")}
        }catch{self.error=error.localizedDescription}
    }
    var token=CancellationToken()
    /// Pending once SIGTERM asked Kumqo to quit; no job starts after that.
    var termination=TerminationRequest()
    var onOpenWheel:(()->Void)?
    var onChooseFiles:(()->Void)?
    var onSettings:(()->Void)?
    var onRecipeSettings:(()->Void)?
    var onWebDownload:((URL?,WebDownloadMode)->Void)?
    var onWebDrop:(([URL])->Void)?
    @Published var webShortcutAvailable=false
    var onShowTool:((ToolKind)->Void)?
    var onEPUBOptions:(()->Void)?
    var onJobStarted:(()->Void)?
    var onSuccess:((SuccessNotice)->Void)?
    var toolWindows:[NSWindow]=[]
    var floatShelves:[FloatShelfController]=[]
    /// The shelf whose files the wheel last acted on. Jobs on those files put their results back into it.
    struct FloatOrigin { weak var shelf:FloatShelfController?;let files:Set<URL> }
    var floatOrigin:FloatOrigin?
    var onFloatWheel:((FloatShelfController,[URL],NSPoint)->Void)?
    private weak var summonedShelf:FloatShelfController?
    private var windowObservers:[ObjectIdentifier:NSObjectProtocol]=[:]
    private var sharingService:NSSharingService?

    private let historyDefaults:UserDefaults
    init(defaults:UserDefaults = .standard) {
        historyDefaults=defaults;recipes=RecipeBook.book(for:defaults);super.init()
        // Decode records one by one so a single unreadable entry cannot erase the whole Library.
        if let data=historyDefaults.data(forKey:"history"),let items=try? JSONDecoder().decode([StoredJobRecord].self,from:data) { history=items.compactMap(\.record) }
    }
    private struct StoredJobRecord:Decodable {
        let record:JobRecord?
        init(from decoder:Decoder) throws { record=try? JobRecord(from:decoder) }
    }
    func removeHistory(_ id:UUID) {
        guard !working else { return }
        history.removeAll { $0.id==id }
        if selectedHistoryID==id { selectedHistoryID=nil }
        saveHistory()
    }
    func clearHistory() {
        guard !working else { return }
        history=[];selectedHistoryID=nil;saveHistory()
    }
    private func saveHistory() { if let data=try? JSONEncoder().encode(history) { historyDefaults.set(data,forKey:"history") } }
    func retainToolWindow(_ window:NSWindow) {
        toolWindows.append(window);let id=ObjectIdentifier(window)
        windowObservers[id]=NotificationCenter.default.addObserver(forName:NSWindow.willCloseNotification,object:window,queue:.main) { [weak self] _ in Task { @MainActor in guard let self else { return };self.toolWindows.removeAll{ObjectIdentifier($0)==id};if let token=self.windowObservers.removeValue(forKey:id) { NotificationCenter.default.removeObserver(token) } } }
    }
    func select(_ operation:KumqoCore.Operation,options:KumqoCore.OperationOptions? = nil,immediate:Bool=false) {
        var settings=options ?? OperationOptions()
        if options == nil,case .convert(let format)=operation { settings=FormatPreferences.shared.options(for:format) }
        if case .convert("epub")=operation,inputs.allSatisfy({FileCategory.detect($0) == .pdf}),!immediate { onEPUBOptions?();return }
        if case .tool(.removeMetadata)=operation,inputs.count>1 { execute(operation,options:settings);return }
        if case .tool(let kind)=operation,!immediate,!([.muteVideo,.extractArchive,.createPDF,.splitPDF].contains(kind)) {
            onShowTool?(kind);return
        }
        execute(operation,options:settings)
    }
    func execute(_ operation:KumqoCore.Operation,options:KumqoCore.OperationOptions = .init(),inputs:[URL]?=nil) {
        guard !working,termination.allowsNewWork else { return }
        let selected=inputs ?? self.inputs
        let request=ConversionRequest(inputs:selected,operation:operation,options:options)
        var tool:ToolKind?;if case .tool(let kind)=operation { tool=kind }
        runJob(operation.title,tool:tool,inputs:selected,outputDirectory:options.outputDirectory) { token,progress in try ConversionEngine.run(request,token:token,progress:progress) }
    }
    func run(_ recipe:Recipe) {
        guard !working,termination.allowsNewWork else { return }
        let selected=inputs,label=recipe.displayName,runner=recipeRunner(for:recipe)
        runJob(recipe.name,tool:nil,inputs:selected,outputDirectory:nil) { token,progress in try runner.run(recipe,inputs:selected,label:label,outputDirectory:nil,token:token,progress:progress) }
    }
    private func recipeRunner(for recipe:Recipe)->RecipeRunner {
        // A recipe converts with the same saved format preferences as the convert wheel.
        let formats=Dictionary(recipe.steps.compactMap { step -> (String,OperationOptions)? in if case .convert(let format)=step { return (format,FormatPreferences.shared.options(for:format)) };return nil },uniquingKeysWith:{first,_ in first})
        return RecipeRunner(factory:RecipeActionFactory(formatOptions:formats))
    }
    /// Runs a magic folder's new files one by one, so a broken file does not hold back the others.
    /// The selection stays as it is and Finder does not come forward.
    func run(_ recipe:Recipe,files:[URL],into folder:URL,settled:(MagicFolderResult)->Void) async {
        guard isAvailable else { settled(MagicFolderResult(interrupted:true));return }
        beginJob(recipe.name)
        defer { finishJob() }
        let cancel=token,label=recipe.displayName,runner=recipeRunner(for:recipe),total=Double(files.count)
        var result=MagicFolderResult(),made:[URL]=[],message:String?
        for (index,file) in files.enumerated() where !cancel.isCancelled {
            do {
                made+=try await Task.detached(priority:.utility) {
                    try withGrantedFolderAccess([file,folder]) {
                        try runner.run(recipe,inputs:[file],label:label,outputDirectory:folder,token:cancel) { [weak self] value,text in
                            Task { @MainActor in self?.receiveProgress(value<0 ? value:(Double(index)+value)/total,label:files.count>1 ? "File \(index+1) of \(files.count) · \(text)":text,token:cancel) }
                        }
                    }
                }.value
                result.finished.append(file.lastPathComponent)
            } catch { if !cancel.isCancelled { result.failures[file.lastPathComponent]=error.localizedDescription;message=error.localizedDescription } }
        }
        stopProgressUpdates();outputs=made;result.interrupted = !termination.allowsNewWork
        if !made.isEmpty {
            history.insert(JobRecord(title:recipe.name,inputs:files.filter{result.finished.contains($0.lastPathComponent)}.map(\.path),outputs:made.map(\.path)),at:0);history=Array(history.prefix(50));saveHistory()
            onSuccess?(.filesReady(made))
        }
        if let message { error=message }
        settled(result)
    }
    private func runJob(_ title:String,tool:ToolKind?,inputs selected:[URL],outputDirectory:URL?,work:@escaping (CancellationToken,@escaping ProgressHandler) throws -> [URL]) {
        beginJob(title)
        let cancel=token,reveal=UserDefaults.standard.bool(forKey:"reveal")
        activeInputs=selected;activeTool=tool
        let origin=floatOrigin.flatMap{!selected.isEmpty && $0.files.isSuperset(of:selected) ? $0.shelf:nil}
        Task { [self] in
            // A deferred update may restart the app as soon as working becomes false.
            // Keep the job active until its outputs and recent history are committed.
            defer { finishJob() }
            do {
                let result=try await Task.detached(priority:.userInitiated) {
                    try withGrantedFolderAccess(selected + [outputDirectory].compactMap{$0}) {
                        try work(cancel) { [weak self] value,label in
                            Task { @MainActor in self?.receiveProgress(value,label:label,token:cancel) }
                        }
                    }
                }.value
                stopProgressUpdates();outputs=result;progress=1
                let record=JobRecord(title:title,inputs:selected.map(\.path),outputs:result.map(\.path))
                history.insert(record,at:0);history=Array(history.prefix(50))
                if let data=try? JSONEncoder().encode(history) { historyDefaults.set(data,forKey:"history") }
                onSuccess?(.filesReady(result))
                let returned=origin?.replace(selected,with:result) ?? false
                if reveal,!returned { NSWorkspace.shared.activateFileViewerSelecting(result) }
            } catch { stopProgressUpdates();if !cancel.isCancelled { self.error=error.localizedDescription } }
        }
    }
    func beginJob(_ label:String) {
        token=CancellationToken();acceptsProgress=true
        error=nil;outputs=[];progress=0;progressIsDeterminate=false;progressLabel=label
        activeTool=nil;activeInputs=[];working=true
        onJobStarted?()
    }
    func receiveProgress(_ value:Double,label:String,token:CancellationToken) {
        guard working,acceptsProgress,self.token === token,!token.isCancelled else { return }
        progressIsDeterminate=value.isFinite && value>=0
        if progressIsDeterminate { progress=min(0.99,max(0,value)) }
        progressLabel=label
    }
    func stopProgressUpdates() { acceptsProgress=false }
    func finishJob() { stopProgressUpdates();working=false }

    func perform(_ action:FileAction,urls:[URL]?=nil) {
        let urls=urls ?? inputs
        guard !urls.isEmpty else { return }
        // Not a tool job: its error must not show in the editor of the last one.
        if !working { activeTool=nil;activeInputs=[] }
        switch action {
        case .copyPath:
            NSPasteboard.general.clearContents()
            if NSPasteboard.general.setString(urls.map(\.path).joined(separator:"\n"),forType:.string) { reportSuccess(.action("File paths copied.",files:urls)) }
            else { error="Could not copy the selected file paths." }
        case .copy:
            NSPasteboard.general.clearContents()
            if NSPasteboard.general.writeObjects(urls as [NSURL]) { reportSuccess(.action("Files copied.",files:urls)) }
            else { error="Could not copy the selected files." }
        case .airDrop:
            if let service=NSSharingService(named:.sendViaAirDrop),service.canPerform(withItems:urls) { sharingService=service;service.delegate=self;service.perform(withItems:urls) }
            else { error="AirDrop is unavailable on this Mac." }
        case .move:
            let panel=NSOpenPanel();panel.canChooseFiles=false;panel.canChooseDirectories=true;panel.canCreateDirectories=true;panel.prompt=L10n.text("Move Here")
            NSApp.activate(ignoringOtherApps:true)
            if panel.runModal() == .OK,let directory=panel.url {
                var moved:[URL:URL]=[:],failure:Error?
                do { for source in urls {
                    let target=directory.appendingPathComponent(source.lastPathComponent)
                    if target.standardizedFileURL == source.standardizedFileURL || sameFolder(source.deletingLastPathComponent(),directory) { continue }
                    moved[source]=try OutputFiles.move(source,into:directory)
                } } catch { failure=error }
                // Point the selection at the moved files first: changing it clears the previous result, not this one.
                inputs=inputs.map{moved[$0] ?? $0}
                if let failure { self.error=failure.localizedDescription } else { reportSuccess(.action("Files moved.",files:urls.map{moved[$0] ?? $0})) }
                // Keep Library records pointing at files Kumqo itself moved.
                let movedPaths=Dictionary(moved.map{($0.key.path,$0.value.path)},uniquingKeysWith:{first,_ in first})
                if !movedPaths.isEmpty {
                    history=history.map{var record=$0;record.outputs=record.outputs.map{OutputFiles.relocated($0,moved:movedPaths)};return record}
                    if let data=try? JSONEncoder().encode(history) { historyDefaults.set(data,forKey:"history") }
                }
            }
        case .terminal:
            let directory=((try? urls[0].resourceValues(forKeys:[.isDirectoryKey]).isDirectory) ?? false) ? urls[0] : urls[0].deletingLastPathComponent()
            // Terminal's Services integration opens the chosen folder without shell interpolation.
            let preferred=UserDefaults.standard.string(forKey:"terminalApp") ?? "Terminal"
            let app=preferred=="iTerm2" ? NSWorkspace.shared.urlForApplication(withBundleIdentifier:"com.googlecode.iterm2"):URL(fileURLWithPath:"/System/Applications/Utilities/Terminal.app")
            if let app {
                NSWorkspace.shared.open([directory],withApplicationAt:app,configuration:NSWorkspace.OpenConfiguration()) { [weak self] _,error in
                    Task { @MainActor in
                        if let error { self?.error=error.localizedDescription }
                        else { self?.reportSuccess(.action("Opened in \(preferred).",files:[directory])) }
                    }
                }
            }
            else { error="\(preferred) is not installed." }
        case .float:
            if UserDefaults.standard.string(forKey:"floatWheelBehavior")=="addToExisting",let existing=floatShelves.reversed().first(where:{$0.window?.isVisible == true}) {
                existing.append(urls);existing.showWindow(nil);reportSuccess(.action("Added to Float.",files:urls));return
            }
            makeFloat(urls).showWindow(nil);reportSuccess(.action("Added to Float.",files:urls))
        }
    }
    private func makeFloat(_ urls:[URL])->FloatShelfController {
        let shelf=FloatShelfController(urls:urls)
        shelf.onClose={ [weak self,weak shelf] in guard let shelf else { return };self?.floatShelves.removeAll{$0 === shelf} }
        shelf.onOpenWheel={ [weak self,weak shelf] urls,point in guard let shelf else { return };self?.onFloatWheel?(shelf,urls,point) }
        floatShelves.append(shelf);return shelf
    }
    /// Brings Float to a file drag: the open shelf moves beside the pointer, or an empty one appears.
    func summonFloat(at point:NSPoint) {
        guard !floatShelves.contains(where:\.isCarrying) else { return }
        let shelf:FloatShelfController
        if let open=floatShelves.last(where:{$0.window?.isVisible == true}) { shelf=open } else { shelf=makeFloat([]);summonedShelf=shelf }
        // Ordered front without taking the keyboard, so the drag's own app keeps it.
        shelf.place(near:point);shelf.window?.orderFrontRegardless()
    }
    /// A summoned shelf that received nothing leaves again. The drop arrives shortly after the button is released.
    func endFloatSummon(after delay:TimeInterval=1) {
        guard let shelf=summonedShelf else { return };summonedShelf=nil
        Task { [weak shelf] in
            try? await Task.sleep(nanoseconds:UInt64(delay*1_000_000_000))
            if let shelf,shelf.urls.isEmpty { shelf.close() }
        }
    }
    func reportSuccess(_ notice:SuccessNotice) { error=nil;onSuccess?(notice) }
    func recordWebDownload(_ files:[URL],site:String) {
        history.insert(JobRecord(title:"Download · \(site)",inputs:files.map(\.path),outputs:files.map(\.path)),at:0)
        history=Array(history.prefix(50))
        if let data=try? JSONEncoder().encode(history) { historyDefaults.set(data,forKey:"history") }
        reportSuccess(.filesReady(files))
    }
}

// Compares folder identity, so a symlinked path or a missing trailing slash still matches.
private func sameFolder(_ a:URL,_ b:URL)->Bool {
    guard let x=try? a.resolvingSymlinksInPath().resourceValues(forKeys:[.fileResourceIdentifierKey]).fileResourceIdentifier,
          let y=try? b.resolvingSymlinksInPath().resourceValues(forKeys:[.fileResourceIdentifierKey]).fileResourceIdentifier else { return false }
    return x.isEqual(y)
}

private func withGrantedFolderAccess<T>(_ urls:[URL],_ action:() throws -> T) throws -> T {
    try FolderAccessPreferences.withAccess(to:urls,action)
}

extension AppState:NSSharingServiceDelegate {
    nonisolated func sharingService(_ sharingService:NSSharingService,didShareItems items:[Any]) {
        let files=items.compactMap{$0 as? URL}
        Task { @MainActor [weak self] in self?.sharingService=nil;self?.reportSuccess(.action("Shared with AirDrop.",files:files)) }
    }
    nonisolated func sharingService(_ sharingService:NSSharingService,didFailToShareItems items:[Any],error:Error) {
        let description=(error as NSError).code == NSUserCancelledError ? nil:error.localizedDescription
        Task { @MainActor [weak self] in self?.error=description;self?.sharingService=nil }
    }
}

enum FileAction:String,CaseIterable {
    case airDrop,float,copy,move,copyPath,terminal
    var title:String { switch self { case .airDrop:return "AirDrop";case .float:return "Float";case .copy:return "Copy";case .move:return "Move";case .copyPath:return "Copy Path";case .terminal:return "Terminal" } }
    var symbol:String { switch self { case .airDrop:return "dot.radiowaves.left.and.right";case .float:return "rectangle.on.rectangle";case .copy:return "doc.on.doc";case .move:return "folder";case .copyPath:return "link";case .terminal:return "terminal" } }
}
