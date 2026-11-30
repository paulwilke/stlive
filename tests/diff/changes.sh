#!/bin/bash
# Differential tests of `changes list`, `changes show` and `changes watch` (StlCmdChanges*), and a self-check of
# StlUnifiedDiff (the port of the similar crate's unified diff) against similar 2.7.0 itself.
#   tests/diff/changes.sh                 everything
#   CHANGES_FUZZ=0 tests/diff/changes.sh  skip the random diff self-check (it needs cargo; similar 2.7.0 comes from crates.io)
#   CHANGES_FUZZ_CASES=N             random pairs per seed (default 4000, seeds 1..5)
#   CHANGES_DIFFTOOL_DIR=D           where the Rust side of the self-check is built (default $TMPDIR/stl-changes-difftool)
# The self-check evaluates StlUnifiedDiff in the control image through its debug port (instance `ctl` in STLIVE_DIR);
# a control image without one is restarted with one (STL_DEBUG_PORTFILE).
# Work images: chan1 (real recorded changes), chan2 (answers stubbed into its StLiveCommands), chan3 (many changes).
. "$(dirname "$0")/lib.sh"
PY="python3 -I"

# ------------------------------------------------------------------------------------------------ helpers

# both_log ARGS...: like `both`, each CLI with its own --log file; the two call logs must agree too (normalised: ts,
# duration_ms)
both_log() {
  local name="log: $*" t
  rm -f "$_tmp/r.log" "$_tmp/l.log"
  _run r "$R" --log "$_tmp/r.log" "$@"; _run l "$L" --log "$_tmp/l.log" "$@"
  for t in r l; do touch "$_tmp/$t.log"; $PY "$TESTS/norm.py" <"$_tmp/$t.log" >"$_tmp/$t.lognorm"; done
  if cmp -s "$_tmp/r.out" "$_tmp/l.out" && cmp -s "$_tmp/r.err" "$_tmp/l.err" && cmp -s "$_tmp/r.rc" "$_tmp/l.rc" \
     && cmp -s "$_tmp/r.lognorm" "$_tmp/l.lognorm" && [ -s "$_tmp/r.lognorm" ]; then ok "$name"
  else no "$name" "$(echo "exit rust=$(cat "$_tmp/r.rc") stl=$(cat "$_tmp/l.rc")"; diff "$_tmp/r.out" "$_tmp/l.out" | head -6; diff "$_tmp/r.lognorm" "$_tmp/l.lognorm" | head -6)"; fi
}

# watch_both SECONDS SIGNAL ARGS...: start `changes watch` through both CLIs at once, send SIGNAL after SECONDS (none
# when SIGNAL is -), compare stdout, stderr, exit code and the call log. WATCH_DURING: a command run after 1 s
# (once, while both watch). Runs both in parallel so that both see the same image state.
watch_both() {
  local secs=$1 sig=$2; shift 2
  local name="${NAME:-watch $sig: $*}"
  rm -f "$_tmp/wr.log" "$_tmp/wl.log"
  $PY - "$secs" "$sig" "$_tmp" "$R" "$L" "${WATCH_DURING:-}" "$@" <<'EOF'
import os, signal, subprocess, sys, time
secs, sig, tmp, r, l, during = float(sys.argv[1]), sys.argv[2], sys.argv[3], sys.argv[4], sys.argv[5], sys.argv[6]
args = sys.argv[7:]
def spawn(prog, tag):
    a = [x.replace("@LOG@", f"{tmp}/w{tag}.log") for x in args]
    return subprocess.Popen([prog] + a, stdin=subprocess.DEVNULL, stdout=open(f"{tmp}/w{tag}.out.raw", "wb"),
                            stderr=open(f"{tmp}/w{tag}.err.raw", "wb"),
                            preexec_fn=lambda: signal.signal(signal.SIGINT, signal.SIG_DFL))
procs = {"r": spawn(r, "r"), "l": spawn(l, "l")}
start = time.time()
if during:
    time.sleep(1.0)
    subprocess.run(["bash", "-c", during], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
while time.time() - start < secs and any(p.poll() is None for p in procs.values()):
    time.sleep(0.05)
for tag, p in procs.items():
    if p.poll() is None and sig != "-":
        p.send_signal(getattr(signal, sig))
for tag, p in procs.items():
    try:
        rc = p.wait(timeout=20)
    except subprocess.TimeoutExpired:
        p.kill(); rc = "hung"
    rc = 128 - rc if isinstance(rc, int) and rc < 0 else rc   # killed by a signal: the shell's 128+n
    open(f"{tmp}/w{tag}.rc", "w").write(f"{rc}\n")
EOF
  local t
  for t in r l; do
    $PY "$TESTS/norm.py" <"$_tmp/w$t.out.raw" >"$_tmp/w$t.out"
    $PY "$TESTS/norm.py" <"$_tmp/w$t.err.raw" >"$_tmp/w$t.err"
    touch "$_tmp/w$t.log"; $PY "$TESTS/norm.py" <"$_tmp/w$t.log" >"$_tmp/w$t.lognorm"
  done
  if cmp -s "$_tmp/wr.out" "$_tmp/wl.out" && cmp -s "$_tmp/wr.err" "$_tmp/wl.err" && cmp -s "$_tmp/wr.rc" "$_tmp/wl.rc" \
     && cmp -s "$_tmp/wr.lognorm" "$_tmp/wl.lognorm"; then ok "$name ($(wc -l <"$_tmp/wr.out" | tr -d ' ') lines, exit $(cat "$_tmp/wr.rc"))"
  else no "$name" "$(echo "exit rust=$(cat "$_tmp/wr.rc") stl=$(cat "$_tmp/wl.rc")"; diff "$_tmp/wr.out" "$_tmp/wl.out" | head -8; diff "$_tmp/wr.err" "$_tmp/wl.err" | head -4; diff "$_tmp/wr.lognorm" "$_tmp/wl.lognorm" | head -4)"; fi
}

compile() { "$R" -i "$1" method compile "$2" "$3" ${4:+--protocol "$4"} >/dev/null || echo "compile failed: $2 $3"; }
count_changes() { "$R" -i "$1" changes list --limit 0 | json 'd["result"]["total"]'; }

# ------------------------------------------------------------------------------------------------ chan1: real changes

start_rust_instance chan1

# nothing recorded yet
both -i chan1 changes list
both -i chan1 changes list --pretty
both -i chan1 --text changes list
both -i chan1 changes show 1
both -i chan1 changes show 0
both -i chan1 changes show 0 --pretty
both -i chan1 --text changes show 0
both -i chan1 changes show 18446744073709551615
both_log -i chan1 changes show 1
both_log -i chan1 changes list

# record changes: a class, new methods, edits (one and several hunks, missing final newline), unicode, a removal
"$R" -i chan1 class create ChanFoo --package ChanPkg --ivars 'a b' >/dev/null
compile chan1 ChanFoo $'foo\n\t^ 1' accessing
compile chan1 ChanFoo $'foo\n\t"changed"\n\t^ 2'
long=$'bar\n\t| x |\n\tx := 0.\n\tx := x + 1.\n\tx := x + 2.\n\tx := x + 3.\n\tx := x + 4.\n\tx := x + 5.\n\tx := x + 6.\n\tx := x + 7.\n\tx := x + 8.\n\t^ x'
compile chan1 ChanFoo "$long" accessing
compile chan1 ChanFoo "${long/x := 0./x := 100.}"
long2=${long/x + 1./x + 10.}; long2=${long2/x + 8./x * 8.}; long2=${long2/\^ x/^ x negated}
compile chan1 ChanFoo "$long2"
compile chan1 ChanFoo $'umlaut\n\t"äöü € 😀   tab\there"\n\t^ \x27ß\x27' accessing
compile chan1 ChanFoo $'umlaut\n\t"äöü € 😀"\n\t^ \x27ßß\x27'
compile chan1 ChanFoo $'foo\n\t"changed"\n\t^ 2'                              # unchanged source: an empty diff
compile chan1 'ChanFoo class' $'make\n\t^ self new' 'instance creation'
compile chan1 'ChanFoo class' $'make\n\t"comment"\n\n\n\n\n\n\t^ self new\n\n\n\n'
"$R" -i chan1 eval "ChanFoo compile: 'viaEval ^ 42' classified: 'eval'" >/dev/null
"$R" -i chan1 eval "ChanFoo compile: 'viaEval
	^ 43' classified: 'eval'" >/dev/null
"$R" -i chan1 method remove ChanFoo viaEval --force >/dev/null
"$R" -i chan1 class create ChanFoo --package ChanPkg --ivars 'a b c' >/dev/null
n=$(count_changes chan1)
check "chan1 has recorded changes ($n)" test "${n:-0}" -ge 14

for i in $(seq 0 $((n + 1))); do
  both -i chan1 changes show "$i"
done
for i in 2 3 5 6 8 11; do
  both -i chan1 changes show "$i" --pretty
  both -i chan1 --text changes show "$i"
done
both_log -i chan1 changes show 3
both_log -i chan1 --pretty changes show 6
both_log -i chan1 --text changes show 8
both_log -i chan1 --tag t1 changes show 5
both_log -i chan1 changes list --limit 3
both -i chan1 changes show --pretty -- 3
both -i chan1 changes show 03

# changes list: every option, combinations, odd values
both -i chan1 changes list
both -i chan1 changes list --pretty
both -i chan1 --text changes list
both -i chan1 changes list --offset 2
both -i chan1 changes list --limit 3
both -i chan1 changes list --since 4
both -i chan1 changes list --since 4 --offset 1 --limit 2
both -i chan1 changes list --offset 1 --since 2
both -i chan1 changes list --limit 0
both -i chan1 changes list --offset 1000
both -i chan1 changes list --since 1000 --limit 5
both -i chan1 changes list --offset=3 --limit=2
both -i chan1 changes list --limit +2
both -i chan1 changes list --offset=+1 --since +0
both -i chan1 changes show +3
both -i chan1 changes list --since 0
both -i chan1 changes list --limit 18446744073709551615
both -i chan1 changes list --offset 18446744073709551615
STLIVE_INSTANCE=chan1 NAME="env instance: changes list" both changes list --limit 2

# usage errors (clap's prose versus our JSON: only the exit code is compared)
both_exit 2 -i chan1 changes
both_exit 2 -i chan1 changes bogus
both_exit 2 -i chan1 changes show
both_exit 2 -i chan1 changes show abc
both_exit 2 -i chan1 changes show -1
both_exit 2 -i chan1 changes show 1 2
both_exit 2 -i chan1 changes show 1.5
both_exit 2 -i chan1 changes show 18446744073709551616
both_exit 2 -i chan1 changes show 1 --bogus
both_exit 2 -i chan1 changes list extra
both_exit 2 -i chan1 changes list --limit
both_exit 2 -i chan1 changes list --limit x
both_exit 2 -i chan1 changes list --offset -1
both_exit 2 -i chan1 changes list --since ''
both_exit 2 -i chan1 changes list --bogus
both_exit 2 -i chan1 changes list --limit 1 --limit 4
both_exit 2 -i chan1 changes list --since=1 --since 2
both_exit 2 -i chan1 changes list --limit 18446744073709551616
both_exit 2 -i chan1 changes list --limit +
both_exit 2 -i chan1 changes list --limit ' 2'
both_exit 2 -i chan1 changes show ++3
both_exit 2 -i chan1 changes watch --interval 5 --interval 6
both_exit 2 -i chan1 changes watch --interval 18446744073709551616
both_exit 2 -i chan1 changes watch extra
both_exit 2 -i chan1 changes watch --interval
both_exit 2 -i chan1 changes watch --interval x
both_exit 2 -i chan1 changes watch --interval -5

# a missing instance: not_running (exit 3, logged with exit code 1)
both -i chanmissing changes list
both -i chanmissing changes show 1
both -i chanmissing changes show 1 --pretty
both_log -i chanmissing changes show 1
both -i chanmissing changes watch
both_log -i chanmissing changes watch --interval 10
both_log -i chanmissing --text changes watch

# watch: the recorded changes at once, then the new ones; ended by a signal (130/143, nothing logged)
WATCH_DURING="'$R' -i chan1 method compile ChanFoo \$'watched\n\t^ 1' --protocol w" \
  NAME="watch: existing and new changes, SIGINT" watch_both 2.5 SIGINT -i chan1 changes watch --interval 200
WATCH_DURING="'$R' -i chan1 method compile ChanFoo \$'watched\n\t^ 2'" \
  NAME="watch --pretty (compact lines), SIGTERM, --log" watch_both 2.5 SIGTERM -i chan1 --pretty --log @LOG@ changes watch --interval 150
NAME="watch --text, SIGINT" watch_both 1.5 SIGINT -i chan1 --text changes watch
NAME="watch --interval=50, SIGINT" watch_both 1.2 SIGINT -i chan1 changes watch --interval=50
NAME="watch --interval 0, SIGHUP" watch_both 1.2 SIGHUP -i chan1 changes watch --interval 0

# a Ctrl-C reaches the control image as a cancel: it serves the next request at once
both -i chan1 changes list --limit 1

# ------------------------------------------------------------------------------------------------ chan3: > 200 changes

start_rust_instance chan3
"$R" -i chan3 class create ChanBar --package ChanPkg3 >/dev/null
"$R" -i chan3 eval "1 to: 230 do: [ :i | ChanBar compile: 'm' , i printString , ' ^ ' , i printString classified: 'gen' ]" >/dev/null
both -i chan3 changes list
both -i chan3 changes list --limit 300 --offset 5
both -i chan3 changes list --since 200
both -i chan3 changes show 231
NAME="watch pages through 231 changes (limit 200 per poll)" watch_both 2.5 SIGINT -i chan3 changes watch --interval 100

# ------------------------------------------------------------------------------------------------ chan2: stubbed answers

start_rust_instance chan2
stub() { local src=${1//\'/\'\'}; "$R" -i chan2 eval "StLiveCommands compile: '$src' classified: 'stub'" | grep -q '"ok":true' || echo "stub failed: $1"; }

# changes.show answers of every shape main::add_diff meets
stub "cmdChangesShow: args
	| i |
	i := args at: 'index'.
	i = 1 ifTrue: [ ^ self ok: (self m: { 'old_source' -> ('a' , String crlf , 'b' , String cr , 'c' , String crlf). 'new_source' -> ('a' , String lf , 'B' , String cr , 'c') }) ].
	i = 2 ifTrue: [ ^ self ok: (self m: { 'kind' -> 'method-compile'. 'new_source' -> 'x ^ 1' }) ].
	i = 3 ifTrue: [ ^ self m: { 'ok' -> true } ].
	i = 4 ifTrue: [ ^ self ok: 'just a string' ].
	i = 5 ifTrue: [ ^ self ok: (self m: { 'old_source' -> 'x ^ 1'. 'new_source' -> nil }) ].
	i = 6 ifTrue: [ ^ self ok: (self m: { 'diff' -> 'stale'. 'old_source' -> 'x'. 'new_source' -> 'y' }) ].
	i = 7 ifTrue: [ ^ self ok: (self m: { 'old_source' -> 'same'. 'new_source' -> 'same' }) ].
	i = 8 ifTrue: [ ^ self m: { 'ok' -> false. 'error' -> (self m: { 'code' -> 'x'. 'message' -> 'y' }). 'result' -> (self m: { 'old_source' -> 'a'. 'new_source' -> 'b' }) } ].
	i = 9 ifTrue: [ ^ self ok: (self m: { 'old_source' -> nil. 'new_source' -> 3 }) ].
	i = 10 ifTrue: [ ^ self ok: (self m: { 'old_source' -> 3. 'new_source' -> 'x' }) ].
	i = 11 ifTrue: [ ^ self ok: nil ].
	i = 12 ifTrue: [ ^ self ok: (self m: { 'old_source' -> ''. 'new_source' -> '' }) ].
	i = 13 ifTrue: [ ^ self ok: (self m: { 'old_source' -> ''. 'new_source' -> ('a' , String lf) }) ].
	i = 14 ifTrue: [ ^ self ok: (self m: { 'old_source' -> (String new: 3 withAll: Character cr). 'new_source' -> (String new: 2 withAll: Character lf) }) ].
	i = 15 ifTrue: [ ^ self ok: (self m: { 'old_source' -> (String withAll: ((1 to: 150) collect: [ :k | (k \\\\ 7) printString first ]) asArray) . 'new_source' -> (String lf join: ((1 to: 150) collect: [ :k | (k \\\\ 5) printString ])) }) ].
	i = 16 ifTrue: [ ^ self m: { 'ok' -> true. 'result' -> #(1 2) } ].
	^ self fail: 'unknown_change' message: 'No change #' , i printString"
for i in $(seq 1 17); do
  both -i chan2 changes show "$i"
done
for i in 1 3 6 8 13; do
  both -i chan2 changes show "$i" --pretty
  both -i chan2 --text changes show "$i"
  both_log -i chan2 changes show "$i"
done

# changes.list answers: not ok (list and watch fail), odd change entries (watch prints them as they are)
stub "cmdChangesList: args
	^ self fail: 'stubbed' message: 'changes.list fails here'"
both -i chan2 changes list
both_log -i chan2 changes list --since 3
NAME="watch: an answer that is not ok ends it (exit 1)" watch_both 5 - -i chan2 changes watch
NAME="watch --pretty: the failing answer is pretty, logged" watch_both 5 - -i chan2 --pretty --log @LOG@ changes watch
NAME="watch --text: the failing answer as text" watch_both 5 - -i chan2 --text changes watch

stub "cmdChangesList: args
	(args at: 'since') = 0 ifFalse: [ ^ self ok: (self m: { 'changes' -> #() }) ].
	^ self ok: (self m: { 'changes' -> {
		self m: { 'index' -> 3. 'note' -> 'first' }.
		'a string'.
		42.
		self m: { 'index' -> 'nine'. 'x' -> nil }.
		self m: { 'ok' -> false. 'index' -> 2. 'error' -> (self m: { 'code' -> 'odd'. 'message' -> 'a change with ok' }) }.
		self m: { 'index' -> -4 }.
		self m: { 'index' -> 7.5 }.
		#(1 2) } })"
NAME="watch: odd change entries" watch_both 1.5 SIGINT -i chan2 changes watch --interval 100
NAME="watch --log: a change with an ok key is logged" watch_both 1.5 SIGINT -i chan2 --log @LOG@ changes watch --interval 100
NAME="watch --text: odd change entries" watch_both 1.5 SIGINT -i chan2 --text changes watch --interval 100

stub "cmdChangesList: args
	^ self ok: (self m: { 'changes' -> 'not an array' })"
NAME="watch: changes not an array" watch_both 1 SIGINT -i chan2 changes watch --interval 100
stub "cmdChangesList: args
	^ self ok: 5"
NAME="watch: result not an object" watch_both 1 SIGINT -i chan2 changes watch --interval 100

stub "cmdChangesList: args
	(Delay forSeconds: 40) wait.
	^ self ok: (self m: { 'changes' -> #() })"
# the request is cancelled in the control image: a Ctrl-C does not wait for the answer
NAME="watch: Ctrl-C while the image is slow to answer" watch_both 1 SIGINT -i chan2 changes watch
stub "cmdChangesList: args
	^ self ok: (self m: { 'changes' -> #() })"

# ------------------------------------------------------------------------------------------------ StlUnifiedDiff self-check

fuzz() {
  local ctlport="$STLIVE_DIR/ctl.port.json" tool="${CHANGES_DIFFTOOL_DIR:-${TMPDIR:-/tmp}/stl-changes-difftool}"
  command -v cargo >/dev/null || { no "diff self-check" "cargo not found"; return; }
  # the Rust side: a tiny program built against the vendored similar 2.7.0 (offline)
  mkdir -p "$tool/src"
  cat >"$tool/Cargo.toml" <<'EOF'
[package]
name = "difftool"
version = "0.1.0"
edition = "2021"

[dependencies]
similar = "=2.7.0"
serde_json = "=1.0.151"

[workspace]
EOF
  cat >"$tool/src/main.rs" <<'EOF'
// JSON lines [old, new] in; one JSON string per pair out: the diff exactly as stlive's main::add_diff builds it
// (TextDiff::from_lines, context radius 2, header before/after), without add_diff's CR normalisation.
use std::io::{BufRead, Write};
fn main() {
    let mut out = std::io::BufWriter::new(std::io::stdout());
    for line in std::io::stdin().lock().lines() {
        let v: serde_json::Value = serde_json::from_str(&line.unwrap()).unwrap();
        let (o, n) = (v[0].as_str().unwrap(), v[1].as_str().unwrap());
        let diff = similar::TextDiff::from_lines(o, n);
        let s = diff.unified_diff().context_radius(2).header("before", "after").to_string();
        writeln!(out, "{}", serde_json::Value::String(s)).unwrap();
    }
}
EOF
  # offline when the crates are in cargo's cache, else with a download
  (cd "$tool" && { cargo build --offline --release -q 2>/dev/null || cargo build --release -q; }) ||
    { no "diff self-check" "cargo build failed in $tool"; return; }
  # the Pharo side: the control image's debug port (instance ctl in STLIVE_DIR); restart it with one when it has none
  if ! "$R" -i ctl ping >/dev/null 2>&1; then
    "$L" ctl stop >/dev/null 2>&1
    STL_DEBUG_PORTFILE="$ctlport" "$L" ctl status >/dev/null
  fi
  "$R" -i ctl ping >/dev/null 2>&1 || { no "diff self-check" "the control image has no debug port"; return; }
  local seed
  for seed in 1 2 3 4 5; do
    $PY - "${CHANGES_FUZZ_CASES:-4000}" "$seed" >"$_tmp/fz.in" <<'EOF'
import json, random, sys
count, seed = int(sys.argv[1]), int(sys.argv[2])
rnd = random.Random(seed)
words = ["a", "b", "c", "foo", "bar", "^ self", "", "  x := 1.", "\t]", "äö", "€", "😀", "﻿", "end"]
ends = ["\n"] * 12 + ["\r\n", "\r", ""]
def text(nlines, alphabet):
    s = "".join(rnd.choice(alphabet) + (rnd.choice(ends) if rnd.random() < 0.1 else "\n") for _ in range(nlines))
    if s and rnd.random() < 0.3:
        s = s.rstrip("\r\n") if rnd.random() < 0.5 else s + rnd.choice(alphabet)
    return s
def mutate(lines, alphabet):
    lines = list(lines)
    for _ in range(rnd.randint(0, 6)):
        op, pos = rnd.random(), rnd.randint(0, len(lines))
        if op < 0.35 and lines:
            p = min(pos, len(lines) - 1); del lines[p:p + rnd.randint(1, 4)]
        elif op < 0.7:
            for _ in range(rnd.randint(1, 4)): lines.insert(pos, rnd.choice(alphabet) + "\n")
        elif lines:
            lines[min(pos, len(lines) - 1)] = rnd.choice(alphabet) + "\n"
    return lines
for _ in range(count):
    alphabet = rnd.sample(words, rnd.randint(1, len(words)))
    old = text(rnd.choice([0, 1, 2, 3, 5, 8, 12, 20, 40, 90, 101, 130]), alphabet)
    kind = rnd.random()
    if kind < 0.6:
        new = "".join(mutate(old.splitlines(keepends=True), alphabet))
        if rnd.random() < 0.2: new = new.rstrip("\n")
    elif kind < 0.8:
        new = text(rnd.choice([0, 1, 3, 10, 50, 120]), alphabet)
    else:
        new = old
    if rnd.random() < 0.5: old, new = new, old
    print(json.dumps([old, new]))
EOF
    "$tool/target/release/difftool" <"$_tmp/fz.in" >"$_tmp/fz.rust"
    "$R" -i ctl eval --timeout 600000 "| out |
out := String streamContents: [ :s |
	('$_tmp/fz.in' asFileReference contents lines) do: [ :l | | p |
		p := StlJson read: l.
		(StlUnifiedDiff stliveDiffOld: p first new: p second) do: [ :c | s print: c asInteger ] separatedBy: [ s space ].
		s lf ] ].
StlFiles writeText: out to: '$_tmp/fz.pharo' asFileReference.
out size" >"$_tmp/fz.eval"
    local verdict
    verdict=$($PY - "$_tmp" <<'EOF'
import json, sys
w = sys.argv[1]
ins = [json.loads(l) for l in open(w + "/fz.in")]
rust = [json.loads(l) for l in open(w + "/fz.rust")]
try:
    ph = ["".join(chr(int(x)) for x in l.split()) for l in open(w + "/fz.pharo").read().split("\n")[:-1]]
except OSError:
    ph = []
bad = [i for i in range(len(ins)) if i >= len(ph) or ph[i] != rust[i]]
print(f"{len(ins) - len(bad)}/{len(ins)} agree, {sum(1 for x in rust if x)} non-empty")
for i in bad[:2]:
    print("case " + json.dumps(ins[i]) + "\n  rust  " + json.dumps(rust[i]) + "\n  pharo " + json.dumps(ph[i] if i < len(ph) else None))
EOF
)
    if [ "$(echo "$verdict" | wc -l | tr -d ' ')" = 1 ]; then ok "diff self-check seed $seed: $verdict"
    else no "diff self-check seed $seed" "$verdict $(head -c 300 "$_tmp/fz.eval")"; fi
  done
}
[ "${CHANGES_FUZZ:-1}" = 0 ] || fuzz

summary
