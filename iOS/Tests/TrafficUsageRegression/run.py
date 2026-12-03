#!/usr/bin/env python3
"""Exercise production traffic accounting with no VPN or Firebase dependency."""
from pathlib import Path
import subprocess
import tempfile
root = Path(__file__).resolve().parents[2]
checks = r'''
import Foundation
@main struct Checks {
 static func main() throws {
  var tracker = TrafficUsageAccumulator()
  tracker.record(rx: 1000, tx: 200, sessionID: "one", uptime: 10)
  precondition(tracker.usage.downloaded == 1000 && tracker.usage.uploaded == 200)
  tracker.record(rx: 1600, tx: 400, sessionID: "one", uptime: 12)
  precondition(tracker.usage.downloaded == 1600 && tracker.usage.downloadSpeed == 300)
  tracker.record(rx: 1600, tx: 400, sessionID: "one", uptime: 14)
  precondition(tracker.usage.downloaded == 1600 && tracker.usage.downloadSpeed == 0)
  tracker.stop()
  precondition(tracker.usage.downloaded == 1600 && tracker.usage.uploaded == 400)
  let suite = "skylink-traffic-test-" + UUID().uuidString
  let defaults = UserDefaults(suiteName: suite)!
  defer { defaults.removePersistentDomain(forName: suite) }
  tracker.usage.save(to: defaults)
  var restored = TrafficUsageAccumulator(usage: TrafficUsage.load(from: defaults))
  restored.record(rx: 1800, tx: 500, sessionID: "one", uptime: 20)
  precondition(restored.usage.downloaded == 1800 && restored.usage.uploaded == 500)
  precondition(restored.usage.downloadSpeed == 0) // No rate across process restart.
  restored.record(rx: 1900, tx: 600, sessionID: "one", uptime: 22)
  precondition(restored.usage.downloaded == 1900 && restored.usage.downloadSpeed == 50)
  restored.record(rx: 100, tx: 50, sessionID: "one", uptime: 24)
  precondition(restored.usage.downloaded == 2000 && restored.usage.uploaded == 650)
  restored.record(rx: 1000, tx: 1000, sessionID: "two", uptime: 26)
  precondition(restored.usage.downloaded == 3000 && restored.usage.uploaded == 1650)
  precondition(restored.usage.downloadSpeed == 0)
  let parsed = TrafficUsageAccumulator.counters(in: "public_key=a\nrx_bytes=3\ntx_bytes=4\npublic_key=b\nrx_bytes=5\ntx_bytes=6")!
  precondition(parsed.rx == 8 && parsed.tx == 10)
  precondition(TrafficUsageAccumulator.counters(in: "transfer_rx=10\ntransfer_tx=20")!.tx == 20)
  precondition(TrafficUsageAccumulator.counters(in: "rx_bytes=0\ntx_bytes=0")!.rx == 0)
  for text in ["", "private_key=hidden", "rx_bytes=12", "rx_bytes=invalid\ntx_bytes=5", "rx_bytes=-1\ntx_bytes=0"] {
   precondition(TrafficUsageAccumulator.counters(in: text) == nil)
  }
  var huge = TrafficUsageAccumulator(usage: TrafficUsage(downloaded: UInt64.max - 2))
  huge.record(rx: 10, tx: 0, sessionID: "overflow", uptime: 1)
  precondition(huge.usage.downloaded == UInt64.max)
  print("PASS: totals survive idle traffic, stop, persistence/reload, counter resets, and new tunnels; rates remain separate; malformed samples do not clear usage.")
 }
}
'''
with tempfile.TemporaryDirectory(prefix='skylink-traffic-') as directory:
    scratch = Path(directory)
    (scratch/'TrafficUsage.swift').write_text((root/'TrafficUsage.swift').read_text())
    (scratch/'Checks.swift').write_text(checks)
    binary = scratch/'checks'
    subprocess.run(['swiftc', str(scratch/'TrafficUsage.swift'), str(scratch/'Checks.swift'), '-o', str(binary)], check=True)
    subprocess.run([str(binary)], check=True)
