import SwiftUI
import SimplifiedAuthKit

final class SkyLinkSettingsController: UIHostingController<SkyLinkSettingsView>, LiveNavigationContent {
    var entersFromLeft: Bool { true }

    init() {
        super.init(rootView: SkyLinkSettingsView())
        rootView = SkyLinkSettingsView(onClose: { [weak self] in self?.goHome() })
    }

    @MainActor required dynamic init?(coder aDecoder: NSCoder) { fatalError("Use init()") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemGroupedBackground
        view.isOpaque = true
        let swipe = UIScreenEdgePanGestureRecognizer(target: self, action: #selector(swipeBack(_:)))
        swipe.edges = .right
        view.addGestureRecognizer(swipe)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(true, animated: false)
    }

    @objc private func swipeBack(_ gesture: UIScreenEdgePanGestureRecognizer) {
        guard gesture.state == .ended, gesture.translation(in: view).x < -60,
              presentedViewController == nil else { return }
        goHome()
    }

    private func goHome() {
        NavigationManager.shared.dismiss(on: navigationController)
    }
}

struct SkyLinkProviderButtons: UIViewRepresentable {
    @Binding var busy: Bool
    @Binding var message: String?

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UIStackView {
        let apple = ASAuthorizationAppleIDButton(type: .signIn, style: .black)
        apple.cornerRadius = 10
        apple.addTarget(context.coordinator, action: #selector(Coordinator.apple(_:)), for: .touchUpInside)
        let google = SimplifiedAuthKit.makeAuthButton(for: .google, color: .white)
        google.layer.cornerRadius = 10
        google.layer.borderWidth = 1
        google.layer.borderColor = UIColor.separator.cgColor
        google.addTarget(context.coordinator, action: #selector(Coordinator.google(_:)), for: .touchUpInside)
        let stack = UIStackView(arrangedSubviews: [apple, google])
        stack.axis = .vertical
        stack.spacing = 10
        stack.distribution = .fillEqually
        return stack
    }

    func updateUIView(_ view: UIStackView, context: Context) {
        context.coordinator.parent = self
        view.arrangedSubviews.compactMap { $0 as? UIControl }.forEach { $0.isEnabled = !busy }
    }

    @MainActor final class Coordinator: NSObject {
        var parent: SkyLinkProviderButtons
        init(_ parent: SkyLinkProviderButtons) { self.parent = parent }
        @objc func apple(_ sender: UIButton) { signIn(.apple, from: sender) }
        @objc func google(_ sender: UIButton) { signIn(.google, from: sender) }

        private func signIn(_ provider: Provider, from sender: UIButton) {
            guard !parent.busy else { return }
            var responder: UIResponder? = sender
            while let current = responder, !(current is UIViewController) { responder = current.next }
            guard let presenter = responder as? UIViewController else { return }
            parent.busy = true
            SimplifiedAuthKit.signIn(with: provider, from: presenter) { [weak self] result in
                guard let self else { return }
                self.parent.busy = false
                if case .failure(let error) = result {
                    let nsError = error as NSError
                    if nsError.domain == ASAuthorizationError.errorDomain && nsError.code == ASAuthorizationError.canceled.rawValue { return }
                    if nsError.domain == kGIDSignInErrorDomain && nsError.code == -5 { return }
                    self.parent.message = error.localizedDescription
                }
            }
        }
    }
}
