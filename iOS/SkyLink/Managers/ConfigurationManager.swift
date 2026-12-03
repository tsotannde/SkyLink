//
//  ConfigurationManager.swift
//  SkyLink
//
//  Created by Adebayo Sotannde on 10/22/25.
//

import Foundation

final class ConfigurationManager
{

    static let shared = ConfigurationManager()
    private let firebaseURL = "https://vpn-se-default-rtdb.firebaseio.com/servers.json"
    private init() {}

    public var freeServers: [Server] = []
    public var premiumServers: [Server] = []
    
}

//MARK: - Fetch Servers either from Firebase or Cache
extension ConfigurationManager
{
    func fetchServerFromFireBase() async throws
    {
        guard let url = URL(string: firebaseURL) else
        {
            throw URLError(.badURL)
        }
        
        let (data, response) = try await URLSession.shared.data(from: url)
        guard let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode) else {
            throw URLError(.badServerResponse)
        }
        // Only the public directory is readable; retain the cache's existing wrapped format.
        let servers = try JSONDecoder().decode([String: Country].self, from: data)
        let cachedData = try JSONEncoder().encode(ServerDatabase(servers: servers))
        AppLoggerManager.shared.log("Fetched public server directory")
        UserDefaults.standard.set(cachedData, forKey: SkyLinkAssets.AppKeys.UserDefaults.cachedServerJSON)
    }
    
    func loadCachedServers() async throws
    {
        AppLoggerManager.shared.log("[ConfigManager] Retrieving cached server JSON")

        guard let data = UserDefaults.standard.data(forKey: SkyLinkAssets.AppKeys.UserDefaults.cachedServerJSON) else
        {
            AppLoggerManager.shared.log("[ConfigurationManager] No cached server JSON found")
            throw URLError(.fileDoesNotExist)
        }

        // Validate before storing the decoded server pools.
        _ = try JSONDecoder().decode(ServerDatabase.self, from: data)
        // Decode and store servers
        freeServers = getFreeServers(with: data)
        premiumServers = getPaidServers(with: data)

        AppLoggerManager.shared.log("[ConfigurationManager] Loaded \(freeServers.count) free servers and \(premiumServers.count) premium servers")
    }
}
//MARK: - Organize the Servers
extension ConfigurationManager
{
    private func getFreeServers(with jsonData: Data) -> [Server]
    {
        guard let decoded = try? JSONDecoder().decode(ServerDatabase.self, from: jsonData) else
        {
            print("Failed to decode server database for free servers.")
            return []
        }

        let servers = decoded.servers.flatMap
        { (_, country) in
            country.servers.compactMap
            { (_, server) in
                server.requiresSubscription == false ? server : nil
            }
        }
        return servers
    }

    private func getPaidServers(with jsonData: Data) -> [Server]
    {
        guard let decoded = try? JSONDecoder().decode(ServerDatabase.self, from: jsonData) else
        {
            print("Failed to decode server database for paid servers.")
            return []
        }

        let servers = decoded.servers.flatMap
        { (_, country) in
            country.servers.compactMap
            { (_, server) in
                server.requiresSubscription == true ? server : nil
            }
        }
        return servers
    }
}

// MARK: - Server Selection & Persistence
extension ConfigurationManager
{
    func getExistingOrSelectServer() async -> Server?
    {
        await SubscriptionManager.shared.refreshEntitlements()
        // Resolve saved selections against the current directory, never a stale node snapshot.
        do {
            try await loadCachedServers()
        } catch {
            AppLoggerManager.shared.log("Failed to load servers: \(error)")
            return nil
        }

        let isSubscribed = SubscriptionManager.shared.isSubcribed()
        let availableServers = (isSubscribed ? premiumServers + freeServers : freeServers).filter {
            $0.allowNewConnection != false && $0.publicIP != nil
        }
        if let data = UserDefaults.standard.data(forKey: SkyLinkAssets.AppKeys.UserDefaults.currentServer),
           let savedServer = try? JSONDecoder().decode(Server.self, from: data),
           let currentServer = availableServers.first(where: { $0.name == savedServer.name }) {
            saveSelectedServer(currentServer)
            return currentServer
        }
        // A removed or inaccessible location must not survive as the next connection target.
        UserDefaults.standard.removeObject(forKey: SkyLinkAssets.AppKeys.UserDefaults.currentServer)

        guard let selectedServer = availableServers.randomElement() else {
            AppLoggerManager.shared.log("No servers available for selection.")
            return nil
        }

        // Step 5: Save selected server to UserDefaults
        saveSelectedServer(selectedServer)
    
        
        // Step 6: Return the selected server
        return selectedServer
    }
    
    //Called External to save the selected server into user defualts
    func saveSelectedServer(_ server: Server)
    {
        if let data = try? JSONEncoder().encode(server)
        {
            UserDefaults.standard.set(data, forKey: SkyLinkAssets.AppKeys.UserDefaults.currentServer)
            AppLoggerManager.shared.log("Saved selected server: \(server.name)")
            NotificationCenter.default.post(name: .serverDidUpdate, object: server) //post notification for other classes to respond accordingly
            
        }
    }
    
    // ConfigurationManager.swift

    func syncInitialVPNState(_ isConnected: Bool) {
        AppLoggerManager.shared.log(
            "[Config] Syncing initial VPN state = \(isConnected)"
        )

        UserDefaults.standard.set(
            isConnected,
            forKey: SkyLinkAssets.AppKeys.UserDefaults.lastConnectionState
        )

        if !isConnected {
            UserDefaults.standard.removeObject(
                forKey: SkyLinkAssets.AppKeys.UserDefaults.lastConnectedDate
            )
        }
    }
    
}
