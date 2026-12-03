# Automatic VPN recovery

Status: proposed; runtime behavior is not implemented yet.

## Initial behavior

- Detect loss of internet reachability through the VPN using bounded HTTPS probes to independent destinations. Require repeated failures and a startup/wake grace period; an idle peer or a missing recent handshake alone is not proof of an outage.
- When the device has no underlying network, wait for network recovery rather than cycling nodes.
- Keep the packet tunnel provider alive during recovery. Report reasserting while rebuilding the WireGuard connection; do not rely on restarting the containing app.
- Randomly select a different eligible location, excluding disabled nodes and locations unavailable to the user's subscription. Do not repeatedly select the failed location when alternatives exist.
- With only one eligible node, retry that node with bounded backoff. Apply cooldowns and a retry budget to prevent endless rapid switching and peer provisioning requests.
- Manual disconnect, location selection, sleep and provider shutdown must cancel pending checks and recovery work. Late callbacks cannot restart a cancelled connection.
- Publish the actual active location and recovery state for the home screen. Preserve cumulative traffic totals across adapter changes.
- Decide and verify the routing behavior during recovery explicitly. Do not claim a kill switch until traffic-leak behavior is tested on a physical device.

## Required plumbing

Today VPNManager requests peer allocation through FirebaseRequestManager and sends only wgQuickConfig to PacketTunnelProvider. ConfigurationManager caches the server directory in app-only UserDefaults. The extension cannot currently provision a replacement node.

Share a versioned, minimal directory/configuration snapshot through the existing App Group, together with a current-node identifier and eligible candidate set. Keep private keys and authentication material separate from public directory JSON. Prefer extension-accessible secure storage for secrets.

Provide an extension-compatible provisioning path that preserves the backend's authentication and entitlement requirements, with request deadlines, response validation and cancellation. Sharing the directory alone does not provide a node's assigned address or WireGuard public key.

Route reachability checks through the VPN and separately observe underlying network availability; do not mistake a provider-originated connection that bypasses the tunnel for proof that VPN client traffic works.

## Later: selection policy

Replace random choice with measured latency, region preference, health, capacity, subscription eligibility and cooldown history. Keep selection behind a replaceable policy so the recovery state machine does not need rewriting.

## Device acceptance

Test a dead node with working Wi-Fi, an entirely offline phone, DNS failure, one probe destination failing, Wi-Fi/cellular handoff, app suspension, user disconnect during recovery, location change during recovery, one-node availability, all-node failure, subscription restrictions, actual active-location display, cumulative usage retention and routing/leak behavior while switching.
