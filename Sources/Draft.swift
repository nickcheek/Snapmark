import AppKit

struct CanvasPoint: Codable {
    var x: Double
    var y: Double

    init(_ point: NSPoint) {
        x = point.x
        y = point.y
    }

    var point: NSPoint { NSPoint(x: x, y: y) }
}

struct CanvasRect: Codable {
    var x: Double
    var y: Double
    var width: Double
    var height: Double

    init(_ rect: NSRect) {
        x = rect.minX
        y = rect.minY
        width = rect.width
        height = rect.height
    }

    var rect: NSRect { NSRect(x: x, y: y, width: width, height: height) }
}

struct InkColor: Codable {
    var red: Double
    var green: Double
    var blue: Double
    var alpha: Double

    init(_ color: NSColor) {
        let rgb = color.usingColorSpace(.deviceRGB) ?? .systemRed
        red = rgb.redComponent
        green = rgb.greenComponent
        blue = rgb.blueComponent
        alpha = rgb.alphaComponent
    }

    var color: NSColor { NSColor(deviceRed: red, green: green, blue: blue, alpha: alpha) }
}

struct Mark: Codable {
    enum Kind: String, Codable { case arrow, rectangle, roundedRectangle, oval, line, pen, highlighter, text, pixelate, redact, stamp }

    var kind: Kind
    var start: CanvasPoint
    var end: CanvasPoint
    var points: [CanvasPoint]
    var color: InkColor
    var width: Double
    var text: String?
}

struct Draft: Codable {
    var id: UUID
    var title: String
    var createdAt: Date
    var marks: [Mark]
    var crop: CanvasRect?
}

enum DraftStore {
    static let historyLimit = 10

    static let root: URL = {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return support.appendingPathComponent("Snapmark/Drafts", isDirectory: true)
    }()

    static func folder(for id: UUID) -> URL {
        root.appendingPathComponent(id.uuidString, isDirectory: true)
    }

    static func imageURL(for id: UUID) -> URL {
        folder(for: id).appendingPathComponent("original.png")
    }

    static func create(imageAt source: URL, title: String) throws -> Draft {
        let data = try Data(contentsOf: source)
        guard let bitmap = NSBitmapImageRep(data: data),
              let png = bitmap.representation(using: .png, properties: [:]) else {
            throw NSError(domain: "Snapmark", code: 1, userInfo: [NSLocalizedDescriptionKey: "This image could not be opened."])
        }
        let draft = Draft(id: UUID(), title: title, createdAt: Date(), marks: [], crop: nil)
        let folder = folder(for: draft.id)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try png.write(to: imageURL(for: draft.id), options: .atomic)
        try save(draft)
        return draft
    }

    static func save(_ draft: Draft) throws {
        let data = try JSONEncoder().encode(draft)
        try data.write(to: folder(for: draft.id).appendingPathComponent("draft.json"), options: .atomic)
    }

    static func load(_ id: UUID) throws -> Draft {
        let data = try Data(contentsOf: folder(for: id).appendingPathComponent("draft.json"))
        return try JSONDecoder().decode(Draft.self, from: data)
    }

    static func recent() -> [Draft] {
        let folders = (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
        return folders.compactMap { folder in
            guard let id = UUID(uuidString: folder.lastPathComponent) else { return nil }
            return try? load(id)
        }.sorted { $0.createdAt > $1.createdAt }
    }

    static func pruneHistory(keepingOpen openIDs: Set<UUID>) throws {
        for draft in recent().dropFirst(historyLimit) where !openIDs.contains(draft.id) {
            try FileManager.default.removeItem(at: folder(for: draft.id))
        }
    }
}
