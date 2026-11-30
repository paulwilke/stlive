#!/bin/bash
# build-image.sh STL_HOME BASE_IMAGE VM SRC_DIR SERVER_SRC_DIR
# Builds the control image into STL_HOME: a copy of BASE_IMAGE (any Pharo 14 image; its .changes and the .sources
# beside it are copied too) with the StLiveControl package loaded from SRC_DIR (Tonel), the StLive server sources
# from SERVER_SRC_DIR (for `init` and the sources hash), the VM pointer and the start scripts.
# Used by tools/build-dev.sh (development) and install.sh (release).
# Everything is built in STL_HOME/.next first; only a build without errors replaces the files in STL_HOME (after the
# running control image of STL_HOME is stopped). A failed or interrupted build leaves the old installation as it was.
set -euo pipefail
home=$1 base=$2 vm=$3 src=$4 serversrc=$5
here=$(cd "$(dirname "$0")" && pwd)
[ -f "$base" ] || { echo "build-image: no image $base" >&2; exit 1; }
[ -x "$vm" ] || { echo "build-image: no VM $vm" >&2; exit 1; }
[ -d "$src/StLiveControl" ] || { echo "build-image: no StLiveControl package in $src" >&2; exit 1; }
[ -d "$serversrc/StLive" ] || { echo "build-image: no StLive server sources in $serversrc" >&2; exit 1; }
src=$(cd "$src" && pwd)
case $src in *"'"*) echo "build-image: the source path must not contain an apostrophe: $src" >&2; exit 1 ;; esac
umask 077
mkdir -p "$home"
next=$home/.next
rm -rf "$next"; mkdir "$next"
trap 'rm -rf "$next"' EXIT
cp "$base" "$next/control.image"
[ -f "${base%.image}.changes" ] && cp "${base%.image}.changes" "$next/control.changes"
cp "$(dirname "$base")"/Pharo*.sources "$next/" 2>/dev/null || true
printf '%s' "$vm" > "$next/vm"
cp -R "$serversrc" "$next/server-src"
cat > "$next/build.st" <<EOF
Metacello new baseline: 'StLiveControl'; repository: 'tonel://$src'; onConflictUseIncoming; load.
"A method with a compile error loads as a stub that fails only when called: refuse to build such an image."
((PackageOrganizer default packageNamed: 'StLiveControl') methods select: [ :m | m isFaulty ])
	ifNotEmpty: [ :bad | Stdio stdout nextPutAll: 'BUILD ERROR: faulty methods: ' , (bad collect: [ :m | m printString ]) asArray printString; lf; flush. Smalltalk exitFailure ].
"A reference to a class this image does not have (Undeclared) would fail only when it runs: refuse that too."
((PackageOrganizer default packageNamed: 'StLiveControl') methods select: [ :m | m usesUndeclareds ])
	ifNotEmpty: [ :bad | Stdio stdout nextPutAll: 'BUILD ERROR: undeclared variables in: ' , (bad collect: [ :m | m printString ]) asArray printString; lf; flush. Smalltalk exitFailure ].
"The sources hash is computed once here, from server-src next to the image (written just above), and saved."
(Smalltalk globals at: #StlHome) resetSourcesHash.
[ Stdio stdout nextPutAll: 'sources hash: ' , (Smalltalk globals at: #StlHome) sourcesHash; lf; flush ]
	on: Error do: [ :e | Stdio stdout nextPutAll: 'BUILD ERROR: sources hash: ' , e messageText asString; lf; flush. Smalltalk exitFailure ].
Smalltalk snapshot: true andQuit: true.
EOF
cat > "$next/serve-control.st" <<'EOF'
"Start the control server. With STL_DEBUG_PORTFILE set when it starts, the image also runs the stlive server, so it can be debugged with stlive (unauthenticated, like any stlive image)."
(OSEnvironment current at: 'STLIVE_PORTFILE' ifAbsent: [ nil ]) ifNotNil: [ :p |
	"only in an image that has the stlive server (the development build from the template)"
	(Smalltalk globals at: #StLiveServer ifAbsent: [ nil ]) ifNotNil: [ :server | server startFromEnvironment ] ].
StlControl runFromEnvironment.
EOF
cp "$here/start-control.sh" "$next/start-control.sh"
"$vm" --headless "$next/control.image" st "$next/build.st" > "$next/build.log" 2>&1 || { cat "$next/build.log" >&2; exit 1; }
if grep -q 'BUILD ERROR' "$next/build.log"; then cat "$next/build.log" >&2; exit 1; fi
rm -f "$next/PharoDebug.log"; rm -rf "$next/pharo-local"

# The build is good: stop the old control image (politely, then by its pid, but only when that pid really runs this
# home's image) and move the new files into place.
for l in "$home/bin/stl" "$here/stl"; do [ -x "$l" ] && STL_HOME=$home "$l" ctl stop >/dev/null 2>&1 && break; done || true
if [ -f "$home/ctl.json" ]; then
  # (the stopping image removes ctl.json itself, possibly right now)
  old=$(sed -n 's/.*"pid":\([0-9][0-9]*\).*/\1/p' "$home/ctl.json" 2>/dev/null || true)
  if [ -n "$old" ] && ps -o command= -p "$old" 2>/dev/null | grep -qF "$home/control.image"; then
    kill "$old" 2>/dev/null || true
  fi
  rm -f "$home/ctl.json"
fi
rm -f "$home/control.changes" "$home"/Pharo*.sources
rm -rf "$home/server-src"
for f in "$next"/*; do mv -f "$f" "$home/"; done
