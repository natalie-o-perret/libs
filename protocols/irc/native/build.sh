#!/usr/bin/env bash
# Build the three static Linux x86-64 IRC apps. Keep the release ABI, compiler
# inputs and existing HTTPS dependencies, replacing only the native host.
set -euo pipefail
native=$(cd "$(dirname "$0")" && pwd)
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
revision=4bc39663b90e5117e3fd5e4fbb740e7138df5965
platform=https://github.com/roc-lang/basic-cli/releases/download/0.28.1/7brgwR8YUqfeGrkdfF1V4GPPN7DnP7ftqub9KcrTEZtr.tar.zst
http=https://github.com/roc-lang/http/releases/download/1.0.0/6ZUwqYhCS8PU9Mo6MF7oV82ET2o7KYb57CLKDq4cq4sS.tar.zst
target=x86_64-unknown-linux-musl

# The optional cache contains cli.tar.zst, http.tar.zst and a basic-cli clone.
# Verify the same inputs whether building from a cache or from GitHub.
unpack() {
    local name=$1 url=$2 sha=$3 archive
    if [[ -n ${IRC_BUILD_CACHE:-} ]]; then
        archive="$IRC_BUILD_CACHE/$name.tar.zst"
    else
        archive="$scratch/$name.tar.zst"
        curl -fsSL --retry 3 "$url" -o "$archive"
    fi
    echo "$sha  $archive" | sha256sum --check
    mkdir "$scratch/$name"
    tar --zstd -xf "$archive" -C "$scratch/$name"
}
unpack cli "$platform" aabb4b24baca04f86607b644be9f4ec8ff373de131b9aea909e2ec722e908356
unpack http "$http" e9efaa950e72f6f76cdf6eaf00424572fa69b04ba612732357ac0453678f02b4
repo=https://github.com/roc-lang/basic-cli.git
if [[ -n ${IRC_BUILD_CACHE:-} ]]; then repo="$IRC_BUILD_CACHE/basic-cli"; fi
git clone -q --depth 1 --branch 0.28.1 --no-checkout "$repo" "$scratch/src"
git -C "$scratch/src" checkout -q --detach "$revision"
test "$(git -C "$scratch/src" rev-parse HEAD)" = "$revision"
git -C "$scratch/src" apply "$native/basic-cli.patch"
cp "$native/tls.rs" "$scratch/src/src/tls.rs"

export CC_x86_64_unknown_linux_musl="${CC_x86_64_unknown_linux_musl:-musl-gcc}"
export CARGO_TARGET_X86_64_UNKNOWN_LINUX_MUSL_RUSTFLAGS="-Crelocation-model=pic"
export CFLAGS_x86_64_unknown_linux_musl="-fPIC"
export CARGO_TARGET_DIR="${CARGO_TARGET_DIR:-$scratch/target}"
cargo build --manifest-path "$scratch/src/Cargo.toml" --locked --release --target "$target"
host="$scratch/cli/targets/x64musl/libhost.a"
cp "$CARGO_TARGET_DIR/$target/release/libhost.a" "$host"
"$(rustc --print sysroot)/lib/rustlib/$(rustc -vV | sed -n 's/^host: //p')/bin/llvm-strip" --strip-unneeded "$host"

for app in server client bouncer; do
    roc build --target=x64musl --replace-dep "$platform" "$scratch/cli/main.roc" \
        --replace-dep "$http" "$scratch/http/main.roc" \
        "$native/../apps/$app.roc" --output="irc-$app"
done
