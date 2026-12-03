<p align="center">
  <img src="Web/dist/assets/skylink-icon.png" alt="SkyLink app icon" width="88" height="88">
</p>

<h1 align="center">SkyLink VPN</h1>

<p align="center">An iOS VPN client, a WireGuard provisioning backend, and repeatable VPN-node deployment tooling.</p>

> **Retired · December 2, 2026.** This repository preserves the project for code review and reference. The product website is no longer publicly accessible. SkyLink is not an actively maintained VPN service.

## The project

SkyLink explored building a subscription VPN product across the whole stack: an iPhone/iPad app, a cloud-assisted connection flow, the servers carrying VPN traffic, and a product website. The native app uses Apple's NetworkExtension framework and WireGuardKit. Node tooling moved from Windows Server to Ubuntu to make smaller, lower-overhead deployments practical.

This is **one consolidated project**. Its mobile, web, backend and operations folders show how those parts were developed together. It remains a development prototype; a public App Store release has not been verified.

## Start exploring

| Interested in… | Start here | What to look for |
| --- | --- | --- |
| iOS development | [VPN manager](iOS/SkyLink/Managers/VPNManager.swift) · [SwiftUI screens](iOS/SkyLink/SwiftUI/) | Tunnel lifecycle, async cancellation, account/settings screens and StoreKit purchase UI |
| Network extensions | [Packet tunnel provider](iOS/network-extension/PacketTunnelProvider.swift) | WireGuard adapter lifecycle and runtime traffic sampling |
| Persistent state | [Traffic accounting](iOS/TrafficUsage.swift) · [regression checks](iOS/Tests/) | Cumulative usage across sessions, counter resets and stale asynchronous callbacks |
| Backend integration | [Firebase backend](Backend/Firebase/README.md) | Server discovery, peer-allocation requests and the client/node configuration contract |
| Linux / infrastructure | [Ubuntu node tooling](Operations/Linux/README.md) | systemd services, SQLite peer allocation, firewall isolation and repeatable setup |
| Frontend development | [Website source](Web/dist/) · [web guide](Web/README.md) | Static product pages, responsive styles and the admin-portal prototype |

For the full connection flow and implementation boundaries, see the [architecture guide](Docs/ARCHITECTURE.md).

## How a connection works

```mermaid
flowchart LR
    Directory["Firebase server directory"] -->|Available locations| App["iOS app"]
    App -->|Peer allocation request| Function["Firebase callable function"]
    Function -->|Provision peer| API["Node peer API"]
    API -->|Update peer configuration| WG["WireGuard node"]
    Function -->|Assigned address and node details| App
    App -->|Tunnel configuration| Extension["Packet tunnel extension"]
    Extension <-->|Encrypted WireGuard traffic| WG
    WG --> Internet["Internet"]
```

Firebase participates in discovery and provisioning. VPN traffic follows the WireGuard path between the device and the node; it is not relayed through the Firebase function. The website is a separate product/sign-in surface, not the VPN data path.

## What's implemented

- **Native connection flow:** location selection, Firebase peer provisioning, tunnel configuration and connection-state controls.
- **Traffic accounting:** shared app/extension usage snapshots, cumulative totals and handling for raw-counter resets and new sessions.
- **Product interfaces:** SwiftUI/UIKit screens for settings, Apple/Google account sign-in, subscription selection and terms acceptance.
- **Ubuntu node installation:** Python/Bash tooling for WireGuard, a peer API, SQLite-backed allocations, systemd services, IPv4 forwarding, NAT and client isolation rules.
- **Website:** product and legal pages, an admin sign-in/dashboard prototype, and static hosting files for Docker/Nginx or another provider.

## What remained unfinished

| Area | State at retirement |
| --- | --- |
| Automatic failover | [Design/backlog only](Docs/App/FAILOVER-BACKLOG.md); no runtime implementation |
| Admin operations | Dashboard prototype; no complete node-monitoring or team-management backend |
| Subscriptions | StoreKit integration exists; production purchase behavior and backend entitlement enforcement are not established by this repository |
| Mobile distribution | Development builds recorded; no verified public App Store release |
| Production security | No completed security audit or hardened public control plane; legacy HTTP provisioning paths remain |

Diagnostic logging exists. The source does not establish a blanket no-logs guarantee, a tested kill switch, IPv6 coverage or production availability.

## Repository layout

```text
SkyLink/
├── iOS/                  App, Xcode project, tunnel extension and Swift checks
├── Web/                  Website source, assets and portable hosting files
├── Backend/Firebase/     Cloud Functions, project config and database rules
├── Operations/
│   ├── Linux/            Ubuntu installer, peer API and tests
│   └── Windows/          Earlier Windows setup and service scripts
└── Docs/                 Architecture, design notes and retirement record
```

## Try the source locally

### Website preview

From the repository root:

```sh
python3 -m http.server 8080 --bind 127.0.0.1 --directory Web/dist
```

Open **http://localhost:8080/**. This serves the static pages; it does not start a VPN or recreate the Firebase services. See the [web guide](Web/README.md) for dependencies and hosting configuration.

### Linux tooling checks

```sh
python3 -m unittest discover -s Operations/Linux/tests -v
```

The node regression suite passed all **16 tests** during public-source preparation. For installation, read the [Ubuntu guide](Operations/Linux/README.md) and review its `--plan` mode first. Installation changes network settings, firewall rules and system services on the target machine.

### Native app and backend

Open [`iOS/SkyLink.xcodeproj`](iOS/SkyLink.xcodeproj) in Xcode, resolve its Swift packages, and configure your own signing, entitlements and Firebase client configuration. A signed physical device is needed to validate tunnel behavior. Source-level regression scripts are under [`iOS/Tests/`](iOS/Tests/).

The [backend guide](Backend/Firebase/README.md) explains the Node.js 22 Cloud Function and its relationship to the node API. Reviewing or serving this repository does not deploy that backend.

## Project record

The public repository begins with a consolidated source snapshot rather than the earlier private development history. Live tunnel configurations, credentials, user data, runtime logs, private backups and bundled Windows installers are excluded. See [public-source notes](Docs/PUBLIC-REPOSITORY.md).

The website was published during development and later restricted to owner access when SkyLink retired. Website retirement did not itself shut down VPN nodes or Firebase resources. The exact scope is recorded in [retirement notes](Docs/RETIREMENT.md).
