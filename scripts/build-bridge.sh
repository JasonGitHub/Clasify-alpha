#!/bin/bash
# Builds LibrespotBridge as one universal (arm64 + x86_64) static library for the app.
# Output: LibrespotBridge/target/universal/liblibrespot_bridge.a
# Run it before you build Clasify.xcodeproj. CI runs it too.
# The library is built again only when its sources, this script or the Rust compiler change:
# target/universal/stamp holds one hash of all three. CI keeps target/universal in a cache.
set -euo pipefail
script="$(cd "$(dirname "$0")" && pwd)/$(basename "$0")"
cd "$(dirname "$0")/../LibrespotBridge"
export MACOSX_DEPLOYMENT_TARGET=15.0
stamp=$( { find Cargo.lock Cargo.toml src include vendor -type f -print0 | LC_ALL=C sort -z | xargs -0 shasum -a 256
           shasum -a 256 < "$script"; rustc -vV; echo "$MACOSX_DEPLOYMENT_TARGET"; } | shasum -a 256 | cut -d' ' -f1 )
if [ -f target/universal/liblibrespot_bridge.a ] && [ "$(cat target/universal/stamp 2>/dev/null)" = "$stamp" ]; then
    echo "The bridge library is up to date (stamp $stamp)."
    lipo -info target/universal/liblibrespot_bridge.a
    exit 0
fi
targets=(aarch64-apple-darwin x86_64-apple-darwin)
rustup target add "${targets[@]}"
libs=()
for target in "${targets[@]}"; do
    cargo build --locked --release --lib --target "$target"
    libs+=("target/$target/release/liblibrespot_bridge.a")
done
mkdir -p target/universal
lipo -create "${libs[@]}" -output target/universal/liblibrespot_bridge.a
lipo -info target/universal/liblibrespot_bridge.a
echo "$stamp" > target/universal/stamp
