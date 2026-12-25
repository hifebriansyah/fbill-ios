import ImageIO
import UIKit

/// The photos on this phone that are not sent yet. They stay here until the server has them, also when the app is closed.
struct Photos: Sendable {
    let folder: URL

    init(folder: URL = .applicationSupportDirectory.appending(path: "waiting")) {
        self.folder = folder
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    var list: [URL] {
        ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension == "jpg" }.sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    func clear() { list.forEach(remove) }
    func remove(_ file: URL) { try? FileManager.default.removeItem(at: file) }

    /// Puts a picture in the queue, made smaller. False when it is no picture.
    nonisolated func add(_ picture: Data) async throws -> Bool {
        guard let small = Self.shrink(picture) else { return false }
        let name = String(format: "%013d-%04d.jpg", Int(Date.now.timeIntervalSince1970 * 1000), Int.random(in: 0...9999))
        try small.write(to: folder.appending(path: name), options: .atomic)
        return true
    }

    /// A JPEG with a longest side of 2000 pixels, the right way up, without the place where it was taken.
    static func shrink(_ picture: Data, longest: Int = 2000) -> Data? {
        let options = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: longest] as CFDictionary
        guard let source = CGImageSourceCreateWithData(picture as CFData, nil), let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options) else { return nil }
        let size = CGSize(width: image.width, height: image.height), format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).jpegData(withCompressionQuality: 0.8) { context in
            UIColor.white.setFill() // a see-through picture would become black
            context.fill(CGRect(origin: .zero, size: size))
            UIImage(cgImage: image).draw(in: CGRect(origin: .zero, size: size))
        }
    }
}
