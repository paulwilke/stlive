#!/bin/bash
# tools/build-reference.sh [OUT]: builds the last Rust stlive (the reference the differential tests compare with)
# from the git history into OUT (default ref/stlive-rust). Needs git and a Rust toolchain (cargo); nothing else in
# this repository needs Rust. The commit is the last one that had the Rust sources: 0.10.0 plus the fixes released
# with 0.11.0, the behaviour the Pharo implementation reproduces byte for byte.
set -euo pipefail
commit=c9a681d
root=$(cd "$(dirname "$0")/.." && pwd)
out=${1:-$root/ref/stlive-rust}
case $out in /*) ;; *) out=$PWD/$out ;; esac
if [ -x "$out" ] && [ "$(cat "$out.commit" 2>/dev/null)" = "$commit" ]; then echo "$out (up to date)"; exit 0; fi
command -v cargo >/dev/null || { echo "build-reference: cargo is needed to build the Rust reference" >&2; exit 1; }
src=$(mktemp -d "${TMPDIR:-/tmp}/stlive-ref.XXXXXX")
trap 'rm -rf "$src"' EXIT
git -C "$root" archive "$commit" | tar -x -C "$src"
(cd "$src" && cargo build --release --locked --quiet)
mkdir -p "$(dirname "$out")"
cp "$src/target/release/stlive" "$out"
echo "$commit" > "$out.commit"
echo "$out"
