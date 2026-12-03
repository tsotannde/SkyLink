import Foundation
@main struct Tests {
    @MainActor static func main() async throws {
        let profile = NETunnelProviderManager()
        let proto = NETunnelProviderProtocol()
        proto.providerBundleIdentifier = SkyLinkAssets.Extensions.shared
        profile.protocolConfiguration = proto
        NETunnelProviderManager.profiles = [profile]
        let vpn = VPNManager()
        let first = Task { try await vpn.startTunnelAsync() }
        while FirebaseRequestManager.shared.gate == nil { await Task.yield() }
        vpn.stopTunnel()
        FirebaseRequestManager.shared.gate?.resume(returning: Response())
        FirebaseRequestManager.shared.gate = nil
        do { try await first.value; fatalError("Cancelled request unexpectedly succeeded") }
        catch is CancellationError {}
        precondition(profile.connection.starts == 0)
        let cancelledStatus = await vpn.connectionStatus()
        precondition(cancelledStatus == .disconnected)
        FirebaseRequestManager.shared.pause = false
        NETunnelProviderManager.pauseSave = true
        let second = Task { try await vpn.startTunnelAsync() }
        while NETunnelProviderManager.saveGate == nil { await Task.yield() }
        try await vpn.stopTunnelAsync()
        NETunnelProviderManager.saveGate?.resume()
        NETunnelProviderManager.saveGate = nil
        do { try await second.value; fatalError("Preference save restarted cancelled tunnel") }
        catch is CancellationError {}
        precondition(profile.connection.starts == 0)
        NETunnelProviderManager.pauseSave = false
        try await vpn.startTunnelAsync()
        precondition(profile.connection.starts == 1)
        try await vpn.stopTunnelAsync()
        ConfigurationManager.shared.selected = Server(publicIP: "192.0.2.1", port: 51000, allowNewConnection: false)
        let requests = FirebaseRequestManager.shared.requests
        try await vpn.startTunnelAsync()
        precondition(FirebaseRequestManager.shared.requests == requests + 1)
        precondition(profile.connection.starts == 2)
        try await vpn.stopTunnelAsync()
        ConfigurationManager.shared.selected = Server(publicIP: "192.0.2.1", port: 51000, allowNewConnection: true)
        FirebaseRequestManager.shared.pause = true
        let obsolete = Task { try await vpn.startTunnelAsync() }
        while FirebaseRequestManager.shared.gate == nil { await Task.yield() }
        let oldResponse = FirebaseRequestManager.shared.gate
        FirebaseRequestManager.shared.gate = nil
        try await vpn.stopTunnelAsync()
        FirebaseRequestManager.shared.pause = false
        try await vpn.startTunnelAsync()
        oldResponse?.resume(returning: Response())
        do { try await obsolete.value; fatalError("Obsolete response succeeded after a new attempt") }
        catch is CancellationError {}
        precondition(profile.connection.starts == 3)
        let latestStatus = await vpn.connectionStatus()
        precondition(latestStatus == .connecting)
        try await vpn.stopTunnelAsync()
        print("PASS: late response cancelled; preference-save cancellation; fresh retry; explicit developer selection attempts connection; obsolete response cannot replace a new attempt")
    }
}
