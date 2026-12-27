import SwiftUI
import KumqoCore

/// Settings › Magic folders: which folders Kumqo watches and what it does with new files.
struct MagicFolderSettingsView:View {
    @ObservedObject var book:MagicFolderBook
    @ObservedObject var recipes:RecipeBook
    @State private var notice:String?
    var body:some View {
        ScrollView {
            VStack(alignment:.leading,spacing:16) {
                KumqoPageHeading(title:"Magic folders",subtitle:"Pick a folder and a recipe. Kumqo runs the recipe on every new file you put there.")
                if book.folders.isEmpty { empty } else { ForEach(book.folders) { folder in card(folder) } }
                if let notice { LText(notice).font(.caption).foregroundStyle(KumqoPalette.accentInk) }
                Button(action:choose) { Label { LText("Add folder…") } icon:{ Image(systemName:"plus") } }.buttonStyle(KumqoButtonStyle(book.folders.isEmpty ? .primary:.secondary,compact:!book.folders.isEmpty))
                VStack(alignment:.leading,spacing:6) {
                    point("doc.on.doc","Results go to a Kumqo folder inside it. Your originals stay as they are.")
                    point("clock","Files already in the folder are left alone.")
                    point("power","Kumqo has to be running. Files that arrive while it is closed are handled the next time you open it.")
                }.padding(.top,4)
            }.padding(28).frame(maxWidth:.infinity,alignment:.leading)
        }
    }
    private var empty:some View {
        VStack(spacing:9) {
            Image(systemName:"folder.badge.gearshape").font(.system(size:32,weight:.light)).foregroundStyle(KumqoPalette.slate)
            LText("No magic folders yet.").font(.system(size:12)).foregroundStyle(.secondary)
        }.frame(maxWidth:.infinity).padding(.vertical,34).kumqoCard()
    }
    private func point(_ symbol:String,_ text:String)->some View {
        HStack(alignment:.firstTextBaseline,spacing:8) { Image(systemName:symbol).frame(width:14);LText(text).fixedSize(horizontal:false,vertical:true) }.font(.system(size:11)).foregroundStyle(.secondary)
    }
    private func card(_ folder:MagicFolder)->some View {
        let recipe=recipes.all.first{$0.id==folder.recipeID}
        return VStack(alignment:.leading,spacing:12) {
            HStack(spacing:11) {
                Image(systemName:"folder").font(.system(size:17)).foregroundStyle(KumqoPalette.slate).frame(width:24)
                VStack(alignment:.leading,spacing:3) {
                    Text(verbatim:folder.url.lastPathComponent).font(.system(size:13,weight:.semibold)).lineLimit(1)
                    Text(verbatim:(folder.path as NSString).abbreviatingWithTildeInPath).font(.system(size:11)).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle).help(folder.path)
                }
                Spacer(minLength:8)
                Toggle("",isOn:Binding(get:{folder.enabled},set:{book.setEnabled($0,for:folder.id)})).toggleStyle(.switch).labelsHidden().accessibilityLabel(L10n.text("Watch this folder"))
                Button { book.remove(folder.id) } label:{ Image(systemName:"xmark").font(.system(size:10,weight:.semibold)).foregroundStyle(.secondary).frame(width:20,height:20).contentShape(Rectangle()) }
                    .buttonStyle(.plain).help(L10n.text("Stop watching this folder")).accessibilityLabel(L10n.text("Stop watching this folder"))
            }
            HStack(spacing:10) {
                LText("Recipe").font(.system(size:12)).foregroundStyle(.secondary)
                Picker("",selection:Binding(get:{folder.recipeID},set:{book.setRecipe($0,for:folder.id)})) {
                    // A deleted recipe keeps its place, so the menu does not quietly show another one.
                    if recipe==nil { LText("Choose a recipe").tag(folder.recipeID) }
                    ForEach(recipes.all) { RecipeName($0).tag($0.id) }
                }.labelsHidden().fixedSize().accessibilityLabel(L10n.text("Recipe"))
                Spacer(minLength:4)
            }
            status(folder,recipe)
        }.padding(14).kumqoCard()
    }
    @ViewBuilder private func status(_ folder:MagicFolder,_ recipe:Recipe?)->some View {
        let status=book.status[folder.id] ?? .init(),formats=recipe.map(recipes.supportedFormats) ?? []
        VStack(alignment:.leading,spacing:6) {
            if recipe==nil { warning("This recipe was deleted. Choose another one.") }
            else if formats.isEmpty { warning("This recipe cannot run yet. Check its steps in Recipes.") }
            else { Text(verbatim:formats.map{$0.uppercased()}.joined(separator:" · ")).font(.system(size:10)).foregroundStyle(.secondary).lineLimit(2).accessibilityLabel(L10n.text("Works with")+" "+formats.joined(separator:", ")) }
            if folder.enabled,status.unreachable { warning("Kumqo cannot open this folder. It may have been moved, or its disk is not connected.") }
            if status.finished>0 { Label { LText(status.finished==1 ? "1 file done since Kumqo opened":"\(status.finished) files done since Kumqo opened") } icon:{ Image(systemName:"checkmark") }.font(.system(size:11)).foregroundStyle(KumqoPalette.slate) }
            if !status.failures.isEmpty {
                HStack(alignment:.top) {
                    VStack(alignment:.leading,spacing:4) {
                        ForEach(status.failures.sorted{$0.key<$1.key}.prefix(3),id:\.key) { name,message in
                            VStack(alignment:.leading,spacing:1) { Text(verbatim:name).font(.system(size:11,weight:.semibold)).lineLimit(1).truncationMode(.middle);LText(message).font(.system(size:11)).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true) }
                        }
                        if status.failures.count>3 { Text(verbatim:"+\(status.failures.count-3)").font(.system(size:11)).foregroundStyle(.secondary) }
                    }
                    Spacer(minLength:8)
                    Button { book.retry(folder.id) } label:{ LText("Try again") }.buttonStyle(KumqoButtonStyle(.secondary,compact:true)).disabled(!folder.enabled)
                }
            }
        }
    }
    private func warning(_ text:String)->some View { Label { LText(text).fixedSize(horizontal:false,vertical:true) } icon:{ Image(systemName:"exclamationmark.circle") }.font(.system(size:11)).foregroundStyle(KumqoPalette.accentInk) }
    private func choose() {
        let panel=NSOpenPanel();panel.canChooseFiles=false;panel.canChooseDirectories=true;panel.canCreateDirectories=true;panel.prompt=L10n.text("Choose");panel.message=L10n.text("Choose the folder Kumqo should watch.")
        guard panel.runModal() == .OK,let url=panel.url else { return }
        notice=book.add(url,recipeID:Recipe.builtIns[0].id) ? nil:"That folder is already on the list."
    }
}
