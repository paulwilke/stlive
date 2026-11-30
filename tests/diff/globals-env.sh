#!/bin/bash
# Globals and wire: clap's env defaults per level, non-UTF-8 arguments and variables (checked where
# clap parses them, PathBuf vs String), `--` alone, the work image's final LF in serde's error positions, the call
# log only for answers with "ok", str::lines and a final CR, add_diff of a null answer, u64 read timeouts, and the
# test.run log fields. Fake work images only (tests/diff/fakeimage.py and a holding one); names prefixed fix2-cli.
. "$(dirname "$0")/lib.sh"
FAKE=$TESTS/fakeimage.py
# clap's help and usage name the binary: call the reference through a link named stlive
mkdir -p "$_tmp/bin" "$STLIVE_DIR"
ln -sf "$R" "$_tmp/bin/stlive"
R=$_tmp/bin/stlive
_fakes=()
_stop_fakes() { for p in "${_fakes[@]}"; do kill "$p" 2>/dev/null; wait "$p" 2>/dev/null; done; _fakes=(); }
trap '_stop_fakes; rm -f "$STLIVE_DIR"/fix2-cli-*.port.json "$STLIVE_DIR"/fix2-cli-*.pid; _cleanup' EXIT

# start_fake NAME ANSWER_FILE [MODE]: a fake work image in $STLIVE_DIR answering with the bytes of ANSWER_FILE
start_fake() {
  rm -f "$STLIVE_DIR/$1.port.json"
  python3 -I "$FAKE" "$STLIVE_DIR" "$1" "$2" "${3:-answer}" >/dev/null & _fakes+=($!)
  for _ in $(seq 50); do [ -s "$STLIVE_DIR/$1.port.json" ] && return; sleep 0.05; done
  echo "fake image $1 did not start"; exit 1
}

# start_holder NAME SECONDS: a fake work image that reads the request and holds the connection (threads: Rust and
# stl may wait at the same time), then closes it without an answer
start_holder() {
  rm -f "$STLIVE_DIR/$1.port.json"
  cat >"$_tmp/holder.py" <<'EOF'
import json, os, socket, sys, threading, time
state, name, hold = sys.argv[1], sys.argv[2], float(sys.argv[3])
s = socket.socket(); s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1); s.bind(("127.0.0.1", 0)); s.listen(16)
with open(os.path.join(state, name + ".port.json"), "w") as f:
    json.dump({"port": s.getsockname()[1]}, f)
def serve(c):
    try:
        time.sleep(hold)
    finally:
        c.close()
while True:
    c, _ = s.accept()
    threading.Thread(target=serve, args=(c,), daemon=True).start()
EOF
  python3 -I "$_tmp/holder.py" "$STLIVE_DIR" "$1" "$2" >/dev/null & _fakes+=($!)
  for _ in $(seq 50); do [ -s "$STLIVE_DIR/$1.port.json" ] && return; sleep 0.05; done
  echo "holding fake image $1 did not start"; exit 1
}

# same_raw NAME: the last two outputs are byte-identical before normalisation
same_raw() { check "$1" cmp -s "$_tmp/r.out.raw" "$_tmp/l.out.raw"; }

_loglines() { [ -f "$1" ] && python3 -I -c 'import json,sys
for l in open(sys.argv[1]): d=json.loads(l); d.pop("ts"); d.pop("duration_ms"); print(json.dumps(d))' "$1" || echo NOLOG; }

# both_log ARGS...: like `both`, and the --log lines agree (apart from ts and duration_ms), or both wrote none
both_log() {
  local name="${NAME:-log: $*}"
  rm -f "$_tmp/r.log" "$_tmp/l.log"
  _run r "$R" --log "$_tmp/r.log" "$@"; _run l "$L" --log "$_tmp/l.log" "$@"
  local lr ll; lr=$(_loglines "$_tmp/r.log"); ll=$(_loglines "$_tmp/l.log")
  if cmp -s "$_tmp/r.out" "$_tmp/l.out" && cmp -s "$_tmp/r.err" "$_tmp/l.err" && cmp -s "$_tmp/r.rc" "$_tmp/l.rc" && [ "$lr" = "$ll" ]; then ok "$name"
  else no "$name" "$(echo "exit rust=$(cat "$_tmp/r.rc") stl=$(cat "$_tmp/l.rc")"; diff "$_tmp/r.out" "$_tmp/l.out" | head -6; echo "log rust: $lr"; echo "log stl:  $ll")"; fi
}

A=$_tmp/answer
answer() { printf -- "$1" > "$A"; }
NOWHERE=$_tmp/nowhere
FF=$'\xff'
unset STLIVE_INSTANCE STLIVE_LOG STLIVE_TAG

# --- globals-1: an empty STLIVE_DIR / STLIVE_LOG counts only at levels without --state-dir / --log ---------------
NAME="g1: STLIVE_DIR= with --state-dir at both levels" STLIVE_DIR= both --state-dir "$NOWHERE/x" status --state-dir "$NOWHERE/y"
rm -f "$_tmp/r.l2" "$_tmp/l.l2"
_run r env STLIVE_LOG= "$R" --state-dir "$NOWHERE" --log "$_tmp/l1" status --log "$_tmp/r.l2"
_run l env STLIVE_LOG= "$L" --state-dir "$NOWHERE" --log "$_tmp/l1" status --log "$_tmp/l.l2"
check "g1: STLIVE_LOG= with --log at both levels: same output" cmp -s "$_tmp/r.out" "$_tmp/l.out"
check "g1: STLIVE_LOG= with --log at both levels: exit 3" [ "$(cat "$_tmp/r.rc")/$(cat "$_tmp/l.rc")" = 3/3 ]
check "g1: STLIVE_LOG= with --log at both levels: same log line" [ "$(_loglines "$_tmp/r.l2")" = "$(_loglines "$_tmp/l.l2")" -a "$(_loglines "$_tmp/l.l2")" != NOLOG ]
NAME="g1: STLIVE_DIR= with --state-dir only at the top" STLIVE_DIR= both_exit 2 --state-dir "$NOWHERE" status
NAME="g1: STLIVE_LOG= with --log only at the command" STLIVE_LOG= both_exit 2 status --log "$_tmp/l3"
NAME="g1: STLIVE_DIR= and --help" STLIVE_DIR= both status --help
NAME="g1: STLIVE_DIR= and --version" STLIVE_DIR= both --version

# --- globals-2: non-UTF-8 arguments and variables, where clap parses them ------------------------------------------
NAME="g2: --help before a non-UTF-8 word" both --help "$FF"
NAME="g2: eval --help before a non-UTF-8 word" both eval --help "$FF"
NAME="g2: a non-UTF-8 positional before --help" both_exit 2 eval "$FF" --help
NAME="g2: a non-UTF-8 --tag value pending at the top, help of the command" both --tag "$FF" status --help
NAME="g2: a non-UTF-8 --tag value at the same level as --help" both_exit 2 --tag "$FF" --help
NAME="g2: --tag=<non-UTF-8> is parsed at once" both_exit 2 --tag="$FF" status --help
NAME="g2: a non-UTF-8 --tag value at the command" both_exit 2 --state-dir "$NOWHERE" status --tag "$FF"
NAME="g2: a non-UTF-8 word after --" both_exit 2 --state-dir "$NOWHERE" raw ping -- "$FF"
NAME="g2: STLIVE_INSTANCE=<non-UTF-8> --version" STLIVE_INSTANCE=$FF both --version
NAME="g2: STLIVE_INSTANCE=<non-UTF-8> help" STLIVE_INSTANCE=$FF both help
NAME="g2: STLIVE_INSTANCE=<non-UTF-8> help status" STLIVE_INSTANCE=$FF both help status
NAME="g2: STLIVE_INSTANCE=<non-UTF-8> --help (lossy in the help)" STLIVE_INSTANCE=$FF both --help
NAME="g2: STLIVE_TAG=<non-UTF-8> with --tag at every level" STLIVE_TAG=$FF both --state-dir "$NOWHERE" --tag x status --tag y
NAME="g2: STLIVE_INSTANCE=<non-UTF-8> with -i at every level" STLIVE_INSTANCE=$FF both --state-dir "$NOWHERE" -i a status -i b
NAME="g2: STLIVE_TAG=<non-UTF-8> used" STLIVE_TAG=$FF both_exit 2 --state-dir "$NOWHERE" status
NAME="g2: STLIVE_INSTANCE=<non-UTF-8> used" STLIVE_INSTANCE=$FF both_exit 2 --state-dir "$NOWHERE" status
NAME="g2: --state-dir '' pending at the top, help of the command" both --state-dir '' status --help
NAME="g2: --state-dir '' pending at the top, help subcommand" both --state-dir '' help status
NAME="g2: --state-dir '' at the level of --help" both_exit 2 --state-dir '' --help
_d=$STLIVE_DIR; unset STLIVE_DIR
NAME="g2: --state-dir '' before a group alone (its help on stderr)" both --state-dir '' obj
NAME="g2: --tag <non-UTF-8> before a group alone (its help on stderr)" both --tag "$FF" obj
export STLIVE_DIR=$_d
NAME="g2: --timeout abc before --help" both_exit 2 eval --timeout abc --help

# --- globals-3: PathBuf or String decides, per command ------------------------------------------------------------
rm -f "$_tmp/r.l4" "$_tmp/l.l4"
_run r "$R" --state-dir "$NOWHERE" --log "$_tmp/r.l4" test run --fresh --load "B$FF" Foo
_run l "$L" --state-dir "$NOWHERE" --log "$_tmp/l.l4" test run --fresh --load "B$FF" Foo
check "g3: test run --load <non-UTF-8> is a usage error" [ "$(cat "$_tmp/r.rc")/$(cat "$_tmp/l.rc")" = 2/2 ]
check "g3: test run --load <non-UTF-8>: no log line" [ ! -e "$_tmp/r.l4" -a ! -e "$_tmp/l.l4" ]
NAME="g3: test run --load=<non-UTF-8>" both_exit 2 --state-dir "$NOWHERE" test run --fresh --load="B$FF" --repository x Foo
NAME="g3: --state-dir <non-UTF-8> (a PathBuf)" both --state-dir "$NOWHERE/$FF" status
NAME="g3: --state-dir=<non-UTF-8> (a PathBuf)" both --state-dir="$NOWHERE/$FF" ping
NAME="g3: raw -- --log <non-UTF-8> (a String positional)" both_exit 2 --state-dir "$NOWHERE" raw ping -- --log "$FF"
NAME="g3: STLIVE_DIR=<non-UTF-8> (a PathBuf)" STLIVE_DIR="$NOWHERE/$FF" both ping

# --- globals-4: a non-UTF-8 STLIVE_DIR is unset for std::env::var (home, state-dirs.txt) --------------------------
H=$_tmp/home; mkdir -p "$H/.stlive" "$_tmp/cwd"
printf '%s\n' "$STLIVE_DIR" > "$H/.stlive/state-dirs.txt"
answer '{"ok":true,"result":{}}\n'
start_fake fix2-cli-g4 "$A"
echo "${_fakes[${#_fakes[@]}-1]}" > "$STLIVE_DIR/fix2-cli-g4.pid"
_home=$STLIVE_HOME; unset STLIVE_HOME; cd "$_tmp/cwd"
NAME="g4: STLIVE_DIR=<non-UTF-8>: the hint from ~/.stlive/state-dirs.txt" HOME="$H" STLIVE_DIR="$_tmp/g4-$FF" both -i fix2-cli-g4 ping
cd "$ROOT"; export STLIVE_HOME=$_home
_stop_fakes
rm -f "$STLIVE_DIR/fix2-cli-g4.pid"

# --- globals-5: `--` alone at a group ---------------------------------------------------------------------------
_d=$STLIVE_DIR; unset STLIVE_DIR
NAME="g5: stlive --" both --
NAME="g5: stlive obj --" both obj --
NAME="g5: stlive --pretty --" both_exit 2 --pretty --
NAME="g5: stlive obj --pretty --" both_exit 2 obj --pretty --
export STLIVE_DIR=$_d
NAME="g5: stlive -- with STLIVE_DIR set" both_exit 2 --
NAME="g5: stlive -- status" both_exit 2 -- status

# --- wire-1: the answer's final LF is part of what serde parses ----------------------------------------------------
for a in '{"ok":tru\n' '\n' '-\n' '{"ok":true}x\n' '{"ok":true,"result":1}\n\n' '{"ok":true,\n'; do
  answer "$a"; start_fake fix2-cli-w1 "$A"
  NAME="w1: answer $a" both -i fix2-cli-w1 ping
  NAME="w1: answer $a, --log" both_log -i fix2-cli-w1 ping
  NAME="w1: answer $a, changes show" both -i fix2-cli-w1 changes show 1
  _stop_fakes
done
answer '{"ok":true,"result":{"a":"\\u00e9"}}\n'; start_fake fix2-cli-w1 "$A"
NAME="w1: a normal answer (fast path)" both -i fix2-cli-w1 ping; same_raw "w1: a normal answer, raw bytes"
NAME="w1: a normal answer --pretty" both -i fix2-cli-w1 --pretty ping
_stop_fakes

# --- wire-2: only an answer with "ok" is logged --------------------------------------------------------------------
for a in '{"x":1}\n' '[1,2]\n' 'null\n' '"s"\n' '{"ok":false}\n'; do
  answer "$a"; start_fake fix2-cli-w2 "$A"
  NAME="w2: answer $a, --log" both_log -i fix2-cli-w2 ping
  _stop_fakes
done
answer 'null\n'; start_fake fix2-cli-w2 "$A"
NAME="w2: null to changes show, --log" both_log -i fix2-cli-w2 changes show 1
NAME="w2: null to raw changes.show, --log" both_log -i fix2-cli-w2 raw changes.show index=1
_stop_fakes

# --- wire-3: str::lines keeps a final CR without LF ---------------------------------------------------------------
for a in '{"ok":true,"result":{"s1":"a\\nb\\r"}}\n' '{"ok":true,"result":{"s1":"a\\r\\nb\\r\\n"}}\n' '{"ok":true,"result":{"s1":"\\r\\n\\r"}}\n'; do
  answer "$a"; start_fake fix2-cli-w3 "$A"
  NAME="w3: --text of $a" both -i fix2-cli-w3 --text ping; same_raw "w3: --text of $a, raw bytes"
  _stop_fakes
done

# --- wire-4: add_diff of a null answer --------------------------------------------------------------------------
answer 'null\n'; start_fake fix2-cli-w4 "$A"
NAME="w4: null to changes show" both -i fix2-cli-w4 changes show 1
NAME="w4: null to raw changes.show" both -i fix2-cli-w4 raw changes.show index=1
NAME="w4: null to changes show --pretty" both -i fix2-cli-w4 --pretty changes show 1
_stop_fakes
answer '{"x":1}\n'; start_fake fix2-cli-w4 "$A"
NAME="w4: an object without ok to changes show" both -i fix2-cli-w4 changes show 1
_stop_fakes

# --- wire-5: the read timeout is a u64 sum (it wraps; 0 is no timeout) ----------------------------------------------
start_holder fix2-cli-w5 20
DIFF_LINES=4
NAME="w5: eval --timeout u64::MAX (14.999 s)" both -i fix2-cli-w5 eval --timeout 18446744073709551615 1
_stop_fakes
start_holder fix2-cli-w5 3
NAME="w5: eval --timeout 2^64-15000 (no read timeout)" both -i fix2-cli-w5 eval --timeout 18446744073709536616 1
NAME="w5: load --timeout 2^64-15000 (no read timeout)" both -i fix2-cli-w5 load X --repository x --timeout 18446744073709536616
_stop_fakes

# --- wire-7: test.run log fields: only arrays count ------------------------------------------------------------------
for a in '{"ok":true,"result":{"groups":[{"sessions":"ab"},{"sessions":{"a":"s1"}},{"sessions":["s2"]}],"failed":0}}\n' \
         '{"ok":true,"result":{"groups":"ab","failed":0}}\n' '{"ok":true,"result":{"groups":{"a":{"sessions":["x"]}},"failed":0}}\n'; do
  answer "$a"; start_fake fix2-cli-w7 "$A"
  NAME="w7: test run log of $a" both_log -i fix2-cli-w7 test run X
  _stop_fakes
done

summary
