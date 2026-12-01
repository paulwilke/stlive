#!/bin/bash
# Differential checks (Rust vs stl) of command details: changes watch, init, run, start,
# image export, attach, open-ui and test run --fresh.
#   tests/diff/commands.sh                  everything (about 4 min)
#   FIXCMDS_SLOW=0 tests/diff/commands.sh   skip the checks that need work images or fresh runs
# Work images: fc-w (a slow test), fc-x1/fc-x2 (export), fc-a1/fc-a2 (attach); fresh runs in their own state dirs.
. "$(dirname "$0")/lib.sh"
PY="python3 -I"
W=$_tmp/w
mkdir -p "$W"
SLOW=${FIXCMDS_SLOW:-1}
# A home of its own (nothing is written into ~/.stlive): the templates' configs and package lists of ~/.stlive (read only)
mkdir -p "$W/home"
for f in "$HOME"/.stlive/config*.json "$HOME"/.stlive/system-packages*.txt; do [ -e "$f" ] && cp "$f" "$W/home/"; done
export STLIVE_HOME=$W/home
export NORM_EXTRA="thread 'main' \\([0-9]+\\)=>thread 'main' (TID)
fresh-[0-9]+-[0-9]+=>fresh-P-T
run-[0-9]+-[0-9]+=>run-P-T
\\(pid [0-9]+\\)=>(pid N)
(\"output_chars\"\\s*:\\s*)[0-9]+=>\\1N
(\"(?:duration|took|elapsed)[a-z_]*\"\\s*:\\s*)[0-9.]+=>\\1N
/private/var/=>/var/"

# both_in DIR_R DIR_L NAME ARGS...: like `both`, the Rust CLI run in DIR_R, stl in DIR_L (both written as D)
both_in() {
  local dr=$1 dl=$2 name=$3; shift 3
  (cd "$dr" && _run r "$R" "$@"); (cd "$dl" && _run l "$L" "$@")
  for t in out err; do sed "s#$dr#D#g" "$_tmp/r.$t" >"$_tmp/r.$t.n"; sed "s#$dl#D#g" "$_tmp/l.$t" >"$_tmp/l.$t.n"; done
  if cmp -s "$_tmp/r.out.n" "$_tmp/l.out.n" && cmp -s "$_tmp/r.err.n" "$_tmp/l.err.n" && cmp -s "$_tmp/r.rc" "$_tmp/l.rc"; then ok "$name"
  else no "$name" "$(echo "exit rust=$(cat "$_tmp/r.rc") stl=$(cat "$_tmp/l.rc")"; diff "$_tmp/r.out.n" "$_tmp/l.out.n" | head -8; diff "$_tmp/r.err.n" "$_tmp/l.err.n" | head -8)"; fi
}
# listing DIR: the entries of DIR (names, and the target of each symlink)
listing() { (cd "$1" && for f in $(ls -A | sort); do if [ -L "$f" ]; then echo "$f -> $(readlink "$f")"; else echo "$f"; fi; done); }

# ------------------------------------------------------------------ 50: start into a state dir that cannot hold the log
echo "== start: the log cannot be created (Rust panics, exit 101)"
mkdir -p "$W/p50r" "$W/p50l"
for d in "$W/p50r" "$W/p50l"; do mkdir -p "$d/ro" && chmod 555 "$d/ro" && touch "$d/afile"; done
for X in ro afile ro/sub; do
  rm -f "$W/p50r/c.log" "$W/p50l/c.log"
  STLIVE_HOME=$W/h50 both_in "$W/p50r" "$W/p50l" "start: state dir $X (panic text, exit 101)" \
    --log c.log --state-dir "$X" start --vm /usr/bin/true --image /nonexistent.image --pharo 14
  check "start: state dir $X: nothing logged (as Rust)" [ ! -e "$W/p50r/c.log" -a ! -e "$W/p50l/c.log" ]
done
chmod 755 "$W/p50r/ro" "$W/p50l/ro"

# ------------------------------------------------------------------ 51: open-ui status text
echo "== open-ui: the browser launcher's exit status"
mkdir -p "$W/o255" "$W/oterm"
printf '#!/bin/sh\nexit 255\n' >"$W/o255/open"; printf '#!/bin/sh\nkill -TERM $$\n' >"$W/oterm/open"
chmod +x "$W/o255/open" "$W/oterm/open"
PATH="$W/o255:$PATH" NAME="open-ui: open exits 255" both open-ui http://x --browser 'Google Chrome'
PATH="$W/oterm:$PATH" NAME="open-ui: open killed by SIGTERM" both open-ui http://x --browser 'Google Chrome'

# ------------------------------------------------------------------ 40: init when a log or the marker cannot be written
echo "== init: neojson.log, prepare.log or neojson.ok cannot be written"
T=$W/init; mkdir -p "$T/fake" "$T/img"
cat >"$T/fake/vm" <<'EOF'
#!/bin/sh
case "$3" in printVersion) echo "14.0"; exit 0;; esac
echo "VMRUN $(basename "$4")" >>"$(dirname "$0")/calls-$FAKE_TAG.txt"
case "$4" in
  *neojson.st) printf 'NEO' >>"$2"; echo "MetacelloNotification: fake"; exit 0;;
  *prepare.st) printf 'Kernel\nStLive\n' >"$STLIVE_PACKAGES_FILE"; echo "Loaded"; exit 0;;
esac
exit 0
EOF
chmod +x "$T/fake/vm"
printf 'image bytes' >"$T/img/Pharo.image"; printf 'changes' >"$T/img/Pharo.changes"
# init_case NAME SETUP: SETUP (a path below the home made a directory) in fresh homes, then init in both
init_case() {
  local name=$1 setup=$2 t
  for t in r l; do rm -rf "$T/h$t" "$T/fake/calls-$t.txt"; mkdir -p "$T/h$t/$(dirname "$setup")" "$T/h$t/$setup/x"; done
  FAKE_TAG=r STLIVE_HOME=$T/hr _run r "$R" init --vm "$T/fake/vm" --image "$T/img/Pharo.image"
  FAKE_TAG=l STLIVE_HOME=$T/hl _run l "$L" init --vm "$T/fake/vm" --image "$T/img/Pharo.image"
  for t in out err; do sed "s#$T/hr#HOME#g" "$_tmp/r.$t" >"$_tmp/r.$t.n"; sed "s#$T/hl#HOME#g" "$_tmp/l.$t" >"$_tmp/l.$t.n"; done
  if cmp -s "$_tmp/r.out.n" "$_tmp/l.out.n" && cmp -s "$_tmp/r.err.n" "$_tmp/l.err.n" && cmp -s "$_tmp/r.rc" "$_tmp/l.rc"; then ok "init: $name"
  else no "init: $name" "$(echo "exit rust=$(cat "$_tmp/r.rc") stl=$(cat "$_tmp/l.rc")"; diff "$_tmp/r.out.n" "$_tmp/l.out.n" | head -6; diff "$_tmp/r.err.n" "$_tmp/l.err.n" | head -6)"; fi
  check "init: $name: the same VM runs" cmp -s "$T/fake/calls-r.txt" "$T/fake/calls-l.txt"
  check "init: $name: the same neojson.image" cmp -s "$T/hr/pharo/neojson.image" "$T/hl/pharo/neojson.image"
  check "init: $name: neojson.ok the same" [ "$(cat "$T/hr/pharo/neojson.ok" 2>&1 | head -c 40)" = "$(cat "$T/hl/pharo/neojson.ok" 2>&1 | sed "s#$T/hl#$T/hr#g" | head -c 40)" ]
}
init_case "neojson.log is a directory (the VM still runs)" neojson.log
init_case "prepare.log is a directory (the VM still runs)" prepare.log
init_case "neojson.ok cannot be written" pharo/neojson.ok

# ------------------------------------------------------------------ 53: a deleted instance image is rebuilt only in the state dir
echo "== start: rebuild of a deleted instance image compares paths like Rust"
mkdir -p "$W/s53r" "$W/s53l"
both_in "$W/s53r" "$W/s53l" "start --image ./sd/missing.image (not the state dir sd)" \
  --state-dir sd -i fcm start --vm /usr/bin/true --image ./sd/missing.image --pharo 14
check "start --image ./sd/...: no image copied, as Rust" [ "$(listing "$W/s53r/sd")" = "$(listing "$W/s53l/sd")" -a ! -e "$W/s53l/sd/fcm.image" ]
rm -rf "$W/s53r/sd" "$W/s53l/sd"
both_in "$W/s53r" "$W/s53l" "start --image sd/missing.image (the state dir: rebuilt)" \
  --state-dir sd -i fcm start --vm /usr/bin/true --image sd/missing.image --pharo 14
check "start --image sd/...: the image is rebuilt in both, the same links" [ "$(listing "$W/s53r/sd")" = "$(listing "$W/s53l/sd")" -a -e "$W/s53l/sd/fcm.image" ]
rm -rf "$W/s53r/sd" "$W/s53l/sd"

# ------------------------------------------------------------------ 44: the links of a run work directory
echo "== run --keep: sources links as Rust makes them"
TPL=$(python3 -I -c 'import json,os;print(json.load(open(os.path.expanduser("~/.stlive/config.json")))["image"])')
TVM=$(python3 -I -c 'import json,os;print(json.load(open(os.path.expanduser("~/.stlive/config.json")))["vm"])')
TDIR=$(dirname "$TPL")
mkdir -p "$W/h44/pharo" "$W/w44r" "$W/w44l"
for f in "$TDIR"/*.sources; do ln -s "$f" "$W/h44/pharo/$(basename "$f")"; done
cp -c "$TPL" "$W/h44/pharo/stlive.image" 2>/dev/null || cp "$TPL" "$W/h44/pharo/stlive.image"
cp "${TPL%.image}.changes" "$W/h44/pharo/stlive.changes"
touch "$W/h44/pharo/.sources"
# a relative template path in the config (Rust links relative to it) and an absolute one with '..'
for cfg in "../h44/pharo/stlive.image" "$W/w44r/../h44/pharo/stlive.image"; do
  printf '{"vm":"%s","image":"%s","pharo":%s}' "$TVM" "$cfg" "$(basename "$(ls "$TDIR"/Pharo*.sources | head -1)" | sed -E 's/^Pharo([0-9]+)\..*/\1/')" >"$W/h44/config.json"
  rm -rf "$W/w44r/.stlive" "$W/w44l/.stlive"
  STLIVE_HOME=$W/h44 both_in "$W/w44r" "$W/w44l" "run --keep --eval 1 (template $cfg)" --state-dir .stlive run --keep --eval 1
  rr=$(ls -d "$W/w44r/.stlive"/run-* 2>/dev/null | head -1); rl=$(ls -d "$W/w44l/.stlive"/run-* 2>/dev/null | head -1)
  check "run --keep (template $cfg): the same links in the work directory" \
    [ -n "$rr" -a -n "$rl" -a "$(listing "$rr" | grep -- '->' | sed "s#$W/w44r#W#g")" = "$(listing "$rl" | grep -- '->' | sed "s#$W/w44r#W#g")" ]
  check "run --keep (template $cfg): no link for the file named .sources" [ -n "$rl" -a ! -L "$rl/.sources" ]
done

if [ "$SLOW" = 1 ]; then
# ------------------------------------------------------------------ 31: changes watch ends at once when the launcher is killed
echo "== changes watch: a launcher killed without a cancel"
start_rust_instance fc-w
active() { "$L" ctl status | $PY -c 'import json,sys; print(json.load(sys.stdin)["result"]["active_connections"])'; }
base=$(active)
"$L" -i fc-w changes watch --interval 3600000 >/dev/null 2>&1 & p=$!
sleep 1.5
during=$(active)
kill -9 $p; wait $p 2>/dev/null
sleep 0.8
after=$(active)
check "changes watch: the connection counts while it runs ($base -> $during)" [ "$during" -gt "$base" ]
check "changes watch --interval 3600000: gone within a second after kill -9 ($after)" [ "$after" = "$base" ]

# ------------------------------------------------------------------ 65: --timeout near u64::MAX wraps as in Rust
echo "== test run --timeout 18446744073709551615 (u64 wrap: 14.98 s)"
"$R" -i fc-w eval "TestCase subclass: #FcSlowTest instanceVariableNames: '' classVariableNames: '' package: 'FcSlow-Tests'. (Smalltalk at: #FcSlowTest) compile: 'testSlow (Delay forSeconds: 20) wait. self assert: true'" >/dev/null
NAME="test run --timeout u64::MAX: timeout after 14.98 s, exit 5" both -i fc-w test run FcSlowTest --timeout 18446744073709551615

# ------------------------------------------------------------------ 55: image export into the instance's own directory
echo "== image export into the state directory (the sources file is the destination itself)"
D=$W/xd; mkdir -p "$D"
src=$(ls "$TDIR"/Pharo*.sources | head -1); sname=$(basename "$src")
cp "$src" "$W/scratch.sources"; size=$(wc -c <"$W/scratch.sources")
for t in r l; do
  n=fc-x$t
  "$R" --state-dir "$D" -i $n stop --force >/dev/null 2>&1
  "$R" --state-dir "$D" -i $n start >/dev/null || no "cannot start $n"
  rm -f "$D/$sname"; ln -s "$W/scratch.sources" "$D/$sname"
  if [ $t = r ]; then _run r "$R" --state-dir "$D" -i $n image export "$D/dist.image" --force
  else _run l "$L" --state-dir "$D" -i $n image export "$D/dist.image" --force; fi
  "$R" --state-dir "$D" -i $n stop --force >/dev/null 2>&1
  [ $t = r ] && { rsize=$(wc -c <"$W/scratch.sources"); cp "$src" "$W/scratch.sources"; rm -f "$D"/dist.*; }
done
sed 's/fc-xr/fc-x/g' "$_tmp/r.out" >"$_tmp/r.out.n"; sed 's/fc-xl/fc-x/g' "$_tmp/l.out" >"$_tmp/l.out.n"
check "image export into the state dir: the same answer as Rust (sources reported)" cmp -s "$_tmp/r.out.n" "$_tmp/l.out.n"
check "image export into the state dir: exit codes as Rust" cmp -s "$_tmp/r.rc" "$_tmp/l.rc"
check "image export into the state dir: the template sources are left intact (Rust truncates them to $rsize)" [ "$(wc -c <"$W/scratch.sources")" = "$size" ]

# ------------------------------------------------------------------ 58: attach: one-shot requests to the old server
echo "== attach: one-shot requests to the old server, the same answer as Rust"
start_rust_instance fc-a1; start_rust_instance fc-a2
port_of() { $PY -c 'import json,sys; print(json.load(open(sys.argv[1]))["port"])' "$STLIVE_DIR/$1.port.json"; }
p1=$(port_of fc-a1); p2=$(port_of fc-a2)
_run r "$R" -i fc-att1 attach --port "$p1"; cp "$_tmp/r.out" "$_tmp/att.r"; cp "$_tmp/r.rc" "$_tmp/att.rrc"
_run l "$L" -i fc-att2 attach --port "$p2"
sed -E 's/fc-att[12]/fc-att/g; s/"(port|pid)":[0-9]+/"\1":N/g; s/"epoch":"[^"]*"/"epoch":"E"/g' "$_tmp/att.r" >"$_tmp/att.r.n"
sed -E 's/fc-att[12]/fc-att/g; s/"(port|pid)":[0-9]+/"\1":N/g; s/"epoch":"[^"]*"/"epoch":"E"/g' "$_tmp/l.out" >"$_tmp/att.l.n"
check "attach: the same answer and exit code as Rust" [ "$(cat "$_tmp/att.rrc")" = "$(cat "$_tmp/l.rc")" ] && cmp -s "$_tmp/att.r.n" "$_tmp/att.l.n"
"$R" -i fc-att1 stop --force >/dev/null 2>&1; "$R" -i fc-att2 stop --force >/dev/null 2>&1

# ------------------------------------------------------------------ fresh runs: interrupt while finishing (64), SIGHUP (66)
temporaries() { ls "$1" 2>/dev/null | sed -n 's/^\(fresh-[0-9]*-[0-9]*\)\.config\.json$/\1/p'; }
pkg() { mkdir -p "$1/$2"; printf "Package { #name : '%s' }\n" "$2" >"$1/$2/package.st"; }
fixture() { # DIR NAME TEST-BODY [extension]: a baseline with one test package
  pkg "$1" "BaselineOf$2"; pkg "$1" "$2-Tests"
  printf "Class {\n\t#name : 'BaselineOf%s',\n\t#superclass : 'BaselineOf',\n\t#package : 'BaselineOf%s'\n}\n\n{ #category : 'baselines' }\nBaselineOf%s >> baseline: spec [\n\t<baseline>\n\tspec for: #common do: [ spec package: '%s-Tests' ]\n]\n" "$2" "$2" "$2" "$2" >"$1/BaselineOf$2/BaselineOf$2.class.st"
  printf "Class {\n\t#name : '%sTest',\n\t#superclass : 'TestCase',\n\t#package : '%s-Tests'\n}\n\n{ #category : 'x' }\n%sTest >> testIt [\n\t%s\n]\n" "$2" "$2" "$2" "$3" >"$1/$2-Tests/$2Test.class.st"
}
dfl() { exec $PY -c 'import os, signal, sys; signal.signal(signal.SIGINT, signal.SIG_DFL); os.execvp(sys.argv[1], sys.argv[1:])' "$@"; }
# FcFin: the test writes a marker; the image does not quit on image.stop (the stop takes its full 10 s)
fixture "$W/fcfin" FcFin "'$W/fin-marker' asFileReference writeStreamDo: [ :s | s nextPutAll: 'x' ]. self assert: true"
printf "Extension { #name : 'StLiveCommands' }\n\n{ #category : '*FcFin-Tests' }\nStLiveCommands >> cmdImageStop: args [\n\t^ self ok: (self m: { 'stopping' -> true })\n]\n" >"$W/fcfin/FcFin-Tests/StLiveCommands.extension.st"
fixture "$W/fchang" FcHang "(Delay forSeconds: 30) wait"

# fresh_signal TAG PROGRAM SIGNAL FIXTURE WAITFOR: a fresh run of FIXTURE, SIGNAL sent once WAITFOR succeeds
fresh_signal() {
  local tag=$1 prog=$2 sig=$3 fx=$4 waitfor=$5 dir=$W/fs-$1 i pid
  rm -rf "$dir" "$W/fin-marker"; mkdir -p "$dir"
  dfl "$prog" --state-dir "$dir" --log "$_tmp/$tag.log" test run --fresh --load "$fx" --repository "tonel://$W/$(echo "$fx" | tr A-Z a-z)" --timeout 60000 \
    >"$_tmp/$tag.out" 2>"$_tmp/$tag.err" </dev/null &
  pid=$!
  for i in $(seq 1 900); do eval "$waitfor" && break; sleep 0.1; done
  sleep 2
  kill -"$sig" "$pid"; wait "$pid"; echo $? >"$_tmp/$tag.rc"
  touch "$_tmp/$tag.log"
}
cmp_fresh() { # NAME TAG_R TAG_L
  local t
  for t in out err log; do
    sed "s#$W/fs-[a-z0-9]*#D#g" "$_tmp/$2.$t" | $PY "$TESTS/norm.py" >"$_tmp/$2.$t.n"
    sed "s#$W/fs-[a-z0-9]*#D#g" "$_tmp/$3.$t" | $PY "$TESTS/norm.py" >"$_tmp/$3.$t.n"
  done
  if cmp -s "$_tmp/$2.rc" "$_tmp/$3.rc" && cmp -s "$_tmp/$2.out.n" "$_tmp/$3.out.n" && cmp -s "$_tmp/$2.err.n" "$_tmp/$3.err.n" && cmp -s "$_tmp/$2.log.n" "$_tmp/$3.log.n"; then ok "$1"
  else no "$1" "$(echo "exit rust=$(cat "$_tmp/$2.rc") stl=$(cat "$_tmp/$3.rc")"; diff "$_tmp/$2.out.n" "$_tmp/$3.out.n" | head -6; diff "$_tmp/$2.err.n" "$_tmp/$3.err.n" | head -4; diff "$_tmp/$2.log.n" "$_tmp/$3.log.n" | head -4)"; fi
}
echo "== test run --fresh: SIGINT while the run is finishing (Rust's FINISHING lock)"
fresh_signal finr "$R" INT FcFin '[ -e "$W/fin-marker" ]'
fresh_signal finl "$L" INT FcFin '[ -e "$W/fin-marker" ]'
cmp_fresh "fresh: SIGINT while finishing: the run's answer, log line and exit code (as Rust)" finr finl
check "fresh: SIGINT while finishing: exit 0 (the run passed)" [ "$(cat "$_tmp/finl.rc")" = 0 ]
check "fresh: SIGINT while finishing: the instance is deleted" [ -z "$(temporaries "$W/fs-finr")$(temporaries "$W/fs-finl")" ]

echo "== test run --fresh: SIGHUP (Rust does not catch it: the instance stays, orphaned)"
for t in hupr hupl; do
  [ $t = hupr ] && prog=$R || prog=$L
  fresh_signal $t "$prog" HUP FcHang 'i_=$(temporaries "$dir"); [ -n "$i_" ] && "$R" --state-dir "$dir" -i "$i_" ping >/dev/null 2>&1'
  sleep 4
  inst=$(temporaries "$W/fs-$t"); vmpid=$(cat "$W/fs-$t/$inst.pid" 2>/dev/null)
  echo "$inst" >"$_tmp/$t.inst"
  if [ -n "$vmpid" ] && kill -0 "$vmpid" 2>/dev/null; then echo alive; else echo gone; fi >"$_tmp/$t.vm"
  "$R" --state-dir "$W/fs-$t" instances >"$_tmp/$t.inst.json" 2>&1
  [ -n "$inst" ] && "$R" --state-dir "$W/fs-$t" -i "$inst" stop --force >/dev/null 2>&1
done
cmp_fresh "fresh: SIGHUP: exit code, stdout, stderr and log as Rust's" hupr hupl
check "fresh: SIGHUP: the temporary image keeps running, as with Rust" [ "$(cat "$_tmp/hupr.vm")" = alive -a "$(cat "$_tmp/hupl.vm")" = alive ]
normi() { $PY "$TESTS/norm.py" <"$1" | sed -E 's/"(pid|port)":[0-9]+/"\1":N/g; s#fs-hup[rl]#fs-hup#g'; }
check "fresh: SIGHUP: instances shows it orphaned, as with Rust" cmp -s <(normi "$_tmp/hupr.inst.json") <(normi "$_tmp/hupl.inst.json")
check "fresh: SIGHUP: it is listed as orphaned" grep -q '"orphaned":true' "$_tmp/hupl.inst.json"
fi

[ -n "${FIXCMDS_KEEP:-}" ] && cp -R "$_tmp" "$FIXCMDS_KEEP"
summary
