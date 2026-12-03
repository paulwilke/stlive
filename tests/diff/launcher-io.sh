#!/bin/bash
# Differential checks (Rust vs stl and stl.sh) of the launcher's signals and I/O:
#   1  test run --fresh catches SIGINT/SIGTERM even when they were ignored on entry (a background job of a script)
#   2  a call log that is a FIFO without a reader: SIGINT/SIGTERM still end the launcher
#   3  stdout blocked on a full pipe: SIGINT ends the launcher at once (not SIGPIPE later)
#   4  no working directory (removed): --version, --help, absolute and relative state dirs as Rust
#   5  stdout that cannot be written: EBADF is a sink, a full non-blocking pipe reports an output error
#   6  Ctrl-C during stop / image clone: the control image does not go on with the side effects
#   7  stl.sh sends the caller's environment (LC_ALL, SHLVL, exported functions)
#   FIX2L_SLOW=0 skips the cases that start Pharo for `run` or a fresh test run.
# Work images: fix2-launcher-w (eval), fix2-launcher-s (stop), fix2-launcher-c (clone); fresh runs in own state dirs.
. "$(dirname "$0")/lib.sh"
PY="python3 -I"
W=$_tmp/w
mkdir -p "$W"
SLOW=${FIX2L_SLOW:-1}
export NORM_EXTRA="thread 'main' \\([0-9]+\\)=>thread 'main' (TID)
fresh-[0-9]+-[0-9]+=>fresh-P-T"

_norm() { local t=$1; $PY "$TESTS/norm.py" <"$_tmp/$t.out.raw" >"$_tmp/$t.out"; $PY "$TESTS/norm.py" <"$_tmp/$t.err.raw" >"$_tmp/$t.err"; }
# sh3 NAME SNIPPET [TAGS]: the snippet with $X = each CLI (default r l b); stdout, stderr, exit code and $LOG as Rust's
sh3() {
  local name=$1 snippet=$2 tags=${3:-r l b} t X LOG
  for t in $tags; do
    case $t in r) X=$R ;; l) X=$L ;; b) X=$B ;; esac
    LOG=$_tmp/$t.log; rm -f "$LOG"
    (eval "$snippet") >"$_tmp/$t.out.raw" 2>"$_tmp/$t.err.raw" </dev/null
    echo $? >"$_tmp/$t.rc"
    _norm "$t"
    touch "$LOG"; $PY "$TESTS/norm.py" <"$LOG" >"$_tmp/$t.lognorm"
  done
  for t in $tags; do
    [ "$t" = r ] && continue
    if cmp -s "$_tmp/r.out" "$_tmp/$t.out" && cmp -s "$_tmp/r.err" "$_tmp/$t.err" && cmp -s "$_tmp/r.rc" "$_tmp/$t.rc" \
       && cmp -s "$_tmp/r.lognorm" "$_tmp/$t.lognorm"; then ok "$name [$t]"
    else no "$name [$t]" "$(echo "exit rust=$(cat "$_tmp/r.rc") $t=$(cat "$_tmp/$t.rc")"; diff "$_tmp/r.out" "$_tmp/$t.out" | head -6; diff "$_tmp/r.err" "$_tmp/$t.err" | head -4; diff "$_tmp/r.lognorm" "$_tmp/$t.lognorm" | head -4)"; fi
  done
}
# cmp3 NAME COMMAND...: COMMAND's output with $X = each CLI (CMP_TAGS, default l b) must equal Rust's
cmp3() {
  local name=$1; shift
  local want got t
  local X=$R
  want=$(eval "$*")
  for t in ${CMP_TAGS:-l b}; do
    if [ $t = l ]; then X=$L; else X=$B; fi
    got=$(eval "$*")
    check "$name [$t: $got] (rust: $want)" [ "$got" = "$want" ]
  done
}

# sigtest MODE SIGNAL DELAY PROGRAM ARGS...: the raw wait status when SIGNAL arrives after DELAY s (negative = killed by
# it), or "hung". MODE: dfl (SIGINT/SIGHUP default, as in a terminal), ign (SIGINT and SIGTERM ignored on entry),
# fullpipe (dfl, stdout a full pipe that is never read)
sigtest() {
  $PY - "$@" <<'EOF'
import os, signal, subprocess, sys, time
mode, sig, delay, argv = sys.argv[1], sys.argv[2], float(sys.argv[3]), sys.argv[4:]
def pre():
    for s in (signal.SIGINT, signal.SIGHUP, signal.SIGTERM):
        signal.signal(s, signal.SIG_DFL)
    if mode == "ign":
        signal.signal(signal.SIGINT, signal.SIG_IGN); signal.signal(signal.SIGTERM, signal.SIG_IGN)
out = subprocess.DEVNULL
r = w = None
if mode == "fullpipe": # already full: the first write blocks
    import fcntl
    r, w = os.pipe(); out = w
    fl = fcntl.fcntl(w, fcntl.F_GETFL)
    fcntl.fcntl(w, fcntl.F_SETFL, fl | os.O_NONBLOCK)
    for chunk in (4096, 1):
        try:
            while True: os.write(w, b"x" * chunk)
        except BlockingIOError: pass
    fcntl.fcntl(w, fcntl.F_SETFL, fl)
p = subprocess.Popen(argv, stdin=subprocess.DEVNULL, stdout=out, stderr=subprocess.DEVNULL, preexec_fn=pre)
if w is not None: os.close(w)
time.sleep(delay)
p.send_signal(getattr(signal, sig))
try: print(p.wait(timeout=10))
except subprocess.TimeoutExpired:
    p.kill(); p.wait(); print("hung")
if r is not None: os.close(r)
EOF
}

# ------------------------------------------------------------------ 4: no working directory
echo "== launcher-4: the working directory was removed"
mkdir -p "$W/abs"
gone() { mkdir -p "$W/gone" && cd "$W/gone" && rmdir "$W/gone"; }
sh3 "no cwd: --version" 'gone; $X --version' "r l"
sh3 "no cwd: --help (first line)" 'gone; $X --help | head -1' "r l"
sh3 "no cwd: ping (./.stlive)" 'gone; $X ping' "r l"
sh3 "no cwd: -i NAME status" 'gone; $X -i fix2-launcher-none status' "r l"
sh3 "no cwd: --state-dir absolute" 'gone; $X --state-dir "$W/abs" ping' "r l"
sh3 "no cwd: --log relative (cannot be written)" 'gone; $X --log rel.log ping' "r l"
sh3 "no cwd: --log absolute" 'gone; $X --log "$LOG" --state-dir "$W/abs" ping' "r l"
# stl.sh: bash itself prints `shell-init: error retrieving current directory` first (a limit of the fallback)
sh3 "no cwd: --version (stdout and exit code only)" 'gone; $X --version 2>/dev/null' "r l b"
sh3 "no cwd: -i NAME status (stdout and exit code only)" 'gone; $X -i fix2-launcher-none status 2>/dev/null' "r l b"
# without STLIVE_DIR (lib.sh exports it), so the relative ./.stlive of a missing cwd is used
sh3 "no cwd, no STLIVE_DIR: ping" 'gone; env -u STLIVE_DIR $X ping' "r l"
sh3 "no cwd, no STLIVE_DIR: instances" 'gone; env -u STLIVE_DIR $X instances' "r l"
# children inherit a removed working directory, as from the Rust CLI: the VM refuses to start
NORM_EXTRA_SAVED=${NORM_EXTRA:-}
export NORM_EXTRA="st-[rlb]=>st-X
pid [0-9]+=>pid P
[0-9]{4}-[0-9][0-9]-[0-9][0-9] [0-9:.]+=>T
run-[0-9]+-[0-9]+=>run-ID"
sh3 "no cwd: start (the VM has no working directory)" 'gone; $X --state-dir "$W/st-$t" -i fix2l-nocwd start --pharo 13' "r l"
sh3 "no cwd: run --eval (the VM has no working directory)" 'gone; $X --state-dir "$W/st-$t" run --pharo 13 --eval "3+4"' "r l"
lsn() { ls -R "$1" | sed -E "s/run-[0-9]+-[0-9]+/run-ID/; s|$1|D|"; }
check "no cwd: files left by start and run as Rust's" [ "$(lsn "$W/st-r")" = "$(lsn "$W/st-l")" ]
export NORM_EXTRA=$NORM_EXTRA_SAVED

# ------------------------------------------------------------------ 5: stdout that cannot be written
echo "== launcher-5: stdout read-only (EBADF) or non-blocking and full (EAGAIN)"
cd "$W" || exit 1
sh3 "stdout read-only: ping is answered into the void, exit code as Rust" '$X --state-dir "$W/abs" ping 1</dev/null'
sh3 "stdout read-only: --log still written" '$X --log "$LOG" --state-dir "$W/abs" ping 1</dev/null'
sh3 "stdout read-only: --version" '$X --version 1</dev/null' "r l"
fullpipe() {
  $PY - "$@" <<'EOF'
import fcntl, os, subprocess, sys
r, w = os.pipe()
fcntl.fcntl(w, fcntl.F_SETFL, fcntl.fcntl(w, fcntl.F_GETFL) | os.O_NONBLOCK)
for chunk in (4096, 1):
    try:
        while True: os.write(w, b"x" * chunk)
    except BlockingIOError: pass
p = subprocess.run(sys.argv[1:], stdin=subprocess.DEVNULL, stdout=w, stderr=subprocess.PIPE, timeout=10)
sys.stderr.buffer.write(p.stderr); sys.exit(p.returncode)
EOF
}
for X in "$L" "$B"; do
  LOG=$_tmp/fullpipe.log
  rm -f "$LOG"
  fullpipe "$X" --log "$LOG" --state-dir "$W/abs" ping 2>"$_tmp/fullpipe.err"
  rc=$?
  check "full non-blocking stdout fails ($(basename "$X"))" [ "$rc" = 1 ]
  check "full non-blocking stdout has a diagnostic ($(basename "$X"))" grep -q 'cannot write to stdout' "$_tmp/fullpipe.err"
  check "full non-blocking stdout writes no call log ($(basename "$X"))" [ ! -s "$LOG" ]
done

# ------------------------------------------------------------------ 2: call log FIFO without a reader
echo "== launcher-2: --log is a FIFO without a reader"
mkfifo "$W/log.fifo"
for s in SIGINT SIGTERM; do
  cmp3 "log FIFO, $s: killed by it" 'sigtest dfl '$s' 1.5 $X --log "$W/log.fifo" --state-dir "$W/abs" ping'
done

# ------------------------------------------------------------------ 3: stdout blocked
echo "== launcher-3: stdout blocked on a full pipe"
start_rust_instance fix2-launcher-w
# stl.sh only: bash restarts a blocked builtin write after a trapped signal (a limit of the fallback launcher)
for s in SIGINT SIGTERM; do
  CMP_TAGS=l cmp3 "stdout pipe full, $s: killed by it at once" \
    'sigtest fullpipe '$s' 2 $X -i fix2-launcher-w eval 42'
done
# ignored on entry and not a fresh run: ignored, as Rust keeps SIG_IGN (the eval ends normally)
cmp3 "SIGINT ignored on entry: eval goes on (exit 0)" 'sigtest ign SIGINT 1 $X -i fix2-launcher-w eval "(Delay forSeconds: 3) wait. 1"'
cmp3 "SIGTERM ignored on entry: eval goes on (exit 0)" 'sigtest ign SIGTERM 1 $X -i fix2-launcher-w eval "(Delay forSeconds: 3) wait. 1"'
cmp3 "SIGHUP during eval (SIGINT ignored on entry): killed by SIGHUP" 'sigtest ign SIGHUP 1 $X -i fix2-launcher-w eval "(Delay forSeconds: 3) wait. 1"'

# ------------------------------------------------------------------ 6: Ctrl-C during stop and image clone
echo "== launcher-6: Ctrl-C during stop --force / image clone"
# stop: the image answers image.stop but does not quit, so stop_quiet waits 15 s and then kills it
start_rust_instance fix2-launcher-s
"$R" -i fix2-launcher-s eval "StLiveCommands compile: 'cmdImageStop: args
	^ self ok: (self m: { ''stopping'' -> true })' classified: 'fix2'" >/dev/null
spid=$(cat "$STLIVE_DIR/fix2-launcher-s.pid")
for t in r l; do
  case $t in r) X=$R ;; l) X=$L ;; esac
  got=$(sigtest dfl SIGINT 1 "$X" -i fix2-launcher-s stop --force)
  check "stop --force, SIGINT after 1 s: killed by it [$t: $got]" [ "$got" = -2 ]
  sleep 17
  check "stop --force interrupted: the image still runs 17 s later [$t]" kill -0 "$spid"
  check "stop --force interrupted: port.json and pid stay [$t]" \
    [ -e "$STLIVE_DIR/fix2-launcher-s.port.json" -a -e "$STLIVE_DIR/fix2-launcher-s.pid" ]
done
kill -9 "$spid" 2>/dev/null; "$R" -i fix2-launcher-s stop --force >/dev/null 2>&1
# clone: image.save takes 4 s here; a Ctrl-C during it leaves no clone (no files, no VM)
start_rust_instance fix2-launcher-c
"$R" -i fix2-launcher-c eval "StLiveCommands compile: 'cmdImageSave: args
	(Delay forSeconds: 4) wait.
	^ self ok: (self m: { ''saved'' -> true })' classified: 'fix2'" >/dev/null
cimg=$($PY -c 'import json,sys; print(json.load(open(sys.argv[1]))["image"])' "$STLIVE_DIR/fix2-launcher-c.config.json")
cdir=$(dirname "$cimg")
for t in r l; do
  case $t in r) X=$R ;; l) X=$L ;; esac
  n=fix2-launcher-c2$t
  got=$(sigtest dfl SIGINT 1.5 "$X" -i fix2-launcher-c image clone $n --start)
  check "image clone --start, SIGINT during image.save: killed by it [$t: $got]" [ "$got" = -2 ]
  sleep 6
  check "image clone interrupted: no $n files [$t]" [ ! -e "$cdir/$n.image" -a ! -e "$STLIVE_DIR/$n.config.json" -a ! -e "$STLIVE_DIR/$n.pid" ]
  "$R" -i $n stop --force >/dev/null 2>&1; rm -f "$cdir/$n.image" "$cdir/$n.changes" "$STLIVE_DIR/$n".*
done
"$R" -i fix2-launcher-c stop --force >/dev/null 2>&1

if [ "$SLOW" = 1 ]; then
# ------------------------------------------------------------------ 7: the environment stl.sh sends
echo "== launcher-7: the caller's environment reaches the processes the image starts"
ENVX="String streamContents: [ :s | (Smalltalk os environment asDictionary associations asSortedCollection: [ :a :b | a key <= b key ]) do: [ :a | ((#('LC_ALL' 'SHLVL' 'FIX2L') includes: a key) or: [ a key beginsWith: 'BASH_FUNC' ]) ifTrue: [ s nextPutAll: a key; nextPutAll: '='; nextPutAll: a value; nextPutAll: '|' ] ] ]"
export ENVX
sh3 "env: exported LC_ALL, SHLVL, a function" \
  '/bin/bash -c '\''f2l() { echo hi; }; export -f f2l; export LC_ALL=en_US.UTF-8 SHLVL=5 FIX2L=1; "$0" run --eval "$ENVX"'\'' "$X"'
sh3 "env: LC_ALL not exported" '/bin/bash -c '\''LC_ALL=en_US.UTF-8; export SHLVL=3; "$0" run --eval "$ENVX"'\'' "$X"'
sh3 "env: background job of a script (SIGINT ignored: stl.sh runs again)" \
  '/bin/bash -c '\''export LC_ALL=en_US.UTF-8 SHLVL=4; "$0" run --eval "$ENVX" & wait'\'' "$X"'
# (a locale the system has: with one that is not installed, the bash of stl.sh itself warns as it starts)

# ------------------------------------------------------------------ 1: fresh run, SIGINT ignored on entry
echo "== launcher-1: test run --fresh in a background job (SIGINT/SIGTERM ignored on entry)"
temporaries() { ls "$1" 2>/dev/null | sed -n 's/^\(fresh-[0-9]*-[0-9]*\)\.config\.json$/\1/p'; }
pkg() { mkdir -p "$1/$2"; printf "Package { #name : '%s' }\n" "$2" >"$1/$2/package.st"; }
fixture() { # DIR NAME TEST-BODY
  pkg "$1" "BaselineOf$2"; pkg "$1" "$2-Tests"
  printf "Class {\n\t#name : 'BaselineOf%s',\n\t#superclass : 'BaselineOf',\n\t#package : 'BaselineOf%s'\n}\n\n{ #category : 'baselines' }\nBaselineOf%s >> baseline: spec [\n\t<baseline>\n\tspec for: #common do: [ spec package: '%s-Tests' ]\n]\n" "$2" "$2" "$2" "$2" >"$1/BaselineOf$2/BaselineOf$2.class.st"
  printf "Class {\n\t#name : '%sTest',\n\t#superclass : 'TestCase',\n\t#package : '%s-Tests'\n}\n\n{ #category : 'x' }\n%sTest >> testIt [\n\t%s\n]\n" "$2" "$2" "$2" "$3" >"$1/$2-Tests/$2Test.class.st"
}
marker=$W/f2hang-started
fixture "$W/f2hang" F2Hang "'$marker' asFileReference ensureCreateFile. (Delay forSeconds: 30) wait"
# Signal only after the test starts, including on slower CI workers.
fresh_ign() {
  local tag=$1 prog=$2 sig=$3 dir=$W/fs-$1 i pid i_
  rm -f "$marker"
  rm -rf "$dir"; mkdir -p "$dir"
  $PY -c 'import os, signal, sys; signal.signal(signal.SIGINT, signal.SIG_IGN); signal.signal(signal.SIGTERM, signal.SIG_IGN); os.execvp(sys.argv[1], sys.argv[1:])' \
    "$prog" --state-dir "$dir" --log "$_tmp/$tag.log" test run --fresh --load F2Hang --repository "tonel://$W/f2hang" --timeout 60000 \
    >"$_tmp/$tag.out" 2>"$_tmp/$tag.err" </dev/null &
  pid=$!
  for i in $(seq 1 900); do
    [ -f "$marker" ] && break
    kill -0 "$pid" 2>/dev/null || break
    sleep 0.1
  done
  if [ -f "$marker" ]; then
    kill -"$sig" "$pid"
  else
    no "fresh run reached the test before SIG$sig ($tag)" "$(cat "$_tmp/$tag.err")"
    kill -9 "$pid" 2>/dev/null
  fi
  for i in $(seq 1 300); do kill -0 "$pid" 2>/dev/null || break; sleep 0.1; done
  if kill -0 "$pid" 2>/dev/null; then echo hung >"$_tmp/$tag.rc"; kill -9 "$pid"; wait "$pid" 2>/dev/null
  else wait "$pid"; echo $? >"$_tmp/$tag.rc"; fi
  touch "$_tmp/$tag.log"
  i_=$(temporaries "$dir"); [ -n "$i_" ] && "$R" --state-dir "$dir" -i "$i_" stop --force >/dev/null 2>&1
  echo "$i_" >"$_tmp/$tag.left"
}
cmp_fresh() { # NAME TAG_R TAG_X
  local t
  for t in out err log; do
    sed "s#$W/fs-[a-z0-9]*#D#g" "$_tmp/$2.$t" | $PY "$TESTS/norm.py" >"$_tmp/$2.$t.n"
    sed "s#$W/fs-[a-z0-9]*#D#g" "$_tmp/$3.$t" | $PY "$TESTS/norm.py" >"$_tmp/$3.$t.n"
  done
  if cmp -s "$_tmp/$2.rc" "$_tmp/$3.rc" && cmp -s "$_tmp/$2.out.n" "$_tmp/$3.out.n" && cmp -s "$_tmp/$2.err.n" "$_tmp/$3.err.n" && cmp -s "$_tmp/$2.log.n" "$_tmp/$3.log.n"; then ok "$1"
  else no "$1" "$(echo "exit rust=$(cat "$_tmp/$2.rc") other=$(cat "$_tmp/$3.rc")"; diff "$_tmp/$2.out.n" "$_tmp/$3.out.n" | head -6; diff "$_tmp/$2.err.n" "$_tmp/$3.err.n" | head -4; diff "$_tmp/$2.log.n" "$_tmp/$3.log.n" | head -4)"; fi
}
for s in INT TERM; do
  fresh_ign ign${s}r "$R" $s
  check "fresh, SIG$s ignored on entry: Rust is interrupted (exit $(cat "$_tmp/ign${s}r.rc"))" [ "$(cat "$_tmp/ign${s}r.rc")" = 130 -o "$(cat "$_tmp/ign${s}r.rc")" = 143 ]
  for t in l b; do
    case $t in l) X=$L ;; b) X=$B ;; esac
    fresh_ign ign$s$t "$X" $s
    cmp_fresh "fresh, SIG$s ignored on entry: answer, log line and exit code as Rust [$t]" ign${s}r ign$s$t
    check "fresh, SIG$s ignored on entry: the instance is deleted [$t]" [ -z "$(cat "$_tmp/ign$s$t.left")" ]
  done
done
fi

summary
