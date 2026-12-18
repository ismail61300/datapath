// Renders the DataPath app icon to the PNG path given as argument.
// Same language as CoPi's and SoundPath's icons: graphite squircle with a faint dot grid, cream shapes with
// dark outlines, one glowing orange wire. Here: a cream source node, an orange wire to a ring end (allowed)
// and a grey wire ending at a shield (blocked).
// macOS icon grid: 1024 canvas, 824×824 body.
import AppKit

let size: CGFloat = 1024
let out = CommandLine.arguments[1]

func color(_ hex: UInt32, _ a: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: a)
}

let graphiteTop = color(0x2A2D35), graphiteBottom = color(0x16181D)
let orange = color(0xFF6B3D), cream = color(0xF4EFE6), ink = color(0x16181C)
let grey = color(0xA6A49E), creamLine = color(0xDDD8D0)

func withShadow(_ shadowColor: NSColor, blur: CGFloat, y: CGFloat = 0, _ draw: () -> Void) {
    NSGraphicsContext.saveGraphicsState()
    let s = NSShadow()
    s.shadowBlurRadius = blur
    s.shadowOffset = NSSize(width: 0, height: -y)
    s.shadowColor = shadowColor
    s.set()
    draw()
    NSGraphicsContext.restoreGraphicsState()
}

let image = NSImage(size: NSSize(width: size, height: size), flipped: false) { _ in
    let body = NSRect(x: 100, y: 100, width: 824, height: 824)
    let bodyPath = NSBezierPath(roundedRect: body, xRadius: 185, yRadius: 185)
    withShadow(.black.withAlphaComponent(0.35), blur: 28, y: 12) {
        graphiteBottom.setFill()
        bodyPath.fill()
    }
    NSGradient(starting: graphiteTop, ending: graphiteBottom)!.draw(in: bodyPath, angle: -90)

    // Faint dot grid
    NSGraphicsContext.saveGraphicsState()
    bodyPath.addClip()
    color(0xFFFFFF, 0.045).setFill()
    var y: CGFloat = 132
    while y < 924 {
        var x: CGFloat = 132
        while x < 924 {
            NSBezierPath(ovalIn: NSRect(x: x - 3, y: y - 3, width: 6, height: 6)).fill()
            x += 56
        }
        y += 56
    }
    NSGraphicsContext.restoreGraphicsState()

    color(0xFFFFFF, 0.07).setStroke()
    let rim = NSBezierPath(roundedRect: body.insetBy(dx: 2, dy: 2), xRadius: 183, yRadius: 183)
    rim.lineWidth = 4
    rim.stroke()

    // Hero: big cream shield, off-centre. A short grey stub ends blocked against it; the orange wire weaves
    // across its face and exits to a small ring end.
    let c = NSPoint(x: 470, y: 490), w: CGFloat = 195, top: CGFloat = 225, tip: CGFloat = 255
    let sh = NSBezierPath()
    sh.move(to: NSPoint(x: c.x - w, y: c.y + top - 30))
    sh.curve(to: NSPoint(x: c.x, y: c.y + top), controlPoint1: NSPoint(x: c.x - w + 70, y: c.y + top - 30),
             controlPoint2: NSPoint(x: c.x - 70, y: c.y + top))
    sh.curve(to: NSPoint(x: c.x + w, y: c.y + top - 30), controlPoint1: NSPoint(x: c.x + 70, y: c.y + top),
             controlPoint2: NSPoint(x: c.x + w - 70, y: c.y + top - 30))
    sh.line(to: NSPoint(x: c.x + w, y: c.y - 10))
    sh.curve(to: NSPoint(x: c.x, y: c.y - tip), controlPoint1: NSPoint(x: c.x + w, y: c.y - 150),
             controlPoint2: NSPoint(x: c.x + 80, y: c.y - 200))
    sh.curve(to: NSPoint(x: c.x - w, y: c.y - 10), controlPoint1: NSPoint(x: c.x - 80, y: c.y - 200),
             controlPoint2: NSPoint(x: c.x - w, y: c.y - 150))
    sh.close()
    sh.lineJoinStyle = .round

    let stub = NSBezierPath()
    stub.move(to: NSPoint(x: 560, y: 330)); stub.line(to: NSPoint(x: 860, y: 330))
    stub.lineCapStyle = .round
    ink.setStroke(); stub.lineWidth = 62; stub.stroke()
    grey.setStroke(); stub.lineWidth = 36; stub.stroke()

    withShadow(.black.withAlphaComponent(0.35), blur: 24, y: 10) { cream.setFill(); sh.fill() }
    ink.setStroke(); sh.lineWidth = 18; sh.stroke()
    creamLine.setFill()
    NSBezierPath(roundedRect: NSRect(x: c.x - 70, y: c.y - 150, width: 140, height: 34), xRadius: 17, yRadius: 17).fill()

    let ringC = NSPoint(x: 800, y: 650)
    let wire = NSBezierPath()
    wire.move(to: NSPoint(x: 150, y: 400))
    wire.curve(to: NSPoint(x: ringC.x - 40, y: ringC.y), controlPoint1: NSPoint(x: 400, y: 300),
               controlPoint2: NSPoint(x: 460, y: 680))
    wire.lineCapStyle = .round
    ink.setStroke(); wire.lineWidth = 64; wire.stroke()
    withShadow(orange.withAlphaComponent(0.6), blur: 30) {
        orange.setStroke(); wire.lineWidth = 38; wire.stroke()
    }
    let ring = NSBezierPath(ovalIn: NSRect(x: ringC.x - 52, y: ringC.y - 52, width: 104, height: 104))
    withShadow(orange.withAlphaComponent(0.6), blur: 30) { orange.setFill(); ring.fill() }
    ink.setStroke(); ring.lineWidth = 16; ring.stroke()
    ink.setFill(); NSBezierPath(ovalIn: NSRect(x: ringC.x - 22, y: ringC.y - 22, width: 44, height: 44)).fill()
    return true
}
let rep = NSBitmapImageRep(data: image.tiffRepresentation!)!
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
