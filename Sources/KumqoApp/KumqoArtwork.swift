import AppKit
import Combine

/// Shared vector artwork: the app, menu bar, installer icon and brand exports all draw the same
/// cut kumquat. Its five segments are the petals of the wheel, and one of them is being picked.
enum KumqoArtwork {
    enum Style { case color,onAccent,monochrome }
    static let accent=NSColor(srgbRed:0.98,green:0.41,blue:0.06,alpha:1)
    static let ink=NSColor(srgbRed:0.106,green:0.118,blue:0.180,alpha:1)
    static let segments=5
    /// Unit square, y up. The first segment points to the upper right and sits outside the ring.
    static func segment(_ index:Int)->CGPath {
        let step=2*CGFloat.pi/CGFloat(segments),middle=CGFloat.pi*0.25-CGFloat(index)*step,half=step/2-0.10
        let shift:CGFloat=index==0 ? 0.185:0.075,radius:CGFloat=0.235
        let apex=CGPoint(x:0.47+cos(middle)*shift,y:0.47+sin(middle)*shift)
        let p=CGMutablePath();p.move(to:apex);p.addArc(center:apex,radius:radius,startAngle:middle-half,endAngle:middle+half,clockwise:false);p.closeSubpath();return p
    }
    /// The peel, open where the picked segment leaves.
    static func peel()->CGPath {
        let p=CGMutablePath();p.addArc(center:CGPoint(x:0.47,y:0.47),radius:0.405,startAngle:.pi*0.25+0.72,endAngle:.pi*0.25-0.72+2*CGFloat.pi,clockwise:false);return p
    }
    static func draw(in rect:NSRect,style:Style = .color) {
        guard let c=NSGraphicsContext.current?.cgContext else { return }
        c.saveGState();defer{c.restoreGState()}
        c.translateBy(x:rect.minX,y:rect.minY);c.scaleBy(x:rect.width,y:rect.height);c.setLineCap(.round);c.setLineJoin(.round)
        let main:NSColor,picked:NSColor
        switch style {
        case .color:main=accent;picked=accent
        case .onAccent:main = .white;picked=ink
        case .monochrome:main = .black;picked = .black
        }
        c.setStrokeColor(main.cgColor);c.setLineWidth(0.075);c.addPath(peel());c.strokePath()
        for index in 0..<segments {
            let color=(index==0 ? picked:main).cgColor
            c.setFillColor(color);c.setStrokeColor(color);c.setLineWidth(0.045);c.addPath(segment(index));c.drawPath(using:.fillStroke)
        }
    }
    static func mark(size:CGFloat)->NSImage {
        NSImage(size:NSSize(width:size,height:size),flipped:false) { rect in draw(in:rect);return true }
    }
    /// The menu bar mark is a template image that follows the menu bar's colour; when an update is waiting
    /// it is drawn in system blue instead, so the update stands out without opening the menu.
    static func menuIcon(updateAvailable:Bool=false)->NSImage {
        let image=NSImage(size:NSSize(width:20,height:20),flipped:false) { rect in
            draw(in:rect.insetBy(dx:1,dy:1),style:.monochrome)
            if updateAvailable { NSColor.systemBlue.setFill();rect.fill(using:.sourceAtop) }
            return true
        }
        image.isTemplate = !updateAvailable;image.accessibilityDescription=updateAvailable ? L10n.text("Kumqo update available"):"Kumqo";return image
    }
    /// VoiceOver reads the description baked into the image, so redraw the icon in the new language.
    static func keepMenuIconTranslated(_ button:NSButton?,updateAvailable:@escaping ()->Bool)->AnyCancellable {
        NotificationCenter.default.publisher(for:.kumqoLanguageChanged).sink { [weak button] _ in button?.image=menuIcon(updateAvailable:updateAvailable()) }
    }
}
