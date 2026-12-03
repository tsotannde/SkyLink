#!/usr/bin/env bash
# Run from this distribution directory; requires the accompanying skylink_node.py.
set -Eeuo pipefail
umask 077
HERE=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
[[ -f "$HERE/skylink_node.py" ]] || { echo 'Missing skylink_node.py' >&2; exit 1; }
if [[ ${1:-} == --help || ${1:-} == -h ]]; then
  exec python3 "$HERE/skylink_node.py" install --help
fi
# Validate all inputs and produce a no-change plan before package installation.
python3 "$HERE/skylink_node.py" install --plan "$@"
for arg in "$@"; do [[ $arg != --plan ]] || exit 0; done
[[ $EUID -eq 0 ]] || { echo 'Run with sudo to install, or use --plan.' >&2; exit 1; }
. /etc/os-release
[[ $ID == ubuntu && $VERSION_ID =~ ^(22.04|24.04|26.04)$ ]] || { echo 'Supported: Ubuntu 22.04, 24.04, 26.04.' >&2; exit 1; }
export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y wireguard-tools iptables python3
exec python3 "$HERE/skylink_node.py" install "$@"
