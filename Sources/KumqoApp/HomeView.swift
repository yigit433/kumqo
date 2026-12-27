import AppKit
import SwiftUI
import KumqoCore
import UniformTypeIdentifiers
import KumqoUpdates

struct HomeView:View {
    @ObservedObject var state:AppState
    @ObservedObject var updater:AppUpdater
    @AppStorage("convertKey") private var convertKey="shift"
    @AppStorage("toolsKey") private var toolsKey="command"
    @AppStorage("actionsKey") private var actionsKey="control"
    @AppStorage("recipesKey") private var recipesKey="option"
    @FocusState private var librarySearchFocused:Bool
    @State private var targeted=false
    @State private var mode:WheelMode = .convert
    @State private var clearHistoryConfirmation=false
    @State private var toolsReady=ExternalToolSetup.status.ready
    var body:some View {
        HStack(spacing:0) {
            rail
            Divider()
            if state.libraryVisible { libraryPage } else { homePage }
        }.frame(minWidth:700,minHeight:580).background(KumqoPalette.canvas).tint(.kumqo)
            .kumqoAnimation(value:state.inputs.isEmpty).kumqoAnimation(value:state.working)
            .kumqoAnimation(value:updater.availableVersion)
            .onChange(of:state.libraryFocusRequest) { _ in librarySearchFocused=true }
            .onReceive(NotificationCenter.default.publisher(for:.toolSetupChanged)) { _ in toolsReady=ExternalToolSetup.status.ready }
            .onReceive(NotificationCenter.default.publisher(for:NSApplication.didBecomeActiveNotification)) { _ in toolsReady=ExternalToolSetup.status.ready }
    }
    private var rail:some View {
        VStack(spacing:6) {
            KumqoMark(size:34).padding(.bottom,14)
            railButton("Home","circle.hexagongrid",active:!state.libraryVisible) { state.libraryVisible=false }
            railButton("Library","tray.full",active:state.libraryVisible) { state.libraryVisible=true }
            Spacer()
            if Bundle.main.object(forInfoDictionaryKey:"KumqoExternalTools") as? Bool == true {
                railButton(toolsReady ? "Tools ready":"Finish setup",toolsReady ? "checkmark.circle":"arrow.down.circle",active:false,tint:toolsReady ? nil:KumqoPalette.accentInk) { NotificationCenter.default.post(name:.showToolSetup,object:nil) }
            }
            railButton("Settings","gearshape",active:false) { state.onSettings?() }
        // The window has no title bar of its own; keep clear of its three buttons.
        }.padding(.top,40).padding(.bottom,14).frame(width:84).background(KumqoPalette.inset.opacity(0.55))
    }
    private func railButton(_ title:String,_ symbol:String,active:Bool,tint:Color?=nil,_ action:@escaping ()->Void)->some View {
        Button(action:action) {
            VStack(spacing:4) {
                Image(systemName:symbol).font(.system(size:17,weight:active ? .semibold:.regular)).frame(height:20)
                LText(title).font(.system(size:10,weight:active ? .semibold:.medium)).multilineTextAlignment(.center).lineLimit(2).fixedSize(horizontal:false,vertical:true)
            }.foregroundStyle(tint ?? (active ? KumqoPalette.slate:Color.secondary)).padding(.vertical,8).frame(width:72)
                .background(active ? KumqoPalette.selection:Color.clear,in:RoundedRectangle(cornerRadius:8)).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(L10n.text(title)).accessibilityAddTraits(active ? .isSelected:[])
    }
    private var homePage:some View {
        VStack(spacing:0) {
            if let version=updater.availableVersion {
                UpdateBanner(updater:updater,version:version).padding(.horizontal,24).padding(.top,20).transition(.opacity)
            }
            if updater.repository != nil, let updateError=updater.lastError {
                HStack(spacing:12) {
                    Label(updateError,systemImage:"exclamationmark.circle").font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                    Spacer(minLength:8)
                    Button("Update Connection…") { NotificationCenter.default.post(name:.showUpdateConnection,object:nil) }
                        .buttonStyle(KumqoButtonStyle(.secondary,compact:true))
                }.padding(14).kumqoCard().padding(.horizontal,24).padding(.top,20)
            }
            HStack(alignment:.top,spacing:20) {
                ScrollView {
                    VStack(alignment:.leading,spacing:20) {
                        if state.inputs.isEmpty { start } else { selection }
                        if state.working || state.error != nil { JobProgressView(state:state) }
                        if !state.history.isEmpty { recentSection }
                    }.padding(.top,40).padding(.bottom,20).frame(maxWidth:.infinity,alignment:.leading)
                }.frame(width:236)
                wheelSection.frame(maxWidth:.infinity,maxHeight:.infinity)
            }.padding(.leading,24).padding(.trailing,16)
        }.frame(maxWidth:.infinity,maxHeight:.infinity)
            .overlay(RoundedRectangle(cornerRadius:10).strokeBorder(targeted ? Color.kumqo:Color.clear,lineWidth:2).padding(8).allowsHitTesting(false))
            .contentShape(Rectangle())
            .onDrop(of:WebLinkPayload.providerTypes,isTargeted:$targeted,perform:receiveDrop)
    }
    private var wheelSection:some View {
        VStack(spacing:14) {
            Spacer(minLength:0)
            WheelModePicker(mode:$mode,keys:[.convert:convertKey,.tools:toolsKey,.actions:actionsKey,.recipes:recipesKey]).opacity(state.inputs.isEmpty ? 0:1).disabled(state.inputs.isEmpty).accessibilityHidden(state.inputs.isEmpty)
            HomeWheel(state:state,book:state.recipes,mode:$mode).frame(maxWidth:.infinity,maxHeight:.infinity).aspectRatio(1,contentMode:.fit).frame(maxWidth:440)
            VStack(spacing:8) {
                LText("Hold a key while dragging in Finder").font(.system(size:11)).foregroundStyle(.secondary)
                if mode == .recipes,!state.inputs.isEmpty { Button("Edit recipes…") { state.onRecipeSettings?() }.buttonStyle(KumqoButtonStyle(.secondary,compact:true)) }
                else if state.inputs.isEmpty {
                    HStack(spacing:12) { ForEach([(convertKey,"Convert"),(toolsKey,"Tools"),(actionsKey,"Actions"),(recipesKey,"Recipes")],id:\.1) { key,title in
                        HStack(spacing:4) { Text(verbatim:ModifierChord.legacy(key)?.symbols ?? key).fontWeight(.semibold).foregroundStyle(KumqoPalette.accentInk);LText(title) }.font(.system(size:11)).fixedSize()
                    } }
                }
            }.multilineTextAlignment(.center).frame(height:52,alignment:.top)
            Spacer(minLength:0)
        }.padding(.top,28).padding(.bottom,8)
    }
    private var start:some View {
        VStack(alignment:.leading,spacing:16) {
            VStack(alignment:.leading,spacing:8) {
                LText("What do you want to do with a file?").font(.kumqoTitle(19)).fixedSize(horizontal:false,vertical:true)
                LText("Drop it on the wheel, or start from here.").font(.system(size:12)).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            }
            VStack(spacing:8) {
                Button { state.onChooseFiles?() } label:{ startLabel("Choose files","plus","⌘O") }.buttonStyle(KumqoButtonStyle(.primary))
                Button { state.pasteContent() } label:{ startLabel("Paste","doc.on.clipboard","⌘V") }.buttonStyle(KumqoButtonStyle(.secondary)).help("⌘V · Paste files, text, an image or link")
                Button { state.onWebDownload?(WebLinkPayload.clipboardLink(),.video) } label:{ startLabel("Download a link","link",state.webShortcutAvailable ? "⌃⇧D":"") }.buttonStyle(KumqoButtonStyle(.secondary))
            }.disabled(state.working)
        }
    }
    private func startLabel(_ title:String,_ symbol:String,_ key:String)->some View {
        HStack(spacing:9) { Image(systemName:symbol).frame(width:16);LText(title);Spacer(minLength:4);Text(verbatim:key).font(.system(size:11)).opacity(0.6).accessibilityHidden(true) }.frame(maxWidth:.infinity)
    }
    private var selection:some View {
        VStack(alignment:.leading,spacing:12) {
            LText(state.inputs.count==1 ? "1 file selected":"\(state.inputs.count) files selected").font(.kumqoTitle(17))
            VStack(spacing:0) {
                ForEach(Array(state.inputs.prefix(6).enumerated()),id:\.element) { index,url in
                    if index>0 { Divider().padding(.leading,42) }
                    HStack(spacing:9) {
                        AsyncFileArtwork(url:url).frame(width:24,height:24)
                        Text(verbatim:url.lastPathComponent).font(.system(size:12,weight:.medium)).lineLimit(2).truncationMode(.middle).help(url.path).frame(maxWidth:.infinity,alignment:.leading)
                        Button { state.inputs.removeAll{$0==url} } label:{ Image(systemName:"xmark").font(.system(size:9,weight:.semibold)).foregroundStyle(.secondary).frame(width:20,height:20).contentShape(Rectangle()) }
                            .buttonStyle(.plain).help("Remove \(url.lastPathComponent) from selection").accessibilityLabel("Remove \(url.lastPathComponent)").disabled(state.working)
                    }.padding(.horizontal,9).padding(.vertical,8)
                }
                if state.inputs.count>6 { Divider();Text(verbatim:"+\(state.inputs.count-6)").font(.system(size:11)).foregroundStyle(.secondary).padding(8) }
            }.kumqoCard()
            HStack(spacing:6) {
                Button("Change") { state.onChooseFiles?() }.buttonStyle(KumqoButtonStyle(.secondary,compact:true))
                Button("Paste") { state.pasteContent() }.buttonStyle(KumqoButtonStyle(.secondary,compact:true)).help("⌘V · Paste files, text, an image or link")
                Button("Clear") { state.inputs=[] }.buttonStyle(KumqoButtonStyle(.quiet,compact:true))
            }.disabled(state.working)
        }
    }
    private var recentSection:some View {
        VStack(alignment:.leading,spacing:8) {
            HStack {
                LText("Recent").font(.system(size:13,weight:.semibold));Spacer()
                Button("See all") { state.libraryVisible=true }.buttonStyle(.link).font(.system(size:11))
            }
            VStack(spacing:0) {
                ForEach(state.history.prefix(4)) { job in
                    CompactRecentRow(job:job,canReuse:!state.working,onPreview:{state.preview(job)},onReuse:{ urls in if !state.working { state.inputs=urls } },onRemove:{state.removeHistory(job.id)})
                }
            }
        }
    }
    private var libraryPage:some View {
        ScrollViewReader { scroll in
            ScrollView {
                VStack(alignment:.leading,spacing:16) {
                    HStack {
                        Text("Library").font(.kumqoTitle(22))
                        Spacer()
                        Button("Clear history") { clearHistoryConfirmation=true }.buttonStyle(KumqoButtonStyle(.secondary,compact:true)).disabled(state.working || state.history.isEmpty)
                    }.confirmationDialog("Clear Library history?",isPresented:$clearHistoryConfirmation) {
                        Button("Clear history",role:.destructive) { state.clearHistory() }
                        Button("Cancel",role:.cancel) {}
                    } message: { Text("This removes history entries. Your files stay on disk.") }
                    Text("Files you made or pasted. Pick one to use it again.").font(.callout).foregroundStyle(.secondary)
                    TextField("Find a file or tool · ⌘F",text:$state.libraryQuery).textFieldStyle(.roundedBorder).focused($librarySearchFocused)
                    if let error=state.error {HStack{Label { LText(error) } icon:{ Image(systemName:"exclamationmark.circle") }.font(.caption).foregroundStyle(.orange);Spacer();Button("Dismiss"){state.error=nil}.buttonStyle(KumqoButtonStyle(.quiet,compact:true))}}
                    if state.filteredHistory.isEmpty {LText(state.history.isEmpty ? "Nothing here yet. Files you convert or paste show up here.":"No matches. Try a file name or tool.").foregroundStyle(.secondary).padding(20)}
                    ForEach(state.filteredHistory) {job in
                        RecentFileRow(job:job,canReuse:!state.working,onPreview:{state.preview(job)},onReuse:{urls in guard !state.working else{return};state.inputs=urls;state.libraryVisible=false},onRemove:{state.removeHistory(job.id)})
                            .kumqoCard(radius:16).overlay(RoundedRectangle(cornerRadius:8).strokeBorder(state.selectedHistoryID==job.id ? Color.kumqo:Color.clear,lineWidth:1.5))
                            .contentShape(Rectangle()).onTapGesture {state.selectedHistoryID=job.id;librarySearchFocused=false}.id(job.id)
                    }
                    Text("↑/↓ choose · Space preview · Return use in Kumqo").font(.caption).foregroundStyle(.secondary)
                }.padding(.horizontal,28).padding(.top,40).padding(.bottom,28)
            }.onChange(of:state.selectedHistoryID) { id in if let id {scroll.scrollTo(id)} }
        }
    }
    private func receiveDrop(_ providers:[NSItemProvider])->Bool {
        guard !state.working else { return false }
        WebLinkPayload.urls(from:providers) { urls in
            guard !state.working else { return }
            if urls.first?.isFileURL == false { state.onWebDrop?(urls) }
            else if !urls.isEmpty { state.inputs=urls }
        }
        return !providers.isEmpty
    }
}

/// A finished file on Home: click to use it again, right-click for the rest.
private struct CompactRecentRow:View {
    let job:JobRecord
    let canReuse:Bool
    let onPreview:()->Void
    let onReuse:([URL])->Void
    let onRemove:()->Void
    @State private var hovered=false
    private var available:[URL] { job.outputs.map{URL(fileURLWithPath:$0)}.filter{FileManager.default.fileExists(atPath:$0.path)} }
    var body:some View {
        let name=job.outputs.first.map{URL(fileURLWithPath:$0).lastPathComponent} ?? job.title
        Button { onReuse(available) } label:{
            HStack(spacing:9) {
                if let first=job.outputs.first { AsyncFileArtwork(url:URL(fileURLWithPath:first)).frame(width:22,height:22) }
                VStack(alignment:.leading,spacing:2) {
                    Text(verbatim:name).font(.system(size:12,weight:.medium)).lineLimit(1).truncationMode(.middle)
                    LText(available.isEmpty ? "Moved or removed":job.title).font(.system(size:10)).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength:0)
            }.padding(.horizontal,7).padding(.vertical,6).background(hovered ? KumqoPalette.inset:Color.clear,in:RoundedRectangle(cornerRadius:7)).contentShape(Rectangle())
        }.buttonStyle(.plain).disabled(available.isEmpty || !canReuse).help("Use these files again").accessibilityLabel("Use \(name) again").onHover{hovered=$0}
            .contextMenu {
                Button("Preview",action:onPreview).disabled(available.isEmpty)
                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting(available) }.disabled(available.isEmpty)
                Divider()
                Button("Remove from history",role:.destructive,action:onRemove).disabled(!canReuse)
            }
    }
}
private struct RecentFileRow:View {
    let job:JobRecord
    let canReuse:Bool
    let onPreview:()->Void
    let onReuse:([URL])->Void
    let onRemove:()->Void
    @State private var hovered=false
    private var urls:[URL] { job.outputs.map{URL(fileURLWithPath:$0)} }
    private var available:[URL] { urls.filter{FileManager.default.fileExists(atPath:$0.path)} }
    var body:some View {
        HStack(spacing:12) {
            if let first=urls.first { AsyncFileArtwork(url:first).frame(width:29,height:29).padding(5).background(KumqoPalette.inset,in:RoundedRectangle(cornerRadius:7)) }
            VStack(alignment:.leading,spacing:4) {
                Text(urls.first?.lastPathComponent ?? job.title).font(.system(size:12,weight:.semibold)).lineLimit(1)
                HStack(spacing:3) { if available.isEmpty { Text("Moved or removed") } else { LText(job.title);Text("· \(job.date,format:.relative(presentation:.named))") } }.font(.system(size:10)).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            if urls.count>1 { Text("\(urls.count) files").font(.caption2).foregroundStyle(.secondary) }
            Button(action:onPreview) {Image(systemName:"eye").font(.system(size:13))}.buttonStyle(KumqoButtonStyle(.quiet,compact:true)).disabled(available.isEmpty).help("Preview").accessibilityLabel("Preview \(urls.first?.lastPathComponent ?? "result")")
            Button { onReuse(available) } label:{Image(systemName:"arrow.up.left").font(.system(size:12,weight:.medium))}
                .buttonStyle(KumqoButtonStyle(.quiet,compact:true)).disabled(available.isEmpty || !canReuse)
                .help(canReuse ? "Use these files again":"Available after the current task finishes")
                .accessibilityLabel("Use \(urls.first?.lastPathComponent ?? "result") again")
            Button { NSWorkspace.shared.activateFileViewerSelecting(available) } label:{Image(systemName:"folder").font(.system(size:13))}
                .buttonStyle(KumqoButtonStyle(.quiet,compact:true)).disabled(available.isEmpty).help("Show in Finder").accessibilityLabel("Show \(urls.first?.lastPathComponent ?? "result") in Finder")
        }.padding(.horizontal,10).padding(.vertical,8).background(hovered ? KumqoPalette.inset.opacity(0.75):Color.clear,in:RoundedRectangle(cornerRadius:8))
            .contextMenu { Button("Remove from history",role:.destructive,action:onRemove).disabled(!canReuse) }
            .onHover{hovered=$0}.kumqoAnimation(value:hovered)
    }
}
struct JobProgressView:View {
    @ObservedObject var state:AppState
    var body:some View {
        VStack(spacing:10) {
            if state.working {
                VStack(alignment:.leading,spacing:12) {
                    HStack(spacing:10) {
                        ProgressView().controlSize(.small)
                        VStack(alignment:.leading,spacing:4) { Text("Working on it…").font(.system(size:13,weight:.semibold));LText(state.progressLabel).font(.system(size:11)).foregroundStyle(.secondary).lineLimit(1) }
                        Spacer()
                        if state.progressIsDeterminate { Text(Int(state.progress*100),format:.percent).font(.system(size:12,weight:.semibold)).monospacedDigit().foregroundStyle(.secondary) }
                        Button("Cancel") { state.token.cancel() }.buttonStyle(KumqoButtonStyle(.secondary,compact:true))
                    }
                    JobProgressBar(state:state)
                }.padding(17).kumqoCard(radius:18).transition(.opacity.combined(with:.move(edge:.top)))
            }
            if let error=state.error {
                HStack(alignment:.top,spacing:10) {
                    Image(systemName:"exclamationmark.circle.fill").foregroundStyle(.orange)
                    VStack(alignment:.leading,spacing:4) { Text("That did not work.").font(.system(size:12,weight:.semibold));LText(error).font(.system(size:11)).foregroundStyle(.secondary).lineLimit(4).textSelection(.enabled) }
                    Spacer();Button { state.error=nil } label:{Image(systemName:"xmark")}.buttonStyle(KumqoButtonStyle(.quiet,compact:true)).accessibilityLabel("Dismiss error")
                }.padding(15).background(Color.orange.opacity(0.10)).background(KumqoPalette.canvas).clipShape(RoundedRectangle(cornerRadius:10)).transition(.opacity)
            }
        }.kumqoAnimation(value:state.working).kumqoAnimation(value:state.outputs.count).kumqoAnimation(value:state.error != nil)
    }
}
