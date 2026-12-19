// Draws the bundled wallpaper and app icon entirely offline. Coordinates run top to bottom.
import AppKit
import Foundation
import CoreGraphics

let rgb = CGColorSpace(name: CGColorSpace.sRGB)!
func color(_ value: Int, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(colorSpace: rgb, components: [CGFloat(value >> 16 & 255) / 255,
        CGFloat(value >> 8 & 255) / 255, CGFloat(value & 255) / 255, alpha])!
}
func bitmap(_ w: Int, _ h: Int) -> CGContext {
    let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w*4,
                    space: rgb, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.translateBy(x: 0, y: CGFloat(h))
    c.scaleBy(x: 1, y: -1)
    return c
}
func save(_ image: CGImage, _ path: String) throws {
    let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!
    try png.write(to: URL(fileURLWithPath: path))
}
func gradient(_ c: CGContext, _ list: [CGColor], _ a: CGPoint, _ b: CGPoint, _ stops: [CGFloat]? = nil) {
    let g = CGGradient(colorsSpace: rgb, colors: list as CFArray, locations: stops)!
    c.drawLinearGradient(g, start: a, end: b, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
}
func light(_ c: CGContext, _ tint: Int, _ strength: CGFloat, _ p: CGPoint, _ radius: CGFloat, aspect: CGFloat = 1) {
    let g = CGGradient(colorsSpace: rgb, colors: [color(tint, strength), color(tint, strength*0.38),
        color(tint, 0)] as CFArray, locations: [0, 0.45, 1])!
    c.saveGState()
    c.translateBy(x: p.x, y: p.y)
    c.scaleBy(x: 1, y: aspect)
    c.drawRadialGradient(g, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: radius, options: [])
    c.restoreGState()
}
func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
var state: UInt64 = 314159
func rnd() -> CGFloat {
    state = state &* 6364136223846793005 &+ 1
    return CGFloat(state >> 32) / 4294967296
}
func noise(_ x: CGFloat, _ s: CGFloat) -> CGFloat {
    var k = floor(x / s)
    let t = x/s - k
    k += 37.9*s
    func hash(_ v: CGFloat) -> CGFloat {
        let n = sin(v*12.9898) * 43758.5453
        return n - floor(n) - 0.5
    }
    return (1-t)*hash(k) + t*hash(k+1)
}
func fir(_ c: CGContext, _ x: CGFloat, _ y: CGFloat, _ h: CGFloat, _ w: CGFloat) {
    c.move(to: point(x,y-h))
    for sign: CGFloat in [1, -1] {
        for i in 1...14 {
            let v = CGFloat(sign > 0 ? i : 15-i)/14
            let width = w*sign*(0.25+v*0.75)*(0.3+rnd()*0.7)
            c.addLine(to: point(x+width*0.29,y-h*(1.05-v)))
            c.addLine(to: point(x+width,y-h*(1-v)))
        }
        c.addLine(to: point(x, y))
    }
    c.closePath()
}
func landscape() -> CGImage {
    let w: CGFloat = 1800
    let h: CGFloat = 1200
    let c = bitmap(Int(w), Int(h))
    let sun = point(1018, 486)
    gradient(c, [0x383397,0x7653d2,0xc482dc,0xfa90ab,0xffb47e,0xffdd9f,0xff9977].map{color($0)},
        point(900,0), point(800,780), [0,0.24,0.43,0.57,0.69,0.84,1])
    light(c,0xff9683,0.85,point(1210,456),780,aspect: 0.56)
    light(c,0xffcc7d,0.92,sun,545,aspect: 0.67)
    light(c,0x5644d2,0.5,point(12,258),685)
    for _ in 0..<270 {
        let x = rnd()*w, y = rnd()*430
        let sz = 0.7 + pow(rnd(),4)*3
        c.setFillColor(color(0xfff4fc, rnd()*0.7*(1-y/430)))
        c.fillEllipse(in:CGRect(x:x,y:y,width:sz,height:sz))
    }
    // Fine streaks of illuminated cloud.
    for _ in 0..<55 {
        let x = rnd()*w, y = 272 + rnd()*280
        let span = 36+rnd()*390
        c.saveGState()
        c.translateBy(x:x,y:y)
        c.rotate(by:-0.035)
        light(c,0xffcab4,0.06+rnd()*0.21,.zero,span,aspect:0.01+rnd()*0.016)
        c.restoreGState()
    }
    light(c,0xffefa1,0.94,sun,205)
    c.setFillColor(color(0xfffbd1))
    c.fillEllipse(in:CGRect(x:sun.x-73,y:sun.y-73,width:146,height:146))
    let shore: CGFloat = 798
    func ridge(_ points: [(CGFloat,CGFloat)], _ top: Int, _ bottom: Int, _ scale: CGFloat,
               _ trees: CGFloat = 0, cutoff: CGFloat = 800, glow: CGFloat = 0) {
        var index = 1
        var profile = [CGFloat]()
        let seed = rnd()*1600
        c.saveGState()
        c.clip(to: CGRect(x:0,y:0,width:w,height:cutoff))
        c.move(to:point(0,h+40))
        for x in 0...Int(w) {
            let xx = CGFloat(x)
            if index+1 < points.count && points[index].0 < xx { index += 1 }
            let (x0,y0) = points[index-1]
            let (x1,y1) = points[index]
            var yy = y0+(xx-x0)/(x1-x0)*(y1-y0)
            for f: CGFloat in [97,49,25,12,6,3,1.5] {
                yy += scale*pow(f,0.78)*noise(xx+seed+f*seed,f)
            }
            c.addLine(to:point(xx,yy))
            profile.append(yy)
        }
        c.addLine(to:point(w,h+40))
        c.closePath()
        if trees > 0 {
            var i = 0
            while i < Int(w) {
                let ht = trees*(0.15+rnd()*0.84)*(0.7+noise(CGFloat(i),51))
                fir(c, CGFloat(i), profile[i]+3, ht, ht*(0.12+0.12*rnd()))
                i += max(1,Int(ht*0.08))
            }
        }
        c.clip()
        let high = points.map{$0.1}.min()!
        gradient(c,[color(top),color(bottom)],point(0,high-25),point(0,cutoff))
        if glow > 0 { light(c,0xffb275,glow,point(1010,585),610,aspect:0.67) }
        c.restoreGState()
    }
    ridge([(0,414),(353,489),(580,440),(646,478),(815,538),(905,518),(985,548),(1078,505),(1170,528),(1364,428),(1580,451),(1800,359)],0xcc668e,0xffb487,0.83,glow:0.57)
    ridge([(0,396),(290,465),(393,446),(757,586),(948,632),(1163,584),(1251,547),(1406,528),(1618,374),(1742,416),(1800,367)],0x8b4f9c,0xff9e96,1.18,glow:0.38)
    ridge([(0,219),(226,351),(311,390),(416,488),(619,531),(830,659),(1050,711),(1250,680),(1400,592),(1682,515),(1800,472)],0x6441ac,0xf68f9f,1.07,glow:0.2)
    ridge([(0,391),(261,513),(441,547),(651,667),(867,709),(1060,754),(1202,717),(1266,658),(1475,561),(1670,405),(1800,391)],0x633497,0xea82aa,1.03,5)
    ridge([(0,362),(98,447),(198,522),(313,547),(440,608),(500,681),(699,720),(810,768),(992,800),(1200,860),(1800,997)],0x423085,0xa85ebe,0.93,11)
    ridge([(0,940),(732,915),(1070,784),(1320,726),(1440,679),(1684,518),(1800,501)],0x402571,0xa659a9,1.15,10)
    // Reflected ridges, sun trail and small ripples across the lake.
    let sky = c.makeImage()!
    c.saveGState()
    c.clip(to:CGRect(x:0,y:shore,width:w,height:h-shore))
    c.draw(sky, in:CGRect(x:0,y:shore*2-h,width:w,height:h))
    gradient(c,[color(0xffb398,0.43),color(0xd674c0,0.31),color(0x5239ae,0.80)],
             point(0,shore),point(0,1148))
    light(c,0xffca8b,0.83,point(995,859),183,aspect:2.2)
    for _ in 0..<5000 {
        let y = rnd(), x = rnd()*w
        c.setFillColor(color(rnd() > 0.5 ? 0xffcbc0 : 0x542c9a,rnd()*0.24))
        c.fill(CGRect(x:x,y:shore+y*420,width:4+rnd()*90,height:0.5+rnd()*2.1))
    }
    for _ in 0..<340 {
        let y = rnd()
        c.setFillColor(color(0xffefad,rnd()*0.80*(1-y)))
        c.fill(CGRect(x:sun.x+(rnd()+rnd()-1)*(80+y*141)-20,y:shore+y*320,
                      width:5+rnd()*43,height:rnd()*3.4))
    }
    c.restoreGState()
    ridge([(0,448),(128,554),(286,661),(405,730),(645,807),(899,842),(956,945),(1800,1210)],0x352270,0x653a98,0.62,24,cutoff:842)
    ridge([(0,1210),(980,970),(1105,870),(1305,818),(1427,746),(1529,719),(1800,541)],0x2b1c69,0x572c8d,0.58,27,cutoff:887)
    ridge([(0,635),(161,713),(287,766),(493,861),(747,949),(868,1066),(1800,1600)],0x21165c,0x492881,0.64,63,cutoff:955)
    ridge([(0,1460),(642,1400),(968,1066),(1164,980),(1316,931),(1493,831),(1640,804),(1800,707)],0x1e1457,0x402278,0.83,64,cutoff:1030)
    ridge([(0,755),(174,862),(392,951),(503,1044),(712,1102),(1072,1219),(1800,1720)],0x201256,0x160f46,0.88,113,cutoff:1200)
    ridge([(0,1550),(965,1375),(1078,1180),(1349,1083),(1524,1041),(1638,946),(1800,802)],0x261559,0x100c38,0.95,124,cutoff:1200)
    for i in 0..<56 {
        let t = pow(rnd(),1.5)
        let ht = (0.3+rnd()*0.7)*(390-280*t)
        let x = i%2 == 0 ? t*555 : w-t*445
        let y = (i%2 == 0 ? 875.0 : 945.0) + t*348 + rnd()*95
        c.setFillColor(color(0x120e40))
        fir(c,x,y,ht,ht*0.17)
        c.fillPath()
    }
    // A little dither prevents gradients banding at thumbnail sizes.
    let pixels = c.data!.assumingMemoryBound(to: UInt8.self)
    for i in stride(from: 0, to: Int(w*h)*4, by: 4) {
        let v = Int((rnd()+rnd()-1)*9)
        for j in i...i+2 { pixels[j] = UInt8(clamping: Int(pixels[j])+v) }
    }
    return c.makeImage()!
}

let root = CommandLine.arguments[1]
let wallpaper = landscape()
try save(wallpaper,root+"/Alpine.png")

func rounded(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> CGPath {
    CGPath(roundedRect: CGRect(x:x, y:y, width:w, height:h), cornerWidth:r, cornerHeight:r, transform:nil)
}

func icon(_ n: Int) -> CGImage {
    let c = bitmap(n,n)
    let unit = CGFloat(n)/1024
    c.scaleBy(x:unit,y:unit)
    let outline = CGMutablePath()
    for i in 0..<1024 {
        let angle = CGFloat(i)*2*CGFloat.pi/1024
        func axis(_ v: CGFloat) -> CGFloat { 512 + (v > 0 ? 1 : -1)*412*pow(abs(v),0.426) }
        let p = point(axis(cos(angle)),axis(sin(angle)))
        if i == 0 { outline.move(to:p) } else { outline.addLine(to:p) }
    }
    outline.closeSubpath()
    c.saveGState()
    c.setShadow(offset: CGSize(width:0,height:-11*unit),blur:23*unit,color:color(0x2b1e4d,0.32))
    c.addPath(outline)
    c.setFillColor(color(0x695fd7))
    c.fillPath()
    c.restoreGState()
    c.saveGState()
    c.addPath(outline)
    c.clip()
    gradient(c,[color(0xa9caff),color(0x7763ee),color(0x3726a5)],point(360,90),point(640,948))
    light(c,0xffafe2,0.73,point(807,188),700)
    light(c,0x88ddff,0.68,point(162,249),440)
    c.addPath(outline)
    c.setStrokeColor(color(0xffffff,0.43))
    c.setLineWidth(13)
    c.strokePath()
    c.restoreGState()
    c.saveGState()
    let base = CGMutablePath()
    base.addRoundedRect(in:CGRect(x:433,y:628,width:158,height:130),cornerWidth:12,cornerHeight:12)
    base.addRoundedRect(in:CGRect(x:347,y:728,width:330,height:48),cornerWidth:24,cornerHeight:24)
    c.setShadow(offset:CGSize(width:0,height:-18*unit),blur:23*unit,color:color(0x160c60,0.46))
    c.addPath(base)
    c.setFillColor(color(0xffffff))
    c.fillPath()
    c.restoreGState()
    c.saveGState()
    c.addPath(base)
    c.clip()
    gradient(c,[color(0x9b94ca),color(0xdbdef7),color(0xffffff)],point(475,654),point(475,758))
    c.restoreGState()
    c.saveGState()
    c.setShadow(offset:CGSize(width:0,height:-14*unit),blur:30*unit,color:color(0x190d5e,0.48))
    c.setFillColor(color(0xffffff))
    c.addPath(rounded(168,232,688,444,68))
    c.fillPath()
    c.restoreGState()
    c.saveGState()
    c.addPath(rounded(209,273,606,362,33))
    c.clip()
    c.translateBy(x:0,y:908)
    c.scaleBy(x:1,y:-1)
    c.interpolationQuality = .high
    c.draw(wallpaper,in:CGRect(x:209,y:247,width:606,height:404))
    c.restoreGState()
    return c.makeImage()!
}

let iconset = root + "/AppIcon.iconset"
try FileManager.default.createDirectory(atPath: iconset, withIntermediateDirectories: true)
for size in [16,32,128,256,512] {
    try save(icon(size), iconset+"/icon_\(size)x\(size).png")
    try save(icon(size*2), iconset+"/icon_\(size)x\(size)@2x.png")
}
