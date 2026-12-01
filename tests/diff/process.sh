#!/bin/bash
# Child processes, copies and OS errors (theme "process"): Rust CLI vs control image.
#   children get the caller's environment (no STL_UMASK/STL_CLIENT_PID), umask and working directory;
#   a Ctrl-C stops the children of run/init (as the terminal's SIGINT does under Rust) and logs nothing;
#   run's exit code is truncated like process::exit; io::Error texts (read, create_dir_all, copy, canonicalize);
#   version detection reads stdout only, lossily, with the caller's env and cwd; strict template configs;
#   work images get their own process group and no control-image descriptors; copies do not block the image;
#   --log appends with O_APPEND.
# Work images: fpw (Rust-started), fpf/fpr (start checks). Needs ~/.stlive templates (pharo, pharo14).
. "$(dirname "$0")/lib.sh"
T=$(mktemp -d "${TMPDIR:-/tmp}/fix-process.XXXXXX")
_fp_cleanup() {
  for n in fpf fpr; do "$R" -i "$n" stop --force >/dev/null 2>&1; done
  for n in fpvr fpvl fpur fpul fpcr fpcl; do "$R" -i "$n" stop --force >/dev/null 2>&1; rm -f "$STLIVE_DIR/$n".*; done
  chmod -R u+w "$T" 2>/dev/null; rm -rf "$T"; _cleanup
}
trap _fp_cleanup EXIT
PROC=$STL_HOME/proc

# sigint_after SECS CMD...: CMD in its own process group (as in a terminal), SIGINT to the group after SECS
sigint_after() {
  python3 -I -c '
import os, sys, time, signal, subprocess
p = subprocess.Popen(sys.argv[2:], preexec_fn=lambda: (os.setpgrp(), signal.signal(signal.SIGINT, signal.SIG_DFL)), stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
time.sleep(float(sys.argv[1]))
try: os.killpg(p.pid, signal.SIGINT)
except ProcessLookupError: pass
p.wait()' "$@"
}
gone() { sleep 1.5; ! pgrep -f "$1" >/dev/null; }
proc_empty() { [ -z "$(ls -A "$PROC" 2>/dev/null)" ]; }
json_pharo() { python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1])).get("pharo"))' "$1" 2>&1; }
# both_in 'SHELL COMMANDS' ARGS...: like both, after the shell commands (cd, umask, variables) in a subshell
both_in() {
  local pre=$1; shift
  local name="${NAME:-$*}"
  _run r sh -c "$pre"' && exec "$@"' sh "$R" "$@"; _run l sh -c "$pre"' && exec "$@"' sh "$L" "$@"
  if cmp -s "$_tmp/r.out" "$_tmp/l.out" && cmp -s "$_tmp/r.err" "$_tmp/l.err" && cmp -s "$_tmp/r.rc" "$_tmp/l.rc"; then ok "$name"
  else no "$name" "$(echo "exit rust=$(cat "$_tmp/r.rc") stl=$(cat "$_tmp/l.rc")"; diff "$_tmp/r.out" "$_tmp/l.out" | head -8; diff "$_tmp/r.err" "$_tmp/l.err" | head -6)"; fi
}

# --- environment of children (16, 35) -------------------------------------------------------------------------
E="(Smalltalk os environment at: 'STL_CLIENT_PID' ifAbsent: ['absent']) , ' ' , (Smalltalk os environment at: 'STL_UMASK' ifAbsent: ['absent'])"
NAME="run: no STL_CLIENT_PID/STL_UMASK in the program's environment" both run --eval "$E"
NAME="run: caller's cwd" both_in "cd '$T'" run --eval "FileSystem workingDirectory fullName"

# init with a fake VM: every child (printVersion probe, neojson, prepare) sees the same environment, umask, cwd
F=$T/fake; mkdir -p "$F/img" "$F/h"
cat >"$F/vm" <<'EOF'
#!/bin/sh
{ echo "umask $(umask)"; env | grep '^STL_' | sort; echo "cwd $(pwd)"; } >> "$FPOUT"
case "$*" in
  *printVersion*) echo '13.9 a log line on stderr' >&2; echo 14.0 ;;
  *) echo other ;;
esac
EOF
chmod +x "$F/vm"; echo img >"$F/img/Pharo.image"
(cd "$T" && umask 027 && FPOUT=$F/out.r STLIVE_HOME=$F/h "$R" init --force --vm "$F/vm" --image "$F/img/Pharo.image" >"$T/i.r" 2>&1; echo $? >>"$T/i.r")
(cd "$T" && umask 027 && FPOUT=$F/out.l STLIVE_HOME=$F/h "$L" init --force --vm "$F/vm" --image "$F/img/Pharo.image" >"$T/i.l" 2>&1; echo $? >>"$T/i.l")
check "init with a fake VM: same output" cmp -s "$T/i.r" "$T/i.l"
check "init: children get the caller's env, umask and cwd (3 runs)" sh -c "cmp -s '$F/out.r' '$F/out.l' && [ \$(grep -c '^umask 0027' '$F/out.l') = 3 ] && ! grep -q -E '^STL_(UMASK|CLIENT_PID)=' '$F/out.l'"

# --- run's exit code (34) -------------------------------------------------------------------------------------
for n in 256 300 -1 7; do NAME="run: exit code $n truncated like process::exit" both run --eval "StLiveRun exit: $n"; done

# --- cancel (9, 33) ------------------------------------------------------------------------------------------
for b in r l; do
  bin=$R; [ $b = l ] && bin=$L
  sd=$T/sd-$b; mkdir -p "$sd"
  sigint_after 4 "$bin" --log "$T/cancel.$b.jsonl" --state-dir "$sd" run --eval "(Delay forSeconds: 40) wait"
  check "run Ctrl-C ($b): the VM is stopped" gone "$sd/run-"
  check "run Ctrl-C ($b): nothing logged" test ! -s "$T/cancel.$b.jsonl"
done
check "run Ctrl-C: no scratch files left in the control home" proc_empty

cat >"$F/vm2" <<'EOF'
#!/bin/sh
case "$*" in
  *printVersion*) echo 14.0 ;;
  *neojson.st*) echo "neo start"; exec python3 -I -c "import time; time.sleep(120)" fpneo-$FPMARK ;;
  *) echo other ;;
esac
EOF
chmod +x "$F/vm2"
for b in r l; do
  bin=$R; [ $b = l ] && bin=$L
  mkdir -p "$T/h2-$b"
  FPMARK=$b-$$ STLIVE_HOME=$T/h2-$b sigint_after 4 "$bin" --log "$T/icancel.$b.jsonl" init --force --vm "$F/vm2" --image "$F/img/Pharo.image"
  check "init Ctrl-C ($b): the NeoJSON VM is stopped" gone "fpneo-$b-$$"
  check "init Ctrl-C ($b): nothing logged" test ! -s "$T/icancel.$b.jsonl"
done
check "init Ctrl-C: no scratch files left" proc_empty

# Ctrl-C while the image waits for the launcher's stdin: no 'protocol' error in the log
for b in r l; do
  bin=$R; [ $b = l ] && bin=$L
  rm -f "$T/fifo"; mkfifo "$T/fifo"
  ( exec 3<>"$T/fifo"; sleep 5 ) &
  sigint_after 2 sh -c "exec '$bin' --log '$T/stdin.$b.jsonl' -i fpnone eval < '$T/fifo'"
  check "Ctrl-C during stdin ($b): nothing logged" test ! -s "$T/stdin.$b.jsonl"
done
wait

# --- io::Error texts (25, 39, 61) ----------------------------------------------------------------------------
D=$T/d; mkdir -p "$D/ro"; touch "$D/f.st" "$D/afile"; chmod 000 "$D/f.st"; chmod 555 "$D/ro"
NAME="read --file: Permission denied" both -i fpnone eval --file "$D/f.st"
NAME="read --file: Not a directory" both -i fpnone eval --file "$D/f.st/x"
NAME="read --file: Is a directory" both -i fpnone eval --file "$D"
NAME="read --file: missing" both -i fpnone eval --file "$D/missing"
NAME="init: home below a file (ENOTDIR)" both_in "cd /tmp && export STLIVE_HOME=/dev/null/x" init
NAME="init: home below a read-only folder (EACCES)" both_in "export STLIVE_HOME='$D/ro/h'" init
NAME="init --vm below a file: canonicalize error" both_in "export STLIVE_HOME='$T/h3'" init --vm "$D/afile/vm" --image "$F/img/Pharo.image"
NAME="init --image unreadable: copy error" both_in "export STLIVE_HOME='$T/h3' FPOUT=/dev/null" init --vm "$F/vm" --image "$D/f.st"
for sd in afile ro ro/sub; do
  NAME="start: image copy into $sd" both --state-dir "$D/$sd" -i fps start
  NAME="run: work dir in $sd" both --state-dir "$D/$sd" run --eval 1
done
NAME="init: --image is a directory" both_in "export STLIVE_HOME='$T/h4' FPOUT=/dev/null" init --vm "$F/vm" --image "$D"

# --- version detection (52, 42) ------------------------------------------------------------------------------
TPL=$HOME/.stlive/pharo; TVM=$TPL/pharo-vm/Pharo.app/Contents/MacOS/Pharo
mkdir -p "$T/v"
for kind in stderr utf8 env; do
  cat >"$T/v/vm-$kind" <<EOF
#!/bin/sh
case "\$*" in
  *printVersion*)
    case $kind in
      stderr) echo '13.9 vm log line' >&2; echo 14.0 ;;
      utf8) printf '\377\n14.0\n' ;;
      env) [ -f ./here-$kind ] && echo "\${FPV:-0}.0" ;;
    esac ;;
  *) echo "args: \$*"; exit 0 ;;
esac
EOF
  chmod +x "$T/v/vm-$kind"
  mkdir -p "$T/v/img-$kind"; echo x >"$T/v/img-$kind/a.image"; touch "$T/v/here-$kind"
done
for kind in stderr utf8 env; do
  for b in r l; do
    bin=$R; [ $b = l ] && bin=$L
    (cd "$T/v" && FPV=14 "$bin" -i fpv$b start --vm "./vm-$kind" --image "img-$kind/a.image" >/dev/null 2>&1)
  done
  vr=$(json_pharo "$STLIVE_DIR/fpvr.config.json"); vl=$(json_pharo "$STLIVE_DIR/fpvl.config.json")
  check "start --vm ($kind): detected version as Rust ($vr / $vl)" test "$vr" = "$vl"
  rm -f "$STLIVE_DIR"/fpv[rl].*
done

# template config with trailing content: serde_json rejects it
mkdir -p "$T/h5"
printf '{"vm":"%s","image":"%s","pharo":14} x' "$HOME/.stlive/pharo14/pharo-vm/Pharo.app/Contents/MacOS/Pharo" "$HOME/.stlive/pharo14/stlive.image" >"$T/h5/config.json"
NAME="template config with trailing content: not_initialized" both_in "export STLIVE_HOME='$T/h5'" run --eval 1
# a pre-0.8 config (no pharo key) with relative paths: detected in the caller's cwd with the caller's environment
mkdir -p "$T/w/img" "$T/h6"; cp -c "$TPL/stlive.image" "$T/w/img/stlive.image" 2>/dev/null || cp "$TPL/stlive.image" "$T/w/img/stlive.image"
cp "$TPL/stlive.changes" "$T/w/img/stlive.changes"; ln -s "$TVM" "$T/w/vm"
printf '{"vm":"./vm","image":"img/stlive.image"}' >"$T/h6/config.json"
for b in r l; do
  bin=$R; [ $b = l ] && bin=$L
  (cd "$T/w" && STLIVE_HOME=$T/h6 "$bin" --state-dir "$T/w/sd" run --pharo 13 --eval 'SystemVersion current major' >"$T/w/o.$b" 2>&1; echo "rc=$?" >>"$T/w/o.$b")
done
check "template without pharo key, relative paths: same answer ($(tr '\n' ' ' <"$T/w/o.r"))" cmp -s "$T/w/o.r" "$T/w/o.l"

# --- work images: own process group, no control-image descriptors (60) -------------------------------------
"$L" -i fpf start >/dev/null
P=$(cat "$STLIVE_DIR/fpf.pid")
check "start: the VM is its own process group" test "$(ps -o pgid= -p "$P" | tr -d ' ')" = "$P"
check "start: the VM has no control-image files" sh -c "! lsof -p $P 2>/dev/null | grep -q -E 'control\\.(changes|image)|\\.stl-home'"
check "start: the VM's only TCP socket is its own listener" test "$(lsof -a -p "$P" -i TCP 2>/dev/null | tail -n +2 | wc -l | tr -d ' ')" = 1
"$L" -i fpf stop --force >/dev/null

# --- copies do not block the control image (14, 43, 47, 67) -------------------------------------------------
mkdir -p "$T/h7"; mkfifo "$T/h7/tpl.image"
printf '{"vm":"%s","image":"%s","pharo":13}' "$TVM" "$T/h7/tpl.image" >"$T/h7/config.json"
STLIVE_HOME=$T/h7 sigint_after 4 "$L" --state-dir "$T/sd7" run --eval 1 &
rp=$!
sleep 1.5
t0=$(python3 -I -c 'import time; print(time.time())')
"$L" ctl status >/dev/null
t1=$(python3 -I -c 'import time; print(time.time())')
check "the control image answers while an image copy waits" python3 -I -c "import sys; sys.exit(0 if $t1 - $t0 < 1.0 else 1)"
check "the copy runs as a child of its own" sh -c "pgrep -f 'bin/cp .*h7/tpl.image' >/dev/null"
wait $rp
check "cancelled copy (Ctrl-C): cp is stopped" gone "bin/cp .*h7/tpl.image"

# --- clone: copy error text (61) -----------------------------------------------------------------------------
start_rust_instance fpw
chmod 555 "$STLIVE_DIR"
NAME="image clone into a read-only state dir" both -i fpw image clone fpc
chmod 755 "$STLIVE_DIR"
rm -f "$STLIVE_DIR"/fpc.*

# --- --log with O_APPEND (18) ---------------------------------------------------------------------------------
LOGF=$T/shared.jsonl
( for i in $(seq 200); do "$L" --log "$LOGF" -i fpw eval 1 >/dev/null; done ) &
( for i in $(seq 200); do "$L" --log "$LOGF" -i fpw eval 2 >/dev/null; done ) &
( for i in $(seq 400); do "$R" --log "$LOGF" -i fpw ping >/dev/null; done ) &
wait
# (Rust's writeln! may write a line in two parts, which interleave with other writers: count, do not parse)
check "shared --log: 800 lines, none lost" python3 -I -c "
import sys
t = open('$LOGF').read()
sys.exit(0 if t.count('\n') == 800 and t.count('{') == 800 and t.count('}') == 800 else 1)"

summary
