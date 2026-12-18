import AppKit

@main
struct RedactionTests {
    static func main() throws {
        let image = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 20, pixelsHigh: 20, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        for y in 0..<20 {
            for x in 0..<20 { image.setColor(.white, atX: x, y: y) }
        }
        let source = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathExtension("png")
        defer { try? FileManager.default.removeItem(at: source) }
        try image.representation(using: .png, properties: [:])!.write(to: source)

        let canvas = try CanvasView(imageURL: source)
        let start = CanvasPoint(NSPoint(x: 4, y: 4))
        let end = CanvasPoint(NSPoint(x: 16, y: 16))
        let color = InkColor(.white)
        canvas.marks = [
            Mark(kind: .redact, start: start, end: end, points: [], color: color, width: 4, text: nil),
            Mark(kind: .pixelate, start: start, end: end, points: [], color: color, width: 4, text: nil)
        ]
        let output = NSBitmapImageRep(data: canvas.pngData()!)!
        precondition(output.colorAt(x: 10, y: 10)!.usingColorSpace(.deviceRGB)!.redComponent == 0)
        precondition(output.colorAt(x: 0, y: 0)!.usingColorSpace(.deviceRGB)!.redComponent == 1)
    }
}
