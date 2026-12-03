import SwiftUI

/// Uses the original CountryCell and ServerCell, including flags and signal indicators.
struct SkyLinkServerView: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> ServerSelectionViewController {
        ServerSelectionViewController()
    }
    func updateUIViewController(_ controller: ServerSelectionViewController, context: Context) {}
}
