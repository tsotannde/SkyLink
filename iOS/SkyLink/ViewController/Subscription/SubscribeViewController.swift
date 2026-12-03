import SwiftUI

final class SubscribeViewController: UIHostingController<SkyLinkSubscriptionView>, LiveNavigationContent {
    init() {
        super.init(rootView: SkyLinkSubscriptionView())
        configureCloseAction()
    }
    @MainActor required dynamic init?(coder aDecoder: NSCoder) {
        super.init(coder: aDecoder, rootView: SkyLinkSubscriptionView())
        configureCloseAction()
    }
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = SkyLinkAssets.Colors.Themes.primary
        view.isOpaque = true
    }
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(true, animated: false)
    }
    private func configureCloseAction() {
        rootView = SkyLinkSubscriptionView(onClose: { [weak self] in
            guard let self else { return }
            if let navigationController = self.navigationController,
               navigationController.viewControllers.first !== self {
                let previous = navigationController.viewControllers.dropLast().last
                NavigationManager.shared.dismiss(to: previous, on: navigationController, animation: .push(direction: .right))
            } else { self.dismiss(animated: true) }
        })
    }
}
