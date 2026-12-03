//
//  OriginalHomeViewController.swift
//  SkyLink
//
//  Created by Adebayo Sotannde on 10/22/25.
//

import UIKit
import SwiftUI
import NetworkExtension
import CoreFoundation

class OriginalHomeViewController: UIViewController
{
    // MARK: - UI Components
    internal let gridButton = createGridButton()
    internal let notSubscribedButton = createNotSubscribedButton()
    internal let  subscribedButton = createSubscribedButtons()
    internal let downloadCard = createDownloadCard()
    internal let uploadCard = createUploadCard()
    internal let connectionStatusView = ConnectionStatusView()
    internal let selectedServerView = SelectedServer()
    internal let powerButtonView = PowerButtonView()
    internal let privacyTagsView = UIStackView()
    private var connectionCheckTimer: Timer?
    private var lastVPNStatus: NEVPNStatus?
    internal var isChangingTunnel = false
    internal var connectionActionID = UUID()
    
    let subscribeVC = SubscribeViewController()
    
    override func viewDidLoad()
    {
        super.viewDidLoad()

        hideNavigationBar()
        setBackgroundColor()
        constructUserInterface()
        gridButton.accessibilityLabel = "Settings and account"
        gridButton.addTarget(self, action: #selector(openSettings), for: .touchUpInside)
        
        updatePremiumButon()
        monitorNotifications()
        startTimer()
    }

    @objc private func openSettings() {
        let controller = SkyLinkSettingsController()
        NavigationManager.shared.navigate(to: controller, on: navigationController, clearStack: false)
    }
    
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        // Preserve the original controls on compact displays instead of overlapping them.
        let statsBottom = downloadCard.convert(downloadCard.bounds, to: view).maxY
        privacyTagsView.isHidden = powerButtonView.frame.minY - statsBottom < 48
    }

    deinit
    {
        connectionCheckTimer?.invalidate()
        NotificationCenter.default.removeObserver(self)
    }
        
}

//MARK: - Timer
extension OriginalHomeViewController
{
    //MARK: - TIMER
    func startTimer() {
        checkConnectionState()
        guard connectionCheckTimer == nil else { return }
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            self?.checkConnectionState()
        }
        connectionCheckTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    func stopTimer() {
        connectionCheckTimer?.invalidate()
        connectionCheckTimer = nil
    }

    @objc func systemVPNStatusDidChange() { checkConnectionState() }

    internal func checkConnectionState() {
        Task { [weak self] in
            guard let self else { return }
            let actionID = self.connectionActionID
            let status = await VPNManager.shared.connectionStatus()
            guard self.connectionActionID == actionID else { return }
            // Setup can temporarily have no system tunnel yet. Never discard a connected event.
            if self.isChangingTunnel && (status == .disconnected || status == .invalid) { return }
            self.applyConnectionStatus(status, connectedAt: VPNManager.shared.connectedDate)
        }
    }

    internal func applyConnectionStatus(_ status: NEVPNStatus, connectedAt: Date? = nil) {
        guard lastVPNStatus != status else { return }
        lastVPNStatus = status
        let defaults = UserDefaults.standard
        let connected = status == .connected
        defaults.set(connected, forKey: SkyLinkAssets.AppKeys.UserDefaults.lastConnectionState)
        defaults.set(connected ? "connected" : "disconnected", forKey: SkyLinkAssets.AppKeys.UserDefaults.vpnState)
        if connected {
            let saved = defaults.object(forKey: SkyLinkAssets.AppKeys.UserDefaults.lastConnectedDate) as? Date
            defaults.set(connectedAt ?? saved ?? Date(), forKey: SkyLinkAssets.AppKeys.UserDefaults.lastConnectedDate)
        }
        switch status {
        case .connected:
            powerButtonView.setState(.connected)
            NotificationCenter.default.post(name: .vpnConnected, object: nil)
        case .connecting, .reasserting:
            powerButtonView.setState(.connecting)
            NotificationCenter.default.post(name: .vpnConnecting, object: nil)
        case .disconnecting:
            powerButtonView.setState(.disconnecting)
            NotificationCenter.default.post(name: .vpnDisconnecting, object: nil)
        default:
            powerButtonView.setState(.disconnected)
            NotificationCenter.default.post(name: .vpnDisconnected, object: nil)
        }
    }
}
