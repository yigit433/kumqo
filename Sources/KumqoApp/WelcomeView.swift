import AppKit
import SwiftUI
import ServiceManagement
import KumqoCore

struct WelcomeView:View {
    let onDone:()->Void
    let onClose:()->Void
    let onMinimize:()->Void
    @State private var page=0
    @State private var folderAllowed=false
    @State private var folderError:String?
    @State private var launchAtLogin=false
    @State private var launchNeedsApproval=false
    @State private var launchUnavailable=false
    @State private var launchError:String?
    private let names=["Welcome","Convert","Tools","Actions","Folders","Ready"]
    @AppStorage("appLanguage") private var language="en"
    private var toolsReady:Bool { ExternalToolSetup.status.ready }
    private var titles:[String] { ["Drop a file.\nPick what happens.","Convert","Edit and compress","Copy, move, share","Choose a working folder",toolsReady ? "Ready to use":"One step left: tools"] }
    var body:some View {
        VStack(spacing:0) {
            HStack(spacing:12) {
                Button(action:onClose) { Image(systemName:"xmark").font(.system(size:11,weight:.semibold)) }.buttonStyle(KumqoButtonStyle(.quiet,compact:true)).accessibilityLabel("Close welcome").keyboardShortcut(.cancelAction)
                ZStack { WindowDragRegion();Color.clear.frame(height:20).allowsHitTesting(false) }
                Button("Skip tour",action:onDone).buttonStyle(KumqoButtonStyle(.quiet,compact:true))
            }.padding(.horizontal,22).padding(.top,15)
            HStack(spacing:28) {
                ZStack {
                    if page==0 || page==5 { KumqoMark(size:210) }
                    else if page==4 { Image(systemName:folderAllowed ? "folder.badge.checkmark":"folder.fill").font(.system(size:112,weight:.light)).foregroundStyle(KumqoPalette.slate).kumqoAnimation(value:folderAllowed) }
                    else { WheelPreview(mode:page==1 ? .convert:page==2 ? .tools:.actions,items:page==1 ? converterItems:page==2 ? toolItems:actionItems).frame(width:300,height:300).allowsHitTesting(false).accessibilityHidden(true) }
                }.frame(width:310,height:330).id("art-\(page)").transition(.opacity)
                VStack(alignment:.leading,spacing:17) {
                    LText(titles[page]).font(.kumqoTitle(26)).fixedSize(horizontal:false,vertical:true)
                    detail
                }.frame(width:310,alignment:.leading).id("copy-\(page)").transition(.opacity)
            }.frame(maxWidth:.infinity,maxHeight:.infinity)
            HStack(spacing:10) {
                HStack(spacing:6) { ForEach(0..<6,id:\.self) { index in Button { page=index } label:{ Capsule().fill(page==index ? Color.kumqo:Color.secondary.opacity(0.22)).frame(width:page==index ? 23:6,height:6).frame(height:24) }.buttonStyle(.plain).accessibilityLabel("Step \(index+1) of 6: \(AppLocalization.text(names[index],language:language))").accessibilityAddTraits(page==index ? .isSelected:[]) } }
                Text("\(page+1) / 6").font(.system(size:10)).monospacedDigit().foregroundStyle(.secondary)
                Spacer()
                if page>0 { Button("Back") { page-=1 }.buttonStyle(KumqoButtonStyle(.quiet)) }
                Button(action:page==5 ? onDone:next) { Label(page==5 ? (toolsReady ? "Get started":"Set up tools"):"Continue",systemImage:"arrow.right") }.buttonStyle(KumqoButtonStyle(.primary)).keyboardShortcut(.defaultAction)
            }.padding(.horizontal,32).padding(.bottom,26)
        }.frame(width:760,height:520).background(KumqoPalette.canvas).clipShape(RoundedRectangle(cornerRadius:14,style:.continuous))
            .overlay(RoundedRectangle(cornerRadius:14).strokeBorder(KumqoPalette.border))
            .tint(.kumqo).kumqoAnimation(value:page)
            .onAppear { folderAllowed = !FolderAccessPreferences.grants().isEmpty;readLaunchStatus() }
            .onChange(of:page) { if $0==5 { readLaunchStatus() } }
    }
    @ViewBuilder private var detail:some View {
        switch page {
        case 0:
            Text("Kumqo converts, edits and shares files from one wheel. Everything runs on this Mac.").font(.system(size:13)).foregroundStyle(.secondary)
            Label("Your files stay local",systemImage:"lock.shield").font(.system(size:11,weight:.medium)).foregroundStyle(KumqoPalette.slate)
        case 1,2,3:
            Text(page==1 ? "Drag a file in Finder, tap Shift, and drop onto its next format.":page==2 ? "Tap Command while dragging to crop, compress, annotate and more.":"Tap Control while dragging to copy, move, share, or carry files in a floating shelf.").font(.system(size:13)).foregroundStyle(.secondary)
            HStack(spacing:9) { Text(page==1 ? "⇧":page==2 ? "⌘":"⌃").font(.system(size:22,weight:.semibold));Text(page==1 ? "Shift to convert":page==2 ? "Command for tools":"Control for actions").font(.system(size:12,weight:.semibold)) }.padding(13).background(KumqoPalette.surface,in:RoundedRectangle(cornerRadius:7))
            Text("You can also choose files from the main window.").font(.system(size:11)).foregroundStyle(.secondary)
        case 4:
            Text("New files are saved beside the originals. Give Kumqo access to a folder you use often.").font(.system(size:13)).foregroundStyle(.secondary)
            Button(action:chooseFolder) { Label(folderAllowed ? "Folder access ready":"Choose a folder",systemImage:folderAllowed ? "checkmark":"folder.badge.plus") }.buttonStyle(KumqoButtonStyle())
            Text("Optional. You can change this in Settings.").font(.system(size:11)).foregroundStyle(.secondary)
            if let folderError { Text(folderError).font(.caption).foregroundStyle(.orange).lineLimit(2) }
        default:
            Text(toolsReady ? "Everything is installed. Drag a file in Finder and hold a key to start.":"Next, download the missing tools for media and Office files. Tools already on your computer do not need another download.").font(.system(size:13)).foregroundStyle(.secondary)
            Toggle("Ready when you log in",isOn:Binding(get:{launchAtLogin},set:updateLaunch)).toggleStyle(.switch).font(.system(size:12)).disabled(launchUnavailable)
            if launchNeedsApproval { Button("Open Login Items") { SMAppService.openSystemSettingsLoginItems() }.buttonStyle(KumqoButtonStyle(.secondary,compact:true)) }
            if launchUnavailable { Text("Launch at login is unavailable for this copy.").font(.caption).foregroundStyle(.secondary) }
            if let launchError { Text(launchError).font(.caption).foregroundStyle(.orange).lineLimit(2) }
        }
    }
    private var converterItems: [WheelItem] {
        ["PNG", "WEBP", "HEIC", "TIFF", "AVIF", "BMP", "PDF"].map { WheelItem(title: $0) }
    }
    private var toolItems: [WheelItem] {
        [WheelItem(title: "COMPRESS", symbol: "arrow.down.right.and.arrow.up.left"),
         WheelItem(title: "METADATA", symbol: "tag"),
         WheelItem(title: "EDIT", symbol: "slider.horizontal.3"),
         WheelItem(title: "ANNOTATE", symbol: "pencil.and.outline"),
         WheelItem(title: "ADD BG", symbol: "photo.artframe"),
         WheelItem(title: "CROP", symbol: "crop"),
         WheelItem(title: "REDACT", symbol: "eye.slash")]
    }
    private var actionItems: [WheelItem] {
        [WheelItem(title: "AIRDROP", symbol: "dot.radiowaves.left.and.right"),
         WheelItem(title: "FLOAT", symbol: "rectangle.on.rectangle"),
         WheelItem(title: "COPY", symbol: "doc.on.doc"),
         WheelItem(title: "MOVE", symbol: "folder"),
         WheelItem(title: "COPY PATH", symbol: "link"),
         WheelItem(title: "TERMINAL", symbol: "terminal")]
    }

    private func next() { page = min(5, page + 1) }

    private func chooseFolder() {
        let picker = NSOpenPanel()
        picker.title = L10n.text("Allow Home Folder Access")
        picker.message = L10n.text("Choose your home folder or a folder where you save files.")
        picker.prompt = L10n.text("Allow Access")
        picker.directoryURL = FileManager.default.homeDirectoryForCurrentUser
        picker.canChooseFiles = false
        picker.canChooseDirectories = true
        picker.canCreateDirectories = false
        picker.allowsMultipleSelection = false
        guard picker.runModal() == .OK, let url = picker.url else { return }
        do {
            try FolderAccessPreferences.add([url])
            folderAllowed = true
            folderError = nil
        } catch {
            folderError = error.localizedDescription
        }
    }

    private func readLaunchStatus() {
        let status = SMAppService.mainApp.status
        launchAtLogin = status == .enabled || status == .requiresApproval
        launchNeedsApproval = status == .requiresApproval
        launchUnavailable = status == .notFound
    }

    private func updateLaunch(_ value: Bool) {
        do {
            if value { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
            launchError = nil
        } catch {
            launchError = error.localizedDescription
        }
        readLaunchStatus()
    }
}
