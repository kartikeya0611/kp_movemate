import SwiftUI
import UIKit
import WorkoutCore

/// The exercise's bundled thumbnail, or an equipment icon when the picture isn't in the app.
struct ExerciseImage: View {
    let exercise: Exercise

    var body: some View {
        let slug = ExerciseSlug.slug(exercise.name)
        ZStack {
            Color.white
            if let image = Self.thumbnail(slug: slug) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: EquipmentSymbol.name(for: exercise.equipment))
                    .font(.title2)
                    .foregroundStyle(.black.opacity(0.7))
            }
        }
        .frame(width: 52, height: 52)
        .clipShape(.rect(cornerRadius: 12))
        .accessibilityHidden(true)
    }

    /// Loads the bundled picture. Many drawings show the start and end poses side by side;
    /// for those wide images only the first (left) pose is kept, so the square tile shows one whole figure.
    private static func thumbnail(slug: String) -> UIImage? {
        guard let url = Bundle.main.url(forResource: slug, withExtension: "jpg", subdirectory: "exercise-images"),
              let image = UIImage(contentsOfFile: url.path(percentEncoded: false)),
              let cgImage = image.cgImage else { return nil }
        let width = CGFloat(cgImage.width), height = CGFloat(cgImage.height)
        guard width / height > 1.6,
              let firstPose = cgImage.cropping(to: CGRect(x: 0, y: 0, width: width / 2, height: height)) else { return image }
        return UIImage(cgImage: firstPose)
    }
}
