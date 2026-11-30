#!/bin/bash
# Differential tests for per-request state (theme reqstate): the caller's umask of concurrent requests, a relative
# stlive home (STLIVE_HOME / STLIVE_DIR) resolved against the caller's cwd, $HOME with a trailing slash or empty,
# and empty values of the clap env= options (STLIVE_INSTANCE, STLIVE_DIR, STLIVE_LOG, STLIVE_TAG).
#   tests/diff/request-state.sh
# Work images: fr1 (in $STLIVE_DIR) and fr-start-* (in temporary state dirs); init runs with a fake VM in temp homes.
. "$(dirname "$0")/lib.sh"
T=$(mktemp -d "${TMPDIR:-/tmp}/fix-reqstate.XXXXXX")
T=$(cd "$T" && pwd -P)
fr_started=()
cleanup_fr() {
  for s in "${fr_started[@]}"; do "$R" --state-dir "${s%%|*}" -i "${s##*|}" stop --force >/dev/null 2>&1; done
  rm -rf "$T"
}
trap 'cleanup_fr; _cleanup' EXIT
export NORM_EXTRA='run-[0-9]+-[0-9]+=>run-P-M'
mkdir -p "$T/sd"

# with_env 'VAR=value'... -- CMD...: run CMD with these variables set (or unset with -u VAR)
# both_env NAME ENV... -- ARGS...: `both` under a changed environment
both_env() {
  local name=$1; shift
  local e=()
  while [ "$1" != "--" ]; do e+=("$1"); shift; done; shift
  _run r env "${e[@]}" "$R" "$@"; _run l env "${e[@]}" "$L" "$@"
  if cmp -s "$_tmp/r.out" "$_tmp/l.out" && cmp -s "$_tmp/r.err" "$_tmp/l.err" && cmp -s "$_tmp/r.rc" "$_tmp/l.rc"; then ok "$name"
  else no "$name" "$(echo "exit rust=$(cat "$_tmp/r.rc") stl=$(cat "$_tmp/l.rc")"; diff "$_tmp/r.out" "$_tmp/l.out" | head -8; diff "$_tmp/r.err" "$_tmp/l.err" | head -6)"; fi
}
# exit_env NAME CODE ENV... -- ARGS...: both exit with CODE (usage errors: the text differs by design)
exit_env() {
  local name=$1 want=$2; shift 2
  local e=()
  while [ "$1" != "--" ]; do e+=("$1"); shift; done; shift
  _run r env "${e[@]}" "$R" "$@"; _run l env "${e[@]}" "$L" "$@"
  if [ "$(cat "$_tmp/r.rc")" = "$want" ] && [ "$(cat "$_tmp/l.rc")" = "$want" ]; then ok "$name"
  else no "$name" "exit rust=$(cat "$_tmp/r.rc") stl=$(cat "$_tmp/l.rc"); stl: $(head -c 300 "$_tmp/l.out.raw")"; fi
}

# ------------------------------------------------------------------ empty env values (clap env=)
echo "== empty environment values"
SD=$T/sd
both_env "STLIVE_INSTANCE= is instance ''" STLIVE_INSTANCE= -- --state-dir "$SD" ping
both_env "STLIVE_INSTANCE=' ' is instance ' '" "STLIVE_INSTANCE= " -- --state-dir "$SD" ping
both_env "STLIVE_INSTANCE= with -i x" STLIVE_INSTANCE= -- -i x --state-dir "$SD" ping
both_env "STLIVE_INSTANCE= image clone" STLIVE_INSTANCE= -- --state-dir "$SD" image clone x
both_env "-i ''" -- -i '' --state-dir "$SD" ping
both_env "-i=" -- -i= --state-dir "$SD" ping
both_env "--instance=" -- --instance= --state-dir "$SD" ping
exit_env "STLIVE_DIR= ping" 2 STLIVE_DIR= -- ping
exit_env "STLIVE_DIR= instances" 2 STLIVE_DIR= -- instances
exit_env "STLIVE_DIR= with --state-dir" 2 STLIVE_DIR= -- --state-dir "$SD" ping
exit_env "STLIVE_LOG= ping" 2 STLIVE_LOG= -- --state-dir "$SD" ping
exit_env "STLIVE_LOG= with --log" 2 STLIVE_LOG= -- --log "$T/x.jsonl" --state-dir "$SD" ping
exit_env "STLIVE_DIR= --version still answers" 0 STLIVE_DIR= -- --version
exit_env "STLIVE_LOG= --help still answers" 0 STLIVE_LOG= -- --help
exit_env "STLIVE_DIR= help still answers" 0 STLIVE_DIR= -- help
exit_env "--log= ping" 2 -- --log= --state-dir "$SD" ping
exit_env "--log '' ping" 2 -- --log '' --state-dir "$SD" ping
exit_env "--state-dir= ping" 2 -- --state-dir= ping
exit_env "--state-dir '' ping" 2 -- --state-dir '' ping
exit_env "--state-dir '' after the command" 2 -- --state-dir "$SD" ping --state-dir ''
exit_env "--log= --version is a usage error" 2 -- --log= --version
exit_env "STLIVE_PRINT_LIMIT= eval" 2 STLIVE_PRINT_LIMIT= -- --state-dir "$SD" eval 1
check "no log written for a usage error" test ! -e "$T/x.jsonl"
both_env "STLIVE_HOME= is unset" STLIVE_HOME= -- --state-dir "$SD" ping
# the call log: STLIVE_TAG= and --tag= give "tag":""
log_same() {  # log_same NAME ENV... -- ARGS... (with --log @LOG@)
  local name=$1; shift
  local e=() a=()
  while [ "$1" != "--" ]; do e+=("$1"); shift; done; shift
  rm -f "$T/lr.jsonl" "$T/ll.jsonl"
  for x in "$@"; do a+=("${x//@LOG@/$T/lr.jsonl}"); done; env "${e[@]}" "$R" "${a[@]}" >/dev/null 2>&1
  a=(); for x in "$@"; do a+=("${x//@LOG@/$T/ll.jsonl}"); done; env "${e[@]}" "$L" "${a[@]}" >/dev/null 2>&1
  local d
  d=$(python3 -I - "$T/lr.jsonl" "$T/ll.jsonl" <<'PY'
import json, sys
def rows(p):
    out = []
    for l in open(p):
        d = json.loads(l); d.pop("ts"); d.pop("duration_ms"); out.append(d)
    return out
a, b = rows(sys.argv[1]), rows(sys.argv[2])
if a != b: print("rust:", a); print("stl: ", b); sys.exit(1)
PY
)
  if [ $? = 0 ]; then ok "$name"; else no "$name" "$d"; fi
}
log_same "STLIVE_TAG= logs tag \"\"" STLIVE_TAG= -- --state-dir "$SD" --log @LOG@ ping
log_same "--tag= logs tag \"\"" -- --state-dir "$SD" --log @LOG@ --tag= ping
log_same "STLIVE_INSTANCE= logs instance \"\"" STLIVE_INSTANCE= -- --state-dir "$SD" --log @LOG@ ping

# ------------------------------------------------------------------ umask per request
echo "== umask of concurrent requests"
start_rust_instance fr1
# mode_of_log BIN: a slow eval logged under umask 077 while another request runs under umask 000
mode_of_log() {
  local f=$T/umask-$2.jsonl
  rm -f "$f"
  (umask 077; "$1" -i fr1 --log "$f" eval '(Delay forSeconds: 2) wait. 1' >/dev/null 2>&1) &
  local bg=$!
  sleep 0.7
  for _ in 1 2 3 4 5; do (umask 000; "$1" -i fr-none ping >/dev/null 2>&1); done
  wait $bg
  stat -f %Lp "$f" 2>/dev/null || stat -c %a "$f"
}
mr=$(mode_of_log "$R" r); ml=$(mode_of_log "$L" l)
check "call log of a waiting request keeps its own umask (rust $mr, stl $ml)" test "$mr" = 600 -a "$ml" = "$mr"

# start under umask 077 while requests with umask 000 keep arriving: every file start writes gets 0600
start_modes() {  # start_modes BIN TAG -> the modes of the instance's files
  local sd=$T/st-$2 name=fr-start-$2 loop
  mkdir -p "$sd"; fr_started+=("$sd|$name")
  ( while [ ! -e "$T/stop-loop-$2" ]; do (umask 000; "$1" --state-dir "$sd" -i fr-none stop >/dev/null 2>&1); done ) &
  loop=$!
  (umask 077; "$1" --state-dir "$sd" -i "$name" start >/dev/null 2>&1)
  touch "$T/stop-loop-$2"; wait $loop
  for x in config.json log pid serve.st port.json; do printf '%s=%s ' "$x" "$(stat -f %Lp "$sd/$name.$x" 2>/dev/null)"; done
  "$R" --state-dir "$sd" -i "$name" stop --force >/dev/null 2>&1
}
sr=$(start_modes "$R" r); sl=$(start_modes "$L" l)
check "start keeps its own umask under concurrent requests (rust: $sr; stl: $sl)" test "$sr" = "$sl"

# ------------------------------------------------------------------ init with a fake VM (home strings and trees)
mkdir -p "$T/fake" "$T/img"
cat >"$T/fake/vm" <<'EOF'
#!/bin/sh
case "$3" in printVersion) echo "${FAKE_VERSION:-14.0}"; exit 0;; esac
case "$4" in
  *neojson.st) echo "MetacelloNotification: fake"; exit 0;;
  *prepare.st) printf 'Kernel\nStLive\n' >"$STLIVE_PACKAGES_FILE"; exit 0;;
esac
exit 0
EOF
chmod +x "$T/fake/vm"
printf 'image bytes' >"$T/img/Pharo.image"; printf 'changes' >"$T/img/Pharo.changes"
FV=$T/fake/vm; IMG=$T/img/Pharo.image

n=0
# pair NAME ENV... -- ARGS...: Rust runs in a fresh $T/c<n>r, stl in $T/c<n>l (the cwd; @D@ in ENV and ARGS is that
# directory; SEED is a function run on each first); outputs compared with the directory written as D, then the trees.
pair() {
  local name=$1; shift
  n=$((n+1))
  local dr=$T/c${n}r dl=$T/c${n}l e=() er=() el=() ar=() al=() x
  mkdir -p "$dr" "$dl"
  [ -n "${SEED:-}" ] && { $SEED "$dr"; $SEED "$dl"; }
  while [ "$1" != "--" ]; do e+=("$1"); shift; done; shift
  for x in "${e[@]}"; do er+=("${x//@D@/$dr}"); el+=("${x//@D@/$dl}"); done
  for x in "$@"; do ar+=("${x//@D@/$dr}"); al+=("${x//@D@/$dl}"); done
  (cd "$dr" && _run r env "${er[@]}" "$R" "${ar[@]}")
  (cd "$dl" && _run l env "${el[@]}" "$L" "${al[@]}")
  for t in out err; do sed "s#$dr#D#g" "$_tmp/r.$t" >"$_tmp/r.$t.n"; sed "s#$dl#D#g" "$_tmp/l.$t" >"$_tmp/l.$t.n"; done
  if cmp -s "$_tmp/r.out.n" "$_tmp/l.out.n" && cmp -s "$_tmp/r.err.n" "$_tmp/l.err.n" && cmp -s "$_tmp/r.rc" "$_tmp/l.rc"; then ok "$name"
  else no "$name" "$(echo "exit rust=$(cat "$_tmp/r.rc") stl=$(cat "$_tmp/l.rc")"; diff "$_tmp/r.out.n" "$_tmp/l.out.n" | head -8; diff "$_tmp/r.err.n" "$_tmp/l.err.n" | head -8)"; fi
  [ -z "${NO_TREE:-}" ] && same_tree "$name: files" "$dr" "$dl"
  return 0
}
same_tree() {
  local out
  out=$(python3 -I - "$2" "$3" <<'PY'
import os, sys, stat
a, b = sys.argv[1], sys.argv[2]
def tree(root):
    t = {}
    for d, dirs, files in os.walk(root):
        for n in dirs + files:
            p = os.path.join(d, n); rel = os.path.relpath(p, root)
            if "/run-" in "/" + rel or rel.endswith("PharoDebug.log") or "pharo-local" in rel or "Library/" in rel: continue
            st = os.lstat(p)
            if stat.S_ISLNK(st.st_mode): t[rel] = ("link", os.readlink(p).replace(root, "D"))
            elif stat.S_ISDIR(st.st_mode): t[rel] = ("dir", oct(st.st_mode & 0o777))
            else: t[rel] = ("file", oct(st.st_mode & 0o777), open(p, "rb").read().replace(root.encode(), b"D"))
    return t
ta, tb = tree(a), tree(b)
bad = False
for k in sorted(set(ta) | set(tb)):
    if ta.get(k) != tb.get(k):
        bad = True; print(k, "rust:", str(ta.get(k))[:140], "stl:", str(tb.get(k))[:140])
sys.exit(1 if bad else 0)
PY
)
  if [ $? = 0 ]; then ok "$1"; else no "$1" "$(echo "$out" | head -10)"; fi
}

echo "== HOME with a trailing slash / empty"
pair "init with HOME ending in /" -u STLIVE_HOME -u STLIVE_DIR HOME=@D@/h/ -- init --vm "$FV" --image "$IMG"
pair "init with HOME=/ -like double slash kept (HOME ending in //)" -u STLIVE_HOME -u STLIVE_DIR HOME=@D@/h// -- init --vm "$FV" --image "$IMG"
pair "init with HOME empty (relative .stlive)" -u STLIVE_HOME -u STLIVE_DIR HOME= -- init --vm "$FV" --image "$IMG"

echo "== relative home"
seed13() { mkdir -p "$1/.stlive"; printf '{"vm":"%s","image":"%s","pharo":13}' "$FV" "$IMG" >"$1/.stlive/config.json"; }
SEED=seed13 pair "init --pharo 14 beside a Pharo 13 default in a relative STLIVE_DIR" -u STLIVE_HOME STLIVE_DIR=.stlive -- init --pharo 14 --vm "$FV" --image "$IMG"
SEED=seed13 pair "init --pharo 14 beside a Pharo 13 default in a relative STLIVE_HOME" STLIVE_HOME=.stlive -- init --pharo 14 --vm "$FV" --image "$IMG"

seedpk() { mkdir -p "$1/sd2"; echo Kernel >"$1/sd2/system-packages.txt"; }
SEED=seedpk pair "attach with a relative STLIVE_DIR as home" -u STLIVE_HOME STLIVE_DIR=sd2 -- attach --port 1 --pharo 14

# run with a relative home: a copy of the real templates' configs (absolute vm/image paths)
seedhome() {
  local h=$1/${2:-h}
  mkdir -p "$h" "$1/state"
  for f in config.json config-13.json config-14.json; do [ -f "$HOME/.stlive/$f" ] && cp "$HOME/.stlive/$f" "$h/"; done
  return 0
}
seedh() { seedhome "$1" h; }
seeds() { seedhome "$1" s; }
seeddot() { seedhome "$1" .stlive; }
SRC="(Smalltalk at: #OSPlatform) current environment at: 'STLIVE_SRC'"
SEED=seedh NO_TREE=1 pair "run with a relative STLIVE_HOME" STLIVE_HOME=h STLIVE_DIR=@D@/state -- run --eval '3 + 4'
SEED=seedh pair "run: STLIVE_SRC of a relative STLIVE_HOME" STLIVE_HOME=h STLIVE_DIR=@D@/state -- run --eval "$SRC"
SEED=seeds pair "run with a relative STLIVE_DIR as home" -u STLIVE_HOME STLIVE_DIR=s -- run --eval "$SRC"
SEED=seedh pair "run with a home of ./ and ../" STLIVE_HOME=./h/../h STLIVE_DIR=@D@/state -- run --eval "$SRC"
seedhh() { seedhome "$1" hh/.stlive; }
SEED=seedhh pair "run: STLIVE_SRC with HOME ending in /" -u STLIVE_HOME -u STLIVE_DIR HOME=@D@/hh/ -- --state-dir @D@/state run --eval "$SRC"
# HOME empty: Pharo itself cannot run without a home, so attach (which only writes the sources) shows the home
seeddotpk() { mkdir -p "$1/.stlive" "$1/state"; echo Kernel >"$1/.stlive/system-packages.txt"; }
SEED=seeddotpk pair "attach with HOME empty (relative .stlive)" -u STLIVE_HOME -u STLIVE_DIR HOME= -- --state-dir @D@/state attach --port 1 --pharo 14
SEED=seedh pair "run with a relative STLIVE_HOME that has no template" STLIVE_HOME=nothing STLIVE_DIR=@D@/state -- run --eval '3 + 4'

# start with a relative STLIVE_HOME: the sources path as given, state-dirs.txt in that home
start_rel() {  # start_rel BIN TAG -> "sources=<as printed, dir as D> remembered=<0|1>"
  local d=$T/start-$2 name=fr-start-rel-$2 out
  rm -rf "$d"; mkdir -p "$d/st"; seedhome "$d" h
  fr_started+=("$d/st|$name")
  out=$(cd "$d" && STLIVE_HOME=h "$1" --state-dir "$d/st" -i "$name" start 2>/dev/null)
  "$R" --state-dir "$d/st" -i "$name" stop --force >/dev/null 2>&1
  printf 'sources=%s remembered=%s src-dir=%s' "$(echo "$out" | json 'd["result"].get("sources")' | sed "s#$d#D#g")" \
    "$(grep -cx "$d/st" "$d/h/state-dirs.txt" 2>/dev/null || echo 0)" "$(ls -d "$d"/h/src-* 2>/dev/null | wc -l | tr -d ' ')"
}
s1=$(start_rel "$R" r); s2=$(start_rel "$L" l)
check "start with a relative STLIVE_HOME (rust: $s1; stl: $s2)" test "$s1" = "$s2"

summary
