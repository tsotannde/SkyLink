import Foundation

enum NEVPNStatus { case invalid, disconnected, connecting, connected, reasserting, disconnecting }
class NEVPNProtocol {}
class NETunnelProviderProtocol: NEVPNProtocol {
    var providerBundleIdentifier: String?
    var serverAddress: String?
    var providerConfiguration: [String: Any]?
}
@MainActor class Connection {
    var status = NEVPNStatus.disconnected
    var connectedDate: Date?
    var starts = 0
    var stops = 0
    func startVPNTunnel() throws { starts += 1; status = .connecting }
    func stopVPNTunnel() { stops += 1; status = .disconnected }
}
@MainActor class NETunnelProviderManager {
    static var profiles: [NETunnelProviderManager] = []
    static var saveGate: CheckedContinuation<Void, Never>?
    static var pauseSave = false
    var protocolConfiguration: NEVPNProtocol?
    var localizedDescription: String?
    var isEnabled = false
    let connection = Connection()
    static func loadAllFromPreferences() async throws -> [NETunnelProviderManager] { profiles }
    func saveToPreferences() async throws {
        if Self.pauseSave { await withCheckedContinuation { Self.saveGate = $0 } }
    }
    func loadFromPreferences() async throws {}
}
struct Server { let publicIP: String?; let port: Int?; let allowNewConnection: Bool? }
@MainActor final class ConfigurationManager {
    static let shared = ConfigurationManager()
    var selected = Server(publicIP: "192.0.2.1", port: 51000, allowNewConnection: true)
    func getExistingOrSelectServer() async -> Server? { selected }
}
@MainActor final class KeyManager {
    static let shared = KeyManager()
    func getPrivateKey() -> String? { "test-private" }
    func getPublicKey() -> String? { "test-public" }
}
struct Response { let ip = "10.66.0.2"; let publicKey = "server-public"; let port = 51820 }
@MainActor final class FirebaseRequestManager {
    static let shared = FirebaseRequestManager()
    var gate: CheckedContinuation<Response, Never>?
    var pause = true
    var requests = 0
    func sendRequest(serverIP: String, serverPort: Int, publicKey: String) async throws -> Response {
        requests += 1
        if pause { return await withCheckedContinuation { gate = $0 } }
        return Response()
    }
}
enum SkyLinkAssets {
    enum Extensions { static let shared = "test.extension" }
    enum AppKeys { enum UserDefaults { static let vpnState = "test-vpn-state" } }
}
extension Notification.Name { static let vpnDisconnected = Notification.Name("testDisconnected") }
