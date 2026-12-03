#!/bin/bash
# The control image itself: auto-start, restart, cancel, closed output, hung and truncated work images, the token.
# Needs: a built control image (tools/build-dev.sh) and running work images difftest1, difftest2 (tests/diff/run.sh
# starts them).
# Usage: tests/diff/control.sh   (prints PASS/FAIL per check; exit 1 if any failed)
. "$(dirname "$0")/lib.sh"   # ROOT, R, L, B, STL_HOME, STLIVE_DIR, STLIVE_HOME; its counters and EXIT trap are replaced below
cd "$ROOT"
tmp=$(mktemp -d "${TMPDIR:-/tmp}/stl-tests.XXXXXX")
pass=0; fail=0
ok() { echo "PASS $1"; pass=$((pass+1)); }
no() { echo "FAIL $1 -- $2"; fail=$((fail+1)); }
check() { local name=$1; shift; if "$@"; then ok "$name"; else no "$name" "$*"; fi; }
json() { python3 -I -c "import json,sys; d=json.load(sys.stdin); print($1)"; }
ctlpid() { sed 's/.*"pid":\([0-9]*\).*/\1/' "$STL_HOME/ctl.json"; }
cleanup() { for p in "${started[@]}"; do kill "$p" 2>/dev/null; done; rm -rf "$tmp" "$_tmp"; }
started=(); trap cleanup EXIT

# The work images these checks use must run (several checks pass vacuously or fail without them).
for n in difftest1 difftest2; do
  if [ ! -s "$STLIVE_DIR/$n.port.json" ] || ! "$R" -i "$n" ping >/dev/null 2>&1; then
    echo "work image $n is not running: start it with  $R -i $n start  (tests/diff/run.sh starts it)"; exit 2
  fi
done

# --- basics ---------------------------------------------------------------------------------------------------
$L ctl stop >/dev/null; sleep 0.5
t0=$(python3 -c 'import time;print(time.time())')
out=$($L -i difftest1 ping); rc=$?
t1=$(python3 -c 'import time;print(time.time())')
check "auto-start + ping (cold $(python3 -c "print(round(($t1-$t0)*1000))") ms)" [ $rc = 0 -a "$(echo "$out" | json 'd["ok"]')" = True ]
check "eval value" [ "$($L -i difftest1 eval '3 + 4' | json 'd["result"]["value"]["print"]')" = 7 ]
check "eval from stdin (C)" [ "$(echo '6 * 7' | $L -i difftest1 eval - | json 'd["result"]["value"]["print"]')" = 42 ]
check "eval from stdin (bash)" [ "$(echo '6 * 7' | $B -i difftest1 eval - | json 'd["result"]["value"]["print"]')" = 42 ]
check "options after the command" [ "$($L eval -i difftest1 '2 + 2' | json 'd["result"]["value"]["print"]')" = 4 ]
$L -i difftest1 eval '1 +' >/dev/null; check "compile error exits 1" [ $? = 1 ]
$L -i nope ping >/dev/null; check "not running exits 3" [ $? = 3 ]
$L -i difftest1 eval 'a' 'b' >/dev/null; check "surplus argument is a usage error (2)" [ $? = 2 ]
$L ctl nope >/dev/null; check "unknown ctl subcommand is a usage error (2)" [ $? = 2 ]

# --- sessions across calls --------------------------------------------------------------------------------------
S=$($L -i difftest1 eval 'Dictionary new at: #missing' | json 'd["error"]["session"]')
f1=$($L -i difftest1 debug frame "$S" 1)
check "debug frame across calls" [ -n "$S" -a "$(echo "$f1" | json 'd["ok"]')" = True ]
check "debug frames --limit" [ "$($L -i difftest1 debug frames "$S" --limit 2 | json 'len(d["result"]["frames"])')" = 2 ]

# --- control image killed: session survives --------------------------------------------------------------------
kill -9 "$(ctlpid)"; sleep 0.2
check "after kill -9 of the control image the session is still there" [ "$($L -i difftest1 debug frame "$S" 0 | json 'd["ok"]')" = True ]

# --- Ctrl-C cancels and frees the control image's resources ------------------------------------------------------
$L -i difftest1 eval '(Delay forSeconds: 20) wait. 1' >/dev/null 2>&1 & p=$!
# a background job inherits SIGINT ignored (and the launcher keeps that), so the cancel is sent with SIGTERM
sleep 0.7; kill -TERM $p; wait $p; rc=$?
sleep 0.3
st=$($L ctl status)
check "cancel: exit 143, one active connection" [ $rc = 143 -a "$(echo "$st" | json 'd["result"]["active_connections"]')" = 1 ]

# --- closed stdout (| head) ----------------------------------------------------------------------------------------
big=$($L -i difftest1 eval 'String new: 5000000 withAll: $x' | json 'd["result"]["value"]["ref"]')
$L -i difftest1 obj text "$big" --limit 5000000 | head -c 10 >/dev/null; rc=${PIPESTATUS[0]}
check "reader gone (5 MB answer): exit 141" [ "$rc" = 141 ]
$L -i difftest1 obj release "$big" >/dev/null

# --- truncated answer from a work image ----------------------------------------------------------------------------
python3 -I -c '
import socket,sys,os,json
s=socket.socket(); s.bind(("127.0.0.1",0)); s.listen(4)
json.dump({"port":s.getsockname()[1],"epoch":"fake"},open(sys.argv[1]+"/fake.port.json","w"))
print(os.getpid(),flush=True)
while True:
    c,_=s.accept(); c.recv(65536); c.sendall(b"{\"ok\":true,\"result\":{\"trunc"); c.close()
' "$STLIVE_DIR" > "$tmp/fake.pid" & started+=($!)
sleep 0.5
out=$($L -i fake ping); rc=$?
rout=$($R -i fake ping); rrc=$?
check "truncated answer is an error as in Rust (rc $rc, $(echo "$out" | json 'd["error"]["code"]'))" [ $rc = $rrc -a "$out" = "$rout" -a $rc = 4 ]
kill "${started[${#started[@]}-1]}" 2>/dev/null; rm -f "$STLIVE_DIR/fake.port.json"

# --- a hung work image does not block requests to others ---------------------------------------------------------
python3 -I -c '
import socket,sys,json,time
s=socket.socket(); s.bind(("127.0.0.1",0)); s.listen(4)
json.dump({"port":s.getsockname()[1],"epoch":"hang"},open(sys.argv[1]+"/hang.port.json","w"))
conns=[]
while True:
    c,_=s.accept(); conns.append(c)
' "$STLIVE_DIR" & started+=($!)
sleep 0.5
$L -i hang ping >/dev/null 2>&1 & hp=$!
sleep 0.5
t0=$(python3 -c 'import time;print(time.time())')
$L -i difftest2 ping >/dev/null; $L ctl status >/dev/null
t1=$(python3 -c 'import time;print(time.time())')
ms=$(python3 -c "print(round(($t1-$t0)*1000))")
check "request to a healthy image while another hangs: $ms ms" [ "$ms" -lt 1000 ]
kill -TERM $hp 2>/dev/null; wait $hp 2>/dev/null   # a background job ignores SIGINT
kill "${started[${#started[@]}-1]}" 2>/dev/null; rm -f "$STLIVE_DIR/hang.port.json"

# --- concurrent auto-start: exactly one control image ---------------------------------------------------------------
H3=$tmp/home3; mkdir -m 700 "$H3"
cp "$STL_HOME"/{control.image,control.changes,vm,serve-control.st,start-control.sh} "$H3"/; cp "$STL_HOME"/*.sources "$H3"/
for i in $(seq 10); do (STL_HOME=$H3 $L ctl status > "$tmp/race.$i" 2>&1; echo $? >> "$tmp/race.$i") & done; wait
okc=$(grep -l '"ok":true' "$tmp"/race.* | wc -l | tr -d ' ')
imgs=$(pgrep -f "$H3/control.image" | wc -l | tr -d ' ')
check "10 launchers start one control image ($okc ok, $imgs images)" [ "$okc" = 10 -a "$imgs" = 1 ]
[ "$imgs" = 1 ] || { ps -ww -o pid,ppid,etime,args -p "$(pgrep -d, -f "$H3/control.image")"; tail -n 20 "$H3/control.log"; cat "$tmp"/race.*; } 2>&1 | sed 's/^/     /'
STL_HOME=$H3 $L ctl stop >/dev/null
for _ in $(seq 1 50); do pgrep -f "$H3/control.image" >/dev/null || break; sleep 0.1; done   # a loaded machine may take a moment to end it
check "ctl stop when nothing runs does not start one" [ "$(STL_HOME=$H3 $L ctl stop | json 'd["result"]["running"]')" = False -a "$(pgrep -f "$H3/control.image" | wc -l | tr -d ' ')" = 0 ]

# --- authentication ----------------------------------------------------------------------------------------------
port=$(sed 's/.*"port":\([0-9]*\).*/\1/' "$STL_HOME/ctl.json")
rss0=$(ps -o rss= -p "$(ctlpid)")
python3 -I -c '
import socket,sys,time
s=socket.create_connection(("127.0.0.1",int(sys.argv[1]))); s.recv(100)
t=time.time()
try:
    s.sendall(b"STL1\0a"); s.sendall(b"x"*(50*1024*1024))
except OSError: pass
print("closed after %.2f s"%(time.time()-t))
' "$port" > "$tmp/dos" 2>&1
rss1=$(ps -o rss= -p "$(ctlpid)")
check "no token: big record refused, memory steady ($(cat "$tmp/dos"); RSS ${rss0}K -> ${rss1}K)" [ $((rss1 - rss0)) -lt 50000 ]
# (python, not nc: nc is not everywhere, and its variants differ in what they do at the end of stdin)
python3 -I -c '
import socket,sys
c=socket.create_connection(("127.0.0.1",int(sys.argv[1])),timeout=10); c.sendall(b"STL1\0tWRONG\0aping\0\0"); c.shutdown(socket.SHUT_WR)
out=b""
while True:
    d=c.recv(65536)
    if not d: break
    out+=d
sys.stdout.buffer.write(out)' "$port" > "$tmp/wrong" 2>/dev/null
check "wrong token: exit 2, nothing run" grep -q '^x 2' "$tmp/wrong"

# --- stale state file pointing at a foreign listener ---------------------------------------------------------------
H4=$tmp/home4; mkdir -m 700 "$H4"
cp "$STL_HOME"/{control.image,control.changes,vm,serve-control.st,start-control.sh} "$H4"/; cp "$STL_HOME"/*.sources "$H4"/
python3 -I -c '
import socket,sys,json,os
s=socket.socket(); s.bind(("127.0.0.1",0)); s.listen(4)
open(sys.argv[1]+"/ctl.json","w").write(json.dumps({"port":s.getsockname()[1],"token":"SECRET","pid":os.getpid()}))
os.chmod(sys.argv[1]+"/ctl.json",0o600)
c,_=s.accept(); c.settimeout(5)
try: data=c.recv(65536)
except Exception: data=b""
open(sys.argv[1]+"/got","wb").write(data)
' "$H4" & started+=($!)
sleep 0.5
STL_HOME=$H4 $L ctl status >/dev/null 2>&1
sleep 0.3
check "foreign listener on a stale port gets no token" [ ! -s "$H4/got" ]
STL_HOME=$H4 $L ctl stop >/dev/null 2>&1

echo "---- $pass passed, $fail failed"
[ $fail = 0 ]
