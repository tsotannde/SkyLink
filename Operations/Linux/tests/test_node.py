import base64
import concurrent.futures
import contextlib
import importlib.util
import json
from pathlib import Path
import tempfile
import threading
import unittest
from unittest.mock import patch
import urllib.request
import urllib.error

spec = importlib.util.spec_from_file_location('node', Path(__file__).parents[1] / 'skylink_node.py')
node = importlib.util.module_from_spec(spec)
spec.loader.exec_module(node)


def public(n):
    return base64.b64encode(n.to_bytes(32, 'big')).decode()


class NodeTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.root = Path(self.temp.name)
        self.cfg = {'name': 'test', 'interface': 'wg-skylink', 'endpoint': '203.0.113.9',
                    'vpnCidr': '10.66.0.0/24', 'serverIP': '10.66.0.1', 'wireGuardPort': 51820,
                    'apiPort': 51000, 'capacity': 253, 'legacyPublicApi': False,
                    'country': 'United States', 'state': 'New York', 'city': 'New York', 'uplink': 'ens18'}
        (self.root / 'node.json').write_text(json.dumps(self.cfg))
        (self.root / 'server.key').write_text(public(999))
        (self.root / 'server.pub').write_text(public(998))
        (self.root / 'api.token').write_text('test-only-token')
        self.patches = [patch.object(node, 'ROOT', self.root), patch.object(node, 'CONF_DIR', self.root),
                        patch.object(node, 'run', return_value='[Interface]\nPrivateKey = test-only')]
        for p in self.patches:
            p.start()

    def tearDown(self):
        for p in reversed(self.patches):
            p.stop()
        self.temp.cleanup()

    def save_cfg(self):
        (self.root / 'node.json').write_text(json.dumps(self.cfg))

    def peers(self):
        with contextlib.closing(node.database()) as db:
            return db.execute('SELECT public_key,ip FROM peers').fetchall()

    def test_repeat_request_keeps_ip_and_correct_udp_port(self):
        first = node.peer_change(public(1))
        self.assertEqual(first, node.peer_change(public(1)))
        self.assertEqual(first['assignedIP'], '10.66.0.2')
        self.assertEqual(first['port'], 51820)
        self.assertNotEqual(first['port'], self.cfg['apiPort'])
        self.assertEqual(len(self.peers()), 1)
        text = (self.root / 'wg-skylink.conf').read_text()
        self.assertIn('\n[Peer]\n', text)
        self.assertNotIn('\\n[Peer]', text)
        self.assertEqual((self.root / 'wg-skylink.conf').stat().st_mode & 0o777, 0o600)

    def test_concurrent_allocations_are_unique(self):
        with concurrent.futures.ThreadPoolExecutor(max_workers=12) as pool:
            result = list(pool.map(node.peer_change, (public(i) for i in range(1, 31))))
        self.assertEqual(len({r['assignedIP'] for r in result}), 30)
        self.assertEqual(len(self.peers()), 30)

    def test_capacity_and_reconnect_at_capacity(self):
        self.cfg['capacity'] = 1
        self.save_cfg()
        node.peer_change(public(1))
        with self.assertRaises(OverflowError):
            node.peer_change(public(2))
        self.assertEqual(node.peer_change(public(1))['assignedIP'], '10.66.0.2')

    def test_remove_persists_and_address_reused(self):
        node.peer_change(public(1))
        self.assertTrue(node.peer_change(public(1), remove=True)['removed'])
        self.assertFalse(node.peer_change(public(1), remove=True)['removed'])
        self.assertEqual(node.peer_change(public(2))['assignedIP'], '10.66.0.2')
        self.assertNotIn(public(1), (self.root / 'wg-skylink.conf').read_text())

    def test_sync_failure_rolls_back_peer_and_config(self):
        node.peer_change(public(1))
        real_sync = node.sync
        calls = 0
        def fail_once(cfg, db):
            nonlocal calls
            calls += 1
            real_sync(cfg, db)
            if calls == 1:
                raise OSError('simulated kernel failure')
        with patch.object(node, 'sync', side_effect=fail_once):
            with self.assertRaises(OSError):
                node.peer_change(public(2))
        self.assertEqual(len(self.peers()), 1)
        self.assertNotIn(public(2), (self.root / 'wg-skylink.conf').read_text())

    def test_reconcile_repairs_config_from_committed_database(self):
        node.peer_change(public(1))
        (self.root / 'wg-skylink.conf').write_text('simulated interrupted update')
        with contextlib.closing(node.database()) as db:
            node.sync(self.cfg, db)
        self.assertIn(public(1), (self.root / 'wg-skylink.conf').read_text())

    def test_bad_keys_rejected(self):
        for value in ('', '\n[Peer]', public(0), 'a' * 44, public(1) + '\n', '"; touch /tmp/bad'):
            with self.subTest(value=value), self.assertRaises(ValueError):
                node.key(value)

    def test_atomic_file_replaces_with_private_permissions(self):
        file = self.root / 'example'
        node.atomic(file, 'one')
        node.atomic(file, 'two')
        self.assertEqual(file.read_text(), 'two')
        self.assertEqual(file.stat().st_mode & 0o777, 0o600)

    def test_firewall_uses_owned_chains_and_no_global_flush(self):
        commands = []
        def fake(*args, check=True):
            commands.append(args)
            return '-C' not in args and '-L' not in args
        with patch.object(node, 'ipt', side_effect=fake):
            node.firewall(True)
        for args in commands:
            if '-F' in args:
                self.assertTrue(args[args.index('-F') + 1].startswith('SKYL_'))
        self.assertTrue(any('169.254.0.0/16' in a and 'DROP' in a for a in commands))
        self.assertFalse(any('51000' in a for a in commands))

    def test_http_auth_errors_and_legacy_contract(self):
        node.Handler.cfg = self.cfg
        node.Handler.token = 'test-only-token'
        node.Handler.requests_at = []
        server = node.ApiServer(('127.0.0.1', 0), node.Handler)
        thread = threading.Thread(target=server.serve_forever, daemon=True)
        thread.start()
        url = f'http://127.0.0.1:{server.server_port}'
        def post(data, auth=None):
            headers = {'Content-Type': 'application/json'}
            if auth:
                headers['Authorization'] = 'Bearer ' + auth
            req = urllib.request.Request(url + '/assign-ip', data=json.dumps(data).encode(), headers=headers)
            try:
                with urllib.request.urlopen(req) as r:
                    return r.status, json.load(r)
            except urllib.error.HTTPError as e:
                with e:
                    return e.code, json.load(e)
        try:
            with urllib.request.urlopen(url + '/healthz') as r:
                self.assertEqual(json.load(r)['status'], 'ok')
            self.assertEqual(post({'publicKey': public(1)})[0], 401)
            self.assertEqual(post({'publicKey': 'bad'}, 'test-only-token')[0], 400)
            status, response = post({'publicKey': public(1)}, 'test-only-token')
            self.assertEqual(status, 200)
            for field in ('assignedIP', 'serverPublicKey', 'port'):
                self.assertIn(field, response)
            self.cfg['legacyPublicApi'] = True
            self.assertEqual(post({'publicKey': public(1)})[0], 200)
            node.Handler.requests_at = [node.time.monotonic()] * 60
            self.assertEqual(post({'publicKey': public(1)})[0], 429)
        finally:
            server.shutdown()
            server.server_close()
            thread.join()

    def test_registration_port_and_disabled_discovery(self):
        import argparse
        import io
        self.cfg['endpoint'] = '8.8.8.8'  # Validation fixture only; no request is sent.
        self.cfg['legacyPublicApi'] = True
        self.save_cfg()
        args = argparse.Namespace(nickname='Test node', requires_subscription=False,
                                  allow_new_connections=False, publish=False)
        with patch('sys.stdout', new_callable=io.StringIO) as output:
            node.registration(args)
        payload = json.loads(output.getvalue())
        self.assertEqual(payload['port'], 51000)
        self.assertEqual(payload['wireGuardPort'], 51820)
        self.assertFalse(payload['allowNewConnection'])
        self.assertEqual(payload['currentCapacity'], 0)
        self.assertNotIn('server.key', output.getvalue())

    def test_apparmor_compatible_service_layout(self):
        units = self.root / 'units'
        units.mkdir()
        node.install_units(self.cfg, units)
        dropin = units / 'wg-quick@wg-skylink.service.d/skylink.conf'
        self.assertIn('Requires=skylink-firewall.service', dropin.read_text())
        firewall = (units / 'skylink-firewall.service').read_text()
        self.assertIn('Before=wg-quick@wg-skylink.service', firewall)
        self.assertIn('ExecStart=/usr/local/sbin/skylink-node firewall-up', firewall)
        text = node.render(self.cfg, [])
        self.assertNotIn('PostUp', text)
        self.assertNotIn('PostDown', text)

    def test_sync_temp_config_is_in_wireguard_directory(self):
        wg_dir = self.root / 'wireguard'
        wg_dir.mkdir()
        with patch.object(node, 'CONF_DIR', wg_dir), patch.object(node, 'run', return_value='[Interface]') as command:
            node.peer_change(public(1))
            sync_calls = [call.args for call in command.call_args_list if call.args[:2] == ('wg', 'syncconf')]
            self.assertEqual(len(sync_calls), 1)
            self.assertEqual(Path(sync_calls[0][3]).parent, wg_dir)
            self.assertFalse(Path(sync_calls[0][3]).exists())

    def test_configure_preserves_keys_and_starts_service_without_lock(self):
        import argparse
        held = False
        @contextlib.contextmanager
        def inventory_lock():
            nonlocal held
            held = True
            try:
                yield
            finally:
                held = False
        def command(*args, **kwargs):
            if args[:2] == ('systemctl', 'start'):
                self.assertFalse(held)
            return ''
        args = argparse.Namespace(endpoint='8.8.8.8', legacy_public_api=True,
                                  country='United States', state='New York', city='Elmont')
        private = (self.root / 'server.key').read_text()
        with patch.object(node, 'lock', inventory_lock), patch.object(node, 'LIB', self.root), patch.object(node, 'run', side_effect=command), patch.object(node, 'firewall'):
            node.configure_node(args)
        cfg = node.config()
        self.assertTrue(cfg['legacyPublicApi'])
        self.assertEqual(cfg['city'], 'Elmont')
        self.assertEqual((self.root / 'server.key').read_text(), private)

    def test_change_wireguard_port_preserves_peers_and_api_port(self):
        import argparse
        node.peer_change(public(1))
        private = (self.root / 'server.key').read_text()
        args = argparse.Namespace(endpoint=None, legacy_public_api=False, wg_port=51870,
                                  country=None, state=None, city=None)
        with patch.object(node, 'LIB', self.root), patch.object(node, 'firewall'):
            node.configure_node(args)
        cfg = node.config()
        self.assertEqual(cfg['wireGuardPort'], 51870)
        self.assertEqual(cfg['apiPort'], 51000)
        self.assertEqual((self.root / 'server.key').read_text(), private)
        self.assertEqual(len(self.peers()), 1)
        self.assertIn('ListenPort = 51870', (self.root / 'wg-skylink.conf').read_text())
        self.assertEqual(node.peer_change(public(1))['port'], 51870)

    def test_validation(self):
        import argparse
        args = argparse.Namespace(endpoint='192.168.68.158', interface='wg-skylink', name='test',
                                  wg_port=51820, api_port=51000, vpn_cidr='10.66.0.0/24',
                                  capacity=253, uplink=None, country='', state='', city='')
        self.assertEqual(str(node.validate(args)), '10.66.0.0/24')
        for field, value in [('vpn_cidr', '10.999.0.0/24'), ('vpn_cidr', '8.8.8.0/24'),
                             ('capacity', 254), ('wg_port', 70000), ('interface', 'x; id'),
                             ('endpoint', 'http://host'), ('endpoint', '999.2.3.4')]:
            old = getattr(args, field)
            setattr(args, field, value)
            with self.subTest(field=field, value=value), self.assertRaises(ValueError):
                node.validate(args)
            setattr(args, field, old)

if __name__ == '__main__':
    unittest.main()
