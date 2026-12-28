#!/bin/sh
# Build each library in isolation. Keep local checkout dependencies untouched.
set -eu

cd "$(dirname "$0")/.."
dest=${1:-dist}
mkdir -p "$dest"
dest=$(cd "$dest" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
trap 'exit 1' HUP INT TERM

for pkg in api-docs data media tui protocols/ftp protocols/http protocols/irc protocols/mail protocols/sftp protocols/torrent; do
    echo "Bundling $pkg"
    src="$tmp/$pkg/src"
    check="$tmp/$pkg/check"
    mkdir -p "$src" "$check" "$dest/$pkg"
    cp "$pkg"/*.roc LICENSE "$src/"
    set -- main.roc LICENSE
    if [ -f "$pkg/UPSTREAM-LICENSE" ]; then
        cp "$pkg/UPSTREAM-LICENSE" "$src/"
        set -- "$@" UPSTREAM-LICENSE
    fi
    case "$pkg" in
        protocols/irc|protocols/mail)
            # Both use only Base64. Stage its source once per standalone archive.
            mkdir "$src/data"
            cp data/Base64.roc "$src/data/"
            printf 'package [Base64] {}\n' > "$src/data/main.roc"
            sed 's|"../../data/main.roc"|"data/main.roc"|' "$pkg/main.roc" > "$src/main.roc"
            ;;
    esac
    (cd "$src" && roc bundle "$@")
    tar -xf "$src"/*.tar.zst -C "$check"
    # Roc 0.1.0 can crash in boxy_lowering on the extracted HTTP tests
    # even with one worker. Lambda-set specialisation avoids that pass.
    case "$pkg" in
        protocols/http) set -- --jobs=1 --opt=interpreter --specialize=yes ;;
        *) set -- --jobs=2 --opt=dev ;;
    esac
    (cd "$check" && roc check main.roc && roc test main.roc --no-cache "$@")
    cp "$src"/*.tar.zst "$dest/$pkg/"
done
