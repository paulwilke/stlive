#!/bin/bash
# tests/diff/run.sh [LABEL] [PHARO]: the differential suites one after another (each at most 30 min), the Rust reference
# (ref/stlive-rust, from tools/build-reference.sh) against the development control image (tools/build-dev.sh).
#   SUITES="control.sh save.sh"  runs only those (names in tests/diff)
#   PHARO (13 or 14)             stops unless the work image difftest1 runs that Pharo version
#   STLIVE_HOME                  the Pharo templates (default ~/.stlive; its default template is the version the
#                                work images get); STLIVE_DIR the work images (default .stlive-test/pharoPHARO,
#                                or .stlive-test); STL_HOME the control image (default .stl-home); STL_RUST
# Output: $OUT (default $TMPDIR/stl-suites)/LABEL/<suite>.txt and one line per suite; exit 1 when one failed.
label=${1:-diff}; want=${2:-}
cd "$(dirname "$0")/../.."
root=$PWD
# work images of one Pharo version per directory: an existing instance keeps the version it was made with
export STL_HOME=${STL_HOME:-$root/.stl-home} STLIVE_DIR=${STLIVE_DIR:-$root/.stlive-test${want:+/pharo$want}} STLIVE_HOME=${STLIVE_HOME:-$HOME/.stlive}
export STL_RUST=${STL_RUST:-$root/ref/stlive-rust}
[ -x "$STL_RUST" ] || { echo "no Rust reference at $STL_RUST: build it with tools/build-reference.sh" >&2; exit 2; }
[ -x "$root/launcher/stl" ] && [ -f "$STL_HOME/control.image" ] || { echo "no development control image in $STL_HOME: run tools/build-dev.sh" >&2; exit 2; }
mkdir -p "$STLIVE_DIR"
O=${OUT:-${TMPDIR:-/tmp}/stl-suites}/$label; mkdir -p "$O"
for i in difftest1 difftest2; do $STL_RUST -i $i stop --force >/dev/null 2>&1; $STL_RUST -i $i start >/dev/null 2>&1; done
v=$($STL_RUST -i difftest1 status 2>/dev/null | python3 -c 'import json,sys; print(json.load(sys.stdin)["result"]["pharo"])'); echo "work image: $v (STLIVE_DIR=$STLIVE_DIR)"
if [ -n "$want" ] && [[ $v != Pharo$want* ]]; then echo "work image is not Pharo $want, stop"; exit 1; fi
status=0
for t in ${SUITES:-control.sh smoke.sh globals-env.sh launcher-io.sh state-files.sh request-state.sh output.sh args.sh launcher-exit.sh process.sh commands.sh protocol.sh changes.sh run-init.sh lifecycle.sh test-run.sh save.sh}; do
  n=$(basename "$t" .sh); FL_SLOW=1 perl -e 'alarm 1800; exec @ARGV' bash "tests/diff/$n.sh" > "$O/$n.txt" 2>&1; rc=$?
  [ $rc = 0 ] || status=1
  echo "$label $n exit $rc $(grep -E '^---- ' "$O/$n.txt" | tail -1)"; grep -A6 -E '^FAIL' "$O/$n.txt" | head -40
done
for i in difftest1 difftest2; do $STL_RUST -i $i stop --force >/dev/null 2>&1; done
exit $status
