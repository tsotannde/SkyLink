import SwiftUI

/// Preserve the original home layout and animated controls during the migration.
struct SkyLinkHomeView: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> OriginalHomeViewController {
        OriginalHomeViewController()
    }
    func updateUIViewController(_ controller: OriginalHomeViewController, context: Context) {}
}
