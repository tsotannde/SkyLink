import UIKit
import NetworkExtension
import Network

/// A compact summary of the system tunnel state, without node statistics.
final class ConnectionInfoView: UIView {
    private let shield = UIImageView()
    private let shieldBadge = UIView()
    private let titleLabel = UILabel()
    private let messageLabel = UILabel()
    private let eyebrow = UILabel()
    private let card = UIView()
    private let locationLabel = UILabel()
    private let ipLabel = UILabel()
    private let networkDetails = UIStackView()
    private var status: NEVPNStatus = .disconnected
    private var ipTask: Task<Void, Never>?
    private var ipRequestID = UUID()

    deinit { ipTask?.cancel() }

    override init(frame: CGRect) {
        super.init(frame: frame)
        setupView()
        setStatus(.disconnected)
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupView()
        setStatus(.disconnected)
    }

    private func setupView() {
        translatesAutoresizingMaskIntoConstraints = false
        card.backgroundColor = .white
        card.layer.cornerRadius = 22
        card.layer.cornerCurve = .continuous
        card.layer.borderWidth = 1
        card.layer.borderColor = UIColor.white.withAlphaComponent(0.65).cgColor
        card.translatesAutoresizingMaskIntoConstraints = false
        addSubview(card)
        layer.shadowColor = UIColor(red: 0.05, green: 0.15, blue: 0.26, alpha: 1).cgColor
        layer.shadowOpacity = 0.10
        layer.shadowRadius = 12
        layer.shadowOffset = CGSize(width: 0, height: 5)

        shieldBadge.layer.cornerRadius = 16
        shieldBadge.layer.cornerCurve = .continuous
        shieldBadge.translatesAutoresizingMaskIntoConstraints = false
        shield.contentMode = .scaleAspectFit
        shield.translatesAutoresizingMaskIntoConstraints = false
        shieldBadge.addSubview(shield)
        eyebrow.text = "CONNECTION STATUS"
        eyebrow.font = SkyLinkAssets.Fonts.semiBold(ofSize: 9)
        eyebrow.textColor = UIColor(red: 0.44, green: 0.51, blue: 0.59, alpha: 1)
        titleLabel.font = SkyLinkAssets.Fonts.semiBold(ofSize: 20)
        titleLabel.textColor = UIColor(red: 0.08, green: 0.16, blue: 0.23, alpha: 1)
        titleLabel.numberOfLines = 0
        titleLabel.setContentCompressionResistancePriority(.required, for: .vertical)
        let heading = UIStackView(arrangedSubviews: [eyebrow, titleLabel])
        heading.axis = .vertical
        heading.spacing = 4
        let headline = UIStackView(arrangedSubviews: [heading, shieldBadge])
        headline.axis = .horizontal
        headline.alignment = .center
        headline.spacing = 12

        messageLabel.font = SkyLinkAssets.Fonts.regular(ofSize: 12)
        messageLabel.textColor = UIColor(red: 0.36, green: 0.43, blue: 0.51, alpha: 1)
        messageLabel.numberOfLines = 0
        messageLabel.setContentCompressionResistancePriority(.required, for: .vertical)
        locationLabel.font = SkyLinkAssets.Fonts.semiBold(ofSize: 11)
        locationLabel.textColor = titleLabel.textColor
        locationLabel.numberOfLines = 1
        ipLabel.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        ipLabel.textColor = messageLabel.textColor
        ipLabel.numberOfLines = 2
        networkDetails.axis = .vertical
        networkDetails.spacing = 4
        networkDetails.addArrangedSubview(locationLabel)
        networkDetails.addArrangedSubview(ipLabel)
        networkDetails.isHidden = true
        let content = UIStackView(arrangedSubviews: [headline, messageLabel, networkDetails])
        content.axis = .vertical
        content.spacing = 8
        content.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(content)
        NSLayoutConstraint.activate([
            card.topAnchor.constraint(equalTo: topAnchor),
            card.bottomAnchor.constraint(equalTo: bottomAnchor),
            card.leadingAnchor.constraint(equalTo: leadingAnchor),
            card.trailingAnchor.constraint(equalTo: trailingAnchor),
            content.topAnchor.constraint(equalTo: card.topAnchor, constant: 18),
            content.bottomAnchor.constraint(lessThanOrEqualTo: card.bottomAnchor, constant: -18),
            content.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 20),
            content.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -20),
            shieldBadge.widthAnchor.constraint(equalToConstant: 50),
            shieldBadge.heightAnchor.constraint(equalToConstant: 50),
            shield.centerXAnchor.constraint(equalTo: shieldBadge.centerXAnchor),
            shield.centerYAnchor.constraint(equalTo: shieldBadge.centerYAnchor),
            shield.widthAnchor.constraint(equalToConstant: 26),
            shield.heightAnchor.constraint(equalToConstant: 30)
        ])
        isAccessibilityElement = true
        accessibilityLabel = "Connection status"
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        layer.shadowPath = UIBezierPath(roundedRect: bounds, cornerRadius: 22).cgPath
    }

    func setStatus(_ status: NEVPNStatus) {
        self.status = status
        ipTask?.cancel()
        ipRequestID = UUID()
        networkDetails.isHidden = status != .connected
        messageLabel.isHidden = status == .connected
        let accent: UIColor
        switch status {
        case .connected:
            shield.image = UIImage(systemName: "checkmark.shield.fill")
            accent = UIColor(red: 0.10, green: 0.58, blue: 0.36, alpha: 1)
            titleLabel.text = "VPN connected"
            messageLabel.text = "Your connection, with more privacy."
        case .connecting, .reasserting:
            shield.image = UIImage(systemName: "shield.lefthalf.filled")
            accent = SkyLinkAssets.Colors.Themes.primary ?? .systemBlue
            titleLabel.text = "Connecting…"
            messageLabel.text = "Setting up your VPN tunnel. We’ll update your status when it’s ready."
        case .disconnecting:
            shield.image = UIImage(systemName: "shield.fill")
            accent = .systemOrange
            titleLabel.text = "Disconnecting…"
            messageLabel.text = "Closing your VPN tunnel and returning to your regular connection."
        default:
            shield.image = UIImage(systemName: "exclamationmark.shield.fill")
            accent = UIColor(red: 0.82, green: 0.23, blue: 0.28, alpha: 1)
            titleLabel.text = "VPN disconnected"
            messageLabel.text = "Your VPN is off. Tap the power button to add privacy to your connection."
        }
        shield.tintColor = accent
        shieldBadge.backgroundColor = accent.withAlphaComponent(0.09)
        accessibilityValue = "\(titleLabel.text ?? ""). \(messageLabel.text ?? "")"
        if status == .connected { refreshNetworkDetails() }
    }

    func refreshNetworkDetails() {
        guard status == .connected else { return }
        if let data = UserDefaults.standard.data(forKey: SkyLinkAssets.AppKeys.UserDefaults.currentServer),
           let server = try? JSONDecoder().decode(Server.self, from: data) {
            let parts = [server.city, server.state, server.country].compactMap { $0 }.filter { !$0.isEmpty }
            locationLabel.text = parts.isEmpty ? "Selected VPN location" : parts.joined(separator: ", ")
        } else { locationLabel.text = "Selected VPN location" }
        ipLabel.text = "Public IP · Checking…"
        ipTask?.cancel()
        let requestID = UUID()
        ipRequestID = requestID
        ipTask = Task { [weak self] in
            let configuration = URLSessionConfiguration.ephemeral
            configuration.timeoutIntervalForRequest = 8
            configuration.timeoutIntervalForResource = 10
            configuration.urlCache = nil
            let session = URLSession(configuration: configuration)
            defer { session.invalidateAndCancel() }
            do {
                // Observe the address through the active route, never substitute
                // the configured server endpoint for an actual public-IP check.
                let (data, response) = try await session.data(from: URL(string: "https://api.ipify.org?format=json")!)
                struct Address: Decodable { let ip: String }
                guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
                let address = try JSONDecoder().decode(Address.self, from: data).ip
                guard IPv4Address(address) != nil || IPv6Address(address) != nil else { throw URLError(.cannotParseResponse) }
                guard !Task.isCancelled, let self, self.ipRequestID == requestID, self.status == .connected else { return }
                self.ipLabel.text = "Public IP · \(address)"
                self.accessibilityValue = "VPN connected. \(self.locationLabel.text ?? ""). Public IP \(address)."
            } catch {
                guard !Task.isCancelled, let self, self.ipRequestID == requestID, self.status == .connected else { return }
                self.ipLabel.text = "Public IP · Unavailable"
                self.accessibilityValue = "VPN connected. \(self.locationLabel.text ?? ""). Public IP unavailable."
            }
        }
    }
}
