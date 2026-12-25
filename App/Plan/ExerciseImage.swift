import SwiftUI
import UIKit
import WorkoutCore

/// The exercise's bundled thumbnail, or an equipment icon when the picture isn't in the app.
/// With no exercise (a row whose exercise was deleted) it shows a question-mark tile of the same size.
struct ExerciseImage: View {
    /// Nil when there is no exercise.
    private let name: String?
    private let equipment: String
    private let size: CGFloat

    init(exercise: Exercise?, size: CGFloat = 52) {
        name = exercise?.name
        equipment = exercise?.equipment ?? ""
        self.size = size
    }

    init(name: String, equipment: String, size: CGFloat) {
        self.name = name
        self.equipment = equipment
        self.size = size
    }

    var body: some View {
        ZStack {
            Color.white
            if let name {
                if let image = Self.thumbnail(slug: ExerciseSlug.slug(name)) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                } else {
                    symbol(EquipmentSymbol.name(for: equipment))
                }
            } else {
                symbol("questionmark")
            }
        }
        .frame(width: size, height: size)
        .clipShape(.rect(cornerRadius: size * 12 / 52))
        .accessibilityHidden(true)
    }

    private func symbol(_ name: String) -> some View {
        Image(systemName: name)
            .font(.system(size: size * 0.4))
            .foregroundStyle(.black.opacity(0.7))
    }

    /// Decoded pictures by slug, so a screen with many thumbnails decodes each file once.
    @MainActor private static let cache = NSCache<NSString, UIImage>()
    /// Stored in the cache for slugs with no bundled picture, so the bundle isn't searched again.
    @MainActor private static let missing = UIImage()

    @MainActor
    private static func thumbnail(slug: String) -> UIImage? {
        let key = slug as NSString
        if let cached = cache.object(forKey: key) {
            return cached === missing ? nil : cached
        }
        let image = load(slug: slug)
        cache.setObject(image ?? missing, forKey: key)
        return image
    }

    /// Loads the bundled picture. Many drawings show the start and end poses side by side;
    /// for those wide images only the first (left) pose is kept, so the square tile shows one whole figure.
    private static func load(slug: String) -> UIImage? {
        guard let url = Bundle.main.url(forResource: slug, withExtension: "jpg", subdirectory: "exercise-images"),
              let image = UIImage(contentsOfFile: url.path(percentEncoded: false)),
              let cgImage = image.cgImage else { return nil }
        let width = CGFloat(cgImage.width), height = CGFloat(cgImage.height)
        guard width / height > 1.6,
              let firstPose = cgImage.cropping(to: CGRect(x: 0, y: 0, width: width / 2, height: height)) else { return image }
        return UIImage(cgImage: firstPose)
    }
}

#Preview("Picture, equipment icon, unknown") {
    HStack(spacing: 12) {
        ExerciseImage(exercise: PreviewPlan.day(named: "Pull").sortedExercises.first?.exercise)
        ExerciseImage(exercise: nil)
        ExerciseImage(exercise: nil, size: 28)
    }
    .padding()
    .modelContainer(PreviewPlan.container)
}
