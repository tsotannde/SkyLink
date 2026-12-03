# SkyLink VPN — Retired

An experimental iPhone/iPad VPN product with a WireGuard tunnel extension, Firebase provisioning backend, website source and Linux/Windows operations tooling.

Former product website: `https://skylink.phonevillage.net/` — public access disabled.

## Status

**Retired December 2, 2026.** SkyLink is no longer under active development. This public repository preserves the consolidated source for reference and portfolio purposes; it is not a maintained VPN offering.

Public access to the product website and admin portal has been disabled through owner-only Sites access controls. The original website source remains here. No public iOS App Store release has been verified. The operations dashboard remains a prototype, and automatic failover in `Docs/App/FAILOVER-BACKLOG.md` was not implemented.

Retiring the website did not shut down VPN nodes or Firebase services. See [retirement notes](Docs/RETIREMENT.md) for the exact scope and remaining operational considerations.

This repository is a consolidated source snapshot. It does not include production credentials, node private keys, user data, runtime configurations, private backups or the earlier private Git history.

## Structure

| Directory | Contents |
| --- | --- |
| `iOS/` | Swift, SwiftUI/UIKit app, NetworkExtension packet tunnel, StoreKit integration and regression checks |
| `Web/` | Static HTML/CSS/JavaScript website, assets and Docker/Nginx hosting configuration |
| `Backend/Firebase/` | Firebase Cloud Functions and Realtime Database rules |
| `Operations/Linux/` | Ubuntu WireGuard node installer, Python peer API and tests |
| `Operations/Windows/` | Earlier Windows setup and service scripts; runtime state excluded |
| `Docs/App/` | Migration notes and proposed failover design |

## Getting started

### iOS

Open `iOS/SkyLink.xcodeproj` in Xcode. Resolve the declared Swift packages, configure signing and NetworkExtension/App Group entitlements for your own team, and supply your own Firebase `GoogleService-Info.plist` in the location expected by the project. Private client configuration and signing credentials are not included. A signed device is required to validate VPN behavior.

### Website

Serve `Web/dist/` as a static website. See `Web/README.md` for local preview, Docker/Nginx and migration instructions. The admin page depends on Firebase Authentication; public Firebase web identifiers do not provide administrator access. For your own deployment, configure your own Firebase project/providers and administrator policy.

### Backend

See `Backend/Firebase/README.md`. Cloud Functions declare Node.js 22. Install dependencies inside `Backend/Firebase/functions/`, configure your Firebase project and review rules before deploying. The source preserves an experimental provisioning flow; it is not a hardened production control plane.

### Linux nodes

See `Operations/Linux/README.md`. Keep `setup-skylink-vpn.sh` and `skylink_node.py` together. Review the installer and use its `--plan` mode before applying it to a machine you administer. Installation changes networking, firewall rules and system services. The optional legacy public HTTP API is development compatibility behavior, not a production authentication design.

## Verification and limits

Development records include successful iOS builds, targeted regression checks and an Ubuntu endpoint test. These do not establish production readiness, current server availability, App Store publication or a security audit. Subscription enforcement, operational APIs and automatic recovery require further work. Diagnostic logs exist; this project does not claim that no logs are kept.

The public snapshot intentionally excludes older archives, bundled third-party Windows installers, live tunnel configurations, device configuration, logs and local metadata. Keep private operational state outside version control.
