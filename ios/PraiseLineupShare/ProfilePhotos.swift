import Observation
import UIKit

/// The share panel shows initials only: the app's `ProfilePhotos` (account photos, sync) is not part of the extension, but `PLAvatar`
/// asks for it in the environment, so this stand-in answers "no picture" to every question.
@Observable
@MainActor
final class ProfilePhotos {
    func image(of userID: UUID) -> UIImage? { nil }
    func image(named name: String) -> UIImage? { nil }
}
