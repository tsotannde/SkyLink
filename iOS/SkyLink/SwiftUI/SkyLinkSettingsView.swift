import SwiftUI
import FirebaseAuth
import SimplifiedAuthKit

struct SkyLinkSettingsView: View {
    var onClose: (() -> Void)? = nil
    @Environment(\.dismiss) private var dismiss
    @State private var busy = false
    @State private var signedIn = Auth.auth().currentUser.map { !$0.isAnonymous } ?? false
    @State private var accountEmail = Auth.auth().currentUser?.email ?? Auth.auth().currentUser?.displayName ?? "Signed in"
    @State private var message: String?
    @State private var listener: AuthStateDidChangeListenerHandle?
    @State private var agreementAccount: TermsAgreementAccount?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Label("Your SkyLink account", systemImage: "person.crop.circle")
                        .font(SkyLinkTheme.font(20, bold: true))
                    if !signedIn {
                        Text("Sign in with Apple or Google, or keep using SkyLink as a guest.")
                            .font(SkyLinkTheme.font(13)).foregroundStyle(.secondary)
                    }
                }

                if signedIn {
                    Section("Account") {
                        Label(accountEmail, systemImage: "person.crop.circle.fill")
                        Button("Sign out", role: .destructive) { signOut() }
                            .disabled(busy)
                    }
                } else {
                    Section {
                        SkyLinkProviderButtons(busy: $busy, message: $message)
                            .frame(height: 110)
                            .listRowInsets(EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16))
                    }

                }

                Section("SkyLink") {
                    Link(destination: URL(string: "https://apps.apple.com/account/subscriptions")!) {
                        Label("Manage subscriptions", systemImage: "creditcard")
                    }
                    Link(destination: URL(string: SkyLinkAssets.URLS.SubscriptionPage.privacyPolicy)!) {
                        Label("Privacy policy", systemImage: "hand.raised")
                    }
                    Link(destination: URL(string: SkyLinkAssets.URLS.SubscriptionPage.termOfUse)!) {
                        Label("Terms of use", systemImage: "doc.text")
                    }
                    LabeledContent("Version", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—")
                }
            }
            .tint(SkyLinkTheme.blue)
            .navigationTitle("Settings & Account")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        if let onClose { onClose() } else { dismiss() }
                    }.disabled(busy)
                }
            }
            .interactiveDismissDisabled(busy)
            .task(id: signedIn && !busy) {
                guard signedIn, !busy, let user = Auth.auth().currentUser,
                      TermsAgreementStore().needsAgreement(accountID: user.uid, isAnonymous: user.isAnonymous) else { return }
                agreementAccount = TermsAgreementAccount(id: user.uid)
            }
            .fullScreenCover(item: $agreementAccount) { account in
                SkyLinkAgreementView(account: account, onFinish: { agreementAccount = nil })
            }
            .onAppear {
                guard listener == nil else { return }
                listener = Auth.auth().addStateDidChangeListener { _, user in
                    signedIn = user != nil && user?.isAnonymous == false
                    accountEmail = user?.email ?? "Signed in"
                }
            }
            .onDisappear {
                if let listener { Auth.auth().removeStateDidChangeListener(listener) }
                listener = nil
            }
            .alert("SkyLink Account", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("OK") { message = nil }
            } message: { Text(message ?? "") }
        }
    }

    private func signOut() {
        do { try Auth.auth().signOut() }
        catch { message = error.localizedDescription }
    }
}
