import UIKit

final class ConnectionStatusView: UIView {
    private let statusLabel = UILabel()
    private let timerLabel = UILabel()
    private var timer: Timer?
    private var startTime: Date?

    override init(frame: CGRect) {
        super.init(frame: frame)
        setupView()
        registerNotifications()
        if UserDefaults.standard.bool(forKey: SkyLinkAssets.AppKeys.UserDefaults.lastConnectionState) {
            vpnConnected()
        } else { vpnDisconnected() }
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupView()
        registerNotifications()
    }

    deinit {
        timer?.invalidate()
        NotificationCenter.default.removeObserver(self)
    }

    private func setupView() {
        statusLabel.textColor = SkyLinkAssets.Colors.softWhite
        statusLabel.font = SkyLinkAssets.Fonts.semiBold(ofSize: 16)
        timerLabel.textColor = SkyLinkAssets.Colors.softWhite
        timerLabel.font = SkyLinkAssets.Fonts.semiBold(ofSize: 14)
        timerLabel.text = "00:00:00"
        timerLabel.accessibilityLabel = "Connection duration"
        let stack = UIStackView(arrangedSubviews: [statusLabel, timerLabel])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor)
        ])
    }

    private func startTimer() {
        let defaults = UserDefaults.standard
        startTime = defaults.object(forKey: SkyLinkAssets.AppKeys.UserDefaults.lastConnectedDate) as? Date ?? Date()
        defaults.set(startTime, forKey: SkyLinkAssets.AppKeys.UserDefaults.lastConnectedDate)
        updateElapsedTime()
        guard timer == nil else { return }
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.updateElapsedTime() }
        self.timer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func updateElapsedTime() {
        guard let startTime else { return }
        let elapsed = max(0, Int(Date().timeIntervalSince(startTime)))
        timerLabel.text = String(format: "%02d:%02d:%02d", elapsed / 3600, elapsed % 3600 / 60, elapsed % 60)
    }

    @objc private func pauseTimer() {
        timer?.invalidate()
        timer = nil
    }

    @objc private func resumeTimer() {
        if UserDefaults.standard.bool(forKey: SkyLinkAssets.AppKeys.UserDefaults.lastConnectionState) {
            startTimer()
        }
    }

    private func registerNotifications() {
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(vpnConnected), name: .vpnConnected, object: nil)
        center.addObserver(self, selector: #selector(vpnDisconnected), name: .vpnDisconnected, object: nil)
        center.addObserver(self, selector: #selector(vpnConnecting), name: .vpnConnecting, object: nil)
        center.addObserver(self, selector: #selector(vpnDisconnecting), name: .vpnDisconnecting, object: nil)
        center.addObserver(self, selector: #selector(pauseTimer), name: UIApplication.didEnterBackgroundNotification, object: nil)
        center.addObserver(self, selector: #selector(resumeTimer), name: UIApplication.didBecomeActiveNotification, object: nil)
    }

    @objc private func vpnConnected() {
        statusLabel.text = SkyLinkAssets.Text.connectedKey
        startTimer()
    }

    @objc private func vpnDisconnected() {
        statusLabel.text = SkyLinkAssets.Text.disconnectedKey
        pauseTimer()
        startTime = nil
        UserDefaults.standard.removeObject(forKey: SkyLinkAssets.AppKeys.UserDefaults.lastConnectedDate)
        timerLabel.text = "00:00:00"
    }

    @objc private func vpnConnecting() { statusLabel.text = SkyLinkAssets.Text.connectingKey }
    @objc private func vpnDisconnecting() { statusLabel.text = SkyLinkAssets.Text.disconnectingKey }
}
