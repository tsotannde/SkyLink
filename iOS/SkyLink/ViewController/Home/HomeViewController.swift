import SwiftUI

final class HomeViewController: UIHostingController<SkyLinkHomeView> {
    init() { super.init(rootView: SkyLinkHomeView()) }
    @MainActor required dynamic init?(coder aDecoder: NSCoder) {
        super.init(coder: aDecoder, rootView: SkyLinkHomeView())
    }
}
