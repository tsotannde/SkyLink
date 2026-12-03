import SwiftUI
import FirebaseAuth

struct SkyLinkAgreementView: View {
    let account: TermsAgreementAccount
    let onFinish: () -> Void
    @State private var errorMessage: String?

    var body: some View {
        ZStack {
            SkyLinkTheme.blue.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    Image(systemName: "hand.raised.shield.fill")
                        .font(.system(size: 38)).foregroundStyle(.white)
                        .accessibilityHidden(true)
                    Text("Your privacy comes first")
                        .font(SkyLinkTheme.font(30, bold: true)).foregroundStyle(.white)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Before you continue, take a moment to understand your SkyLink account and connection.")
                        .font(SkyLinkTheme.font(14)).foregroundStyle(.white.opacity(0.95))
                    VStack(alignment: .leading, spacing: 22) {
                        detail("person.crop.circle", "Your account", "Sign in with Apple or Google, or use SkyLink as a guest. Firebase handles sign-in, and SkyLink uses your account identifier to recognize your account.")
                        detail("lock.shield", "Your VPN connection", "Connecting uses a VPN public key and an assigned tunnel address. Connection diagnostics may be processed to operate and troubleshoot the service.")
                        detail("arrow.up.arrow.down", "Your usage", "Download and upload totals are saved on this device. Live speeds can change as traffic starts and stops.")
                        Divider()
                        Text("Read the full details")
                            .font(SkyLinkTheme.font(16, bold: true))
                        Link("Privacy Policy ↗", destination: URL(string: SkyLinkAssets.URLS.SubscriptionPage.privacyPolicy)!)
                        Link("Terms of Use ↗", destination: URL(string: SkyLinkAssets.URLS.SubscriptionPage.termOfUse)!)
                        Text("By choosing Agree and continue, you agree to SkyLink’s Terms of Use and acknowledge its Privacy Policy.")
                            .font(SkyLinkTheme.font(12)).foregroundStyle(SkyLinkTheme.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .font(SkyLinkTheme.font(14))
                    .foregroundStyle(SkyLinkTheme.ink)
                    .tint(SkyLinkTheme.blue)
                    .padding(24)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.white, in: RoundedRectangle(cornerRadius: 24))
                }
                .padding(24)
                .frame(maxWidth: 650)
                .frame(maxWidth: .infinity)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 12) {
                Button("Agree and continue") { accept() }
                    .font(SkyLinkTheme.font(17, bold: true))
                    .foregroundStyle(SkyLinkTheme.blue)
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .background(.white, in: Capsule())
                Button("Not now — sign out") { decline() }
                    .font(SkyLinkTheme.font(12)).foregroundStyle(.white)
            }
            .frame(maxWidth: 602)
            .padding(.horizontal, 24).padding(.top, 12).padding(.bottom, 8)
            .frame(maxWidth: .infinity)
            .background(SkyLinkTheme.blue)
        }
        .interactiveDismissDisabled()
        .preferredColorScheme(.light)
        .alert("SkyLink", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("OK") { errorMessage = nil }
        } message: { Text(errorMessage ?? "") }
    }

    private func detail(_ symbol: String, _ title: String, _ message: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol).font(.system(size: 22)).foregroundStyle(SkyLinkTheme.blue).frame(width: 26)
            VStack(alignment: .leading, spacing: 8) {
                Text(title).font(SkyLinkTheme.font(16, bold: true))
                Text(message).font(SkyLinkTheme.font(13)).foregroundStyle(SkyLinkTheme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func accept() {
        guard let user = Auth.auth().currentUser, user.uid == account.id, !user.isAnonymous else {
            onFinish(); return
        }
        TermsAgreementStore().accept(accountID: user.uid)
        onFinish()
    }

    private func decline() {
        do {
            // This leaves the account intact and never records acceptance.
            if Auth.auth().currentUser?.uid == account.id { try Auth.auth().signOut() }
            onFinish()
        } catch { errorMessage = error.localizedDescription }
    }
}
