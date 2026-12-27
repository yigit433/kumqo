import SwiftUI
import KumqoCore

/// Built-in names are translated; the user's own names are shown as typed.
struct RecipeName:View {
    let recipe:Recipe
    init(_ recipe:Recipe) { self.recipe=recipe }
    var body:some View { if recipe.isBuiltIn { LText(recipe.name) } else { Text(verbatim:recipe.name) } }
}

/// What the editor offers for each kind of step.
private enum RecipeStepKind:String,CaseIterable,Identifiable {
    case crop="Crop to shape",resize="Limit dimensions",convert="Convert format",limitSize="Limit file size",removeMetadata="Remove metadata"
    var id:String { rawValue }
    init(_ step:RecipeStep) { switch step { case .crop:self = .crop;case .resize:self = .resize;case .convert:self = .convert;case .limitSize:self = .limitSize;case .removeMetadata:self = .removeMetadata } }
    var symbol:String { switch self { case .crop:return "crop";case .resize:return "arrow.down.right.and.arrow.up.left";case .convert:return "arrow.triangle.2.circlepath";case .limitSize:return "gauge.with.dots.needle.33percent";case .removeMetadata:return "tag.slash" } }
    var initial:RecipeStep { switch self { case .crop:return .crop(width:1,height:1);case .resize:return .resize(maxEdge:1920);case .convert:return .convert(format:"jpg");case .limitSize:return .limitSize(bytes:1_000_000);case .removeMetadata:return .removeMetadata } }
    static let shapes:[RecipeStep]=[(1,1),(4,5),(3,4),(4,3),(3,2),(16,9),(9,16)].map{.crop(width:$0.0,height:$0.1)}
    static let edges=[640,1080,1280,1920,2560,3840]
    static let sizes:[Int64]=[200_000,500_000,1_000_000,2_000_000,5_000_000,10_000_000,25_000_000]
    static let formats=["jpg","png","webp","heic","avif","tiff","pdf","mp4","mov","webm","gif","mp3","m4a","wav","flac"]
}

/// Settings › Recipes: the built-in recipes to look at or copy, and the user's own to edit.
struct RecipeSettingsView:View {
    @ObservedObject var book:RecipeBook
    @State private var selected=Recipe.builtIns[0].id
    @State private var deleting=false
    private var recipe:Recipe { book.all.first{$0.id==selected} ?? Recipe.builtIns[0] }
    var body:some View {
        HStack(spacing:0) {
            VStack(alignment:.leading,spacing:4) {
                ScrollView { VStack(alignment:.leading,spacing:4) {
                    section("Built in",Recipe.builtIns)
                    if !book.custom.isEmpty { section("Yours",book.custom).padding(.top,10) }
                } }
                Button { add(Recipe(name:L10n.text("New recipe"),steps:[])) } label:{ Label { LText("New recipe") } icon:{ Image(systemName:"plus") } }
                    .buttonStyle(KumqoButtonStyle(.secondary,compact:true))
            }.padding(12).frame(width:184).frame(maxHeight:.infinity,alignment:.top).background(KumqoPalette.surface)
            Divider()
            ScrollView { RecipeEditor(recipe:recipe,formats:book.supportedFormats(recipe),onChange:book.update,onDuplicate:duplicate,onDelete:{ deleting=true }).padding(22) }
                .id(selected).frame(maxWidth:.infinity,maxHeight:.infinity)
        }.confirmationDialog("Delete this recipe?",isPresented:$deleting) {
            Button("Delete recipe",role:.destructive) { let id=recipe.id;selected=Recipe.builtIns[0].id;book.remove(id) }
            Button("Cancel",role:.cancel) {}
        } message:{ Text("Files you made with it stay where they are.") }
    }
    @ViewBuilder private func section(_ title:String,_ recipes:[Recipe])->some View {
        VStack(alignment:.leading,spacing:4) {
            LText(title.uppercased()).font(.system(size:9,weight:.bold,design:.rounded)).tracking(1).foregroundStyle(.secondary).padding(.leading,8)
            ForEach(recipes) { item in
                Button { selected=item.id } label:{
                    HStack(spacing:8) { Image(systemName:item.symbol).frame(width:16);RecipeName(item).lineLimit(1);Spacer(minLength:0) }
                        .font(.system(size:12,weight:selected==item.id ? .semibold:.medium,design:.rounded))
                        .foregroundStyle(selected==item.id ? KumqoPalette.forest:Color.secondary)
                        .padding(.horizontal,8).padding(.vertical,8)
                        .background(selected==item.id ? KumqoPalette.sage:Color.clear,in:RoundedRectangle(cornerRadius:10)).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityAddTraits(selected==item.id ? .isSelected:[])
            }
        }
    }
    private func add(_ recipe:Recipe) { book.add(recipe);selected=recipe.id }
    private func duplicate() {
        // A copy of a built-in recipe becomes the user's own, so it takes the name they see.
        add(Recipe(name:"\(recipe.displayName) 2",symbol:recipe.symbol,steps:recipe.steps))
    }
}

private struct RecipeEditor:View {
    let recipe:Recipe
    let formats:[String]
    let onChange:(Recipe)->Void
    let onDuplicate:()->Void
    let onDelete:()->Void
    private var locked:Bool { recipe.isBuiltIn }
    var body:some View {
        VStack(alignment:.leading,spacing:18) {
            KumqoPageHeading(eyebrow:"Recipes",title:"Many steps, one drop.",subtitle:"A recipe runs its steps in order and saves one finished file beside the original.")
            if locked { LText("Built-in recipes stay as they are. Duplicate one to make it yours.").font(.caption).foregroundStyle(.secondary) }
            else { TextField("Recipe name",text:Binding(get:{recipe.name},set:{ value in change{$0.name=value} })).textFieldStyle(.roundedBorder) }
            VStack(alignment:.leading,spacing:8) {
                ForEach(Array(recipe.steps.enumerated()),id:\.offset) { index,step in row(index,step) }
                if recipe.steps.isEmpty { LText("Add the first step.").font(.callout).foregroundStyle(.secondary).padding(.vertical,8) }
            }
            if !locked {
                Menu { ForEach(RecipeStepKind.allCases) { kind in Button { change{$0.steps.append(kind.initial)} } label:{ Label { LText(kind.rawValue) } icon:{ Image(systemName:kind.symbol) } } } }
                    label:{ LText("Add step") }.fixedSize()
            }
            compatibility
            HStack {
                Button(action:onDuplicate) { LText("Duplicate") }.buttonStyle(KumqoButtonStyle(.secondary,compact:true))
                if !locked { Button(action:onDelete) { LText("Delete recipe") }.buttonStyle(KumqoButtonStyle(.quiet,compact:true)) }
            }
        }.frame(maxWidth:.infinity,alignment:.leading)
    }
    @ViewBuilder private var compatibility:some View {
        if !recipe.steps.isEmpty {
            if formats.isEmpty { Label { LText("These steps don’t fit together. Change their order or remove one.") } icon:{ Image(systemName:"exclamationmark.circle") }.font(.caption).foregroundStyle(.orange) }
            else { VStack(alignment:.leading,spacing:4) { LText("Works with").font(.caption.weight(.semibold));Text(verbatim:formats.map{$0.uppercased()}.joined(separator:" · ")).font(.caption).foregroundStyle(.secondary) } }
        }
    }
    private func row(_ index:Int,_ step:RecipeStep)->some View {
        let kind=RecipeStepKind(step)
        return HStack(spacing:7) {
            Text(verbatim:"\(index+1)").font(.system(size:11,weight:.bold,design:.rounded)).foregroundStyle(KumqoPalette.goldInk).frame(width:14)
            Image(systemName:kind.symbol).foregroundStyle(KumqoPalette.forest).frame(width:20)
            LText(kind.rawValue).font(.system(size:12,weight:.semibold,design:.rounded)).lineLimit(2).fixedSize(horizontal:false,vertical:true)
            Spacer(minLength:4)
            value(index,step).disabled(locked)
            if !locked {
                control("chevron.up","Move step up",disabled:index==0) { change{$0.steps.swapAt(index,index-1)} }
                control("chevron.down","Move step down",disabled:index==recipe.steps.count-1) { change{$0.steps.swapAt(index,index+1)} }
                control("xmark","Remove step",disabled:false) { change{$0.steps.remove(at:index)} }
            }
        }.padding(12).kumqoCard(radius:14)
    }
    private func control(_ symbol:String,_ label:String,disabled:Bool,_ action:@escaping ()->Void)->some View {
        Button(action:action) { Image(systemName:symbol).font(.system(size:10,weight:.semibold)).frame(width:16,height:20).contentShape(Rectangle()) }
            .buttonStyle(.plain).disabled(disabled).opacity(disabled ? 0.3:1).accessibilityLabel(L10n.text(label)).help(L10n.text(label))
    }
    @ViewBuilder private func value(_ index:Int,_ step:RecipeStep)->some View {
        switch step {
        case .crop: picker(index,step,RecipeStepKind.shapes)
        case .resize: picker(index,step,RecipeStepKind.edges.map{.resize(maxEdge:$0)})
        case .convert: picker(index,step,RecipeStepKind.formats.map{.convert(format:$0)})
        case .limitSize: picker(index,step,RecipeStepKind.sizes.map{.limitSize(bytes:$0)})
        case .removeMetadata: EmptyView()
        }
    }
    private func picker(_ index:Int,_ step:RecipeStep,_ choices:[RecipeStep])->some View {
        // A stored value outside the list stays selectable instead of showing an empty menu.
        let options=choices.contains(step) ? choices:[step]+choices
        return Picker("",selection:Binding(get:{step},set:{ value in change{$0.steps[index]=value} })) { ForEach(options,id:\.self) { Text(verbatim:Self.title($0)).tag($0) } }
            .labelsHidden().fixedSize().accessibilityLabel(L10n.text(RecipeStepKind(step).rawValue))
    }
    private static func title(_ step:RecipeStep)->String {
        switch step {
        case .crop(let width,let height): return "\(width):\(height)"
        case .resize(let edge): return "\(edge) px"
        case .convert(let format): return format.uppercased()
        case .limitSize(let bytes): return bytes>=1_000_000 ? "\(bytes/1_000_000) MB":"\(bytes/1000) KB"
        case .removeMetadata: return ""
        }
    }
    private func change(_ edit:(inout Recipe)->Void) { guard !locked else { return };var copy=recipe;edit(&copy);onChange(copy) }
}
