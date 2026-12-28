#!/usr/bin/env bash
set -euo pipefail

root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../../.." && pwd)"
tmp="$(mktemp -d "${TMPDIR:-/tmp}/blood-irc.XXXXXXXX")"
trap 'rm -rf -- "$tmp"' EXIT
cd "$root"
blood check protocols/irc
blood test protocols/irc
bash protocols/irc/build.sh "$tmp"
python3 -B protocols/irc/tests/apps.py \
    "$tmp/irc-server" "$tmp/irc-client" "$tmp/irc-bouncer" "$tmp/ircx" "$tmp/ircd"
python3 -B protocols/irc/tests/runtime.py "$tmp/ircd" "$tmp/irc-client" "$tmp/irc-bouncer"
python3 -B protocols/irc/tests/interactive.py "$tmp/ircd" "$tmp/irc-client" "$tmp/irc-bouncer" "$tmp/ircx"
python3 -B protocols/irc/tests/openssl_transport.py "$tmp/ircd" "$tmp/irc-client" "$tmp/irc-bouncer"
