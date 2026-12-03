//
//  PacketTunnelProvider.swift
//  network-extension
//
//  Created by Developer on 10/6/25.
//

import NetworkExtension
import WireGuardKit

enum PacketTunnelProviderError: String, Error
{
    case invalidProtocolConfiguration
    case cantParseWgQuickConfig
}

class PacketTunnelProvider: NEPacketTunnelProvider
{

    private var statsTimer: Timer?
    private var statsGeneration = UUID()
    private var statsRequestInFlight = false
    private var trafficSessionID = UUID().uuidString
    private var traffic = TrafficUsageAccumulator(usage: TrafficUsage.load(from: UserDefaults(suiteName: TrafficUsage.suiteName)))
    
    
    private lazy var adapter: WireGuardAdapter =
    {
        return WireGuardAdapter(with: self) { [weak self] _, message in
            self?.log(message)
        }
    }()

    func log(_ message: String)
    {
        NSLog("WireGuard Tunnel: %@\n", message)
    }

    override func startTunnel(options: [String : NSObject]?, completionHandler: @escaping (Error?) -> Void)
    {
        log("Starting tunnel")
        guard let protocolConfiguration = self.protocolConfiguration as? NETunnelProviderProtocol,
              let providerConfiguration = protocolConfiguration.providerConfiguration,
              let wgQuickConfig = providerConfiguration["wgQuickConfig"] as? String else
        {
            log("Invalid provider configuration")
            completionHandler(PacketTunnelProviderError.invalidProtocolConfiguration)
            return
        }

        guard let tunnelConfiguration = try? TunnelConfiguration(fromWgQuickConfig: wgQuickConfig) else
        {
            log("wg-quick config not parseable")
            completionHandler(PacketTunnelProviderError.cantParseWgQuickConfig)
            return
        }

        adapter.start(tunnelConfiguration: tunnelConfiguration)
        { [weak self] adapterError in
            guard let self = self else { return }
            if let adapterError = adapterError
            {
                self.log("WireGuard adapter error: \(adapterError.localizedDescription)")
            }
            else
            {
                let interfaceName = self.adapter.interfaceName ?? "unknown"
                self.log("Tunnel interface is \(interfaceName)")
                
                //Periodic Reporting
                DispatchQueue.main.async { self.startStatsReportingLoop() }
             
            }
            completionHandler(adapterError)
        }
    }
    
    

       

    override func stopTunnel(with reason: NEProviderStopReason, completionHandler: @escaping () -> Void) {
        log("Stopping tunnel")
        DispatchQueue.main.async {
            self.statsTimer?.invalidate()
            self.statsTimer = nil
            self.statsGeneration = UUID() // Ignore a poll completing after the final sample.
            self.adapter.getRuntimeConfiguration { [weak self] configuration in
                DispatchQueue.main.async {
                    guard let self else { completionHandler(); return }
                    self.recordTraffic(configuration)
                    self.traffic.stop()
                    self.persistTraffic()
                    self.adapter.stop { error in
                        if let error { self.log("Failed to stop WireGuard adapter: \(error.localizedDescription)") }
                        completionHandler()
                        #if os(macOS)
                        exit(0)
                        #endif
                    }
                }
            }
        }
    }

    override func handleAppMessage(_ messageData: Data, completionHandler: ((Data?) -> Void)?) {
        // Add code here to handle the message.
        if let handler = completionHandler {
            handler(messageData)
        }
    }

    override func sleep(completionHandler: @escaping () -> Void) {
        // Add code here to get ready to sleep.
        completionHandler()
    }

    override func wake() {
        // Add code here to wake up.
    }
}

extension PacketTunnelProvider {
    private func startStatsReportingLoop() {
        statsTimer?.invalidate()
        trafficSessionID = UUID().uuidString
        statsGeneration = UUID()
        statsRequestInFlight = false
        sampleTraffic()
        let timer = Timer(timeInterval: 2, repeats: true) { [weak self] _ in self?.sampleTraffic() }
        statsTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func sampleTraffic() {
        guard !statsRequestInFlight else { return }
        statsRequestInFlight = true
        let generation = statsGeneration
        adapter.getRuntimeConfiguration { [weak self] configuration in
            DispatchQueue.main.async {
                guard let self, self.statsGeneration == generation else { return }
                self.statsRequestInFlight = false
                self.recordTraffic(configuration)
            }
        }
    }

    private func recordTraffic(_ configuration: String?) {
        guard let configuration,
              let counters = TrafficUsageAccumulator.counters(in: configuration) else { return }
        traffic.record(rx: counters.rx, tx: counters.tx, sessionID: trafficSessionID,
                       uptime: ProcessInfo.processInfo.systemUptime)
        persistTraffic()
    }

    private func persistTraffic() {
        let defaults = UserDefaults(suiteName: TrafficUsage.suiteName)
        traffic.usage.save(to: defaults)
        // Keep older readers compatible; these are rates, never cumulative totals.
        defaults?.set(traffic.usage.downloadSpeed, forKey: "downloadSpeed")
        defaults?.set(traffic.usage.uploadSpeed, forKey: "uploadSpeed")
    }
}
