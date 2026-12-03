# Architecture guide

SkyLink combines a native VPN client, a provisioning backend, VPN nodes and a separate website. This guide describes the retained implementation, not a current hosted-service guarantee.

## Two paths: configuration and traffic

The **configuration path** discovers locations and provisions a WireGuard peer. The **traffic path** carries device traffic through WireGuard to a node. Firebase participates in the first path; it is not the VPN traffic relay.

### Connection setup

1. [`ConfigurationManager`](../iOS/SkyLink/Managers/ConfigurationManager.swift) fetches the public server directory and caches it for the app. Saved selections are resolved against currently eligible cached locations before connecting.
2. [`VPNManager`](../iOS/SkyLink/Managers/VPNManager.swift) reads the selected node and the device's WireGuard key pair. It uses an operation identifier and cancellation checks to prevent a superseded connection attempt from starting a tunnel.
3. [`FirebaseRequestManager`](../iOS/SkyLink/Managers/FirebaseRequestManager.swift) calls `requestIPAddress` with the server address, API port and client public key.
4. The [`Cloud Function`](../Backend/Firebase/functions/index.js) forwards the public key to the node's `/assign-ip` API and returns the assigned client address, node public key and WireGuard port.
5. The app constructs a WireGuard configuration, saves a `NETunnelProviderProtocol` and starts the VPN connection.
6. [`PacketTunnelProvider`](../iOS/network-extension/PacketTunnelProvider.swift) parses that configuration and starts its WireGuard adapter.

The private client key is used locally to construct the tunnel configuration; the provisioning request sends the client public key.

### Packet routing

The current generated configuration uses an IPv4 default route (`0.0.0.0/0`) and a configured DNS resolver. The Ubuntu node enables IPv4 forwarding and NAT through its uplink. Its firewall rules isolate VPN clients from one another, local node services and designated private/reserved networks.

This code path does not establish complete IPv6 tunneling or a tested kill switch. An OS-level connected state alone is not proof of internet reachability through the tunnel.

## Native application

The app mixes UIKit controllers and SwiftUI screens rather than being an entirely SwiftUI application.

| Responsibility | Code |
| --- | --- |
| Tunnel preferences and start/stop coordination | [`VPNManager.swift`](../iOS/SkyLink/Managers/VPNManager.swift) |
| Location discovery, caching and selection | [`ConfigurationManager.swift`](../iOS/SkyLink/Managers/ConfigurationManager.swift) |
| Runtime tunnel adapter and statistics polling | [`PacketTunnelProvider.swift`](../iOS/network-extension/PacketTunnelProvider.swift) |
| Shared cumulative traffic model | [`TrafficUsage.swift`](../iOS/TrafficUsage.swift) |
| Account, subscription and agreement interfaces | [`SwiftUI/`](../iOS/SkyLink/SwiftUI/) |
| Original home layout and controls | [`ViewController/Home/`](../iOS/SkyLink/ViewController/Home/) |

Traffic sampling stores shared app/extension snapshots in the App Group. The accumulator separates cumulative totals from live rates and handles new sessions and raw-counter resets. Generation checks prevent stale polling callbacks from changing state after shutdown.

Account and subscription interfaces are present, but their presence does not establish verified production purchase behavior or backend enforcement of paid access.

## Provisioning backend and nodes

The [`Firebase backend`](../Backend/Firebase/) contains a Node.js 22 callable function and Realtime Database rules. The public directory is intentionally readable under `/servers`; broad client writes are denied by the retained rules.

The [`Ubuntu installer`](../Operations/Linux/) configures WireGuard, systemd services, forwarding/NAT and a Python peer API. Peer address allocation is persisted in SQLite. Existing keys and allocations are preserved during supported reconciliation/configuration flows. The [`Windows scripts`](../Operations/Windows/) preserve the earlier deployment approach.

Two API modes matter when reading the source:

- The Linux installer's default control API is loopback-bound and bearer-authenticated.
- The historical iOS/Firebase flow forwards to an HTTP `/assign-ip` endpoint. The node's legacy public HTTP compatibility mode was used to support that development integration.

The safer default node API and the historical Cloud Function are not a fully integrated production control plane. Authentication, transport security, input validation and entitlement enforcement need review before a new deployment.

## Website and admin portal

[`Web/dist/`](../Web/dist/) is buildless HTML/CSS/JavaScript, with bundled fonts and the app icon. The product illustration is an interactive preview; it does not create a VPN connection.

The admin page uses Firebase Authentication with Apple and Google provider buttons. Its JavaScript UID allowlist controls which prototype interface is displayed. It is not server-side authorization, and no complete node monitoring, team management or notes backend is connected to that dashboard.

The production website is no longer publicly accessible. Its source is preserved for local review. Hosting files and preview instructions are in the [web guide](../Web/README.md).

## Verification and unfinished work

The repository includes [native regression scripts](../iOS/Tests/) for connection/location behavior, directory access, agreement persistence and traffic accounting, plus [Linux node tests](../Operations/Linux/tests/). The Linux suite passed 16 tests during public-source preparation. Development records also contain successful iOS builds and a development endpoint test; a fresh signed-device run is a separate check.

Automatic failover remained a [design proposal](App/FAILOVER-BACKLOG.md). It would require more than sharing the directory with the extension: recovery needs a valid peer allocation, cancellation/backoff behavior and reachability checks that actually traverse the tunnel.

For publication exclusions and the retirement scope, see [public-source notes](PUBLIC-REPOSITORY.md) and [retirement notes](RETIREMENT.md).
