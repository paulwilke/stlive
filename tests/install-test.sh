#!/bin/bash
# tests/install-test.sh ARCHIVE [WORKDIR]: installation scenarios for a release archive made by tools/make-dist.sh.
# Uses only WORKDIR (default: a new temporary directory): fresh install with the real Pharo download, an update in
# place, an update interrupted during the build (the old installation must keep working), --bin next to a foreign
# stlive, --uninstall in a home that also holds other files. The control images it starts are stopped at the end.
set -uo pipefail
archive=$(cd "$(dirname "$1")" && pwd)/$(basename "$1")
w=${2:-$(mktemp -d "${TMPDIR:-/tmp}/stl-install-test.XXXXXX")}
mkdir -p "$w"; cd "$w" || exit 1
pass=0 fail=0
ok() { echo "PASS $1"; pass=$((pass + 1)); }
no() { echo "FAIL $1"; [ -n "${2:-}" ] && echo "$2" | sed 's/^/     /'; fail=$((fail + 1)); }
check() { local n=$1; shift; if "$@"; then ok "$n"; else no "$n"; fi; }
rm -rf unpack; mkdir unpack; tar -xzf "$archive" -C unpack
inst=$(echo unpack/*/install.sh); inst=$w/$inst
H=$w/home
snap() { ls -laR "$HOME/.stl" "$HOME/.stlive" 2>/dev/null | grep -v '^total' | grep -v ' \.\.$' | shasum; }
before_homes=$(snap)
vm_in() { # the VM binary of a get.pharo.org download in directory $1 (macOS app bundle or Linux layout)
  local c; for c in "$1/pharo-vm/Pharo.app/Contents/MacOS/Pharo" "$1/pharo-vm/pharo" "$1/pharo-vm/lib/pharo"; do
    [ -x "$c" ] && { echo "$c"; return 0; }; done; return 1
}
works() { STL_HOME=$1 "$1/bin/stlive" --version >/dev/null 2>&1 && STL_HOME=$1 "$1/bin/stl" ctl status >/dev/null 2>&1; }

echo "== release archive contents and ownership"
if python3 -I - "$archive" <<'PYTHON'
import sys
import tarfile

with tarfile.open(sys.argv[1]) as archive:
    entries = archive.getmembers()
    root = entries[0].name
    for name in ("README.md", "docs/operations.md", "skill/SKILL.md", "skill/references/workflows.md"):
        assert archive.getmember(f"{root}/{name}").isfile(), name
    for entry in entries:
        assert (entry.uid, entry.gid, entry.uname, entry.gname) == (0, 0, "root", "root"), entry.name
        assert "/._" not in entry.name, entry.name
PYTHON
then ok "archive ships documentation and skill with neutral metadata"
else no "archive contents and ownership"; fi

echo "== fresh install, Pharo downloaded"
rm -rf "$H"
out=$(STL_HOME=$H "$inst" 2>&1); rc=$?
check "fresh install exits 0" [ $rc = 0 ]
[ $rc = 0 ] || echo "$out" | tail -5
check "Pharo was downloaded into the home" [ -f "$H/pharo/Pharo.image" ]
check "the installed stlive answers" works "$H"
check "INSTALL.json is valid JSON" python3 -I -c 'import json,sys; json.load(open(sys.argv[1]))' "$H/INSTALL.json"
version=$(sed -n 's/.*"version":"\([^"]*\)".*/\1/p' "$(dirname "$inst")/VERSION")
check "the version is the archive's ($version)" [ "$(STL_HOME=$H "$H/bin/stlive" --version)" = "stlive $version" ]

echo "== update in place (the download is reused)"
t0=$(date +%s)
out=$(STL_HOME=$H "$inst" 2>&1); rc=$?
check "update exits 0" [ $rc = 0 ]
check "update did not download again" bash -c '! grep -q downloading <<<"$1"' _ "$out"
check "the updated stlive answers" works "$H"

echo "== update interrupted during the build"
STL_HOME=$H "$H/bin/stl" ctl status >/dev/null 2>&1   # a running control image, as in daily use
before=$(shasum "$H/control.image" | cut -c1-40)
# The build is made to hang deterministically: a wrapper VM runs the real one, except for the build step, where it
# records its pid and waits until it is killed (a real build may finish before any test could interrupt it).
rv=$(vm_in "$H/pharo")
rm -f "$w/build-vm.pid"
printf '#!/bin/bash\ncase " $* " in *"/.next/control.image st "*) echo $$ > "%s"; exec sleep 600 ;; esac\nexec "%s" "$@"\n' \
  "$w/build-vm.pid" "$rv" > "$w/hangvm"; chmod 755 "$w/hangvm"
STL_HOME=$H "$inst" --vm "$w/hangvm" --image "$H/pharo/Pharo.image" >/dev/null 2>&1 &
ipid=$!
for _ in $(seq 1 600); do [ -s "$w/build-vm.pid" ] && break; sleep 0.1; done
if [ -s "$w/build-vm.pid" ]; then
  kill -9 "$(cat "$w/build-vm.pid")"; wait "$ipid"; irc=$?
  check "the interrupted install fails" [ $irc != 0 ]
  check "the old control image file is untouched" [ "$(shasum "$H/control.image" | cut -c1-40)" = "$before" ]
  check "the old installation still answers" works "$H"
  check "no build directory is left" [ ! -e "$H/.next" ]
  check "the old INSTALL.json is kept" grep -q '"pharo_vm":"'"$rv"'"' "$H/INSTALL.json"
else
  kill "$ipid" 2>/dev/null; wait "$ipid"; no "interrupt the build" "the build step was not reached"
fi

echo "== --bin next to a foreign stlive"
mkdir -p bin1 bin2; printf '#!/bin/sh\necho foreign\n' > bin1/stlive; chmod 755 bin1/stlive
out=$(STL_HOME=$H "$inst" --bin "$w/bin1" 2>&1); rc=$?
check "--bin refuses to replace a foreign stlive" [ $rc != 0 ]
check "the foreign stlive is unchanged" [ "$(bin1/stlive)" = foreign ]
out=$(STL_HOME=$H "$inst" --bin "$w/bin2" 2>&1); rc=$?
check "--bin into an empty directory" [ $rc = 0 ]
check "the --bin link runs this installation" [ "$(readlink bin2/stlive)" = "$H/bin/stl" ]

echo "== update preserves the existing --bin link"
out=$(STL_HOME=$H "$inst" 2>&1); rc=$?
check "update without --bin exits 0" [ "$rc" = 0 ]
check "existing --bin link still runs stlive" [ "$(STL_HOME=$H "$w/bin2/stlive" --version)" = "stlive $version" ]

echo "== --uninstall"
rm -rf "$w/pharo14"; cp -R "$H/pharo" "$w/pharo14"   # the downloaded Pharo 14, for --vm/--image below
STL_HOME=$H "$inst" --uninstall >/dev/null 2>&1
check "uninstall removed the home" [ ! -e "$H" ]
check "uninstall removed the --bin link" [ ! -L bin2/stlive ]
check "uninstall left the foreign stlive" [ -x bin1/stlive ]

echo "== a home that holds other files"
F=$w/foreign; mkdir -p "$F"; echo mine > "$F/notes.txt"
out=$(STL_HOME=$F "$inst" 2>&1); rc=$?
check "install refuses a home with other files" [ $rc != 0 ]
check "the other files are untouched" [ "$(cat "$F/notes.txt")" = mine ]
E=$w/empty; mkdir -p "$E"
P14=${PHARO14:-$w/pharo14}   # a local Pharo 14 (no second download)
STL_HOME=$E "$inst" --vm "$(vm_in "$P14")" --image "$P14/Pharo.image" >/dev/null 2>&1
check "install with --vm/--image" works "$E"
echo mine > "$E/later.txt"
STL_HOME=$E "$inst" --uninstall >/dev/null 2>&1
check "uninstall keeps files it did not make" [ "$(cat "$E/later.txt" 2>/dev/null)" = mine ]
check "uninstall removed its own files" [ ! -e "$E/control.image" ] && [ ! -e "$E/bin" ]

check "~/.stl and ~/.stlive were not touched" [ "$(snap)" = "$before_homes" ]
for h in "$H" "$E"; do [ -x "$h/bin/stl" ] && STL_HOME=$h "$h/bin/stl" ctl stop >/dev/null 2>&1; done
echo "---- $pass passed, $fail failed  (work dir $w)"
[ $fail = 0 ]
