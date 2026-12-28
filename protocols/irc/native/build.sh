#!/usr/bin/env bash
# Build natively for any of the five targets in the pinned basic-cli SDK.
set -euo pipefail
native=$(cd "$(dirname "$0")" && pwd)
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
revision=4bc39663b90e5117e3fd5e4fbb740e7138df5965
platform=https://github.com/roc-lang/basic-cli/releases/download/0.28.1/7brgwR8YUqfeGrkdfF1V4GPPN7DnP7ftqub9KcrTEZtr.tar.zst
http=https://github.com/roc-lang/http/releases/download/1.0.0/6ZUwqYhCS8PU9Mo6MF7oV82ET2o7KYb57CLKDq4cq4sS.tar.zst
library=libhost.a
suffix=
case "$(uname -s)-$(uname -m)" in
    Linux-x86_64)   sdk=x64musl; target=x86_64-unknown-linux-musl ;;
    Linux-aarch64)  sdk=arm64musl; target=aarch64-unknown-linux-musl ;;
    Darwin-x86_64)  sdk=x64mac; target=x86_64-apple-darwin ;;
    Darwin-arm64)   sdk=arm64mac; target=aarch64-apple-darwin ;;
    MINGW*-x86_64|MSYS*-x86_64)
        sdk=x64win; target=x86_64-pc-windows-msvc; library=host.lib; suffix=.exe ;;
    *) echo "Unsupported basic-cli host: $(uname -sm)" >&2; exit 1 ;;
esac
echo "Building IRC applications for $sdk ($target)"

# The optional cache contains cli.tar.zst, http.tar.zst and a basic-cli clone.
# Verify the same inputs whether building from a cache or from GitHub.
unpack() {
    local name=$1 url=$2 sha=$3 archive hash
    if [[ -n ${IRC_BUILD_CACHE:-} ]]; then
        archive="$IRC_BUILD_CACHE/$name.tar.zst"
    else
        archive="$scratch/$name.tar.zst"
        curl -fsSL --retry 3 "$url" -o "$archive"
    fi
    if command -v sha256sum >/dev/null; then
        hash=$(sha256sum < "$archive")
    else
        hash=$(shasum -a 256 < "$archive")
    fi
    [[ ${hash%% *} == "$sha" ]] || { echo "Invalid $name archive" >&2; exit 1; }
    mkdir "$scratch/$name"
    if command -v zstd >/dev/null; then
        zstd -dc < "$archive" | tar -xf - -C "$scratch/$name"
    else
        7z x -so "$archive" | tar -xf - -C "$scratch/$name"
    fi
}
unpack cli "$platform" aabb4b24baca04f86607b644be9f4ec8ff373de131b9aea909e2ec722e908356
unpack http "$http" e9efaa950e72f6f76cdf6eaf00424572fa69b04ba612732357ac0453678f02b4
repo=https://github.com/roc-lang/basic-cli.git
if [[ -n ${IRC_BUILD_CACHE:-} ]]; then repo="$IRC_BUILD_CACHE/basic-cli"; fi
git clone -q --depth 1 --branch 0.28.1 --no-checkout -c core.autocrlf=false "$repo" "$scratch/src"
git -C "$scratch/src" checkout -q --detach "$revision"
test "$(git -C "$scratch/src" rev-parse HEAD)" = "$revision"
git -C "$scratch/src" apply "$native/basic-cli.patch"
cp "$native/tls.rs" "$scratch/src/src/tls.rs"

# Retain the verified SDK's system libraries and ABI. Replace just the host
# for this target. The Windows adapter uses Zig with the dynamic MSVC CRT.
host="$scratch/cli/targets/$sdk/$library"
test -f "$host"
if [[ $sdk == x64win ]]; then
    (
        cd "$scratch/src"
        unset CARGO_TARGET_DIR
        python -c 'from scripts import build
env, _ = build.windows_build_env()
build.run("cargo", "build", "--locked", "--release", "--lib", "--target", build.WINDOWS_TARGET, env=env)'
    )
    cp "$scratch/src/target/$target/release/$library" "$host"
else
    key=${target//-/_}
    if [[ $sdk == *musl ]]; then
        compiler=CC_$key
        export "$compiler=${!compiler:-musl-gcc}"
    fi
    export "CFLAGS_$key=-fPIC"
    export RUSTFLAGS="${RUSTFLAGS:-} -Crelocation-model=pic"
    export CARGO_TARGET_DIR="${CARGO_TARGET_DIR:-$scratch/target}"
    cargo build --manifest-path "$scratch/src/Cargo.toml" --locked --release --lib --target "$target"
    cp "$CARGO_TARGET_DIR/$target/release/$library" "$host"
    if [[ $sdk == *musl ]]; then
        "$(rustc --print sysroot)/lib/rustlib/$(rustc -vV | sed -n 's/^host: //p')/bin/llvm-strip" --strip-unneeded "$host"
    fi
fi
for app in server client bouncer; do
    roc build --target="$sdk" --replace-dep "$platform" "$scratch/cli/main.roc" \
        --replace-dep "$http" "$scratch/http/main.roc" \
        "$native/../apps/$app.roc" --output="irc-$app$suffix"
done
