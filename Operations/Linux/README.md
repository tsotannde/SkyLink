# SkyLink Ubuntu endpoint

Ubuntu 22.04 / 24.04 / 26.04, systemd, IPv4. Run the shell script **with its accompanying Python file**. No Docker, Python packages, or copied Windows credentials required. The Windows setup and old prototype are unchanged.

## What it installs

- WireGuard interface `wg-skylink`, UDP 51820 by default.
- IPv4 forwarding and NAT through the detected default uplink.
- Dedicated `SKYL_*` iptables chains; existing firewall tables are not flushed, SSH settings are not edited. VPN clients cannot access the node's local services, other VPN clients, RFC1918 LANs, link-local metadata, or shared CGNAT ranges.
- A SQLite peer inventory with stable addresses, a single allocator lock, atomic configuration writes, and live `wg syncconf` updates. Restart reconciliation repairs an interrupted update from committed inventory.
- A systemd peer API, bounded requests, input validation, 60 requests/minute globally, root-only local commands, and owner-only files containing keys/tokens. No private keys in install output or HTTP responses.

Capacity means **registered public keys**, not online users. Stale peers must be removed manually for now. Health is local WireGuard/API readiness, not proof of external reachability. This does not implement node telemetry, a management dashboard, subscription enforcement, a kill switch, IPv6 tunneling, or an HTTPS public control plane.

## Preview without changing the server

```bash
bash setup-skylink-vpn.sh --name skylink-lab-01 --endpoint 192.168.68.158 --plan
```

`--endpoint` is what a client uses to reach the node. Use the LAN IP for LAN testing. Use the router's public IPv4 or a DNS hostname for a standalone production WireGuard endpoint. The existing iOS/Firebase integration specifically requires a literal public IPv4. The script does not guess location or publish a discovered WAN IP.

## Install

On the test Ubuntu machine:

```bash
sudo bash setup-skylink-vpn.sh \
  --name skylink-lab-01 \
  --endpoint 192.168.68.158
sudo skylink-node status
```

Default API: `127.0.0.1:51000`, bearer-authenticated. Token: `/etc/skylink-vpn/api.token`. Keep the token on the server or in a trusted backend. Use an SSH tunnel for remote administration; no token belongs in the iPhone binary or Firebase discovery record.

Run the **same command** again to reconcile the installation without changing keys or allocations. Changed node parameters are refused rather than silently replacing a running configuration. Installation failure leaves files for inspection; inspect journal output and partial state rather than deleting keys and starting over. Package installation and forwarding are not automatically rolled back after a failure.

Files:

- `/etc/skylink-vpn/node.json`, `server.key`, `server.pub`, `api.token`, `peers.sqlite`
- `/etc/wireguard/wg-skylink.conf`
- `/usr/local/sbin/skylink-node`
- `/usr/local/lib/skylink-vpn/skylink_node.py`
- `/etc/sysctl.d/80-skylink-vpn.conf`
- `/etc/systemd/system/skylink-peer-api.service`, `skylink-firewall.service`
- `/etc/systemd/system/wg-quick@wg-skylink.service.d/skylink.conf`

Firewall startup is a separate systemd dependency, not a wg-quick hook. Ubuntu AppArmor profiles remain enabled and unchanged. WireGuard sync files stay under `/etc/wireguard` so the packaged `wg` profile can read them.

Back up the entire `/etc/skylink-vpn` directory securely before changes. It contains private material. SQLite is authoritative for peers: do not append peers directly to the generated WireGuard file.

## Peer management / first real tunnel test

Generate a client key on the **client device** using its WireGuard application. Copy only its public key to:

```bash
sudo skylink-node add-peer 'CLIENT_PUBLIC_KEY'
```

The result provides `assignedIP`, `serverPublicKey`, and the **UDP** `port`. Use a client configuration such as:

```ini
[Interface]
PrivateKey = CLIENT_PRIVATE_KEY
Address = ASSIGNED_IP/32
DNS = 1.1.1.1

[Peer]
PublicKey = SERVER_PUBLIC_KEY
Endpoint = NODE_ENDPOINT:51820
AllowedIPs = 0.0.0.0/0
PersistentKeepalive = 25
```

Keep client private keys on the client. This IPv4-only configuration does **not** prevent native IPv6 traffic bypassing the tunnel; do not describe this release as complete traffic protection. IPv6 support/client leak prevention is separate work.

Connect first from the LAN. Verify an actual recent handshake with `sudo wg show wg-skylink`, then verify DNS and external IPv4 browsing from the client. For internet access to a node behind a router, reserve its LAN address and forward **UDP 51820** to it. Test from a different internet connection; router hairpin NAT is not guaranteed. Cloud/security-group and Proxmox/router firewalls must also permit the traffic. No router or Proxmox configuration is changed by this installer.

```bash
sudo skylink-node remove-peer 'CLIENT_PUBLIC_KEY'
sudo skylink-node status
```

## Existing SkyLink app / Firebase compatibility

The inspected app calls `requestIPAddress` in Firebase Functions. That function forwards unauthenticated HTTP to `/assign-ip`. It reads `assignedIP`, `serverPublicKey`, and `port`, translating `assignedIP` to `ip` for Swift. The database's `port` is the **TCP API port**; the assignment response's `port` is the **UDP WireGuard port**. Both are deliberately separate here.

For deliberate prototype compatibility, choose this mode on the **first installation**:

```bash
sudo bash setup-skylink-vpn.sh \
  --name ubuntu-nyc-01 --endpoint YOUR_PUBLIC_IPV4 \
  --country 'United States' --state 'New York' --city 'New York' \
  --legacy-public-api
```

This flag exposes an **unauthenticated HTTP peer-registration API on TCP 51000**, matching the current Windows/function behavior. Anyone able to reach it can enroll a key and consume endpoint capacity/use its VPN. The request limit is not authentication. Use this only for intentional compatibility testing; a trusted authenticated HTTPS provisioning backend should replace it before production. The default loopback/token mode cannot be reached by the existing Firebase function.

If testing the legacy integration from the internet, TCP 51000 must additionally be forwarded to the node. The script does not open a router or bypass CGNAT. Do not share the server private key or add an API bearer token to a public database.

Registration is a separate command so a new, untested node is not automatically offered to customers:

```bash
# Preview only; nothing sent to Firebase:
sudo skylink-node register --nickname 'New York · Ubuntu'

# Write discovery metadata but keep new connections disabled:
sudo skylink-node register --nickname 'New York · Ubuntu' --publish

# After successful external tunnel testing, deliberately enable discovery:
sudo skylink-node register --nickname 'New York · Ubuntu' --publish --allow-new-connections
```

`--requires-subscription` sets this node's flag. Existing country-wide subscription flags are preserved; a missing required country flag is initialized conditionally using an ETag (`false` unless `--new-country-requires-subscription`). An existing node with the same name but a different endpoint is refused. Default database is `https://vpn-se-default-rtdb.firebaseio.com`; override with `--firebase-url`. For protected database rules, supply `--token-file /root/firebase-id-token` with a valid scoped Firebase credential. The installer never changes Firebase rules or creates credentials. `currentCapacity` remains zero (no fabricated online-user count); `registeredPeers` is a distinct inventory count. Registration is a snapshot; it is not telemetry.

## Operations

```bash
sudo systemctl status wg-quick@wg-skylink skylink-firewall skylink-peer-api
sudo journalctl -u skylink-peer-api -u wg-quick@wg-skylink --no-pager -n 80
curl --fail http://127.0.0.1:51000/healthz
```

A separate firewall manager may remove custom rules on reload. After UFW/firewall reloads or network uplink changes, verify NAT/forwarding and run `sudo skylink-node firewall-up` to restore the node-owned chains (uplink changes require reviewing `node.json`). Never flush all iptables rules. This distribution assumes it owns the three `SKYL_*` chains; it refuses existing/partial install files but does not claim exclusive ownership of the machine.

To stop the endpoint without deleting keys or peer inventory:

```bash
sudo systemctl disable --now skylink-peer-api
sudo systemctl disable --now wg-quick@wg-skylink
sudo skylink-node firewall-down
```

This removes only SkyLink's firewall chains. It does not globally disable IPv4 forwarding, since another service may need it. The persistent forwarding setting remains until an operator reviews/removes `/etc/sysctl.d/80-skylink-vpn.conf`.

## Validation

```bash
python3 -m unittest discover -s tests -v
bash -n setup-skylink-vpn.sh
```

Tests use a temporary inventory and mocked WireGuard commands. They cover reconnect idempotence, concurrent allocation, exhaustion, removal/reuse, failed-update rollback, restart recovery, file permissions, key validation, default authentication, legacy response contract, rate limiting, and owned-chain firewall operations. They do not replace a privileged install, reboot, real handshake, router forwarding, and end-to-end DNS/IPv4 test.

Implementation references: [WireGuard quick start](https://www.wireguard.com/quickstart/), [Ubuntu VPN gateway routing](https://ubuntu.com/server/docs/wireguard-vpn-defaultgw/).

## Enable current-app compatibility on an existing node

An installed loopback node can be changed without regenerating keys or peers:

```bash
sudo python3 skylink_node.py configure --endpoint YOUR_PUBLIC_IPV4 \
  --country 'United States' --state 'New York' --city 'Elmont' --legacy-public-api
```

This deliberately opens unauthenticated HTTP provisioning on TCP 51000 for the current Firebase function. A backup of node metadata is retained; WireGuard keys and peers are preserved. Configure router forwarding separately. Re-run installation using the updated metadata/mode if reconciling afterward.

To reuse the old Windows WireGuard forwarding port on an installed node:

```bash
sudo python3 skylink_node.py configure --wg-port 51870
```

This updates both persistent WireGuard configuration and its live listening port, refreshes the firewall, and restarts the peer API so new assignment responses return 51870. The API remains TCP 51000. Disconnect/reconnect clients afterward to obtain the changed UDP endpoint port. Keys and peer allocations are preserved.


## Database security update — November 5, 2026
Public Realtime Database writes are now disabled. The node runs and allocates peers locally without database write access. `register --publish` cannot anonymously publish metadata under the new rules; use the Firebase console or a trusted Admin SDK registration backend. An ordinary Firebase user ID token is not sufficient with the current deny-write policy. Public discovery reads are limited to `/servers`.
