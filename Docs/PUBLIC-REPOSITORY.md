# Public source snapshot

This public repository consolidates SkyLink's iOS app, website, Firebase backend and VPN node scripts. It starts a new Git history; the former private archive remains separate.

Excluded local material includes:

- Earlier source snapshots and private Git metadata under `Archive/`.
- Live WireGuard tunnel configuration, private keys, signing credentials and API tokens.
- Device configuration, peer databases and runtime logs.
- Bundled Windows executables and transfer archives.
- The iOS Firebase client plist, generated build files and personal IDE state.
- Internal file inventories and historical account-setup notes.

Ignored material remains on the owner's local disk. `.gitignore` is a publishing boundary, not a guarantee that arbitrary future additions are secret-free; inspect staged changes before pushing. Keep runtime secrets outside the repository and configure your own Firebase project and signing identities before deployment.

The public code contains experimental provisioning and legacy compatibility paths. Public availability does not establish production readiness, a security audit or a mobile release. No license has been added; review redistribution requirements and third-party dependencies before reuse.
