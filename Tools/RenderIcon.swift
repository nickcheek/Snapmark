import AppKit

@main
struct RenderIcon {
    static func main() throws {
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1024, pixelsHigh: 1024, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        let context = NSGraphicsContext(bitmapImageRep: bitmap)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        context.imageInterpolation = .high

        let tile = NSBezierPath(roundedRect: NSRect(x: 72, y: 78, width: 880, height: 880), xRadius: 205, yRadius: 205)
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.36)
        shadow.shadowBlurRadius = 32
        shadow.shadowOffset = NSSize(width: 0, height: -18)
        NSGraphicsContext.saveGraphicsState()
        shadow.set()
        NSGradient(starting: NSColor(srgbRed: 0.20, green: 0.58, blue: 0.64, alpha: 1), ending: NSColor(srgbRed: 0.055, green: 0.15, blue: 0.21, alpha: 1))!.draw(in: tile, angle: 135)
        NSGraphicsContext.restoreGraphicsState()

        NSGraphicsContext.saveGraphicsState()
        tile.addClip()
        let panel = NSBezierPath(roundedRect: NSRect(x: 173, y: 181, width: 678, height: 674), xRadius: 127, yRadius: 127)
        NSColor.white.withAlphaComponent(0.07).setFill()
        panel.fill()
        NSColor.white.withAlphaComponent(0.13).setStroke()
        panel.lineWidth = 3
        panel.stroke()
        NSGraphicsContext.restoreGraphicsState()

        let rim = NSBezierPath(roundedRect: NSRect(x: 79, y: 85, width: 866, height: 866), xRadius: 198, yRadius: 198)
        rim.lineWidth = 9
        NSColor.white.withAlphaComponent(0.20).setStroke()
        rim.stroke()

        let corners = NSBezierPath()
        corners.lineWidth = 42
        corners.lineCapStyle = .round
        corners.lineJoinStyle = .round
        corners.move(to: NSPoint(x: 365, y: 772))
        corners.line(to: NSPoint(x: 252, y: 772))
        corners.line(to: NSPoint(x: 252, y: 659))
        corners.move(to: NSPoint(x: 659, y: 772))
        corners.line(to: NSPoint(x: 772, y: 772))
        corners.line(to: NSPoint(x: 772, y: 659))
        corners.move(to: NSPoint(x: 252, y: 365))
        corners.line(to: NSPoint(x: 252, y: 252))
        corners.line(to: NSPoint(x: 365, y: 252))
        corners.move(to: NSPoint(x: 659, y: 252))
        corners.line(to: NSPoint(x: 772, y: 252))
        corners.line(to: NSPoint(x: 772, y: 365))
        NSColor(srgbRed: 0.94, green: 0.99, blue: 0.99, alpha: 1).setStroke()
        corners.stroke()

        let arrow = NSBezierPath()
        arrow.lineCapStyle = .round
        arrow.lineJoinStyle = .round
        arrow.move(to: NSPoint(x: 351, y: 353))
        arrow.line(to: NSPoint(x: 668, y: 670))
        arrow.move(to: NSPoint(x: 520, y: 670))
        arrow.line(to: NSPoint(x: 668, y: 670))
        arrow.line(to: NSPoint(x: 668, y: 522))
        NSGraphicsContext.saveGraphicsState()
        let arrowShadow = NSShadow()
        arrowShadow.shadowColor = NSColor.black.withAlphaComponent(0.32)
        arrowShadow.shadowBlurRadius = 20
        arrowShadow.shadowOffset = NSSize(width: 0, height: -10)
        arrowShadow.set()
        arrow.lineWidth = 93
        NSColor(srgbRed: 0.96, green: 0.99, blue: 0.98, alpha: 1).setStroke()
        arrow.stroke()
        NSGraphicsContext.restoreGraphicsState()
        arrow.lineWidth = 69
        NSColor(srgbRed: 1, green: 0.32, blue: 0.39, alpha: 1).setStroke()
        arrow.stroke()

        context.flushGraphics()
        NSGraphicsContext.restoreGraphicsState()
        let output = URL(fileURLWithPath: CommandLine.arguments[1])
        try bitmap.representation(using: .png, properties: [:])!.write(to: output, options: .atomic)
    }
}
