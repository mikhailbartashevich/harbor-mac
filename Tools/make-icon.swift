import AppKit

// Renders the 1024×1024 app icon: a mint → indigo squircle with a glass phone and a two-way arrow.
let size = 1024.0
let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon_1024.png"
let image = NSImage(size: NSSize(width: size, height: size))
image.lockFocus()
let rect = NSRect(x: 100, y: 100, width: 824, height: 824)
let shape = NSBezierPath(roundedRect: rect, xRadius: 185, yRadius: 185)
NSGradient(colors: [NSColor(red: 0.30, green: 0.92, blue: 0.72, alpha: 1),
                    NSColor(red: 0.10, green: 0.55, blue: 0.78, alpha: 1),
                    NSColor(red: 0.38, green: 0.30, blue: 0.86, alpha: 1)])!.draw(in: shape, angle: -55)
NSGraphicsContext.current?.saveGraphicsState()
shape.addClip()
// Soft light bloom in the top-left corner.
NSGradient(colors: [NSColor.white.withAlphaComponent(0.35), NSColor.white.withAlphaComponent(0)])!
    .draw(in: NSBezierPath(ovalIn: NSRect(x: 40, y: 520, width: 620, height: 620)), relativeCenterPosition: .zero)
// Glass phone.
let phone = NSBezierPath(roundedRect: NSRect(x: 352, y: 216, width: 320, height: 592), xRadius: 64, yRadius: 64)
NSColor.white.withAlphaComponent(0.22).setFill(); phone.fill()
NSColor.white.withAlphaComponent(0.75).setStroke(); phone.lineWidth = 14; phone.stroke()
NSColor.white.withAlphaComponent(0.7).setFill()
NSBezierPath(roundedRect: NSRect(x: 482, y: 744, width: 60, height: 18), xRadius: 9, yRadius: 9).fill()
let cfg = NSImage.SymbolConfiguration(pointSize: 200, weight: .bold).applying(.init(paletteColors: [.white]))
if let sym = NSImage(systemSymbolName: "arrow.left.arrow.right", accessibilityDescription: nil)?.withSymbolConfiguration(cfg) {
    let s = sym.size
    sym.draw(in: NSRect(x: (size - s.width) / 2, y: (size - s.height) / 2 - 10, width: s.width, height: s.height))
}
NSGraphicsContext.current?.restoreGraphicsState()
image.unlockFocus()
let rep = NSBitmapImageRep(data: image.tiffRepresentation!)!
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
