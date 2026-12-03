#!/usr/bin/env python3
"""SkyLink Ubuntu endpoint installer, peer store, and compatibility API. Stdlib only."""
import argparse
import base64
import contextlib
import datetime
import fcntl
import hashlib
import hmac
import ipaddress
import json
import os
from pathlib import Path
import re
import secrets
import shutil
import socket
import sqlite3
import subprocess
import sys
import tempfile
import threading
import time
import urllib.error
import urllib.parse
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

ROOT = Path('/etc/skylink-vpn')
LIB = Path('/usr/local/lib/skylink-vpn')
CONF_DIR = Path('/etc/wireguard')
BLOCKED = ('0.0.0.0/8', '10.0.0.0/8', '100.64.0.0/10', '127.0.0.0/8',
           '169.254.0.0/16', '172.16.0.0/12', '192.168.0.0/16', '224.0.0.0/4', '240.0.0.0/4')


def run(*args, input=None):
    return subprocess.run(args, input=input, text=True, capture_output=True, check=True).stdout.strip()


def atomic(path, text, mode=0o600):
    path = Path(path)
    fd, temporary = tempfile.mkstemp(prefix='.' + path.name, dir=path.parent)
    try:
        os.fchmod(fd, mode)
        with os.fdopen(fd, 'w') as stream:
            stream.write(text)
            stream.flush()
            os.fsync(stream.fileno())
        os.replace(temporary, path)
        directory = os.open(path.parent, os.O_DIRECTORY)
        try:
            os.fsync(directory)
        finally:
            os.close(directory)
    finally:
        if os.path.exists(temporary):
            os.unlink(temporary)


def key(value):
    try:
        decoded = base64.b64decode(value, validate=True)
        if len(decoded) != 32 or decoded == bytes(32) or base64.b64encode(decoded).decode() != value:
            raise ValueError()
    except (ValueError, TypeError):
        raise ValueError('Expected a canonical 32-byte WireGuard public key') from None
    return value


def config():
    return json.loads((ROOT / 'node.json').read_text())


def root_only():
    if os.geteuid() != 0:
        raise ValueError('Run this command with sudo')


def endpoint(value):
    if not value or len(value) > 253 or not re.fullmatch(r'[A-Za-z0-9.-]+', value):
        raise ValueError('--endpoint must be an IPv4 address or DNS hostname (without a port)')
    try:
        address = ipaddress.ip_address(value)
        if address.version != 4 or address.is_unspecified or address.is_multicast:
            raise ValueError('Endpoint must be a usable IPv4 address')
    except ValueError:
        if re.fullmatch(r'[0-9.]+', value):
            raise ValueError('Invalid endpoint IPv4 address') from None
        if any(not re.fullmatch(r'[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?', label)
               for label in value.split('.')):
            raise ValueError('Invalid endpoint hostname') from None
    return value


def validate(args):
    endpoint(args.endpoint)
    if not re.fullmatch(r'[a-zA-Z0-9_-]{1,15}', args.interface):
        raise ValueError('Interface must be 1–15 letters, numbers, underscores, or hyphens')
    if not re.fullmatch(r'[a-zA-Z0-9_-]{1,63}', args.name):
        raise ValueError('Node name must be 1–63 letters, numbers, underscores, or hyphens')
    for port in (args.wg_port, args.api_port):
        if not 1024 <= port <= 65535:
            raise ValueError('Ports must be between 1024 and 65535')
    network = ipaddress.ip_network(args.vpn_cidr, strict=True)
    private = (ipaddress.ip_network('10.0.0.0/8'), ipaddress.ip_network('172.16.0.0/12'), ipaddress.ip_network('192.168.0.0/16'))
    if network.version != 4 or network.prefixlen != 24 or not any(network.subnet_of(p) for p in private):
        raise ValueError('VPN network must be an RFC1918 IPv4 /24 network')
    if not 1 <= args.capacity <= 253:
        raise ValueError('Capacity must be 1–253 registered peers for a /24')
    if args.uplink and not re.fullmatch(r'[a-zA-Z0-9_.:-]{1,15}', args.uplink):
        raise ValueError('Invalid uplink interface')
    for field in ('country', 'state', 'city'):
        if any(ord(c) < 32 for c in getattr(args, field)):
            raise ValueError('Location cannot contain control characters')
    return network


@contextlib.contextmanager
def lock():
    with (ROOT / 'peer.lock').open('a') as stream:
        fcntl.flock(stream, fcntl.LOCK_EX)
        yield


def database():
    db = sqlite3.connect(ROOT / 'peers.sqlite', timeout=15)
    db.execute('PRAGMA journal_mode=DELETE')
    db.execute('CREATE TABLE IF NOT EXISTS peers (public_key TEXT PRIMARY KEY, ip TEXT UNIQUE NOT NULL, created TEXT NOT NULL)')
    db.commit()
    return db


def render(cfg, peers):
    private = (ROOT / 'server.key').read_text().strip()
    # Values are validated before writing. No SaveConfig: SQLite is the peer source of truth.
    text = (f"[Interface]\nAddress = {cfg['serverIP']}/24\nListenPort = {cfg['wireGuardPort']}\n"
            f"PrivateKey = {private}\n")
    for public, address in peers:
        text += f'\n[Peer]\nPublicKey = {public}\nAllowedIPs = {address}/32\n'
    return text


def sync(cfg, db):
    peers = db.execute('SELECT public_key, ip FROM peers ORDER BY ip').fetchall()
    path = CONF_DIR / (cfg['interface'] + '.conf')
    atomic(path, render(cfg, peers))
    # syncconf changes peers without resetting active WireGuard sessions.
    stripped = run('wg-quick', 'strip', str(path))
    fd, temporary = tempfile.mkstemp(dir=CONF_DIR, prefix='.skylink-sync-')
    try:
        os.fchmod(fd, 0o600)
        with os.fdopen(fd, 'w') as stream:
            stream.write(stripped + '\n')
        run('wg', 'syncconf', cfg['interface'], temporary)
    finally:
        os.unlink(temporary)


def peer_change(public, remove=False):
    key(public)
    cfg = config()
    with lock(), contextlib.closing(database()) as db:
        existing = db.execute('SELECT ip FROM peers WHERE public_key=?', (public,)).fetchone()
        if remove and not existing:
            return {'removed': False}
        if not remove and existing:
            sync(cfg, db)  # Also repairs kernel state if a previous sync was interrupted.
            return response(cfg, existing[0])
        if not remove:
            used = {row[0] for row in db.execute('SELECT ip FROM peers')}
            if len(used) >= cfg['capacity']:
                raise OverflowError('Registered peer limit reached')
            address = next((str(ip) for ip in ipaddress.ip_network(cfg['vpnCidr']).hosts()
                            if str(ip) != cfg['serverIP'] and str(ip) not in used), None)
            if address is None:
                raise OverflowError('No client addresses available')
        db.execute('BEGIN IMMEDIATE')
        try:
            if remove:
                db.execute('DELETE FROM peers WHERE public_key=?', (public,))
            else:
                db.execute('INSERT INTO peers VALUES (?,?,?)', (public, address, utc()))
            sync(cfg, db)
            db.commit()
        except Exception:
            db.rollback()
            # Restore persistent and runtime state; never return success on a failed update.
            sync(cfg, db)
            raise
    return {'removed': True} if remove else response(cfg, address)


def utc():
    return datetime.datetime.now(datetime.timezone.utc).isoformat()


def response(cfg, address):
    return {'assignedIP': address, 'serverPublicKey': (ROOT / 'server.pub').read_text().strip(),
            'port': cfg['wireGuardPort'], 'endpoint': f"{cfg['endpoint']}:{cfg['wireGuardPort']}"}


def ipt(*args, check=True):
    proc = subprocess.run(['iptables', '-w', '10', *args], capture_output=True, text=True)
    if check and proc.returncode:
        raise RuntimeError('iptables operation failed: ' + proc.stderr.strip())
    return proc.returncode == 0


def firewall(up):
    cfg = config()
    # Only these dedicated chains and exact jumps are changed. Existing SSH/input policies stay intact.
    chains = [('filter', 'INPUT', 'SKYL_INPUT'), ('filter', 'FORWARD', 'SKYL_FORWARD'),
              ('nat', 'POSTROUTING', 'SKYL_NAT')]
    for table, parent, child in chains:
        while ipt('-t', table, '-C', parent, '-j', child, check=False):
            ipt('-t', table, '-D', parent, '-j', child)
        if not up:
            if ipt('-t', table, '-L', child, check=False):
                ipt('-t', table, '-F', child)
                ipt('-t', table, '-X', child)
            continue
        if not ipt('-t', table, '-L', child, check=False):
            ipt('-t', table, '-N', child)
        ipt('-t', table, '-F', child)
    if not up:
        return
    iface, uplink = cfg['interface'], cfg['uplink']
    ipt('-A', 'SKYL_INPUT', '-p', 'udp', '--dport', str(cfg['wireGuardPort']), '-j', 'ACCEPT')
    if cfg['legacyPublicApi']:
        ipt('-A', 'SKYL_INPUT', '-p', 'tcp', '--dport', str(cfg['apiPort']), '-j', 'ACCEPT')
    ipt('-A', 'SKYL_INPUT', '-i', iface, '-j', 'DROP')  # No access to node services via VPN.
    for blocked in BLOCKED:
        ipt('-A', 'SKYL_FORWARD', '-i', iface, '-d', blocked, '-j', 'DROP')
    ipt('-A', 'SKYL_FORWARD', '-i', iface, '-s', cfg['vpnCidr'], '-o', uplink, '-j', 'ACCEPT')
    ipt('-A', 'SKYL_FORWARD', '-i', uplink, '-o', iface, '-m', 'conntrack', '--ctstate', 'ESTABLISHED,RELATED', '-j', 'ACCEPT')
    ipt('-A', 'SKYL_FORWARD', '-i', iface, '-j', 'DROP')
    ipt('-A', 'SKYL_FORWARD', '-o', iface, '-j', 'DROP')
    ipt('-t', 'nat', '-A', 'SKYL_NAT', '-s', cfg['vpnCidr'], '-o', uplink, '-j', 'MASQUERADE')
    for table, parent, child in chains:
        ipt('-t', table, '-I', parent, '1', '-j', child)


def install_units(cfg, systemd_dir=Path('/etc/systemd/system')):
    # wg-quick is AppArmor-confined on Ubuntu 26.04. It must not execute our Python helper.
    firewall_unit = """[Unit]
Description=SkyLink IPv4 forwarding firewall
Wants=network-online.target
After=network-online.target
Before=wg-quick@%s.service
PartOf=wg-quick@%s.service
[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/usr/local/sbin/skylink-node firewall-up
ExecStop=/usr/local/sbin/skylink-node firewall-down
[Install]
WantedBy=multi-user.target
""" % (cfg['interface'], cfg['interface'])
    atomic(systemd_dir / 'skylink-firewall.service', firewall_unit, 0o644)
    dropin = systemd_dir / ('wg-quick@' + cfg['interface'] + '.service.d')
    dropin.mkdir(parents=True, exist_ok=True)
    atomic(dropin / 'skylink.conf', '[Unit]\nRequires=skylink-firewall.service\nAfter=skylink-firewall.service\n', 0o644)
    unit = f'''[Unit]
Description=SkyLink peer assignment API
Requires=wg-quick@{cfg['interface']}.service
After=network-online.target wg-quick@{cfg['interface']}.service
Wants=network-online.target
[Service]
Type=simple
ExecStart=/usr/local/sbin/skylink-node serve
ExecStartPre=/usr/local/sbin/skylink-node reconcile
Restart=on-failure
RestartSec=3
User=root
UMask=0077
NoNewPrivileges=true
PrivateTmp=true
ProtectHome=true
ProtectSystem=strict
ReadWritePaths=/etc/skylink-vpn /etc/wireguard
CapabilityBoundingSet=CAP_NET_ADMIN
RestrictAddressFamilies=AF_INET AF_UNIX AF_NETLINK
[Install]
WantedBy=multi-user.target
'''
    atomic(systemd_dir / 'skylink-peer-api.service', unit, 0o644)


def install(args):
    network = validate(args)
    if args.plan:
        print(json.dumps({'mode': 'NO CHANGES', 'node': args.name, 'endpoint': args.endpoint,
                          'vpnCidr': str(network), 'wireGuardPort': args.wg_port, 'apiPort': args.api_port,
                          'apiMode': 'PUBLIC UNAUTHENTICATED HTTP (legacy)' if args.legacy_public_api else 'loopback + bearer token',
                          'registration': 'manual; no automatic Firebase writes'}, indent=2))
        return
    root_only()
    info = dict(line.strip().split('=', 1) for line in Path('/etc/os-release').read_text().splitlines() if '=' in line)
    if info.get('ID') != 'ubuntu' or info.get('VERSION_ID', '').strip('"') not in ('22.04', '24.04', '26.04'):
        raise ValueError('Supported: Ubuntu 22.04, 24.04, 26.04')
    for command in ('wg', 'wg-quick', 'iptables', 'ip', 'systemctl'):
        if not shutil.which(command):
            raise ValueError('Missing required command: ' + command)
    if (ROOT / 'node.json').exists():
        old = config()
        expected = {'name': args.name, 'endpoint': args.endpoint, 'interface': args.interface,
                    'vpnCidr': str(network), 'wireGuardPort': args.wg_port, 'apiPort': args.api_port,
                    'capacity': args.capacity, 'legacyPublicApi': args.legacy_public_api,
                    'country': args.country, 'state': args.state, 'city': args.city}
        if any(old.get(k) != v for k, v in expected.items()) or (args.uplink and old['uplink'] != args.uplink):
            raise ValueError('Installed configuration differs. Refusing to overwrite a running node; use its original install arguments.')
        if Path(__file__).resolve() != (LIB / 'skylink_node.py').resolve():
            atomic(LIB / 'skylink_node.py', Path(__file__).read_text(), 0o700)
        with lock(), contextlib.closing(database()) as db:
            atomic(CONF_DIR / (old['interface'] + '.conf'), render(old, db.execute('SELECT public_key,ip FROM peers').fetchall()))
        install_units(old)
        run('systemctl', 'daemon-reload')
        run('sysctl', '-p', '/etc/sysctl.d/80-skylink-vpn.conf')
        run('systemctl', 'enable', '--now', 'wg-quick@' + old['interface'])
        firewall(True)
        run('systemctl', 'enable', '--now', 'skylink-peer-api')
        run('systemctl', 'restart', 'skylink-peer-api')
        print('Existing node reconciled. Keys and peer allocations preserved.')
        return
    if (CONF_DIR / (args.interface + '.conf')).exists() or ROOT.exists():
        raise ValueError('Existing or partial node files found. Inspect them before retrying; nothing overwritten.')
    routes = json.loads(run('ip', '-j', '-4', 'route', 'show'))
    uplink = args.uplink or next((r['dev'] for r in routes if r.get('dst') == 'default'), None)
    if not uplink or not Path('/sys/class/net', uplink).exists():
        raise ValueError('No usable uplink; specify --uplink')
    for route in routes:
        dst = route.get('dst', 'default')
        if dst != 'default' and network.overlaps(ipaddress.ip_network(dst, strict=False)):
            raise ValueError('VPN subnet overlaps an existing route: ' + dst)
    if args.interface in run('ip', '-o', 'link', 'show'):
        raise ValueError('Interface name already in use')
    # Probe ports before writing state, even with loopback API.
    for kind, port in ((socket.SOCK_DGRAM, args.wg_port), (socket.SOCK_STREAM, args.api_port)):
        with socket.socket(socket.AF_INET, kind) as probe:
            probe.bind(('0.0.0.0', port))
    for directory in (ROOT, LIB, CONF_DIR):
        directory.mkdir(parents=True, exist_ok=True)
        directory.chmod(0o700)
    private = run('wg', 'genkey')
    atomic(ROOT / 'server.key', private + '\n')
    atomic(ROOT / 'server.pub', run('wg', 'pubkey', input=private + '\n') + '\n')
    atomic(ROOT / 'api.token', secrets.token_urlsafe(32) + '\n')
    cfg = {'name': args.name, 'endpoint': args.endpoint, 'interface': args.interface, 'uplink': uplink,
           'vpnCidr': str(network), 'serverIP': str(network.network_address + 1),
           'wireGuardPort': args.wg_port, 'apiPort': args.api_port, 'capacity': args.capacity,
           'legacyPublicApi': args.legacy_public_api, 'country': args.country, 'state': args.state, 'city': args.city}
    atomic(ROOT / 'node.json', json.dumps(cfg, indent=2) + '\n')
    atomic(LIB / 'skylink_node.py', Path(__file__).read_text(), 0o700)
    atomic('/usr/local/sbin/skylink-node', '#!/bin/sh\nexec /usr/bin/python3 /usr/local/lib/skylink-vpn/skylink_node.py "$@"\n', 0o700)
    with contextlib.closing(database()) as db:
        atomic(CONF_DIR / (args.interface + '.conf'), render(cfg, []))
    atomic('/etc/sysctl.d/80-skylink-vpn.conf', 'net.ipv4.ip_forward = 1\n', 0o644)
    run('sysctl', '-p', '/etc/sysctl.d/80-skylink-vpn.conf')
    install_units(cfg)
    run('systemctl', 'daemon-reload')
    run('systemctl', 'enable', '--now', 'wg-quick@' + args.interface)
    run('systemctl', 'enable', '--now', 'skylink-peer-api')
    run('systemctl', 'is-active', '--quiet', 'wg-quick@' + args.interface, 'skylink-peer-api')
    for attempt in range(20):
        try:
            with urllib.request.urlopen(f'http://127.0.0.1:{args.api_port}/healthz', timeout=2) as stream:
                if json.load(stream).get('status') == 'ok':
                    break
        except (OSError, ValueError):
            pass
        time.sleep(0.25)
    else:
        raise RuntimeError('Peer API health check failed; inspect journalctl -u skylink-peer-api')
    print('Installed. Run sudo skylink-node status to inspect the endpoint.')
    print(f'Router/cloud firewall: forward UDP {args.wg_port} to this machine.')
    if args.legacy_public_api:
        print(f'LEGACY MODE: TCP {args.api_port} exposes unauthenticated peer registration. Forward only when intentionally testing the current app.')
    else:
        print('API listens on 127.0.0.1. Bearer token is in /etc/skylink-vpn/api.token; it is not printed.')
    print('No Firebase records have been published. External connectivity still requires a real client handshake.')


class ApiServer(ThreadingHTTPServer):
    daemon_threads = True
    request_queue_size = 16

    def __init__(self, *args, **kwargs):
        self.slots = threading.BoundedSemaphore(16)
        super().__init__(*args, **kwargs)

    def process_request(self, request, address):
        if not self.slots.acquire(blocking=False):
            self.shutdown_request(request)
            return
        try:
            super().process_request(request, address)
        except Exception:
            self.slots.release()
            raise

    def process_request_thread(self, request, address):
        try:
            super().process_request_thread(request, address)
        finally:
            self.slots.release()


class Handler(BaseHTTPRequestHandler):
    server_version = 'SkyLink'
    sys_version = ''
    cfg = None
    token = None
    rate_lock = threading.Lock()
    requests_at = []

    def setup(self):
        self.request.settimeout(8)
        super().setup()

    def log_message(self, *_):
        pass  # No client keys, bodies, or credentials in request logs.

    def reply(self, status, value):
        data = json.dumps(value).encode()
        self.send_response(status)
        self.send_header('Content-Type', 'application/json')
        self.send_header('Content-Length', str(len(data)))
        self.send_header('Cache-Control', 'no-store')
        self.send_header('Connection', 'close')
        self.end_headers()
        self.wfile.write(data)
        self.close_connection = True

    def do_GET(self):
        if self.path != '/healthz':
            return self.reply(404, {'error': 'Not found'})
        try:
            run('wg', 'show', self.cfg['interface'], 'public-key')
            self.reply(200, {'status': 'ok'})
        except subprocess.CalledProcessError:
            self.reply(503, {'status': 'unavailable'})

    def do_POST(self):
        if self.path != '/assign-ip':
            return self.reply(404, {'error': 'Not found'})
        if not self.cfg['legacyPublicApi'] and not hmac.compare_digest(
                self.headers.get('Authorization', '').encode('utf-8'), ('Bearer ' + self.token).encode('utf-8')):
            return self.reply(401, {'error': 'Unauthorized'})
        with self.rate_lock:
            now = time.monotonic()
            self.requests_at[:] = [t for t in self.requests_at if now - t < 60]
            if len(self.requests_at) >= 60:
                return self.reply(429, {'error': 'Request limit reached; try again later'})
            self.requests_at.append(now)
        try:
            lengths = self.headers.get_all('Content-Length', [])
            if len(lengths) != 1 or self.headers.get('Transfer-Encoding'):
                raise ValueError('One Content-Length header is required')
            length = int(lengths[0])
            if not 2 <= length <= 4096:
                raise ValueError('Request must be 2–4096 bytes')
            raw = self.rfile.read(length)
            if len(raw) != length:
                raise ValueError('Incomplete request body')
            body = json.loads(raw)
            if not isinstance(body, dict) or not isinstance(body.get('publicKey'), str):
                raise ValueError('publicKey is required')
            self.reply(200, peer_change(body['publicKey']))
        except (ValueError, UnicodeError):
            self.reply(400, {'error': 'Invalid request or WireGuard publicKey'})
        except OverflowError:
            self.reply(409, {'error': 'Registered peer limit reached'})
        except (subprocess.CalledProcessError, OSError, sqlite3.Error):
            self.reply(503, {'error': 'Peer configuration unavailable'})


def configure_node(args):
    old = config()
    updated = dict(old)
    if args.endpoint:
        updated['endpoint'] = endpoint(args.endpoint)
    if args.legacy_public_api:
        updated['legacyPublicApi'] = True
    if getattr(args, 'wg_port', None) is not None:
        if not 1024 <= args.wg_port <= 65535:
            raise ValueError('WireGuard port must be between 1024 and 65535')
        updated['wireGuardPort'] = args.wg_port
    for field in ('country', 'state', 'city'):
        value = getattr(args, field)
        if value is not None:
            if not value or any(ord(c) < 32 for c in value):
                raise ValueError('Location values must be nonempty text')
            updated[field] = value
    if updated == old:
        print('Configuration already matches.')
        return
    run('systemctl', 'stop', 'skylink-peer-api')
    try:
        with lock():
            atomic(ROOT / ('node.backup-' + str(time.time_ns()) + '.json'), json.dumps(old, indent=2) + '\n')
            atomic(ROOT / 'node.json', json.dumps(updated, indent=2) + '\n')
            if updated['wireGuardPort'] != old['wireGuardPort']:
                with contextlib.closing(database()) as db:
                    sync(updated, db)
            if Path(__file__).resolve() != (LIB / 'skylink_node.py').resolve():
                atomic(LIB / 'skylink_node.py', Path(__file__).read_text(), 0o700)
        firewall(True)
        # ExecStartPre reconciles peers and acquires the inventory lock itself.
        run('systemctl', 'start', 'skylink-peer-api')
    except Exception:
        with lock():
            atomic(ROOT / 'node.json', json.dumps(old, indent=2) + '\n')
            if updated['wireGuardPort'] != old['wireGuardPort']:
                with contextlib.closing(database()) as db:
                    sync(old, db)
        firewall(True)
        run('systemctl', 'start', 'skylink-peer-api')
        raise
    print('Configuration updated; existing WireGuard keys and peers preserved.')
    print('API mode: ' + ('public HTTP compatibility' if updated['legacyPublicApi'] else 'loopback bearer'))


def serve():
    Handler.cfg = config()
    Handler.token = (ROOT / 'api.token').read_text().strip()
    address = '0.0.0.0' if Handler.cfg['legacyPublicApi'] else '127.0.0.1'
    ApiServer((address, Handler.cfg['apiPort']), Handler).serve_forever()


def registration(args):
    cfg = config()
    for field in ('country', 'state', 'city'):
        value = cfg[field]
        if not value or re.search(r'[.$#\[\]/\x00-\x1f\x7f]', value):
            raise ValueError('Valid country, state, and city required at install time to register')
    if not cfg['legacyPublicApi']:
        raise ValueError('Current Firebase proxy requires --legacy-public-api. Authenticated integration is a separate app/backend update.')
    try:
        if not ipaddress.ip_address(cfg['endpoint']).is_global:
            raise ValueError('Firebase registration requires a public IPv4 endpoint')
    except ValueError:
        raise ValueError('Current iOS app requires a literal public IPv4 endpoint for Firebase registration') from None
    with contextlib.closing(database()) as db:
        count = db.execute('SELECT count(*) FROM peers').fetchone()[0]
    payload = {'name': cfg['name'], 'nickname': args.nickname or cfg['name'],
               'location': ', '.join((cfg['city'], cfg['state'], cfg['country'])),
               'country': cfg['country'], 'state': cfg['state'], 'city': cfg['city'],
               'port': cfg['apiPort'], 'publicIP': cfg['endpoint'], 'wireGuardPort': cfg['wireGuardPort'],
               'osVersion': 'Ubuntu', 'requiresSubscription': args.requires_subscription,
               'capacity': cfg['capacity'], 'currentCapacity': 0, 'registeredPeers': count,
               'lastUpdated': utc(), 'allowNewConnection': args.allow_new_connections}
    # A node is disabled in discovery by default until an operator verifies connectivity.
    if not args.publish:
        print(json.dumps(payload, indent=2))
        return
    url = urllib.parse.urlsplit(args.firebase_url)
    if url.scheme != 'https' or not url.hostname or not url.hostname.endswith(('.firebaseio.com', '.firebasedatabase.app')) or url.query or url.fragment or url.path not in ('', '/'):
        raise ValueError('--firebase-url must be a Firebase HTTPS database origin')
    token = args.token_file.read_text().strip() if args.token_file else None
    country_path = '/servers/' + urllib.parse.quote(cfg['country'], safe='')
    node_path = country_path + '/servers/' + urllib.parse.quote(cfg['name'], safe='') + '.json'
    def request(path, method='GET', value=None, headers=None):
        target = args.firebase_url.rstrip('/') + path
        if token:
            target += '?' + urllib.parse.urlencode({'auth': token})
        hdr = {'Content-Type': 'application/json', **(headers or {})}
        data = json.dumps(value).encode() if method == 'PUT' else None
        req = urllib.request.Request(target, data=data, method=method, headers=hdr)
        try:
            with urllib.request.urlopen(req, timeout=15) as result:
                return json.load(result), result.headers.get('ETag')
        except urllib.error.HTTPError as error:
            raise ValueError(f'Firebase request rejected (HTTP {error.code}); check database rules/credentials') from None
        except urllib.error.URLError:
            raise ValueError('Firebase request failed; check network connectivity') from None
    existing, _ = request(node_path)
    if existing is not None and (not isinstance(existing, dict) or existing.get('publicIP') != cfg['endpoint']):
        raise ValueError('A different endpoint already uses this Firebase node name; choose a unique --name')
    # Country.requiresSubscription is required by the current Swift decoder. Never overwrite an existing policy.
    flag_path = country_path + '/requiresSubscription.json'
    flag, etag = request(flag_path, headers={'X-Firebase-ETag': 'true'})
    if flag is None:
        if not etag:
            raise ValueError('Firebase did not provide an ETag; refusing an unsafe country policy write')
        request(flag_path, 'PUT', args.new_country_requires_subscription, {'If-Match': etag})
    request(node_path, 'PUT', payload)
    print('Published this node record. Existing country subscription policy was preserved.')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest='command', required=True)
    p = sub.add_parser('install', help='Install or reconcile an Ubuntu WireGuard endpoint')
    p.add_argument('--name', required=True)
    p.add_argument('--endpoint', required=True, help='Advertised IPv4 or hostname; router forwards to this node')
    p.add_argument('--interface', default='wg-skylink')
    p.add_argument('--wg-port', type=int, default=51820)
    p.add_argument('--api-port', type=int, default=51000)
    p.add_argument('--vpn-cidr', default='10.66.0.0/24')
    p.add_argument('--capacity', type=int, default=253, help='Registered peers, not concurrent connections')
    p.add_argument('--uplink')
    for field in ('country', 'state', 'city'):
        p.add_argument('--' + field, default='')
    p.add_argument('--legacy-public-api', action='store_true', help='Expose unauthenticated HTTP API for existing Firebase function (prototype only)')
    p.add_argument('--plan', action='store_true', help='Validate and print plan without changing anything')
    p = sub.add_parser('configure', help='Update endpoint, WireGuard port, location or API mode without replacing keys')
    p.add_argument('--endpoint')
    p.add_argument('--wg-port', type=int)
    p.add_argument('--legacy-public-api', action='store_true')
    for field in ('country', 'state', 'city'):
        p.add_argument('--' + field)
    sub.add_parser('status')
    sub.add_parser('serve')
    sub.add_parser('reconcile')
    sub.add_parser('firewall-up')
    sub.add_parser('firewall-down')
    for command in ('add-peer', 'remove-peer'):
        p = sub.add_parser(command)
        p.add_argument('public_key', help='Client public key; never its private key')
    p = sub.add_parser('register', help='Preview or explicitly publish a legacy Firebase discovery record')
    p.add_argument('--firebase-url', default='https://vpn-se-default-rtdb.firebaseio.com')
    p.add_argument('--token-file', type=Path)
    p.add_argument('--nickname')
    p.add_argument('--requires-subscription', action='store_true')
    p.add_argument('--allow-new-connections', action='store_true')
    p.add_argument('--new-country-requires-subscription', action='store_true', help='Only used when creating a missing country subscription flag')
    p.add_argument('--publish', action='store_true')
    args = parser.parse_args()
    if args.command == 'install':
        return install(args)
    root_only()
    if args.command == 'configure':
        configure_node(args)
    elif args.command == 'status':
        cfg = config()
        with contextlib.closing(database()) as db:
            count = db.execute('SELECT count(*) FROM peers').fetchone()[0]
        print(json.dumps({**cfg, 'registeredPeers': count,
                          'serverPublicKey': (ROOT / 'server.pub').read_text().strip()}, indent=2))
        print(run('wg', 'show', cfg['interface']))  # wg show hides private key.
    elif args.command == 'serve':
        serve()
    elif args.command == 'reconcile':
        with lock(), contextlib.closing(database()) as db:
            sync(config(), db)
    elif args.command in ('firewall-up', 'firewall-down'):
        firewall(args.command == 'firewall-up')
    elif args.command in ('add-peer', 'remove-peer'):
        print(json.dumps(peer_change(args.public_key, args.command == 'remove-peer'), indent=2))
    elif args.command == 'register':
        registration(args)


if __name__ == '__main__':
    os.umask(0o077)
    try:
        main()
    except (ValueError, RuntimeError, OSError, sqlite3.Error) as error:
        print('ERROR: ' + str(error), file=sys.stderr)
        sys.exit(1)
    except subprocess.CalledProcessError as error:
        command = ' '.join(str(part) for part in error.cmd[:2])
        print(f'ERROR: {command} failed (exit {error.returncode}). Inspect systemctl status and journalctl for the SkyLink services; keys are never printed.', file=sys.stderr)
        sys.exit(1)
