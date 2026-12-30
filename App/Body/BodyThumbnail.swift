import SwiftUI
import UIKit
import WorkoutCore

/// A small body for cards and rows. Each look is drawn once and kept, so scrolling only shows finished pictures.
/// Hidden from VoiceOver, because what it shows is written beside it.
struct BodyThumbnail: View {
    enum Tint: Hashable {
        /// `glow` is the accent for the moment in which a finished exercise flashes.
        case accent, white, glow

        var color: Color {
            switch self {
            case .accent: Theme.accent
            case .white: Theme.bright
            case .glow: Theme.pale
            }
        }
    }

    @Environment(\.displayScale) private var displayScale

    let parts: Set<BodyPart>
    let side: BodySide
    /// Always shown whole. When `size` has other proportions, the body around it fills the rest.
    let crop: BodyCrop
    var tint = Tint.accent
    let size: CGSize

    var body: some View {
        let look = BodyPicture.Look(parts: parts, side: side, crop: crop, tint: tint, size: size, scale: displayScale)
        ZStack {
            if let picture = BodyPicture.picture(look) {
                Image(uiImage: picture)
            }
        }
        .frame(width: size.width, height: size.height)
        .accessibilityHidden(true)
    }
}

/// Draws the small bodies and keeps the finished pictures.
@MainActor
private enum BodyPicture {
    /// Everything that changes the picture.
    struct Look: Hashable {
        let parts: Set<BodyPart>
        let side: BodySide
        let crop: BodyCrop
        let tint: BodyThumbnail.Tint
        let size: CGSize
        let scale: CGFloat
    }

    /// `NSCache` only takes objects as keys.
    private final class Key: NSObject {
        let look: Look

        init(_ look: Look) {
            self.look = look
        }

        override var hash: Int { look.hashValue }

        override func isEqual(_ object: Any?) -> Bool {
            (object as? Key)?.look == look
        }
    }

    private static let store: NSCache<Key, UIImage> = {
        let store = NSCache<Key, UIImage>()
        store.countLimit = 150
        store.totalCostLimit = 24 * 1024 * 1024
        NotificationCenter.default.addObserver(
            store,
            selector: #selector(NSCache<Key, UIImage>.removeAllObjects),
            name: UIApplication.didReceiveMemoryWarningNotification,
            object: nil
        )
        return store
    }()

    /// Nil when the drawing can't be read.
    static func picture(_ look: Look) -> UIImage? {
        let key = Key(look)
        if let stored = store.object(forKey: key) { return stored }
        guard let drawing = BodyLibrary.drawing else { return nil }
        let picture = draw(look, from: drawing)
        store.setObject(picture, forKey: key, cost: byteSize(of: picture))
        return picture
    }

    private static func byteSize(of picture: UIImage) -> Int {
        picture.cgImage.map { $0.bytesPerRow * $0.height } ?? 0
    }

    private static func draw(_ look: Look, from drawing: BodyDrawing) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = look.scale
        // Plain colours: the wide range would take twice the memory.
        format.preferredRange = .standard
        let palette = BodyPalette.onCard
        let area = look.crop.rect
        return UIGraphicsImageRenderer(size: look.size, format: format).image { renderer in
            let context = renderer.cgContext
            let zoom = min(look.size.width / area.width, look.size.height / area.height)
            context.translateBy(x: look.size.width / 2, y: look.size.height / 2)
            context.scaleBy(x: zoom, y: zoom)
            context.translateBy(x: -area.midX, y: -area.midY)

            // Each colour in one go: filled one by one, the halves of a split muscle would show a line between them.
            func fill(_ paths: [CGPath], _ color: Color) {
                for path in paths {
                    context.addPath(path)
                }
                context.setFillColor(UIColor(color).cgColor)
                context.fillPath()
            }

            fill([drawing.outline(look.side)], palette.figure)
            fill(drawing.shapes(look.side).map(\.path), palette.muscles)
            fill(drawing.paths(of: look.parts, on: look.side), look.tint.color)
        }
    }
}

#Preview("Day cards: done, to do, no targets") {
    let size = CGSize(width: 60, height: 90)
    HStack(spacing: 16) {
        BodyThumbnail(parts: [.lats, .upperBack], side: .back, crop: .whole, size: size)
        BodyThumbnail(parts: [.outerQuad, .innerQuad], side: .front, crop: .whole, tint: .white, size: size)
        BodyThumbnail(parts: [], side: .front, crop: .whole, tint: .white, size: size)
    }
    .padding()
    .background(Theme.surface)
}
