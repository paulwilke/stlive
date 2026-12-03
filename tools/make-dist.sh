#!/bin/bash
# tools/make-dist.sh [VERSION [OUTDIR]]: the release archive OUTDIR/stlive-VERSION-<os>.tar.gz (default OUTDIR: dist/).
# Run in a checkout (needs cc and python3). The archive needs neither: install.sh in it downloads Pharo 14 (or takes
# --vm/--image) and builds the control image.
# Contents: install.sh, VERSION, README.md, LICENSE, THIRD-PARTY-NOTICES, bin/stl (the C launcher; on macOS for arm64
# and x86_64, on Linux statically linked), bin/stl.sh, share/src (StLiveControl, Tonel), share/server-src (the StLive
# server sources), share/launcher (build scripts), docs/ and skill/.
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
src=$here/smalltalk/src
# The version `stlive --version` reports (StlHelp); VERSION, when given, must be the same (as for a tag vX.Y.Z).
code=$(sed -n 's/.*"version": "stlive \([^"\\]*\)\\n".*/\1/p' "$src/StLiveControl/StlHelp.class.st")
[ -n "$code" ] || { echo "make-dist: no version found in StlHelp.class.st" >&2; exit 1; }
version=${1:-$code}
[ "$version" = "$code" ] || { echo "make-dist: VERSION $version differs from the version in StlHelp.class.st ($code)" >&2; exit 1; }
out=${2:-$here/dist}
case $(uname -s) in Darwin) os=macos ;; Linux) os=linux-$(uname -m) ;; *) os=$(uname -s | tr A-Z a-z)-$(uname -m) ;; esac
name=stlive-$version-$os
stage=$(mktemp -d "${TMPDIR:-/tmp}/stl-dist.XXXXXX")
trap 'rm -rf "$stage"' EXIT
d=$stage/$name
mkdir -p "$d/bin" "$d/share/src" "$d/share/launcher" "$out"
python3 -I "$here/tools/server_src.py" "$src" "$d/share/server-src"
# only the Tonel files of the two packages (no tests, nothing a test run may have left in the tree)
for p in BaselineOfStLiveControl StLiveControl; do
  extra=$(find "$src/$p" -mindepth 1 \( -type d -o ! -name '*.st' ! -name .DS_Store \) -print)
  [ -z "$extra" ] || { echo "make-dist: unexpected entries in smalltalk/src/$p:" >&2; echo "$extra" >&2; exit 1; }
  mkdir -p "$d/share/src/$p"; cp "$src/$p"/*.st "$d/share/src/$p/"
done
if [ "$os" = macos ]; then
  cc -O2 -Wall -arch arm64 -arch x86_64 -mmacosx-version-min=11.0 -o "$d/bin/stl" "$here/launcher/stl.c"
elif [ "$(uname -s)" = Linux ]; then
  # static (it uses no NSS: loopback only), so the bundled launcher runs whatever glibc the user's distribution has;
  # dynamic when this system has no static libc (install.sh compiles or falls back to stl.sh where it does not run)
  cc -O2 -Wall -static -o "$d/bin/stl" "$here/launcher/stl.c" 2>/dev/null || cc -O2 -Wall -o "$d/bin/stl" "$here/launcher/stl.c"
else
  cc -O2 -Wall -o "$d/bin/stl" "$here/launcher/stl.c"
fi
cp "$here/launcher/stl.sh" "$d/bin/stl.sh"
cp "$here/launcher/stl.c" "$here/launcher/build-image.sh" "$here/launcher/start-control.sh" "$d/share/launcher/"
cp "$here/install.sh" "$d/install.sh"
cp "$here/README.md" "$here/CHANGELOG.md" "$here/LICENSE" "$here/THIRD-PARTY-NOTICES" "$d/"
mkdir -p "$d/docs" "$d/skill/references"
cp "$here/docs/"*.md "$d/docs/"
cp "$here/skill/SKILL.md" "$d/skill/"
cp "$here/skill/references/"*.md "$d/skill/references/"
chmod 755 "$d/install.sh" "$d/bin/stl" "$d/bin/stl.sh" "$d/share/launcher/build-image.sh" "$d/share/launcher/start-control.sh"
commit=$(git -C "$here" rev-parse --short HEAD 2>/dev/null || echo unknown)
printf '{"version":"%s","os":"%s","commit":"%s","built":"%s"}\n' \
  "$version" "$os" "$commit" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" > "$d/VERSION"
python3 -I - "$d" "$out/$name.tar.gz" <<'PYTHON'
import pathlib
import sys
import tarfile

directory, archive = map(pathlib.Path, sys.argv[1:])

def normalize_owner(entry):
    entry.uid = entry.gid = 0
    entry.uname = entry.gname = "root"
    return entry

with tarfile.open(archive, "w:gz") as output:
    output.add(directory, arcname=directory.name, filter=normalize_owner)
PYTHON
echo "$out/$name.tar.gz"
