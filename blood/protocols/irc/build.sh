#!/usr/bin/env bash
# Build the native tools from a checkout with the workspace dependencies fetched.
set -euo pipefail

root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)"
out="${1:-$root/target/irc}"
mkdir -p -- "$out"
out="$(cd -- "$out" && pwd)"
cd "$root"
blood build irc.apps.server.main -o "$out/irc-server"
blood build irc.apps.client.main -o "$out/irc-client"
blood build irc.apps.bouncer.main -o "$out/irc-bouncer"
blood build irc.apps.ircx.main -o "$out/ircx"
blood build irc.apps.ircd.main -o "$out/ircd"
