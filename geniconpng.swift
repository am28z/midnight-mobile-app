import AppKit

let S: CGFloat = 1024
let img = NSImage(size: NSSize(width: S, height: S))
img.lockFocus()
let ctx = NSGraphicsContext.current!.cgContext

// rounded background with a midnight gradient
let bg = NSBezierPath(roundedRect: NSRect(x: 0, y: 0, width: S, height: S), xRadius: S*0.225, yRadius: S*0.225)
bg.addClip()
let cs = CGColorSpaceCreateDeviceRGB()
let grad = CGGradient(colorsSpace: cs, colors: [
    CGColor(red: 0.20, green: 0.16, blue: 0.55, alpha: 1),
    CGColor(red: 0.09, green: 0.09, blue: 0.22, alpha: 1)] as CFArray,
    locations: [0, 1])!
ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: S), end: CGPoint(x: S, y: 0), options: [])

// soft accent glow top-left
let glow = CGGradient(colorsSpace: cs, colors: [
    CGColor(red: 0.49, green: 0.42, blue: 0.96, alpha: 0.55),
    CGColor(red: 0.49, green: 0.42, blue: 0.96, alpha: 0.0)] as CFArray, locations: [0, 1])!
ctx.drawRadialGradient(glow, startCenter: CGPoint(x: S*0.30, y: S*0.74), startRadius: 0,
                       endCenter: CGPoint(x: S*0.30, y: S*0.74), endRadius: S*0.5, options: [])

// crescent moon (big circle minus offset circle)
let moon = NSBezierPath(ovalIn: NSRect(x: S*0.30, y: S*0.30, width: S*0.42, height: S*0.42))
let cut = NSBezierPath(ovalIn: NSRect(x: S*0.40, y: S*0.345, width: S*0.42, height: S*0.42))
NSColor.white.setFill()
moon.fill()
ctx.setBlendMode(.destinationOut)
cut.fill()
ctx.setBlendMode(.normal)

// a couple of stars
func star(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ a: CGFloat) {
    NSColor(white: 1, alpha: a).setFill()
    NSBezierPath(ovalIn: NSRect(x: x-r, y: y-r, width: 2*r, height: 2*r)).fill()
}
star(S*0.70, S*0.70, S*0.020, 0.95)
star(S*0.74, S*0.58, S*0.012, 0.8)
star(S*0.30, S*0.30, S*0.010, 0.7)

img.unlockFocus()

guard let tiff = img.tiffRepresentation,
      let rep = NSBitmapImageRep(data: tiff),
      let png = rep.representation(using: .png, properties: [:]) else { exit(1) }
let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon_1024.png"
try? png.write(to: URL(fileURLWithPath: out))
print("wrote \(out)")
