#!/bin/bash
# Differential tests of the lifecycle commands: start, stop, instances/list, image clone, image export, attach, open-ui.
#
# Every command runs twice with the same arguments: the Rust CLI in the state directory $W/life-r, the control image
# in $W/life-l (same instance names, so outputs differ only by pids, ports, epochs and that one letter, which are
# normalised). Files the commands write (config.json, .gitignore, serve.st, logs, exported files) are compared too.
# Argument tokens: @S is the side (r or l), @P / @Q the side's values in $P_r / $P_l and $Q_r / $Q_l.
# LIFE_SLOW=0 skips the 60 s port-file timeout case (2 x 70 s).
. "$(dirname "$0")/lib.sh"

W=$_tmp/w
mkdir -p "$W/life-r" "$W/life-l" "$W/emptyhome" "$W/img"
W=$(cd "$W" && pwd -P)
cd "$W" || exit 1
ORIG_HOME=$STLIVE_HOME
ORIG_DIR=$STLIVE_DIR
_sleepers=()

life_cleanup() {
  for s in r l; do
    for f in "$W/life-$s"/*.pid; do
      [ -e "$f" ] || continue
      n=$(basename "$f" .pid)
      STLIVE_DIR="$W/life-$s" STLIVE_HOME="$ORIG_HOME" "$R" -i "$n" stop --force >/dev/null 2>&1
    done
  done
  for p in "${_sleepers[@]}"; do kill "$p" 2>/dev/null; done
}
trap 'life_cleanup; _cleanup' EXIT

export NORM_EXTRA='life-[rl]\b=>life-X
out-[rl]\b=>out-X
("pid"\s*:\s*)-?[0-9]+=>\1N
("port"\s*:\s*)[0-9]+=>\1N
\bpid: [0-9]+=>pid: N
\bport: [0-9]+=>port: N
\(pid [0-9]+=>(pid N
port [0-9]+$=>port N
127\.0\.0\.1:[0-9]+=>127.0.0.1:N'
NORM_CHARS='("output_chars"\s*:\s*)[0-9]+=>\1N'

_subst() { # SIDE WORD
  local s=$1 a=$2 v="P_$1" q="Q_$1"
  a=${a//@S/$s}
  [[ $a == *@P* ]] && a=${a//@P/${!v}}
  [[ $a == *@Q* ]] && a=${a//@Q/${!q}}
  printf '%s' "$a"
}

# _side SIDE PROGRAM ARGS...: one run in the side's state directory ($SETUP SIDE runs first when set)
_side() {
  local s=$1 prog=$2 a=() x; shift 2
  for x in "$@"; do a+=("$(_subst "$s" "$x")"); done
  [ -n "${SETUP:-}" ] && $SETUP "$s"
  local old=$STLIVE_DIR
  export STLIVE_DIR="$W/life-$s"
  _run "$s" "$prog" "${a[@]}"
  export STLIVE_DIR="$old"
}

# pair NAME ARGS...: same stdout, stderr and exit code on both sides
pair() {
  local name=$1; shift
  _side r "$R" "$@"; _side l "$L" "$@"
  [ -n "${LIFE_SHOW:-}" ] && { echo "---- $name"; head -c 600 "$_tmp/r.out.raw"; head -c 600 "$_tmp/r.err.raw"; echo "rc $(cat "$_tmp/r.rc")"; }
  if cmp -s "$_tmp/r.out" "$_tmp/l.out" && cmp -s "$_tmp/r.err" "$_tmp/l.err" && cmp -s "$_tmp/r.rc" "$_tmp/l.rc"; then ok "$name"
  else no "$name" "$(echo "exit rust=$(cat "$_tmp/r.rc") stl=$(cat "$_tmp/l.rc")"; diff "$_tmp/r.out" "$_tmp/l.out" | head -${DIFF_LINES:-12}; diff "$_tmp/r.err" "$_tmp/l.err" | head -8)"; fi
}

# pair_exit CODE NAME ARGS...: usage errors (clap prose against a JSON line): only the exit codes are compared
pair_exit() {
  local want=$1 name=$2; shift 2
  _side r "$R" "$@"; _side l "$L" "$@"
  if [ "$(cat "$_tmp/r.rc")" = "$want" ] && [ "$(cat "$_tmp/l.rc")" = "$want" ]; then ok "$name"
  else no "$name" "exit rust=$(cat "$_tmp/r.rc") stl=$(cat "$_tmp/l.rc"); stl: $(head -c 300 "$_tmp/l.out.raw")"; fi
}

# same_file NAME RELPATH [EXTRA_RULES]: the file in both state directories (or relative to $W with @S), normalised
same_file() {
  local name=$1 rel=$2 extra=${3:-} fr fl
  fr="$W/$(_subst r "$rel")"; fl="$W/$(_subst l "$rel")"
  [[ $rel == *@S* ]] || { fr="$W/life-r/$rel"; fl="$W/life-l/$rel"; }
  if [ ! -e "$fr" ] && [ ! -e "$fl" ]; then ok "$name (both absent)"; return; fi
  if [ ! -e "$fr" ] || [ ! -e "$fl" ]; then no "$name" "exists: rust=$([ -e "$fr" ] && echo y || echo n) stl=$([ -e "$fl" ] && echo y || echo n)"; return; fi
  NORM_EXTRA="$NORM_EXTRA
$extra" python3 -I "$TESTS/norm.py" <"$fr" >"$_tmp/fr"
  NORM_EXTRA="$NORM_EXTRA
$extra" python3 -I "$TESTS/norm.py" <"$fl" >"$_tmp/fl"
  if cmp -s "$_tmp/fr" "$_tmp/fl" && [ "$(stat -f %Sp "$fr")" = "$(stat -f %Sp "$fl")" ]; then ok "$name"
  else no "$name" "$(stat -f %Sp "$fr" "$fl" | tr '\n' ' '; diff "$_tmp/fr" "$_tmp/fl" | head -8)"; fi
}

# same_listing NAME [DIR]: the same file names (and modes) in both state directories (or $W/DIR with @S)
same_listing() {
  local name=$1 rel=${2:-life-@S}
  local lr ll
  lr=$(cd "$W/$(_subst r "$rel")" 2>/dev/null && ls -la | awk 'NR>1 && $NF!="." && $NF!=".." {print $1, $NF}')
  ll=$(cd "$W/$(_subst l "$rel")" 2>/dev/null && ls -la | awk 'NR>1 && $NF!="." && $NF!=".." {print $1, $NF}')
  if [ "$lr" = "$ll" ]; then ok "$name"; else no "$name" "$(diff <(echo "$lr") <(echo "$ll") | head -10)"; fi
}

port_of() { python3 -I -c "import json,sys; print(json.load(open(sys.argv[1]))['port'])" "$W/life-$1/$2.port.json"; }
cfg_set() { # SIDE NAME JSON: write NAME.config.json
  printf '%s' "$3" > "$W/life-$1/$2.config.json"; }
cfg_add() { # SIDE NAME KEY JSONVALUE: add a key to a config (testrun::mark)
  python3 -I -c "import json,sys; p=sys.argv[1]; d=json.load(open(p)); d[sys.argv[2]]=json.loads(sys.argv[3]); open(p,'w').write(json.dumps(d,separators=(',',':')))" "$W/life-$1/$2.config.json" "$3" "$4"; }
sleeper() { sleep 600 & disown $!; _sleepers+=($!); echo $!; }

# ---------------------------------------------------------------- usage errors (exit 2 on both sides)
pair_exit 2 'start --gui --gtk' start --gui --gtk
pair_exit 2 'start --pharo x' start --pharo x
pair_exit 2 'start --pharo too big' start --pharo 99999999999
pair_exit 2 'start --pharo -1' start --pharo -1
pair_exit 2 'start --vm empty' start --vm ''
pair_exit 2 'start --vm missing value' start --vm
pair_exit 2 'start extra positional' start foo
export STLIVE_VM=; pair_exit 2 'start STLIVE_VM empty' start; unset STLIVE_VM
export STLIVE_IMAGE=; pair_exit 2 'start STLIVE_IMAGE empty' start; unset STLIVE_IMAGE
pair_exit 2 'stop extra' stop now
pair_exit 2 'stop --bogus' stop --bogus
pair_exit 2 'instances extra' instances x
pair_exit 2 'list --bogus' list --bogus
pair_exit 2 'image clone without NAME' image clone
pair_exit 2 'image clone two names' image clone a b
pair_exit 2 'image export without OUT' image export --force
pair_exit 2 'attach without --port' attach
pair_exit 2 'attach --port too big' attach --port 70000
pair_exit 2 'attach --pid -5' attach --port 1 --pid -5
pair_exit 2 'attach --pid x' attach --port 1 --pid x
pair_exit 2 'open-ui without URL' open-ui
pair_exit 2 'open-ui two URLs' open-ui a b

# ---------------------------------------------------------------- not initialized (empty STLIVE_HOME)
export STLIVE_HOME=$W/emptyhome
pair 'not_initialized' start
pair 'not_initialized --pharo 13' start --pharo 13
pair 'not_initialized --pretty' start --pretty
pair 'not_initialized --text' --text start --pharo 14
pair 'not_initialized only --vm' start --vm /nonexistent/vm
pair 'not_initialized --log' --log "$W/ni-@S.log" -i x start
same_file 'not_initialized log line' 'ni-@S.log'
pair 'attach not_initialized' -i attx attach --port 1
same_listing 'attach not_initialized: state dir'
export STLIVE_HOME=$ORIG_HOME

# ---------------------------------------------------------------- errors before the VM runs
setup_mm() { cfg_set "$1" mm "{\"vm\":\"/nonexistent/vm\",\"image\":\"$W/life-$1/mm.image\",\"pharo\":13}"; : > "$W/life-$1/mm.image"; }
SETUP=setup_mm pair 'pharo_mismatch' -i mm start --pharo 14
pair 'pharo_mismatch --pretty' -i mm start --pharo 14 --pretty
pair 'pharo_mismatch --log' --log "$W/mm-@S.log" -i mm start --pharo 14
same_file 'pharo_mismatch log line' 'mm-@S.log'
pair 'same version: spawn_failed' -i mm start --pharo 13
same_file 'spawn_failed: config.json' mm.config.json
same_file 'spawn_failed: .gitignore' .gitignore
same_file 'spawn_failed: serve.st' mm.serve.st
same_file 'spawn_failed: log (truncated)' mm.log
pair 'explicit files: no mismatch' -i mm start --pharo 14 --vm /nonexistent/vm2 --image "$W/life-@S/mm.image"
same_file 'explicit files: config.json' mm.config.json
pair 'pharo_unknown' -i pu start --vm /nonexistent/vm --image "$W/img/x.image"
: > "$W/notexec"; chmod 644 "$W/notexec"
pair 'spawn_failed: not executable' -i ne start --vm "$W/notexec" --image "$W/img/x.image" --pharo 14
pair 'spawn_failed: directory' -i nd start --vm "$W/img" --image "$W/img/x.image" --pharo 14
pair 'spawn_failed: not in PATH' -i np start --vm no-such-vm-life --image "$W/img/x.image" --pharo 14
pair 'missing instance: stop' -i nosuch stop
pair 'missing instance: image clone' -i nosuch image clone n2
pair 'missing instance: export without --force' -i nosuch image export "$W/out-@S/x"
pair 'missing instance: export' -i nosuch image export "$W/out-@S/x" --force
same_listing 'export of a missing instance: out dir' 'out-@S'
pair 'missing config: clone' -i mm2 image clone x

# ---------------------------------------------------------------- a VM that ends at once (start_failed, its log)
cat > "$W/fakevm" <<'EOF'
#!/bin/sh
echo "fake vm: $*"
echo "umask $(umask)"
echo "portfile ${STLIVE_PORTFILE} src ${STLIVE_SRC:+set} hash ${#STLIVE_SOURCES_HASH} client ${STL_CLIENT_PID:-none} umaskvar ${STL_UMASK:-none}"
echo "mypid $$" > "$(dirname "$0")/fake-$(basename "$(dirname "$STLIVE_PORTFILE")").pid"
echo "cwd $(pwd)"
echo "to stderr" >&2
for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16; do echo "line $i"; done
exit 3
EOF
chmod 755 "$W/fakevm"
pair 'start_failed: the image ended' -i fk start --vm "$W/fakevm" --image "$W/img/x.image" --pharo 14
same_file 'start_failed: log' fk.log
check 'start_failed: the pid printed is the VM (stl)' [ "mypid $(last_out l | json "d['error']['message'].split('(pid ')[1].split(')')[0]")" = "$(cat "$W/fake-life-l.pid")" ]
same_file 'start_failed: config.json' fk.config.json
pair 'start_failed: --pharo 13 adds --no-quit' -i fk start --vm "$W/fakevm" --image "$W/img/x.image" --pharo 13
pair 'start_failed: --gui' -i fk start --gui --vm "$W/fakevm" --image "$W/img/x.image" --pharo 14
pair 'start_failed: --gtk' -i fk start --gtk --vm "$W/fakevm" --image "$W/img/x.image" --pharo 14
pair 'start_failed: --vm-arg with hyphen values' -i fk start --vm-arg --worker --vm-arg=-x --vm-arg plain --vm "$W/fakevm" --image "$W/img/x.image" --pharo 14
pair 'start_failed: --vm-arg takes --gui as its value' -i fk start --vm-arg --gui --gtk --vm "$W/fakevm" --image "$W/img/x.image" --pharo 14
export STLIVE_VM=$W/fakevm STLIVE_IMAGE=$W/img/x.image
pair 'start_failed: STLIVE_VM and STLIVE_IMAGE' -i fk start --pharo 14
pair 'start_failed: --text' --text -i fk start --pharo 14
unset STLIVE_VM STLIVE_IMAGE
pair 'start_failed: saved config is used' -i fk start
pair 'start_failed: relative state dir' --state-dir life-@S -i fkrel start --vm "$W/fakevm" --image img/x.image --pharo 14
same_file 'start_failed: relative state dir config.json' fkrel.config.json
printf '\377\376 not utf-8\n' > "$W/badlog"; cat > "$W/fakevm2" <<EOF
#!/bin/sh
cat "$W/badlog"
exit 0
EOF
chmod 755 "$W/fakevm2"
pair 'start_failed: log that is not UTF-8' -i fk2 start --vm "$W/fakevm2" --image "$W/img/x.image" --pharo 14

if [ "${LIFE_SLOW:-1}" = 1 ]; then
  printf '#!/bin/sh\necho slow vm\nexec sleep 75\n' > "$W/slowvm"; chmod 755 "$W/slowvm"
  pair 'start_failed: no port file within 60 s' -i slow start --vm "$W/slowvm" --image "$W/img/x.image" --pharo 14
  same_file 'start_failed (60 s): log' slow.log
  pair 'stop --force kills a VM without a port' -i slow stop --force
  same_listing 'state dirs after the slow VM'
fi

# ---------------------------------------------------------------- a real start
pair 'start' -i a start
same_file 'start: config.json' a.config.json
same_file 'start: .gitignore' .gitignore
same_file 'start: serve.st' a.serve.st
same_file 'start: log' a.log
same_listing 'start: state directory'
check 'start: pid file holds the printed pid (stl)' [ "$(cat "$W/life-l/a.pid")" = "$(last_out l | json "d['result']['pid']")" ]
check 'start: the stl VM runs in the caller directory' [ "$(lsof -a -p "$(cat "$W/life-l/a.pid")" -d cwd -Fn 2>/dev/null | sed -n 's/^n//p')" = "$W" ]
check 'state-dirs.txt remembers the stl state dir' grep -qx "$W/life-l" "$STLIVE_HOME/state-dirs.txt"
pair 'start: already running' -i a start
pair 'start: already running --pretty' -i a start --pretty
pair 'start: already running --text' --text -i a start
pair 'start: already running --log' --log "$W/ar-@S.log" -i a start
same_file 'start: already running log line' 'ar-@S.log' "$NORM_CHARS"
pair 'instances' instances
pair 'list --text' list --text
pair 'instances --pretty' instances --pretty
pair 'instances --log' --log "$W/in-@S.log" instances
same_file 'instances log line' 'in-@S.log' "$NORM_CHARS"
pair 'stop (nothing to lose)' -i a stop
same_listing 'stop: state directory'
pair 'stop: not running' -i a stop
pair 'start: real pharo_mismatch' -i a start --pharo 14
for s in r l; do sleeper > "$W/life-$s/dp.pid"; printf '{"port":1}' > "$W/life-$s/dp.port.json"; done
pair 'start: pid alive, port dead (ping fails)' -i dp start
for s in r l; do rm -f "$W/life-$s"/dp.*; done
pair 'start again from the saved config' --log "$W/st-@S.log" -i a start
same_file 'start log line' 'st-@S.log' "$NORM_CHARS"
same_file 'start again: config.json' a.config.json
same_file 'start again: log' a.log

# ---------------------------------------------------------------- stop: confirmation_required
for s in r l; do
  export STLIVE_DIR=$W/life-$s
  "$R" -i a eval '1/0' >/dev/null
  "$R" -i a eval 'Object new' >/dev/null
done
export STLIVE_DIR=$ORIG_DIR
pair 'stop: confirmation_required (session, refs)' -i a stop
pair 'stop: confirmation_required --pretty' -i a stop --pretty
pair 'stop: confirmation_required --text' --text -i a stop
pair 'stop: confirmation_required --log' --log "$W/cr-@S.log" -i a stop
same_file 'confirmation_required log line' 'cr-@S.log'
for s in r l; do
  export STLIVE_DIR=$W/life-$s
  "$R" -i a method compile Object 'lifecycleProbe ^ 42' >/dev/null
done
export STLIVE_DIR=$ORIG_DIR
pair 'stop: confirmation_required (with a change)' -i a stop
pair 'stop --force' -i a stop --force
same_listing 'stop --force: state directory'
for s in r l; do rm -f "$W/life-$s"/a.image "$W/life-$s"/a.changes; done
pair 'start: a deleted instance image is copied from the template again' --text -i a start
same_listing 'rebuilt image: state directory'
pair 'stop --force (rebuilt)' -i a stop --force

# ---------------------------------------------------------------- temporary instances
pair 'start a temporary one' -i tmp1 start
for s in r l; do cfg_add $s tmp1 temporary true; done
pair 'instances: temporary, running' instances
pair 'stop: a temporary instance loses its files' -i tmp1 stop --force
same_listing 'stop of a temporary instance: state directory'

setup_temporaries() {
  local s=$1 d="$W/life-$1"
  cfg_set "$s" fresh-999999-1 '{"temporary":true}'
  cfg_set "$s" "fresh-$$-2" '{"temporary":true}'; sleeper > "$d/fresh-$$-2.pid"; printf '{"port":1}' > "$d/fresh-$$-2.port.json"
  cfg_set "$s" fresh-999998-3 '{"temporary":true,"kept":true,"pharo":14}'; sleeper > "$d/fresh-999998-3.pid"; printf '{"port":2,"epoch":"x"}' > "$d/fresh-999998-3.port.json"
  cfg_set "$s" fresh-999997-4 '{"temporary":true}'; sleeper > "$d/fresh-999997-4.pid"; printf '{"port":1}' > "$d/fresh-999997-4.port.json"; : > "$d/fresh-999997-4.image"
  cfg_set "$s" fresh-x-5 '{"temporary":true,"kept":true}'
  cfg_set "$s" zz-weird '[1]'; printf ' abc \n' > "$d/zz-weird.pid"; printf 'not json' > "$d/zz-weird.port.json"
  cfg_set "$s" zz-plain '{"vm":"/x","image":"/y","pharo":"13"}'; printf ' 999999 \n' > "$d/zz-plain.pid"; printf '[3]' > "$d/zz-plain.port.json"
}
SETUP=setup_temporaries pair 'instances: temporary and orphaned' instances
pair 'instances --text: temporary and orphaned' --text instances
SETUP=setup_temporaries pair 'instances --prune-temporary' instances --prune-temporary
same_listing 'prune: state directory'
check 'prune: the orphaned running instance was killed (stl)' [ -z "$(ps -p "${_sleepers[$(( ${#_sleepers[@]} - 1 ))]}" -o pid= 2>/dev/null)" ]
pair 'instances after the prune' instances
for s in r l; do rm -f "$W/life-$s"/fresh-* "$W/life-$s"/zz-*; done

# ---------------------------------------------------------------- image clone
pair 'start c --pretty' --pretty -i c start
pair 'image clone' -i c image clone c2
same_file 'clone: config.json' c2.config.json
same_listing 'clone: state directory'
pair 'image clone: exists' -i c image clone c2
pair 'image clone --start' -i c image clone c3 --start
same_file 'clone --start: config.json' c3.config.json
same_file 'clone --start: log' c3.log
pair 'image clone of a stopped instance' -i c2 image clone c4
pair 'image clone --pretty --log' --pretty --log "$W/cl-@S.log" -i c image clone c5
same_file 'clone log line' 'cl-@S.log'
for s in r l; do rm -f "$W/life-$s"/c5.*; mkdir "$W/life-$s/c6.changes"; done
pair 'image clone: copy_failed (changes target is a directory)' -i c image clone c6
same_listing 'clone failures: state directory'

# ---------------------------------------------------------------- image export
pair 'image export without --force' -i c image export "$W/out-@S/x"
pair 'image export' -i c image export "$W/out-@S/x" --force
same_listing 'export: files written' 'out-@S'
same_listing 'export: state directory'
pair 'image export: relative OUT, other extension, --keep-server' -i c3 image export out-@S/sub/y.img --keep-server --force
same_listing 'export: relative OUT files' 'out-@S/sub'
pair 'image export: instance gone' -i c image export "$W/out-@S/q" --force
pair 'instances after the exports' instances

# ---------------------------------------------------------------- attach
pair 'start att' -i att start
P_r=$(port_of r att); P_l=$(port_of l att)
pair 'attach' -i attb attach --port @P
same_listing 'attach: state directory'
sleeper > "$W/q-r"; sleeper > "$W/q-l"; Q_r=$(cat "$W/q-r"); Q_l=$(cat "$W/q-l")
pair 'attach --pid --pharo --pretty' --pretty -i attc attach --port @P --pid @Q --pharo 13
same_file 'attach: pid file' attc.pid '^[0-9]+$=>N'
pair 'attach: unreachable port' -i attx attach --port 1 --pharo 13
same_listing 'attach: attach-old.port.json is left behind'
pair 'attach: unreachable port, version asked' --log "$W/at-@S.log" -i atty attach --port 1
same_file 'attach failure log line' 'at-@S.log'

# ---------------------------------------------------------------- open-ui
pair 'open-ui: unknown browser' open-ui http://localhost:1/x --browser NoSuchBrowserLifecycle
pair 'open-ui: --log' --log "$W/ou-@S.log" open-ui 'http://localhost:1/a  b' --browser NoSuchBrowserLifecycle
same_file 'open-ui log line' 'ou-@S.log'
mkdir -p "$W/Fake.app/Contents/MacOS"
printf '#!/bin/sh\nprintf "%%s\\n" "$@" >> "%s/fake-$1.args"\n' "$W" > "$W/Fake.app/Contents/MacOS/Fake"
sed -i '' 's/fake-$1/fake-${1##*life-}/' "$W/Fake.app/Contents/MacOS/Fake"
chmod 755 "$W/Fake.app/Contents/MacOS/Fake"
cat > "$W/Fake.app/Contents/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict><key>CFBundleExecutable</key><string>Fake</string><key>CFBundleIdentifier</key><string>invalid.stlive.lifecycle.fakebrowser</string><key>CFBundlePackageType</key><string>APPL</string><key>LSBackgroundOnly</key><true/></dict></plist>
EOF
pair 'open-ui: a (fake) browser app' open-ui http://localhost:1/life-@S --browser "$W/Fake.app"
for i in 1 2 3 4 5 6 7 8 9 10; do [ -e "$W/fake-r.args" ] && [ -e "$W/fake-l.args" ] && break; sleep 0.5; done
same_file 'open-ui: the arguments the browser got' 'fake-@S.args'

summary
