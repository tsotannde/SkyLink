import UIKit
@_exported import Hero

/// Hosting screens that need live-view navigation instead of Hero's snapshots.
protocol LiveNavigationContent: AnyObject {
    var entersFromLeft: Bool { get }
}
extension LiveNavigationContent {
    var entersFromLeft: Bool { false }
}

@MainActor
final class NavigationManager {
    static let shared = NavigationManager()
    private let liveTransitionDelegate = LiveNavigationDelegate()
    private init() {}

    func toggleNavigationBar(on navigationController: UINavigationController?, animated: Bool = false, shouldShow: Bool = true) {
        navigationController?.setNavigationBarHidden(!shouldShow, animated: animated)
    }

    func navigate(to viewController: UIViewController, on navigationController: UINavigationController?, clearStack: Bool = true, animation: HeroDefaultAnimationType? = nil) {
        guard let navigationController,
              navigationController.topViewController !== viewController,
              navigationController.transitionCoordinator == nil else { return }
        configureTransition(on: navigationController, to: viewController, animation: animation)
        // Give hosting views an opaque, laid-out surface before the first transition frame.
        viewController.loadViewIfNeeded()
        viewController.view.frame = navigationController.view.bounds
        viewController.view.layoutIfNeeded()
        if clearStack {
            navigationController.setViewControllers([viewController], animated: true)
        } else {
            navigationController.pushViewController(viewController, animated: true)
        }
    }

    func dismiss(to viewController: UIViewController? = nil, on navigationController: UINavigationController?, animation: HeroDefaultAnimationType? = nil, animated: Bool = true) {
        guard let navigationController, navigationController.transitionCoordinator == nil else { return }
        let destination: UIViewController?
        if let viewController, navigationController.viewControllers.contains(where: { $0 === viewController }) {
            destination = viewController
        } else {
            destination = navigationController.viewControllers.first
        }
        guard let destination else { return }
        configureTransition(on: navigationController, to: destination, animation: animation)
        navigationController.popToViewController(destination, animated: animated)
    }

    private func configureTransition(on navigationController: UINavigationController, to destination: UIViewController, animation: HeroDefaultAnimationType?) {
        if destination is LiveNavigationContent || navigationController.topViewController is LiveNavigationContent {
            navigationController.hero.isEnabled = false
            navigationController.view.backgroundColor = SkyLinkAssets.Colors.Themes.primary
            navigationController.delegate = liveTransitionDelegate
        } else if let animation {
            navigationController.hero.isEnabled = true
            navigationController.hero.navigationAnimationType = animation
        }
    }
}

/// Premium enters from the right and exits back to the right when returning home.
private final class LiveNavigationDelegate: NSObject, UINavigationControllerDelegate {
    func navigationController(_ navigationController: UINavigationController, animationControllerFor operation: UINavigationController.Operation, from fromVC: UIViewController, to toVC: UIViewController) -> UIViewControllerAnimatedTransitioning? {
        guard fromVC is LiveNavigationContent || toVC is LiveNavigationContent else { return nil }
        let screen = operation == .push ? toVC : fromVC
        return PremiumSlideAnimator(isPush: operation == .push,
                                    entersFromLeft: (screen as? LiveNavigationContent)?.entersFromLeft ?? false)
    }
}

private final class PremiumSlideAnimator: NSObject, UIViewControllerAnimatedTransitioning {
    private let isPush: Bool
    private let direction: CGFloat
    init(isPush: Bool, entersFromLeft: Bool) {
        self.isPush = isPush
        direction = entersFromLeft ? -1 : 1
    }

    func transitionDuration(using context: UIViewControllerContextTransitioning?) -> TimeInterval { 0.35 }

    func animateTransition(using context: UIViewControllerContextTransitioning) {
        guard let from = context.view(forKey: .from), let to = context.view(forKey: .to),
              let destination = context.viewController(forKey: .to) else {
            context.completeTransition(false)
            return
        }
        let container = context.containerView
        let width = container.bounds.width
        let finalFrame = context.finalFrame(for: destination)
        to.frame = finalFrame.isEmpty ? container.bounds : finalFrame
        to.layoutIfNeeded()
        if isPush {
            container.addSubview(to)
            to.transform = CGAffineTransform(translationX: direction * width, y: 0)
        } else {
            container.insertSubview(to, belowSubview: from)
            to.transform = CGAffineTransform(translationX: -direction * width / 3, y: 0)
        }
        UIView.animate(withDuration: transitionDuration(using: context), delay: 0, options: [.curveEaseInOut, .beginFromCurrentState]) {
            to.transform = .identity
            from.transform = CGAffineTransform(translationX: self.direction * (self.isPush ? -width / 3 : width), y: 0)
        } completion: { _ in
            let cancelled = context.transitionWasCancelled
            from.transform = .identity
            to.transform = .identity
            if cancelled && self.isPush { to.removeFromSuperview() }
            context.completeTransition(!cancelled)
        }
    }
}
