#!/bin/bash
# Differential tests of the launcher's exits and files: exit codes beyond 0..255,
# death by SIGINT/SIGTERM/SIGHUP/SIGPIPE, files named on the command line read and call logs written by the launcher
# (/dev/stdin, <(...), /dev/fd/N, FIFOs, /dev/stderr, io::Error texts), invalid UTF-8 in arguments, variables and
# stdin, a stale ctl.json whose pid was reused, and the bash launcher (physical cwd, private ctl.json, SIGHUP).
# Every case runs through the Rust CLI (R), the C launcher (L) and, where it says so, the bash launcher (B).
# FL_SLOW=0 skips the `run` cases (each starts a Pharo).
. "$(dirname "$0")/lib.sh"
PY=${PY:-python3 -I}
WORK=$_tmp/work
mkdir -p "$WORK"
cd "$WORK" || exit 1
start_rust_instance fl1

# _norm TAG: normalise the last raw outputs of TAG
_norm() { local t=$1; $PY "$TESTS/norm.py" <"$_tmp/$t.out.raw" >"$_tmp/$t.out"; $PY "$TESTS/norm.py" <"$_tmp/$t.err.raw" >"$_tmp/$t.err"; }

# sh3 NAME SNIPPET [TAGS]: run the shell snippet with $X set to each CLI (default: r l b); stdout, stderr and the exit
# code of every launcher must equal Rust's. $LOG is a call log of the CLI's own ($_tmp/<tag>.log), compared too.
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

# exit3 NAME CODE SNIPPET [TAGS]: only the exit codes (usage errors: clap's text differs by design)
exit3() {
  local name=$1 want=$2 snippet=$3 tags=${4:-r l b} t X got=
  for t in $tags; do
    case $t in r) X=$R ;; l) X=$L ;; b) X=$B ;; esac
    (eval "$snippet") >/dev/null 2>&1 </dev/null
    got="$got $t=$?"
  done
  [ "$got" = "$(for t in $tags; do printf ' %s=%s' "$t" "$want"; done)" ] && ok "$name" || no "$name" "want $want:$got"
}

# ------------------------------------------------------------------------------------------------ 7: exit codes

if [ "${FL_SLOW:-1}" = 1 ]; then
  for c in 256 -1 300 7; do
    sh3 "run: StLiveRun exit: $c keeps the low 8 bits" "\$X run --eval '(Smalltalk globals at: #StLiveRun) exit: $c'"
  done
fi

# ------------------------------------------------------------------------------------------------ 8 + 20: signals

# sig_rc PROGRAM SIGNAL ARGS...: the raw wait status of PROGRAM ARGS when SIGNAL arrives after 1.5 s (SIG_DFL for
# SIGINT, as in a terminal); negative = killed by that signal
sig_rc() {
  $PY - "$@" <<'EOF'
import signal, subprocess, sys, time
prog, sig, args = sys.argv[1], sys.argv[2], sys.argv[3:]
p = subprocess.Popen([prog] + args, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                     preexec_fn=lambda: [signal.signal(s, signal.SIG_DFL) for s in (signal.SIGINT, signal.SIGHUP)])
time.sleep(1.5)
p.send_signal(getattr(signal, sig))
try: print(p.wait(timeout=20))
except subprocess.TimeoutExpired: p.kill(); print("hung")
EOF
}
for s in SIGINT SIGTERM SIGHUP; do
  want=$(sig_rc "$R" $s -i fl1 eval '(Delay forSeconds: 4) wait')
  for t in l b; do
    case $t in l) X=$L ;; b) X=$B ;; esac
    got=$(sig_rc "$X" $s -i fl1 eval '(Delay forSeconds: 4) wait')
    check "$s during eval: killed by the signal like Rust ($want) [$t: $got]" [ "$got" = "$want" ]
  done
done
# Ctrl-C in a shell loop: Rust stops the loop (bash's wait-and-cooperative-exit), so must the launchers
loop_rc() {
  $PY - "$1" <<'EOF'
import os, signal, subprocess, sys, time
x = sys.argv[1]
script = 'for i in 1 2 3; do "$0" -i fl1 eval "(Delay forSeconds: 3) wait" >/dev/null; echo next; done; echo end'
p = subprocess.Popen(["bash", "-c", script, x], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, start_new_session=True,
                     preexec_fn=lambda: signal.signal(signal.SIGINT, signal.SIG_DFL))
time.sleep(1.5)
os.killpg(p.pid, signal.SIGINT)
try: out, _ = p.communicate(timeout=30)
except subprocess.TimeoutExpired: p.kill(); out = b"hung"
print(p.returncode, out.decode().replace("\n", " ").strip())
EOF
}
want=$(loop_rc "$R")
for t in l b; do
  case $t in l) X=$L ;; b) X=$B ;; esac
  got=$(loop_rc "$X")
  check "Ctrl-C ends a shell loop like Rust ($want) [$t: $got]" [ "$got" = "$want" ]
done
# a reader that is gone: killed by SIGPIPE, as Rust
pipe_rc() {
  $PY - "$@" <<'EOF'
import os, subprocess, sys
r, w = os.pipe(); os.close(r)
p = subprocess.Popen(sys.argv[1:], stdin=subprocess.DEVNULL, stdout=w, stderr=subprocess.DEVNULL)
os.close(w)
print(p.wait(timeout=30))
EOF
}
want=$(pipe_rc "$R" -i fl1 eval 42)
check "stdout closed: killed by SIGPIPE like Rust ($want) [l: $(pipe_rc "$L" -i fl1 eval 42)]" [ "$(pipe_rc "$L" -i fl1 eval 42)" = "$want" ]
want=$(pipe_rc "$R" --log /dev/stdout -i nope ping)
check "--log /dev/stdout into a closed pipe: as Rust ($want)" [ "$(pipe_rc "$L" --log /dev/stdout -i nope ping)" = "$want" ]

# ------------------------------------------------------------------------------------------------ 13 + 24: files

printf '3+4' >code.st
printf '\xef\xbb\xbf3+4' >bom.st
printf "'a\xff' size" >bad.st
printf '1+1' >secret.st; chmod 000 secret.st
mkdir -p adir
printf 'foo ^ 42' >m.st
sh3 "eval --file <(...)" '$X -i fl1 eval --file <(echo 3+4)'
sh3 "eval --file /dev/stdin" 'echo 3+4 | $X -i fl1 eval --file /dev/stdin'
sh3 "eval --file /dev/fd/3" '$X -i fl1 eval --file /dev/fd/3 3< <(echo 5+6)'
sh3 "eval --file relative" '$X -i fl1 eval --file code.st'
sh3 "eval --file=relative" '$X -i fl1 eval --file=code.st'
sh3 "eval --file missing" '$X -i fl1 eval --file nope.st'
sh3 "eval --file a directory" '$X -i fl1 eval --file adir'
sh3 "eval --file unreadable: Permission denied (os error 13)" '$X -i fl1 eval --file secret.st'
sh3 "eval --file not UTF-8" '$X -i fl1 eval --file bad.st'
sh3 "eval --file with a BOM (logged summary keeps it)" '$X --log "$LOG" -i fl1 eval --file bom.st'
sh3 "eval --file under a file (Not a directory)" '$X -i fl1 eval --file code.st/x'
exit3 "eval --file '' (empty path): usage error" 2 '$X -i fl1 eval --file ""'
RM='"$R" -i fl1 eval "#(flFoo flBar) do: [ :s | (Object includesSelector: s) ifTrue: [ Object removeSelector: s ] ]" >/dev/null; '
export NORM_EXTRA='"change_index":[0-9]+=>"change_index":N'
sh3 "method compile --file <(...)" "$RM"'$X -i fl1 method compile Object --file <(printf "flFoo ^ 42") --protocol fl-test'
sh3 "method compile --file /dev/stdin" "$RM"'printf "flBar ^ 43" | $X -i fl1 method compile Object --file /dev/stdin --protocol fl-test'
unset NORM_EXTRA
sh3 "method compile --file missing" '$X -i fl1 method compile Object --file nope.st'
"$R" -i fl1 eval '#(flFoo flBar) do: [ :s | (Object includesSelector: s) ifTrue: [ Object removeSelector: s ] ]' >/dev/null
chmod 600 secret.st

# FIFO: only the launcher waits; the control image keeps serving others; Ctrl-C ends the waiting launcher
mkfifo fifo1
"$L" -i fl1 eval --file fifo1 >"$_tmp/fifo.out" 2>&1 &
fpid=$!
sleep 1
t0=$SECONDS
q() { "$@" >/dev/null 2>&1; }
check "eval --file FIFO with no writer: other requests are served meanwhile" q "$L" -i fl1 ping
check "  ... at once" [ $((SECONDS - t0)) -le 3 ]
echo 3+4 >fifo1
wait $fpid
check "  ... and the FIFO's code is evaluated when it comes" grep -q '"print":"7"' "$_tmp/fifo.out"
mkfifo fifo2
want=$(sig_rc "$R" SIGINT -i fl1 eval --file fifo2)
check "SIGINT while waiting for a FIFO: as Rust ($want)" [ "$(sig_rc "$L" SIGINT -i fl1 eval --file fifo2)" = "$want" ]
check "  ... (bash launcher)" [ "$(sig_rc "$B" SIGINT -i fl1 eval --file fifo2)" = "$want" ]

# --log: opened by the launcher
sh3 "--log /dev/stderr" '$X --log /dev/stderr -i nope ping'
sh3 "--log /dev/stdout" '$X --log /dev/stdout -i fl1 eval 3+4'
sh3 "--log relative, missing parents are created" '$X --log lg/sub/c.log -i nope ping; cat lg/sub/c.log; rm -r lg'
sh3 "--log into a directory: ignored" '$X --log adir -i nope ping'
sh3 "--log mode with umask 027" 'umask 027; rm -f m.log; $X --log m.log -i nope ping >/dev/null; stat -f %Lp m.log; rm -f m.log'
sh3 "STLIVE_LOG=/dev/stderr" 'STLIVE_LOG=/dev/stderr $X -i nope ping'

# ------------------------------------------------------------------------------------------------ 10 + 23: invalid UTF-8

sh3 "a variable that is not UTF-8 is ignored" 'env X=$'"'"'\xff'"'"' $X -i nope ping'
sh3 "a variable name that is not UTF-8 is ignored" 'env $'"'"'X\xff=1'"'"' $X -i nope ping'
exit3 "an argument that is not UTF-8: usage error" 2 '$X -i fl1 eval $'"'"'\x27a\xff\x27 size'"'"
exit3 "an instance name that is not UTF-8: usage error" 2 '$X -i $'"'"'n\xff'"'"' ping'
exit3 "STLIVE_INSTANCE not UTF-8: usage error (even with -i)" 2 'STLIVE_INSTANCE=$'"'"'a\xff'"'"' $X -i nope ping'
exit3 "STLIVE_TAG not UTF-8: usage error" 2 'STLIVE_TAG=$'"'"'a\xff'"'"' $X -i nope ping'
exit3 "STLIVE_PRINT_LIMIT not UTF-8, eval: usage error" 2 'STLIVE_PRINT_LIMIT=$'"'"'\xff'"'"' $X -i fl1 eval 1'
sh3 "STLIVE_PRINT_LIMIT not UTF-8, ping: ignored" 'STLIVE_PRINT_LIMIT=$'"'"'\xff'"'"' $X -i nope ping'
sh3 "--file path not UTF-8 (lossy in the message)" '$X -i fl1 eval --file $'"'"'x\xffy.st'"'"
sh3 "--file=path not UTF-8" '$X -i fl1 eval --file=$'"'"'x\xff.st'"'"
sh3 "--log path not UTF-8 (cannot be created on APFS: nothing written)" '$X --log $'"'"'lg\xff.log'"'"' -i nope ping; ls | grep -c "^lg" '
sh3 "stdin not UTF-8: empty code" 'printf "\xff" | $X --log "$LOG" -i fl1 eval'
sh3 "stdin not UTF-8: method compile gets empty source" 'printf "a\xff" | $X --log "$LOG" -i fl1 method compile Object'
sh3 "stdin with a BOM: kept (log summary)" 'printf "\xef\xbb\xbf3+4" | $X --log "$LOG" -i fl1 eval'
sh3 "stdin closed: empty code" '$X -i fl1 eval <&-'
sh3 "stdout and stderr closed" '$X -i fl1 eval 2 >&- 2>&-; echo "rc=$?"'
sh3 "U+FEFF inside an argument is kept (log summary)" '$X --log "$LOG" -i fl1 eval $'"'"'\xef\xbb\xbf3+4'"'"
sh3 "multi-line answer with U+FEFF passes unchanged" '$X -i fl1 --pretty eval $'"'"'\x27\xef\xbb\xbfx\x27'"'"

# ------------------------------------------------------------------------------------------------ 20: bash launcher

SYM=$_tmp/sym
mkdir -p "$SYM/real/sub" "$SYM/real/.stlive"
ln -s real/sub "$SYM/link"
sh3 "physical cwd in a symlinked directory (.stlive walk)" 'cd "$SYM/link" && env -u STLIVE_DIR STLIVE_HOME="$SYM/home" $X -i nope ping'
chmod 644 "$STL_HOME/ctl.json"
for t in l b; do
  case $t in l) X=$L ;; b) X=$B ;; esac
  out=$("$X" ctl status 2>&1); rc=$?
  check "ctl.json readable by others: refused [$t]" [ "$rc" = 3 -a "$out" = "stl: ctl.json is not private to this user; refusing to use it" ]
done
chmod 600 "$STL_HOME/ctl.json"

# ------------------------------------------------------------------------------------------------ 15: stale ctl.json

# A state file whose pid is alive but no control image (a reused pid after a crash or reboot): the next call
# starts a new control image instead of failing with exit 3 forever. (Restarts this copy's control image.)
for t in l b; do
  case $t in l) X=$L ;; b) X=$B ;; esac
  "$L" ctl stop >/dev/null 2>&1; sleep 0.5
  echo "{\"port\":1,\"token\":\"x\",\"pid\":$$}" >"$STL_HOME/ctl.json"; chmod 600 "$STL_HOME/ctl.json"
  "$R" -i nope ping >"$_tmp/st.r" 2>&1; echo "rc=$?" >>"$_tmp/st.r"
  "$X" -i nope ping >"$_tmp/st.l" 2>&1; echo "rc=$?" >>"$_tmp/st.l"
  check "stale ctl.json with a reused pid: a new control image starts [$t]" cmp -s "$_tmp/st.r" "$_tmp/st.l"
  check "  ... and ctl.json names it [$t]" grep -qv "\"pid\":$$}" "$STL_HOME/ctl.json"
done
# a stale lock of a crashed starter (older than 30 s) is broken
"$L" ctl stop >/dev/null 2>&1; sleep 0.5
mkdir -p "$STL_HOME/start.lock"; touch -t 202001010000 "$STL_HOME/start.lock"
check "a stale start lock is broken" q "$L" ctl status
check "  ... and removed" [ ! -d "$STL_HOME/start.lock" ]

summary
