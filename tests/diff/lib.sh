# Differential test helpers: the same command line through the Rust CLI (reference) and through the control image.
# Source it from a test script in this directory:
#   . "$(dirname "$0")/lib.sh"
#   start_rust_instance NAME            # a work image both CLIs talk to (started with the Rust CLI)
#   both -i NAME eval '3 + 4'          # PASS when stdout, stderr and exit code agree after normalisation
#   both_exit 2 eval                    # usage errors: only the exit codes are compared (clap prints text, stl JSON)
#   summary                             # prints the totals; exit 1 when something failed
# Environment it sets: STL_HOME (default ROOT/.stl-home, the development control image of tools/build-dev.sh),
# STLIVE_DIR (default ROOT/.stlive-test, the work images), STLIVE_HOME (~/.stlive, the Pharo templates, read only;
# override for init tests). R = Rust binary, L = C launcher, B = bash launcher.
# BOTH_STDIN: when set, its content is the stdin of both commands. NORM_EXTRA: more normalisation rules (norm.py).
TESTS=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
ROOT=$(cd "$TESTS/../.." && pwd)
export STL_HOME=${STL_HOME:-$ROOT/.stl-home}
export STLIVE_DIR=${STLIVE_DIR:-$ROOT/.stlive-test}
export STLIVE_HOME=${STLIVE_HOME:-$HOME/.stlive}
R=${STL_RUST:-$ROOT/ref/stlive-rust}
[ -x "$R" ] || { echo "no Rust reference at $R: build it with tools/build-reference.sh (or set STL_RUST)" >&2; exit 2; }
L=$ROOT/launcher/stl
B=$ROOT/launcher/stl.sh
mkdir -p "$STLIVE_DIR"
pass=0; fail=0; failed_names=()
_tmp=$(mktemp -d "${TMPDIR:-/tmp}/stl-diff.XXXXXX")
_started=()
_cleanup() { for n in "${_started[@]}"; do "$R" -i "$n" stop --force >/dev/null 2>&1; done; rm -rf "$_tmp"; }
trap _cleanup EXIT

ok() { echo "PASS $1"; pass=$((pass+1)); }
no() { echo "FAIL $1"; [ -n "${2:-}" ] && echo "$2" | sed 's/^/     /'; fail=$((fail+1)); failed_names+=("$1"); }

# run_one PROGRAM ARGS... -> $_tmp/out, $_tmp/err, $_tmp/rc (normalised)
_run() {
  local tag=$1; shift
  if [ -n "${BOTH_STDIN+x}" ]; then printf '%s' "$BOTH_STDIN" | "$@" >"$_tmp/$tag.out.raw" 2>"$_tmp/$tag.err.raw"
  else "$@" </dev/null >"$_tmp/$tag.out.raw" 2>"$_tmp/$tag.err.raw"; fi
  echo $? >"$_tmp/$tag.rc"
  python3 -I "$TESTS/norm.py" <"$_tmp/$tag.out.raw" >"$_tmp/$tag.out"
  python3 -I "$TESTS/norm.py" <"$_tmp/$tag.err.raw" >"$_tmp/$tag.err"
}

# both ARGS...: same stdout, stderr and exit code
both() {
  local name="${NAME:-$*}"
  _run r "$R" "$@"; _run l "$L" "$@"
  if cmp -s "$_tmp/r.out" "$_tmp/l.out" && cmp -s "$_tmp/r.err" "$_tmp/l.err" && cmp -s "$_tmp/r.rc" "$_tmp/l.rc"; then ok "$name"
  else no "$name" "$(echo "exit rust=$(cat "$_tmp/r.rc") stl=$(cat "$_tmp/l.rc")"; diff "$_tmp/r.out" "$_tmp/l.out" | head -${DIFF_LINES:-12}; diff "$_tmp/r.err" "$_tmp/l.err" | head -6)"; fi
}

# both_exit CODE ARGS...: both end with this exit code (for usage errors, whose text differs by design)
both_exit() {
  local want=$1; shift
  local name="${NAME:-exit $want: $*}"
  _run r "$R" "$@"; _run l "$L" "$@"
  if [ "$(cat "$_tmp/r.rc")" = "$want" ] && [ "$(cat "$_tmp/l.rc")" = "$want" ]; then ok "$name"
  else no "$name" "exit rust=$(cat "$_tmp/r.rc") stl=$(cat "$_tmp/l.rc"); stl: $(head -c 300 "$_tmp/l.out.raw")"; fi
}

# check NAME COMMAND...: a plain assertion
check() { local name=$1; shift; if "$@"; then ok "$name"; else no "$name" "$*"; fi; }

# The last raw (unnormalised) outputs: $(last_out r) / $(last_out l)
last_out() { cat "$_tmp/$1.out.raw"; }

json() { python3 -I -c "import json,sys; d=json.load(sys.stdin); print($1)"; }

# start_rust_instance NAME: a running work image in $STLIVE_DIR, stopped (force) when the script ends
start_rust_instance() {
  "$R" -i "$1" stop --force >/dev/null 2>&1
  "$R" -i "$1" start >/dev/null || { echo "cannot start $1"; exit 1; }
  _started+=("$1")
}

summary() {
  echo "---- $pass passed, $fail failed"
  [ $fail = 0 ] || { printf '  failed: %s\n' "${failed_names[@]}"; exit 1; }
}
