import AppKit

@main struct MakeKumqoIcon {
    static func main() throws {
        let output=URL(fileURLWithPath:CommandLine.arguments[1]);try FileManager.default.createDirectory(at:output,withIntermediateDirectories:true)
        func bitmap(_ width:Int,_ height:Int,_ draw:(NSRect)->Void)->NSBitmapImageRep {
            let rep=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:width,pixelsHigh:height,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
            NSGraphicsContext.saveGraphicsState();NSGraphicsContext.current=NSGraphicsContext(bitmapImageRep:rep);draw(NSRect(x:0,y:0,width:width,height:height));NSGraphicsContext.restoreGraphicsState();return rep
        }
        let mark=bitmap(256,256) { rect in KumqoArtwork.draw(in:rect) };try mark.representation(using:.png,properties:[:])!.write(to:output.appendingPathComponent("KumqoMark.png"))
        let icon=bitmap(1024,1024) { _ in
            let background=NSBezierPath(roundedRect:NSRect(x:48,y:48,width:928,height:928),xRadius:205,yRadius:205)
            KumqoArtwork.accent.setFill();background.fill()
            KumqoArtwork.draw(in:NSRect(x:178,y:178,width:688,height:688),style:.onAccent)
        }
        let png=icon.representation(using:.png,properties:[:])!;try png.write(to:output.appendingPathComponent("KumqoIcon.png"))
        let iconset=output.appendingPathComponent("KumqoIcon.iconset");try FileManager.default.createDirectory(at:iconset,withIntermediateDirectories:true)
        let image=NSImage(data:png)!
        for size in [16,32,128,256,512] { for factor in [1,2] {
            let pixels=size*factor;let rep=bitmap(pixels,pixels) { rect in NSGraphicsContext.current?.imageInterpolation = .high;image.draw(in:rect) }
            try rep.representation(using:.png,properties:[:])!.write(to:iconset.appendingPathComponent("icon_\(size)x\(size)\(factor==2 ? "@2x":"").png"))
        } }
        let banner=bitmap(1280,640) { rect in
            NSColor(srgbRed:0.957,green:0.961,blue:0.973,alpha:1).setFill();rect.fill()
            KumqoArtwork.draw(in:NSRect(x:110,y:150,width:340,height:340))
            let font=NSFont.systemFont(ofSize:104,weight:.semibold,width:.expanded)
            ("Kumqo" as NSString).draw(at:NSPoint(x:515,y:315),withAttributes:[.font:font,.foregroundColor:KumqoArtwork.ink])
            ("Drop a file. Pick what happens." as NSString).draw(at:NSPoint(x:523,y:265),withAttributes:[.font:NSFont.systemFont(ofSize:32,weight:.medium),.foregroundColor:NSColor(srgbRed:0.25,green:0.28,blue:0.40,alpha:1)])
            ("Convert. Edit. Organize. Download." as NSString).draw(at:NSPoint(x:523,y:208),withAttributes:[.font:NSFont.systemFont(ofSize:23),.foregroundColor:NSColor(srgbRed:0.42,green:0.45,blue:0.55,alpha:1)])
        }
        try banner.representation(using:.png,properties:[:])!.write(to:output.appendingPathComponent("KumqoSocial.png"))
        print(output.path)
    }
}
