//
//  Home+Functions.swift
//  SkyLink
//
//  Created by Adebayo Sotannde on 11/21/25.
//

import UIKit
import NetworkExtension

//MARK: - Notifications
extension OriginalHomeViewController
{
    internal func monitorNotifications()
    {
        NotificationCenter.default.addObserver(self, selector: #selector(systemVPNStatusDidChange), name: .NEVPNStatusDidChange, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(appWillEnterForeground), name: UIApplication.didBecomeActiveNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(locationDidChange), name: .vpnLocationChanged, object: nil)
        // VPN state changes are applied centrally.
        NotificationCenter.default.addObserver(self, selector: #selector(showSubscriptionPage), name: .showSubscriptionPage, object: nil)
        
        //LifeCycle
        NotificationCenter.default.addObserver(self,selector: #selector(appDidEnterBackground),name: UIApplication.didEnterBackgroundNotification,object: nil)
        NotificationCenter.default.addObserver(self,selector: #selector(appWillEnterForeground),name: UIApplication.willEnterForegroundNotification,object: nil)
        
        //Subscription Status
        NotificationCenter.default.addObserver(self,selector: #selector(subscriptionStatusUpdated),name: .subscriptionStatusChanged,object: nil)
    }
}

//MARK: - Notifincation - VPN State Function
extension OriginalHomeViewController
{
    @objc internal func showSubscriptionPage()
    {
        NavigationManager.shared.navigate(to: subscribeVC,on: navigationController,clearStack: false, animation: .push(direction: .left))
    }
   
    @objc internal func handleVPNDidConnect()
    {
        DispatchQueue.main.async
        {
            self.powerButtonView.setState(.connected)
        }
    }
    
    @objc internal func handleVPNDidDisconnect()
    {
        DispatchQueue.main.async
        {
            self.powerButtonView.setState(.disconnected)
        }
    }
    
    @objc internal func handleVPNIsConnecting()
    {
        DispatchQueue.main.async
        {
            self.powerButtonView.setState(.connecting)
        }
    }
    
    @objc internal func handleVPNIsDisconnecting()
    {
        DispatchQueue.main.async {
            self.powerButtonView.setState(.disconnecting)
        }
    }
    

}

//MARK: - Notifincation - LifeCycle
extension OriginalHomeViewController
{
@objc private func appDidEnterBackground()
{
    stopTimer()
}

@objc private func appWillEnterForeground()
{
    startTimer()
}
}

//MARK: - Direct User Interaction Functons
extension OriginalHomeViewController
{
    @objc internal func premiumButtonTapped()
    {
       
        if SubscriptionManager.shared.isSubscribed()
        {
            let title = SkyLinkAssets.Text.alreadySubscribedKey
            let message = SkyLinkAssets.Text.youAreAlreadySubscribedKey
            SkyLinkAssets.Alerts.showAlert(from: self, title: title, message: message)
        }
        else
        {
            NavigationManager.shared.navigate(to: subscribeVC, on: self.navigationController, clearStack: false,animation: .push(direction: .left))
        }
        
        
        
       
        
    }
    
    @objc internal func selectedServerTapped()
    {
        let viewController = ServerSelectionViewController()
        
        if let sheet = viewController.sheetPresentationController
        {
            sheet.detents = [.medium(), .large()]
            sheet.prefersGrabberVisible = true
            
            // Make it appear at the top
            sheet.prefersEdgeAttachedInCompactHeight = true
            sheet.widthFollowsPreferredContentSizeWhenEdgeAttached = true
            sheet.prefersScrollingExpandsWhenScrolledToEdge = false
        }
        
       
        present(viewController, animated: true, completion: nil)
    }
    

    @objc internal func locationDidChange() {
        connectionActionID = UUID()
        isChangingTunnel = false
        powerButtonView.isUserInteractionEnabled = true
        applyConnectionStatus(.disconnected)
    }

    @objc internal func powerButtonTapped() {
        guard !isChangingTunnel else { return }
        let actionID = UUID()
        connectionActionID = actionID
        isChangingTunnel = true
        powerButtonView.isUserInteractionEnabled = false
        Task {
            defer {
                if self.connectionActionID == actionID {
                    self.isChangingTunnel = false
                    self.powerButtonView.isUserInteractionEnabled = true
                    self.checkConnectionState()
                }
            }
            let status = await VPNManager.shared.connectionStatus()
            guard self.connectionActionID == actionID else { return }
            guard status == .connected || status == .disconnected || status == .invalid else { return }
            do {
                if status == .connected {
                    self.applyConnectionStatus(.disconnecting)
                    try await VPNManager.shared.stopTunnelAsync()
                } else {
                    self.applyConnectionStatus(.connecting)
                    try await VPNManager.shared.startTunnelAsync()
                }
            } catch {
                guard self.connectionActionID == actionID, !(error is CancellationError) else { return }
                self.applyConnectionStatus(.disconnected)
                SkyLinkAssets.Alerts.showAlert(from: self, title: "VPN connection", message: error.localizedDescription)
            }
        }
    }

    @objc internal func subscriptionStatusUpdated ()
    {
        updatePremiumButon()
    }
}

//MARK: -
extension OriginalHomeViewController
{
    internal  func updatePremiumButon()
    {
        //Remove Exsiting targets to avoid stacking
        notSubscribedButton.removeTarget(nil, action: nil, for: .touchUpInside)
        subscribedButton.removeTarget(nil, action: nil, for: .touchUpInside)
        
        //add or re-add target
        notSubscribedButton.addTarget(self,action: #selector(premiumButtonTapped),for: .touchUpInside)
        subscribedButton.addTarget(self,action: #selector(premiumButtonTapped),for: .touchUpInside)
        
        if SubscriptionManager.shared.isSubscribed()
        {
            notSubscribedButton.isHidden = true
            subscribedButton.isHidden = false
               
        }
        else
        {
            notSubscribedButton.isHidden = false
            subscribedButton.isHidden = true
        }
    }
}


