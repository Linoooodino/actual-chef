// Run from the project folder: swiftc -O Tools/MakeGlazeIcons.swift -o /tmp/makeglaze && /tmp/makeglaze <Icons folder with AppIcon-Clay + AppIcon-Gold> <output folder>
// The Clay icon (Kiln earth brushed background) was the source; it is no longer in Assets, keep a copy if you need to regenerate.
// Makes a Glaze icon for every colour theme from the Clay icon: the brushed background is recoloured
// to the theme's Cook wall, the gold hat (found by comparing with the Gold icon) stays untouched.
import CoreGraphics
import ImageIO
import Foundation
import UniformTypeIdentifiers

struct Bitmap { var d: [UInt8]; let w: Int; let h: Int }
let space = CGColorSpace(name: CGColorSpace.sRGB)!
func load(_ p: String) -> Bitmap {
    let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: p) as CFURL, nil)!
    let img = CGImageSourceCreateImageAtIndex(src, 0, nil)!
    var buf = [UInt8](repeating: 0, count: img.width*img.height*4)
    let ctx = CGContext(data: &buf, width: img.width, height: img.height, bitsPerComponent: 8, bytesPerRow: img.width*4,
                        space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    ctx.draw(img, in: CGRect(x: 0, y: 0, width: img.width, height: img.height))
    return Bitmap(d: buf, w: img.width, h: img.height)
}
func save(_ b: Bitmap, _ p: String, size: Int? = nil) {
    var data = b.d
    let ctx = CGContext(data: &data, width: b.w, height: b.h, bitsPerComponent: 8, bytesPerRow: b.w*4,
                        space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    var img = ctx.makeImage()!
    if let size {
        let small = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                              space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        small.interpolationQuality = .high
        small.draw(img, in: CGRect(x: 0, y: 0, width: size, height: size))
        img = small.makeImage()!
    }
    let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: p) as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, img, nil)
    CGImageDestinationFinalize(dest)
}
func lin(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
func srgb(_ c: Double) -> Double { let v = max(0, min(1, c)); return v <= 0.0031308 ? v * 12.92 : 1.055 * pow(v, 1 / 2.4) - 0.055 }
func rgb(_ hex: UInt32) -> [Double] { [Double((hex >> 16) & 255) / 255, Double((hex >> 8) & 255) / 255, Double(hex & 255) / 255] }

func glaze(clay: Bitmap, gold: Bitmap, base: UInt32, target: UInt32) -> Bitmap {
    var out = clay
    let b = rgb(base).map(lin), t = rgb(target).map(lin)
    for i in stride(from: 0, to: clay.d.count, by: 4) {
        let c = (0..<3).map { Double(clay.d[i + $0]) / 255 }
        let g = (0..<3).map { Double(gold.d[i + $0]) / 255 }
        // Same pixel in Clay and Gold = the hat. A soft edge so there's no hard cut-out.
        let diff = (0..<3).map { abs(c[$0] - g[$0]) }.max()!
        let hat = max(0, min(1, 1 - (diff - 0.04) / 0.08))
        // Background: keep the brush strokes' light and dark, in the new colour.
        let cl = c.map(lin)
        let new = (0..<3).map { k in srgb(t[k] * cl[k] / max(b[k], 0.002)) }
        for k in 0..<3 {
            let v = hat * c[k] + (1 - hat) * new[k]
            out.d[i + k] = UInt8(max(0, min(255, (v * 255).rounded())))
        }
    }
    return out
}

let args = CommandLine.arguments
let icons = args[1], out = args[2]
let clayL = load("\(icons)/AppIcon-Clay.appiconset/light.png"), clayD = load("\(icons)/AppIcon-Clay.appiconset/dark.png")
let goldL = load("\(icons)/AppIcon-Gold.appiconset/light.png"), goldD = load("\(icons)/AppIcon-Gold.appiconset/dark.png")
// id, cook light, cook dark (from Themes.swift)
let themes: [(String, UInt32, UInt32)] = [
    ("I", 0xB6BEC2, 0x3B4D53), ("J", 0xB4BFCB, 0x1C3E68), ("K", 0xB0BFC0, 0x404F4D), ("L", 0xCFBAA5, 0x63462A),
    ("M", 0xD0B9AB, 0x6B4130), ("N", 0xC7B9BB, 0x5A455C), ("O", 0xC2BCB6, 0x2A2E33), ("P", 0xCEBAA7, 0x5C4833),
    ("Q", 0xCEBAA7, 0x5C4833), ("R", 0xDAD5BB, 0x4B4C3A), ("S", 0xDDC0B5, 0x61453F), ("T", 0xD3B7AB, 0x63443C),
]
for (id, light, dark) in themes {
    let l = glaze(clay: clayL, gold: goldL, base: 0xD0B9AB, target: light)
    let d = glaze(clay: clayD, gold: goldD, base: 0x6B4130, target: dark)
    save(l, "\(out)/\(id)-light.png"); save(d, "\(out)/\(id)-dark.png")
    save(l, "\(out)/\(id)-light-small.png", size: 240); save(d, "\(out)/\(id)-dark-small.png", size: 240)
    print("made", id)
}
