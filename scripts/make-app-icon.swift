// Draws the app icon (#9): a white-to-grey "fog" background with the yellow position arrow.
// The arrow is drawn here as a plain shape; SF Symbols may not be used in app icons.
//
//   swift scripts/make-app-icon.swift App/Assets.xcassets/AppIcon.appiconset/AppIcon.png
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let size = 1024
let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon.png"
let rgb = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                    space: rgb, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!

func color(_ r: Int, _ g: Int, _ b: Int) -> CGColor {
    CGColor(colorSpace: rgb, components: [CGFloat(r) / 255, CGFloat(g) / 255, CGFloat(b) / 255, 1])!
}

// Fog: near white at the top, light grey-blue at the bottom. Full square, no transparency:
// iOS rounds the corners itself.
let fog = CGGradient(colorsSpace: rgb, colors: [color(0xF4, 0xF6, 0xF8), color(0xC9, 0xD2, 0xDB)] as CFArray,
                     locations: [0, 1])!
ctx.drawLinearGradient(fog, start: CGPoint(x: 0, y: size), end: CGPoint(x: 0, y: 0), options: [])

// The arrow, pointing up (CoreGraphics y grows upwards): tip, right wing, notch, left wing.
// Same proportions as the icon mock-up, on a 120-unit grid.
let s = CGFloat(size) / 120
func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * s, y: CGFloat(size) - y * s) }
let arrow = CGMutablePath()
arrow.move(to: p(60, 22))
arrow.addLine(to: p(88, 92))
arrow.addLine(to: p(60, 76))
arrow.addLine(to: p(32, 92))
arrow.closeSubpath()
ctx.addPath(arrow)
ctx.setFillColor(color(0xFF, 0xC4, 0x00))
ctx.fillPath()

let image = ctx.makeImage()!
let url = URL(fileURLWithPath: out)
let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(dest, image, nil)
guard CGImageDestinationFinalize(dest) else { fatalError("could not write \(out)") }
print("wrote \(out)")
