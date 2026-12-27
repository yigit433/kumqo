import AppKit
import SwiftUI

// One shared visual language, with native light/dark appearance and motion preferences.
enum KumqoPalette {
    static func adaptive(_ light:(Double,Double,Double),_ dark:(Double,Double,Double))->NSColor {
        NSColor(name:nil) { appearance in
            let rgb=appearance.bestMatch(from:[.darkAqua,.aqua]) == .darkAqua ? dark:light
            return NSColor(srgbRed:rgb.0,green:rgb.1,blue:rgb.2,alpha:1)
        }
    }
    // Cool paper and blue-black ink. Orange is kept for the wheel, the logo and the current choice.
    static let canvas=Color(nsColor:adaptive((0.957,0.961,0.973),(0.067,0.071,0.094)))
    static let surface=Color(nsColor:adaptive((1,1,1),(0.110,0.118,0.153)))
    static let inset=Color(nsColor:adaptive((0.918,0.925,0.945),(0.047,0.051,0.071)))
    static let slate=Color(nsColor:adaptive((0.165,0.196,0.345),(0.745,0.784,0.945)))
    static let peel=Color(nsColor:adaptive((1,0.914,0.859),(0.243,0.145,0.086)))
    static let selection=Color(nsColor:adaptive((0.878,0.894,0.953),(0.165,0.184,0.282)))
    static let border=Color.primary.opacity(0.10)
    static let accent=KumqoArtwork.accent
    static let ink=KumqoArtwork.ink
    static let accentInk=Color(nsColor:adaptive((0.690,0.224,0),(1,0.647,0.427)))
    static let action=Color(nsColor:adaptive((0.106,0.118,0.180),(0.933,0.941,0.973)))
    static let onAction=Color(nsColor:adaptive((1,1,1),(0.067,0.071,0.094)))
}
extension Font {
    /// Page titles use the wide cut of the system face; everything else stays at its normal width.
    static func kumqoTitle(_ size:CGFloat)->Font { .system(size:size,weight:.semibold).width(.expanded) }
}
extension Color { static let kumqo=Color(nsColor:KumqoPalette.accent) }

enum KumqoMotion {
    static var enabled:Bool { !UserDefaults.standard.bool(forKey:"reduceAnimations") && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
}
enum KumqoAppearance {
    @MainActor static func apply(_ choice:String?=nil) {
        let choice=choice ?? UserDefaults.standard.string(forKey:"appAppearance") ?? "system"
        NSApp.appearance=choice=="light" ? NSAppearance(named:.aqua):choice=="dark" ? NSAppearance(named:.darkAqua):nil
    }
}

struct KumqoMotionModifier<Value:Equatable>:ViewModifier {
    let value:Value
    @Environment(\.accessibilityReduceMotion) private var systemReduced
    @AppStorage("reduceAnimations") private var reduced=false
    func body(content:Content)->some View { content.animation(systemReduced || reduced ? nil:.spring(response:0.32,dampingFraction:0.88),value:value) }
}
struct KumqoEntrance:ViewModifier {
    var delay=0.0
    @State private var visible=false
    @Environment(\.accessibilityReduceMotion) private var systemReduced
    @AppStorage("reduceAnimations") private var reduced=false
    func body(content:Content)->some View {
        content.opacity(visible ? 1:0).offset(y:visible || systemReduced || reduced ? 0:8)
            .onAppear {
                if systemReduced || reduced { visible=true }
                else { withAnimation(.easeOut(duration:0.24).delay(delay)) { visible=true } }
            }
    }
}
extension View {
    func kumqoAnimation<V:Equatable>(value:V)->some View { modifier(KumqoMotionModifier(value:value)) }
    func kumqoEntrance(delay:Double=0)->some View { modifier(KumqoEntrance(delay:delay)) }
    func kumqoCard(radius:CGFloat=10)->some View {
        background(KumqoPalette.surface,in:RoundedRectangle(cornerRadius:radius,style:.continuous))
            .overlay(RoundedRectangle(cornerRadius:radius,style:.continuous).strokeBorder(KumqoPalette.border,lineWidth:1))
    }
}

enum KumqoButtonKind { case primary,secondary,quiet }
struct KumqoButtonStyle:ButtonStyle {
    var kind:KumqoButtonKind = .secondary
    var compact=false
    init(_ kind:KumqoButtonKind = .secondary,compact:Bool=false) { self.kind=kind;self.compact=compact }
    func makeBody(configuration:Configuration)->some View { KumqoButtonBody(configuration:configuration,kind:kind,compact:compact) }
}
private struct KumqoButtonBody:View {
    let configuration:ButtonStyleConfiguration
    let kind:KumqoButtonKind
    let compact:Bool
    @State private var hovered=false
    @Environment(\.isEnabled) private var enabled
    @Environment(\.isFocused) private var focused
    @Environment(\.accessibilityReduceMotion) private var systemReduced
    @AppStorage("reduceAnimations") private var reduced=false
    private var primary:Bool { kind == .primary }
    var body:some View {
        configuration.label.font(.system(size:compact ? 11:13,weight:.semibold))
            .multilineTextAlignment(.center)
            .fixedSize(horizontal:false,vertical:true)
            .frame(minHeight:compact ? 14:18,alignment:.center)
            .padding(.horizontal,compact ? 10:15).padding(.vertical,compact ? 6:9)
            .foregroundStyle(primary ? KumqoPalette.onAction:Color.primary)
            .background {
                RoundedRectangle(cornerRadius:compact ? 10:13,style:.continuous)
                    .fill(primary ? KumqoPalette.action:kind == .quiet ? Color.clear:KumqoPalette.surface)
                    .overlay(RoundedRectangle(cornerRadius:compact ? 10:13,style:.continuous).strokeBorder(primary ? Color.clear:KumqoPalette.border,lineWidth:kind == .quiet ? 0:1))
            }
            .overlay(RoundedRectangle(cornerRadius:compact ? 10:13).fill(primary ? KumqoPalette.onAction.opacity(hovered ? 0.12:0):Color.primary.opacity(hovered ? 0.05:0)))
            .overlay(RoundedRectangle(cornerRadius:compact ? 10:13).strokeBorder(focused ? KumqoPalette.accentInk:Color.clear,lineWidth:2).padding(-3))
            .scaleEffect(systemReduced || reduced ? 1:configuration.isPressed ? 0.98:1)
            .opacity(enabled ? 1:0.4).contentShape(RoundedRectangle(cornerRadius:7))
            .onHover { hovered=$0 }
            .animation(systemReduced || reduced ? nil:.easeOut(duration:0.14),value:configuration.isPressed)
            .animation(systemReduced || reduced ? nil:.easeOut(duration:0.16),value:hovered)
    }
}
struct KumqoGroupBoxStyle:GroupBoxStyle {
    func makeBody(configuration:Configuration)->some View {
        VStack(alignment:.leading,spacing:16) {
            configuration.label.font(.system(size:13,weight:.semibold)).foregroundStyle(KumqoPalette.slate)
            configuration.content
        }.padding(20).frame(maxWidth:.infinity,alignment:.leading).kumqoCard()
    }
}

/// Label on the left, switch on the right edge, so settings rows line up.
struct KumqoToggleStyle:ToggleStyle {
    func makeBody(configuration:Configuration)->some View {
        HStack { configuration.label.accessibilityHidden(true);Spacer(minLength:12);Toggle(configuration).toggleStyle(.switch).labelsHidden() }
    }
}

struct KumqoMark:View {
    var size:CGFloat=44
    var body:some View {
        Image(nsImage:KumqoArtwork.mark(size:size*2)).resizable().interpolation(.high).frame(width:size,height:size).accessibilityHidden(true)
    }
}

struct KumqoPill:View {
    let title:String
    var symbol:String?=nil
    var color:Color=KumqoPalette.slate
    var body:some View {
        HStack(spacing:5) { if let symbol { Image(systemName:symbol) };LText(title) }
            .font(.system(size:10,weight:.semibold)).foregroundStyle(color == .kumqo ? KumqoPalette.accentInk:color)
            .padding(.horizontal,9).padding(.vertical,5).background(color.opacity(0.10),in:RoundedRectangle(cornerRadius:4))
    }
}
struct KumqoPageHeading:View {
    let title:String
    let subtitle:String
    var body:some View {
        VStack(alignment:.leading,spacing:8) {
            LText(title).font(.kumqoTitle(22))
            LText(subtitle).font(.system(size:12)).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
        }
    }
}
struct KumqoCheck:View {
    @State private var arrived=false
    var body:some View {
        Image(systemName:"checkmark").font(.system(size:14,weight:.bold)).foregroundStyle(KumqoPalette.slate)
            .frame(width:34,height:34).background(KumqoPalette.selection,in:RoundedRectangle(cornerRadius:8))
            .scaleEffect(arrived ? 1:0.75).opacity(arrived ? 1:0)
            .kumqoAnimation(value:arrived).onAppear{arrived=true}.accessibilityHidden(true)
    }
}
