import AppKit
import SwiftUI
import KumqoCore

/// The wheel as the centre of Home. With files it runs what you pick; without, it shows the four wheels.
struct HomeWheel:NSViewRepresentable {
    @ObservedObject var state:AppState
    @ObservedObject var book:RecipeBook
    @Binding var mode:WheelMode
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage("appLanguage") private var language="en"

    func makeNSView(context:Context)->HomeWheelView { HomeWheelView(frame:NSRect(x:0,y:0,width:320,height:320)) }
    func updateNSView(_ view:HomeWheelView,context:Context) {
        let inputs=state.inputs
        view.mode=mode;view.inputs=inputs
        view.items=inputs.isEmpty ? WheelMode.allCases.map{WheelItem(title:$0.title,symbol:$0.symbol)}:
            WheelItem.fileItems(mode:mode,inputs:inputs,hidden:WheelVisibility.hidden(mode),recipes:mode == .recipes ? book.recipes(for:inputs):[])
        view.centerTitle=inputs.isEmpty ? "Drop files here":mode.title
        if let selected=view.selected,!view.items.indices.contains(selected) { view.selected=nil }
        view.locked=state.working;view.alphaValue=state.working ? 0.45:1
        view.onDragInputs={ urls in if !state.working { state.inputs=urls } }
        view.onSelect={ item in
            guard !state.working else { return }
            if state.inputs.isEmpty {
                if let next=WheelMode.allCases.first(where:{$0.title==item.title}) { mode=next }
                state.onChooseFiles?()
            } else if let recipe=item.recipe { state.run(recipe) }
            else if let action=item.action { state.perform(action) }
            else if let operation=item.operation { state.select(operation) }
        }
        view.needsDisplay=true;view.updateAccessibility()
    }
}

final class HomeWheelView:WheelView {
    var locked=false
    private var before:[URL]?
    override var ticks:Bool { false }
    override init(frame:NSRect) {
        super.init(frame:frame)
        // Links and other drops belong to the page behind the wheel.
        unregisterDraggedTypes();registerForDraggedTypes([.fileURL])
    }
    required init?(coder:NSCoder) { fatalError() }
    override func layout() { super.layout();updateAccessibility() }
    override func scrollWheel(with event:NSEvent) { nextResponder?.scrollWheel(with:event) }
    override func draggingEntered(_ sender:NSDraggingInfo)->NSDragOperation {
        guard !locked else { return [] }
        before=inputs;_=super.draggingEntered(sender);return .copy
    }
    override func draggingUpdated(_ sender:NSDraggingInfo)->NSDragOperation {
        guard !locked else { return [] }
        _=super.draggingUpdated(sender);return .copy
    }
    /// Hovering previews the petals for the dragged files; leaving without a drop puts the selection back.
    override func draggingExited(_ sender:NSDraggingInfo?) {
        super.draggingExited(sender)
        if let before { onDragInputs?(before) };before=nil
    }
    override func prepareForDragOperation(_ sender:NSDraggingInfo)->Bool { !locked }
    override func performDragOperation(_ sender:NSDraggingInfo)->Bool {
        before=nil
        // A drop in the middle keeps the files selected; a drop on a petal runs it.
        if selected != nil { return super.performDragOperation(sender) }
        return !inputs.isEmpty
    }
}

extension WheelMode {
    var title:String { switch self { case .convert:return "Convert";case .tools:return "Tools";case .actions:return "Actions";case .recipes:return "Recipes" } }
    var symbol:String { switch self { case .convert:return "arrow.triangle.2.circlepath";case .tools:return "slider.horizontal.3";case .actions:return "paperplane";case .recipes:return "wand.and.stars" } }
}

/// Picks which wheel Home shows. Each wheel's drag key sits next to its name.
struct WheelModePicker:View {
    @Binding var mode:WheelMode
    let keys:[WheelMode:String]
    var body:some View {
        HStack(spacing:2) {
            ForEach(WheelMode.allCases,id:\.self) { item in
                Button { mode=item } label:{
                    HStack(spacing:4) {
                        Text(verbatim:ModifierChord.legacy(keys[item] ?? "")?.symbols ?? keys[item] ?? "").fixedSize().foregroundStyle(mode==item ? KumqoPalette.accentInk:Color.secondary)
                        LText(item.title).lineLimit(1).fixedSize()
                    }.font(.system(size:11,weight:mode==item ? .semibold:.medium))
                        .padding(.horizontal,7).padding(.vertical,6)
                        .background(mode==item ? KumqoPalette.surface:Color.clear,in:RoundedRectangle(cornerRadius:6))
                        .contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityAddTraits(mode==item ? .isSelected:[])
            }
        }.padding(3).background(KumqoPalette.inset,in:RoundedRectangle(cornerRadius:9))
    }
}
