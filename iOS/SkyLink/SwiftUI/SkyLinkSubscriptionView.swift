import SwiftUI
import StoreKit
import Lottie

struct SkyLinkSubscriptionView: View {
    var onClose: (() -> Void)? = nil
    @Environment(\.dismiss) private var dismiss
    @State private var products: [Product] = []
    @State private var selectedID = SubscriptionTier.yearly.productID
    @State private var busy = false
    @State private var loading = true
    @State private var trialText: String?
    @State private var message: String?
    @State private var loadError: String?
    private let tiers: [SubscriptionTier] = [.weekly, .monthly, .yearly]

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                SkyLinkTheme.blue.ignoresSafeArea()
                VStack(spacing: 0) {
                    HStack {
                        Button { close() } label: {
                            Image(systemName: "xmark").font(.system(size: 15, weight: .bold))
                                .frame(width: 44, height: 44)
                                .background(Color.red, in: RoundedRectangle(cornerRadius: 14))
                        }.accessibilityLabel("Close")
                        Spacer()
                        Button("Restore") { Task { await restore() } }
                            .font(SkyLinkTheme.font(16, bold: true))
                    }.foregroundStyle(.white).disabled(busy)
                        .padding(.horizontal, 24).padding(.top, 10).padding(.bottom, 16)
                    ScrollView {
                        Group {
                            if geometry.size.width > 850 && geometry.size.width > geometry.size.height {
                                HStack(alignment: .center, spacing: 36) {
                                    featureCard.frame(maxWidth: .infinity)
                                    purchasePanel.frame(maxWidth: .infinity)
                                }
                            } else {
                                VStack(spacing: 16) {
                                    featureCard
                                    trialDisclosure
                                }
                            }
                        }
                        .padding(.horizontal, 24).padding(.bottom, 12)
                        .frame(maxWidth: 1100)
                        .frame(maxWidth: .infinity)
                    }
                    .safeAreaInset(edge: .bottom, spacing: 0) {
                        if !(geometry.size.width > 850 && geometry.size.width > geometry.size.height) {
                            VStack(spacing: 12) {
                                planCards
                                priceStatus
                                purchaseControls
                            }
                                .frame(maxWidth: 1100)
                                .padding(.horizontal, 24)
                                .padding(.top, 12)
                                .padding(.bottom, 8)
                                .background(SkyLinkTheme.blue)
                        }
                    }
                }
            }
        }
        .preferredColorScheme(.light)
        .interactiveDismissDisabled(busy)
        .task { await load() }
        .task(id: products.map(\.id) + [selectedID]) {
            trialText = nil
            guard let product = products.first(where: { $0.id == selectedID }),
                  let subscription = product.subscription,
                  let offer = subscription.introductoryOffer,
                  offer.paymentMode == .freeTrial,
                  await subscription.isEligibleForIntroOffer,
                  !Task.isCancelled else { return }
            let period = offer.period
            let unit: String
            switch period.unit {
            case .day: unit = period.value == 1 ? "day" : "days"
            case .week: unit = period.value == 1 ? "week" : "weeks"
            case .month: unit = period.value == 1 ? "month" : "months"
            case .year: unit = period.value == 1 ? "year" : "years"
            @unknown default: return
            }
            trialText = "Free for \(period.value) \(unit), then \(product.displayPrice) per billing period."
        }
        .alert("SkyLink Premium", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK") { message = nil }
        } message: { Text(message ?? "") }
    }

    private var featureCard: some View {
        VStack(spacing: 24) {
            Text(SkyLinkAssets.Text.stayAnonymousOnlineKey)
                .font(SkyLinkTheme.font(26, bold: true)).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .layoutPriority(1)
            Text(SkyLinkAssets.Text.subTitleTextKey)
                .font(SkyLinkTheme.font(13)).foregroundStyle(SkyLinkTheme.muted).multilineTextAlignment(.center)
            VStack(alignment: .leading, spacing: 24) {
                feature("lock.shield", SkyLinkAssets.Text.secureYourConnectionKey)
                feature("eye.slash", SkyLinkAssets.Text.hideYourIPKey)
                feature("bolt", SkyLinkAssets.Text.fastLowKey)
                feature("globe", SkyLinkAssets.Text.accessContentKey)
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
        .foregroundStyle(SkyLinkTheme.ink).padding(28)
        .frame(maxWidth: .infinity)
        .background {
            ZStack {
                Color.white
                SkyLinkStarBackground().opacity(0.65).allowsHitTesting(false).accessibilityHidden(true)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .shadow(color: .black.opacity(0.14), radius: 12, y: 6)
    }

    private func feature(_ icon: String, _ text: String) -> some View {
        HStack(spacing: 18) {
            Image(systemName: icon).font(.system(size: 24)).foregroundStyle(SkyLinkTheme.blue).frame(width: 28)
            Text(text).font(SkyLinkTheme.font(14)).fixedSize(horizontal: false, vertical: true)
        }
    }

    private var purchasePanel: some View {
        VStack(spacing: 16) {
            trialDisclosure
            planCards
            priceStatus
            purchaseControls
        }
    }

    private var planCards: some View {
        HStack(spacing: 12) {
            ForEach(tiers, id: \.productID) { tier in
                planCard(tier)
            }
        }
    }

    @ViewBuilder private var trialDisclosure: some View {
        if let trialText {
            Label(trialText, systemImage: "gift")
                .font(SkyLinkTheme.font(13)).foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var priceStatus: some View {
        Group {
            if loading {
                ProgressView("Loading App Store prices…").tint(.white).foregroundStyle(.white)
                    .font(SkyLinkTheme.font(12))
            } else if let loadError {
                VStack(spacing: 8) {
                    Text(loadError).font(SkyLinkTheme.font(12)).multilineTextAlignment(.center)
                    Button("Try again") { Task { await load() } }
                        .font(SkyLinkTheme.font(13, bold: true)).underline().disabled(busy)
                }.foregroundStyle(.white.opacity(0.9))
            }
        }
    }

    private var purchaseControls: some View {
        VStack(spacing: 12) {
            Button { Task { await purchase() } } label: {
                HStack {
                    if busy { ProgressView().tint(SkyLinkTheme.blue) }
                    Text("Continue").font(SkyLinkTheme.font(18, bold: true))
                }
                .foregroundStyle(SkyLinkTheme.blue)
                .frame(maxWidth: .infinity).frame(minHeight: 56)
                .background(Color.white.opacity(canPurchase ? 1 : 0.7), in: Capsule())
            }.buttonStyle(.plain).disabled(!canPurchase)
            Text("Subscriptions renew automatically unless cancelled in your App Store account settings.")
                .font(SkyLinkTheme.font(11)).foregroundStyle(.white.opacity(0.85))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                if let url = URL(string: SkyLinkAssets.URLS.SubscriptionPage.termOfUse) {
                    Link(SkyLinkAssets.Text.termOfUseKey, destination: url)
                }
                Spacer()
                if let url = URL(string: SkyLinkAssets.URLS.SubscriptionPage.privacyPolicy) {
                    Link(SkyLinkAssets.Text.privacyPolicyKey, destination: url)
                }
            }.font(SkyLinkTheme.font(12, bold: true)).foregroundStyle(.white)
        }
    }

    private var canPurchase: Bool {
        !busy && !loading && products.contains(where: { $0.id == selectedID })
    }

    private func planCard(_ tier: SubscriptionTier) -> some View {
        let product = products.first { $0.id == tier.productID }
        let selected = selectedID == tier.productID
        return Button { selectedID = tier.productID } label: {
            VStack(spacing: 12) {
                Text(tier.title).font(SkyLinkTheme.font(16, bold: true))
                Rectangle().fill(Color.gray.opacity(0.18)).frame(height: 1)
                Text(product?.displayPrice ?? (loading ? "Loading…" : "Unavailable"))
                    .font(SkyLinkTheme.font(product == nil ? 11 : 16))
                    .lineLimit(1).minimumScaleFactor(0.7)
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 20)).foregroundStyle(selected ? SkyLinkTheme.blue : Color.gray.opacity(0.5))
            }
            .foregroundStyle(SkyLinkTheme.ink)
            .frame(maxWidth: .infinity).padding(.horizontal, 10).padding(.vertical, 16)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 20))
            .overlay {
                RoundedRectangle(cornerRadius: 20)
                    .strokeBorder(selected ? SkyLinkTheme.purple : Color.gray.opacity(0.2), lineWidth: selected ? 3 : 1)
            }
        }.buttonStyle(.plain).disabled(busy)
    }

    private func close() {
        if let onClose { onClose() } else { dismiss() }
    }

    @MainActor private func load() async {
        loading = true
        loadError = nil
        defer { loading = false }
        do {
            products = try await Product.products(for: tiers.map(\.productID))
            if products.isEmpty { loadError = "App Store prices could not be loaded. Check your connection and try again." }
            if !products.contains(where: { $0.id == selectedID }), let first = products.first { selectedID = first.id }
        } catch { loadError = error.localizedDescription }
    }

    @MainActor private func purchase() async {
        guard let tier = tiers.first(where: { $0.productID == selectedID }), !busy else { return }
        busy = true
        defer { busy = false }
        switch await SubscriptionManager.shared.purchase(tier: tier) {
        case .success: close()
        case .cancelled: break
        case .pending: message = "Your purchase is awaiting approval."
        case .failed(let error): message = error.localizedDescription
        }
    }

    @MainActor private func restore() async {
        busy = true
        defer { busy = false }
        if await SubscriptionManager.shared.restorePurchases() { close() }
        else { message = "No active subscription could be restored. Please check your App Store account and try again." }
    }
}

private struct SkyLinkStarBackground: UIViewRepresentable {
    func makeUIView(context: Context) -> LottieAnimationView {
        let view = LottieAnimationView(name: "stars")
        view.loopMode = .autoReverse
        view.animationSpeed = 0.4
        view.contentMode = .scaleAspectFill
        view.backgroundBehavior = .pauseAndRestore
        view.play()
        return view
    }
    func updateUIView(_ view: LottieAnimationView, context: Context) {}
}
