import SwiftUI
import FirebaseAuth

final class SplashViewController: UIHostingController<SkyLinkSplashView> {
    init() { super.init(rootView: SkyLinkSplashView()) }
    @MainActor required dynamic init?(coder aDecoder: NSCoder) {
        super.init(coder: aDecoder, rootView: SkyLinkSplashView())
    }
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = SkyLinkAssets.Colors.Themes.primary
    }
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(true, animated: false)
    }
}

struct SkyLinkSplashView: View {
    @State private var ready = false
    @State private var error: String?
    @State private var attempt = 0
    @State private var agreementAccount: TermsAgreementAccount?

    var body: some View {
        Group {
            if ready { SkyLinkHomeView() }
            else {
                ZStack {
                    Color(uiColor: SkyLinkAssets.Colors.Themes.primary ?? .systemBlue).ignoresSafeArea()
                    VStack(spacing: 24) {
                        ZStack {
                            if let cloud = SkyLinkAssets.Images.skyIcon { Image(uiImage: cloud).resizable().scaledToFit() }
                            if let key = SkyLinkAssets.Images.keyIcon { Image(uiImage: key).resizable().scaledToFit() }
                        }.frame(width: 160, height: 160).accessibilityHidden(true)
                        ProgressView("Preparing SkyLink…").tint(.white).foregroundStyle(.white)
                    }
                }
                .task(id: attempt) { await start() }
                .alert("Unable to start SkyLink", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                    Button("Retry") { error = nil; attempt += 1 }
                } message: { Text(error ?? "") }
            }
        }
        .fullScreenCover(item: $agreementAccount) { account in
            SkyLinkAgreementView(account: account, onFinish: { agreementAccount = nil })
        }
    }

    @MainActor private func start() async {
        do {
            // Cached locations allow startup when the service is temporarily unavailable.
            do { try await ConfigurationManager.shared.fetchServerFromFireBase() }
            catch { try await ConfigurationManager.shared.loadCachedServers() }
            let user = try await AccountManager.shared.ensureAccountExists()
            KeyManager.shared.generateKeysIfNeeded()
            _ = await ConfigurationManager.shared.getExistingOrSelectServer()
            ready = true
            if TermsAgreementStore().needsAgreement(accountID: user.uid, isAnonymous: user.isAnonymous) {
                agreementAccount = TermsAgreementAccount(id: user.uid)
            }
        } catch { self.error = error.localizedDescription }
    }
}
