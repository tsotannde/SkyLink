//
//  VPNManager.swift
//  SkyLink
//
//  Created by Adebayo Sotannde on 10/24/25.
//

import Foundation
import NetworkExtension

@MainActor
final class VPNManager
{
    static let shared = VPNManager()
    
    init(){}

    private var manager: NETunnelProviderManager?
    private var operationID = UUID()
    private var stopRequested = false

    private func checkOperation(_ id: UUID) throws {
        try Task.checkCancellation()
        guard operationID == id, !stopRequested else { throw CancellationError() }
    }

    func startTunnel()
    {
        print("[VPN Manager] Starting tunnel in background...")
        Task.detached(priority: .userInitiated)
        {
            do { try await self.startTunnelAsync() } catch is CancellationError {
                // A location change intentionally cancelled this attempt.
            } catch {
                await MainActor.run { NotificationCenter.default.post(name: .vpnDisconnected, object: nil) }
            }
        }
    }

    func startTunnelAsync() async throws
    {
        if stopRequested, let status = manager?.connection.status,
           status != .disconnected && status != .invalid { throw TunnelError.stopping }
        let id = UUID()
        operationID = id
        stopRequested = false
        do {
            print("[VPNManager] Starting tunnel...")

            //loads the server that will be used for connecting
            guard let server = await ConfigurationManager.shared.getExistingOrSelectServer() else
            {
                throw TunnelError.noServer
            }
            
            try checkOperation(id)

            //Req to make a request to firebase ie what server to send a request to
            guard let serverIP = server.publicIP else
            {
                throw TunnelError.invalidServer
            }

            guard let privateKey = KeyManager.shared.getPrivateKey(), let publicKey = KeyManager.shared.getPublicKey() else
            {
                throw TunnelError.missingKeys
            }

            //Send a Request to Firebase, Response is here
            let response = try await FirebaseRequestManager.shared.sendRequest( serverIP: serverIP, serverPort: server.port ?? 5000, publicKey: publicKey)

            try checkOperation(id)
            print("[VPNManager] Creating VPN configuration...")
            let wgQuickConfig = """
            [Interface]
            PrivateKey = \(privateKey)
            Address = \(response.ip)/32
            DNS = 1.1.1.1

            [Peer]
            PublicKey = \(response.publicKey)
            Endpoint = \(server.publicIP ?? "0.0.0.0"):\(response.port)
            AllowedIPs = 0.0.0.0/0
            PersistentKeepalive = 25
            """

            let tunnelManager = try await self.loadOrCreateTunnelProvider()
            try checkOperation(id)
            self.manager = tunnelManager
            tunnelManager.protocolConfiguration = self.makeProtocolConfig(wgQuickConfig: wgQuickConfig)
            tunnelManager.localizedDescription = "SkyLink VPN" //Name that appears in VPN Settings
            tunnelManager.isEnabled = true
            try await tunnelManager.saveToPreferences()
            try checkOperation(id)
            try await tunnelManager.loadFromPreferences()
            try checkOperation(id)

            self.manager = tunnelManager
            try tunnelManager.connection.startVPNTunnel()

        }
        catch
        {
            guard operationID == id, !stopRequested else { throw CancellationError() }
            print("[VPNManager] Failed to start tunnel: \(error.localizedDescription)")
            throw error

        }
    }
    
    
    func stopTunnel() {
        let id = UUID()
        operationID = id
        stopRequested = true
        manager?.connection.stopVPNTunnel()
        Task { try? await stopLoadedTunnels(operation: id) }
    }

    func stopTunnelAsync() async throws {
        let id = UUID()
        operationID = id
        stopRequested = true
        manager?.connection.stopVPNTunnel()
        try await stopLoadedTunnels(operation: id)
    }

    private func stopLoadedTunnels(operation: UUID) async throws {
        let managers = try await NETunnelProviderManager.loadAllFromPreferences()
        guard operationID == operation else { return }
        let owned = managers.filter(ownsTunnel)
        if manager == nil { manager = owned.first }
        for tunnel in owned { tunnel.connection.stopVPNTunnel() }
    }

    private func ownsTunnel(_ manager: NETunnelProviderManager) -> Bool {
        (manager.protocolConfiguration as? NETunnelProviderProtocol)?.providerBundleIdentifier == SkyLinkAssets.Extensions.shared
    }

    /// Retain the connection object so its status notifications and connectedDate stay current.
    func connectionStatus() async -> NEVPNStatus {
        if stopRequested { return .disconnected }
        if let manager { return manager.connection.status }
        do {
            let managers = try await NETunnelProviderManager.loadAllFromPreferences()
            if stopRequested { return .disconnected }
            // Prefer an active SkyLink profile if an older duplicate profile exists.
            if let manager { return manager.connection.status }
            let owned = managers.filter(ownsTunnel)
            manager = owned.first(where: {
                [.connected, .connecting, .reasserting, .disconnecting].contains($0.connection.status)
            }) ?? owned.first
            return manager?.connection.status ?? .disconnected
        } catch { return .invalid }
    }

    var connectedDate: Date? { manager?.connection.connectedDate }

    enum TunnelError: LocalizedError {
        case noServer, invalidServer, missingKeys, stopping
        var errorDescription: String? {
            switch self {
            case .stopping: return "The previous VPN connection is stopping. Please try again in a moment."
            case .noServer: return "No available server was found. Please choose another location."
            case .invalidServer: return "This server has no connection address. Please choose another location."
            case .missingKeys: return "VPN keys are missing. Please restart SkyLink."
            }
        }
    }

    // MARK: - Helpers
    private func loadOrCreateTunnelProvider() async throws -> NETunnelProviderManager
    {
        let managers = try await NETunnelProviderManager.loadAllFromPreferences()

        if let existing = managers.first(where: ownsTunnel)
        {
            return existing //Reused existing config
        }

        let newManager = NETunnelProviderManager()
        newManager.protocolConfiguration = makeProtocolConfig(wgQuickConfig: "")
        newManager.isEnabled = true
        return newManager
    }

    private func makeProtocolConfig(wgQuickConfig: String) -> NETunnelProviderProtocol
    {
        let proto = NETunnelProviderProtocol()
        proto.providerBundleIdentifier = SkyLinkAssets.Extensions.shared
        proto.serverAddress = "SkyLink VPN"
        proto.providerConfiguration = ["wgQuickConfig": wgQuickConfig]
        return proto
    }
}

// MARK: - VPN Status Check
extension VPNManager
{

    
    func isConnectedToVPN() async -> Bool {
        let connected = await connectionStatus() == .connected
        UserDefaults.standard.set(connected ? "connected" : "disconnected", forKey: SkyLinkAssets.AppKeys.UserDefaults.vpnState)
        return connected
    }
}
