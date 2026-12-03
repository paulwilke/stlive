#!/bin/bash
# Differential tests of `run` and `init` (group runinit): Rust CLI against the control image.
#   tests/diff/run-init.sh            everything, including a real init with the Pharo 14 VM (NeoJSON needs network; minutes)
#   RUNINIT_QUICK=1 tests/diff/run-init.sh   without the real init
# init always runs in temporary homes (STLIVE_HOME), never in ~/.stlive. `run` uses the templates of $STLIVE_HOME.
. "$(dirname "$0")/lib.sh"
T=$(mktemp -d "${TMPDIR:-/tmp}/runinit.XXXXXX")
started_homes=()
cleanup_runinit() {
  for h in "${started_homes[@]}"; do STLIVE_DIR=${h%%|*} "$R" -i "${h##*|}" stop --force >/dev/null 2>&1; done
  rm -rf "$T"
}
trap 'cleanup_runinit; _cleanup' EXIT
export NORM_EXTRA='run-[0-9]+-[0-9]+=>run-P-M'
# run's work directories go below a state directory of this script's own (never another group's)
export STLIVE_DIR=$T/state
mkdir -p "$STLIVE_DIR"

# ------------------------------------------------------------------ run
echo "== run"
both run --eval '3 + 4'
both run --eval "'héllo ✓ ünïcode'"
both run --eval "'no newline'"
both run --eval "String lf join: #('a' 'b' '')"
both run --eval 'nil'
both run --eval "StLiveRun stdout: 'out line'; stdout: String lf; stdout: 'out tail'; stderr: 'err ✓ line'; stderr: String lf; stderr: 'err tail'. nil"
both run --eval "StLiveRun stdout: 'before exit'. StLiveRun exit: 3"
both run --eval "StLiveRun exit: 0"
both run --eval "StLiveRun exit: 255"
both run --eval '1/0'
both run --eval "Object new foo"
both run --eval "#(1 2 3) collect: [ :x | x * x ]"
both run --eval "Error signal: 'boom ✗'"
both run --eval "StLiveRun arguments printString" -- a 'b c' --x -i
both run --eval "StLiveRun arguments size printString" --
both run --eval "StLiveRun arguments printString" -- 'ünï'
both -i other run --eval "'with -i'"
both run --pretty --eval "'pretty is ignored'"
both --text run --eval "'text is ignored'"

# a file, a prepare file, a Tonel package to load
mkdir -p "$T/prog/src/RuniDemo" "$T/prog/src/RuniOther"
cat >"$T/prog/src/RuniDemo/package.st" <<'EOF'
Package { #name : 'RuniDemo' }
EOF
cat >"$T/prog/src/RuniDemo/RuniDemo.class.st" <<'EOF'
Class {
	#name : 'RuniDemo',
	#superclass : 'Object',
	#package : 'RuniDemo'
}

{ #category : 'running' }
RuniDemo class >> greet: aName [
	^ 'Hello, ' , aName , '!'
]
EOF
cat >"$T/prog/src/RuniOther/package.st" <<'EOF'
Package { #name : 'RuniOther' }
EOF
cat >"$T/prog/src/RuniOther/RuniOther.class.st" <<'EOF'
Class {
	#name : 'RuniOther',
	#superclass : 'Object',
	#package : 'RuniOther'
}
EOF
cat >"$T/prog/main.st" <<'EOF'
StLiveRun stdout: (RuniDemo greet: (StLiveRun arguments ifEmpty: [ 'world' ] ifNotEmpty: [ :a | a first ])); stdout: String lf.
(Smalltalk globals includesKey: #RuniOther) printString
EOF
cat >"$T/prog/prepare.st" <<'EOF'
Smalltalk globals at: #RuniPrepared put: 'prepared ✓'.
EOF
cat >"$T/prog/fail.st" <<'EOF'
StLiveRun stderr: 'about to fail'; stderr: String lf.
nil foo: 1 bar: 2
EOF
printf '%s' "StLiveRun finish. ((OSEnvironment current at: 'STLIVE_RUN_DIR') asFileReference / 'out.txt') ensureDelete; binaryWriteStreamDo: [ :s | s nextPutAll: #[255 254 10 65 0 66] ]. ((OSEnvironment current at: 'STLIVE_RUN_DIR') asFileReference / 'err.txt') ensureDelete; binaryWriteStreamDo: [ :s | s nextPutAll: #[200 10 10 67] ]. Smalltalk exit: 0" >"$T/prog/raw.st"
both run --load "$T/prog/src" --file "$T/prog/main.st"
both run --load "$T/prog/src" --file "$T/prog/main.st" -- Paul
both run --load "$T/prog/src" --package RuniDemo --file "$T/prog/main.st"
both run --load "$T/prog/src" --package RuniDemo --package RuniOther --file "$T/prog/main.st"
both run --load "$T/prog/src" --package NoSuchPackage --eval '3'
both run --load "$T/prog/nosuchdir" --eval '3'
both run --prepare "$T/prog/prepare.st" --eval "Smalltalk globals at: #RuniPrepared"
both run --prepare "$T/prog/nosuch.st" --eval "3"
both run --file "$T/prog/fail.st"
both run --file "$T/prog/nosuch.st"
both run --file "$T/prog/raw.st"
both run --eval "'eval and file: file wins'" --file "$T/prog/main.st" --load "$T/prog/src"
(cd "$T/prog" && both run --load src --file main.st --prepare prepare.st)

# timeout, keep, the image ending without a result
NAME="run --timeout 3 (endless loop)" both run --timeout 3 --eval '[ true ] whileTrue'
NAME="run --timeout 3 --keep" both run --timeout 3 --keep --eval '[ true ] whileTrue'
both run --keep --eval "'kept'"
NAME="run: image ends without a result" both run --eval 'Smalltalk exit: 5'
NAME="run: image ends without a result, keep" both run --keep --eval 'Smalltalk exit: 0'
both run --timeout 0 --eval '3'
check "exactly the kept run directories are left (4 per CLI)" test "$(ls -d "$STLIVE_DIR"/run-* 2>/dev/null | wc -l)" -eq 8
for d in "$STLIVE_DIR"/run-*; do rm -rf "$d"; done

# a relative state directory: the messages show it as given
mkdir -p "$T/rel"
(cd "$T/rel" && NAME="run --state-dir relative --keep" both --state-dir st run --keep --eval "'rel'")
check "relative state dir has its .gitignore" test -f "$T/rel/st/.gitignore"
check "relative state dir got the run directories" test "$(ls -d "$T/rel/st"/run-* | wc -l)" -eq 2
(cd "$T/rel" && NAME="run: nearest .stlive above the cwd" both run --eval "'found'")
mkdir -p "$T/rel2/.stlive/x/y"
(cd "$T/rel2/.stlive/x/y" && unset STLIVE_DIR && NAME="run: .stlive found above cwd" both run --keep --eval "'up'")
check "run dir created in the .stlive above" test "$(ls -d "$T/rel2/.stlive"/run-* | wc -l)" -eq 2

# the call log
rm -f "$T/run.log"
both --log "$T/run.log" run --eval "'logged'"
both --log "$T/run.log" --tag t1 run --eval 'StLiveRun exit: 4'
both --log "$T/run.log" run --timeout 1 --eval '[ true ] whileTrue'
both --log "$T/run.log" run --file "$T/prog/fail.st"
both --log "$T/run.log" run
both --log "$T/run.log" run --eval "'a very long expression that is longer than sixty characters,   with    spaces'"
same_log_pairs() {
  python3 -I - "$1" <<'PY'
import json, sys, re
lines = [json.loads(l) for l in open(sys.argv[1])]
ok = len(lines) % 2 == 0
for a, b in zip(lines[0::2], lines[1::2]):
    for d in (a, b):
        d["ts"] = "TS"; d["duration_ms"] = 0
    if a != b:
        ok = False
        print("  rust:", a); print("  stl: ", b)
sys.exit(0 if ok else 1)
PY
}
check "run --log lines agree (pairwise)" same_log_pairs "$T/run.log"

# errors
both run
both --pretty run
both --text run
both run --pharo 12 --eval 3
both run --pharo 99 --eval 3
both_exit 2 run --eval 3 extra
both_exit 2 run --timeout abc --eval 3
both_exit 2 run --pharo x --eval 3
both_exit 2 run --bogus --eval 3
both_exit 2 run --eval
mkdir -p "$T/emptyhome"
STLIVE_HOME="$T/emptyhome" both run --eval 3
STLIVE_HOME="$T/emptyhome" both run --pharo 13 --eval 3
mkdir -p "$T/badhome"
printf '{"vm":"%s","image":"%s","pharo":14}' "$T/badhome/no-vm" "$T/badhome/no.image" >"$T/badhome/config.json"
STLIVE_HOME="$T/badhome" both run --eval 3
: >"$T/badhome/some.image"
printf '{"vm":"%s","image":"%s","pharo":14}' "$T/badhome/no-vm" "$T/badhome/some.image" >"$T/badhome/config.json"
STLIVE_HOME="$T/badhome" both run --eval 3
printf '{"vm":"%s","image":"%s","pharo":14}' "/bin/false" "$T/badhome/some.image" >"$T/badhome/config.json"
NAME="run: a VM that fails at once" STLIVE_HOME="$T/badhome" both run --eval 3
for d in "$STLIVE_DIR"/run-*; do rm -rf "$d"; done

# ------------------------------------------------------------------ init (fake VM: fast and offline)
echo "== init (fake VM)"
mkdir -p "$T/fake/bin" "$T/img" "$T/imgsrc"
cat >"$T/fake/vm" <<'EOF'
#!/bin/sh
# A stand-in for the Pharo VM: --headless IMAGE printVersion | st SCRIPT ...
case "$3" in printVersion) echo "${FAKE_VERSION:-14.0}"; echo "fake vm stderr" >&2; exit 0;; esac
case "$4" in
  *neojson.st) echo "MetacelloNotification: fake"; [ -n "$FAKE_NEO_FAIL" ] && echo "stlive: NeoJSON not loaded: no network ✗"; echo "neo stderr" >&2; exit 0;;
  *prepare.st)
    echo "MetacelloNotification: Loaded -> StLive"; [ -n "$FAKE_PREP_OUT" ] && printf '%s\n' "$FAKE_PREP_OUT"
    echo "Error: only on stderr" >&2
    printf 'Kernel\nStLive\n' >"$STLIVE_PACKAGES_FILE"
    echo "src=$STLIVE_SRC hash=$STLIVE_SOURCES_HASH" >>"$(dirname "$STLIVE_PACKAGES_FILE")/fake-prepare-env.txt"
    exit "${FAKE_PREP_EXIT:-0}";;
esac
exit 0
EOF
chmod +x "$T/fake/vm"
printf 'image bytes' >"$T/img/Pharo.image"; printf 'changes' >"$T/img/Pharo.changes"
printf 'image bytes 2' >"$T/imgsrc/Pharo.image"; printf 's' >"$T/imgsrc/Pharo14.0-64bit-fake.sources"
# fake curl: writes a get.pharo.org script that "downloads" an image and a VM (the fake one)
cat >"$T/fake/bin/curl" <<EOF
#!/bin/sh
[ -n "\$FAKE_CURL_FAIL" ] && { echo "curl: (22) The requested URL returned error: 404" >&2; exit 22; }
out=""; while [ \$# -gt 0 ]; do case "\$1" in -o) out=\$2; shift;; http*) url=\$1;; esac; shift; done
cat >"\$out" <<SCRIPT
echo "get-pharo for \$url"
echo "downloading (stderr)" >&2
printf 'downloaded image' > Pharo.image
printf 'downloaded changes' > Pharo.changes
mkdir -p pharo-vm && cp "$T/fake/vm" pharo-vm/pharo
[ -n "\\\$FAKE_SCRIPT_FAIL" ] && exit 9
exit 0
SCRIPT
EOF
chmod +x "$T/fake/bin/curl"

n=0
# both_init NAME ARGS...: init with the Rust CLI in $T/h/<n>r and with stl in $T/h/<n>l (fresh homes unless KEEP_HOMES
# names the pair to reuse); outputs compared with both homes written as HOME; then the written trees are compared.
both_init() {
  local name=$1; shift
  local hr hl
  if [ -n "${REUSE:-}" ]; then hr=$T/h/${REUSE}r; hl=$T/h/${REUSE}l
  else n=$((n+1)); hr=$T/h/${n}r; hl=$T/h/${n}l; rm -rf "$hr" "$hl"; mkdir -p "$hr" "$hl"
    [ -n "${SEED:-}" ] && { $SEED "$hr"; $SEED "$hl"; }
  fi
  local ar=() al=() a
  for a in "$@"; do ar+=("${a//@HOME@/$hr}"); al+=("${a//@HOME@/$hl}"); done
  local pre=(); [ -n "${CLI_PATH:-}" ] && pre=(env "PATH=$CLI_PATH")
  STLIVE_HOME=$hr _run r "${pre[@]}" "$R" "${ar[@]}"; STLIVE_HOME=$hl _run l "${pre[@]}" "$L" "${al[@]}"
  for t in out err; do sed "s#$hr#HOME#g" "$_tmp/r.$t" >"$_tmp/r.$t.n"; sed "s#$hl#HOME#g" "$_tmp/l.$t" >"$_tmp/l.$t.n"; done
  if cmp -s "$_tmp/r.out.n" "$_tmp/l.out.n" && cmp -s "$_tmp/r.err.n" "$_tmp/l.err.n" && cmp -s "$_tmp/r.rc" "$_tmp/l.rc"; then ok "init: $name"
  else no "init: $name" "$(echo "exit rust=$(cat "$_tmp/r.rc") stl=$(cat "$_tmp/l.rc")"; diff "$_tmp/r.out.n" "$_tmp/l.out.n" | head -8; diff "$_tmp/r.err.n" "$_tmp/l.err.n" | head -8)"; fi
  if [ -z "${NO_TREE:-}" ]; then same_tree "init tree: $name" "$hr" "$hl"; fi
}
# same_tree NAME DIR_R DIR_L: same files (names, types, modes, sizes, contents with the home written as HOME)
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
            if rel.startswith("pharo-local") or "/pharo-local" in rel or rel.endswith("PharoDebug.log"): continue
            st = os.lstat(p)
            if stat.S_ISLNK(st.st_mode): t[rel] = ("link", os.readlink(p).replace(root, "HOME"))
            elif stat.S_ISDIR(st.st_mode): t[rel] = ("dir", oct(st.st_mode & 0o777))
            else:
                data = open(p, "rb").read()
                if rel.endswith((".image", ".changes")) and len(data) > 1000000: data = b"BIG"
                t[rel] = ("file", oct(st.st_mode & 0o777), data.replace(root.encode(), b"HOME"))
    return t
ta, tb = tree(a), tree(b)
bad = False
for k in sorted(set(ta) | set(tb)):
    if ta.get(k) != tb.get(k):
        bad = True
        print(k, "rust:", str(ta.get(k))[:150], "stl:", str(tb.get(k))[:150])
sys.exit(1 if bad else 0)
PY
)
  if [ $? = 0 ]; then ok "$1"; else no "$1" "$(echo "$out" | head -12)"; fi
}

FV=$T/fake/vm; IMG=$T/img/Pharo.image
both_init "fresh, --vm/--image" init --vm "$FV" --image "$IMG"
n_fresh=$n
REUSE=$n_fresh both_init "again: NeoJSON cached" init --vm "$FV" --image "$IMG"
REUSE=$n_fresh both_init "again with --force" init --vm "$FV" --image "$IMG" --force
REUSE=$n_fresh both_init "again with --pharo 14" init --pharo 14 --vm "$FV" --image "$IMG"
REUSE=$n_fresh FAKE_VERSION=13.1 both_init "a Pharo 13 image beside the default 14 one" init --vm "$FV" --image "$IMG"
REUSE=$n_fresh FAKE_VERSION=13.1 both_init "the Pharo 13 one again" init --vm "$FV" --image "$IMG"
both_init "--pretty" --pretty init --vm "$FV" --image "$IMG"
both_init "--text" --text init --vm "$FV" --image "$IMG"
rm -f "$T/init.log"
NO_TREE=1 both_init "--log" --log "$T/init.log" --tag tg init --vm "$FV" --image "$IMG"
NO_TREE=1 FAKE_VERSION=12.0 both_init "--log of a failure" --log "$T/init.log" init --vm "$FV" --image "$IMG"
check "init --log lines agree (pairwise)" same_log_pairs "$T/init.log"
both_init "image with a sources file next to it" init --vm "$FV" --image "$T/imgsrc/Pharo.image"
both_init "--pharo 13 but the image is 14" init --pharo 13 --vm "$FV" --image "$IMG"
FAKE_VERSION=12.0 both_init "unsupported version from the image" init --vm "$FV" --image "$IMG"
both_init "--pharo 12 unsupported" init --pharo 12
FAKE_VERSION="no version here" both_init "version cannot be told" init --vm "$FV" --image "$IMG"
FAKE_VERSION="[version] 'Pharo13.1.0' 'Pharo-13.1.0+SNAPSHOT'" both_init "printVersion plain form" init --vm "$FV" --image "$IMG"
both_init "VM missing (version from sources)" init --vm "$T/fake/no-such-vm" --image "$T/imgsrc/Pharo.image"
both_init "VM missing, no sources" init --vm "$T/fake/no-such-vm" --image "$IMG"
both_init "image missing" init --vm "$FV" --image "$T/img/no-such.image"
FAKE_NEO_FAIL=1 both_init "NeoJSON not loaded: warning" init --vm "$FV" --image "$IMG"
FAKE_PREP_OUT="Syntax Error: x
ok line
UndeclaredVariable Undeclared y
MNU did not understand #z
Error: one
Missing opener
Error: six" both_init "prepare.log reports problems" init --vm "$FV" --image "$IMG"
FAKE_PREP_EXIT=3 both_init "prepare fails" init --vm "$FV" --image "$IMG"
REUSE=$n_fresh both_init "init with the template's own base image" init --vm "$FV" --image @HOME@/pharo/Pharo.image
check "the base image is intact after init onto itself" test "$(cat "$T/h/${n_fresh}l/pharo/Pharo.image")" = "image bytes"
(cd "$T/img" && NO_TREE=1 both_init "relative --vm and --image" init --vm ../fake/vm --image Pharo.image)
both_exit 2 init --vm "$FV"
both_exit 2 init --image "$IMG"
both_exit 2 init --pharo x
both_exit 2 init extra
both_exit 2 init --bogus

# the download path (fake curl in PATH; the get.pharo.org script it writes installs the fake VM)
PATH="$T/fake/bin:$PATH" both_init "download (fresh home)" init
PATH="$T/fake/bin:$PATH" both_init "download --pharo 13" init --pharo 13
n_dl=$n
PATH="$T/fake/bin:$PATH" REUSE=$n_dl both_init "downloaded home: no new download" init
PATH="$T/fake/bin:$PATH" REUSE=$n_dl both_init "downloaded home: --force downloads again" init --force
PATH="$T/fake/bin:$PATH" REUSE=$n_dl both_init "downloaded 13 home: a 14 beside it" init --pharo 14
PATH="$T/fake/bin:$PATH" FAKE_CURL_FAIL=1 both_init "curl fails" init
PATH="$T/fake/bin:$PATH" FAKE_SCRIPT_FAIL=1 both_init "get.pharo.org script fails" init
# /bin without curl: on macOS /bin itself; where /bin is /usr/bin (Arch, Fedora, …) a copy of it without curl
nocurl=/bin
if [ -e /bin/curl ]; then
  nocurl=$T/nocurl-bin; mkdir -p "$nocurl"
  for f in /bin/*; do case ${f##*/} in curl) ;; *) ln -s "$f" "$nocurl/" ;; esac; done
fi
CLI_PATH=$nocurl both_init "no curl in PATH" init
seed_image_only() { mkdir -p "$1/pharo"; printf 'img' >"$1/pharo/Pharo.image"; }
seed_image_and_vm() { seed_image_only "$1"; mkdir -p "$1/pharo/pharo-vm"; cp "$T/fake/vm" "$1/pharo/pharo-vm/pharo"; }
seed_default_13() { seed_image_and_vm "$1"; printf '{"vm":"%s","image":"%s","pharo":13}' "$1/pharo/pharo-vm/pharo" "$1/pharo/stlive.image" >"$1/config.json"; }
PATH="$T/fake/bin:$PATH" SEED=seed_image_only both_init "image without VM: download" init
SEED=seed_image_and_vm both_init "image and VM present: no download" init
SEED=seed_image_and_vm both_init "image and VM present, --pharo 13" init --pharo 13
SEED=seed_default_13 both_init "default 13 template: init again (13)" init
SEED=seed_default_13 FAKE_VERSION=14.0 both_init "default 13 template: --vm/--image of a 14" init --vm "$FV" --image "$IMG"
PATH="$T/fake/bin:$PATH" SEED=seed_default_13 both_init "default 13 template: --pharo 14 downloads beside it" init --pharo 14

# ------------------------------------------------------------------ init with the real Pharo 14 VM
if [ -z "${RUNINIT_QUICK:-}" ]; then
  echo "== init (real Pharo 14 VM; NeoJSON from the network)"
  P14=$HOME/.stlive/pharo14
  mkdir -p "$T/pristine"
  cp "$P14/Pharo.image" "$P14/Pharo.changes" "$T/pristine/"
  cp "$P14"/Pharo14*.sources "$T/pristine/"
  VM14=$(vm_in "$P14")
  n=$((n+1)); hr=$T/h/${n}r; hl=$T/h/${n}l; mkdir -p "$hr" "$hl"
  ( STLIVE_HOME=$hr "$R" init --vm "$VM14" --image "$T/pristine/Pharo.image" >"$T/real.r.out" 2>"$T/real.r.err"; echo $? >"$T/real.r.rc" ) &
  ( STLIVE_HOME=$hl "$L" init --vm "$VM14" --image "$T/pristine/Pharo.image" >"$T/real.l.out" 2>"$T/real.l.err"; echo $? >"$T/real.l.rc" ) &
  wait
  for t in out err; do sed "s#$hr#HOME#g" "$T/real.r.$t" >"$T/real.r.$t.n"; sed "s#$hl#HOME#g" "$T/real.l.$t" >"$T/real.l.$t.n"; done
  if cmp -s "$T/real.r.out.n" "$T/real.l.out.n" && cmp -s "$T/real.r.err.n" "$T/real.l.err.n" && cmp -s "$T/real.r.rc" "$T/real.l.rc"; then ok "real init: same output"
  else no "real init: same output" "$(cat "$T/real.r.rc" "$T/real.l.rc"; diff "$T/real.r.out.n" "$T/real.l.out.n"; diff "$T/real.r.err.n" "$T/real.l.err.n")"; fi
  check "real init: exit 0" test "$(cat "$T/real.l.rc")" = 0
  check "real init: NeoJSON loaded (no warning)" test "$(grep -c -e 'loading NeoJSON' -e 'warning' "$T/real.l.err")" = 1
  for f in config.json prepare.st neojson.st; do
    if d=$(diff <(sed "s#$hr#HOME#g" "$hr/$f") <(sed "s#$hl#HOME#g" "$hl/$f")); then ok "real init: same $f"
    else no "real init: same $f" "$(echo "$d" | head -12)"; cp "$hr/$f" "${TMPDIR:-/tmp}/runinit-$f.r"; cp "$hl/$f" "${TMPDIR:-/tmp}/runinit-$f.l"; fi
  done
  check "real init: same src tree" diff -r "$hr/src" "$hl/src"
  check "real init: same file list" diff <(cd "$hr" && find . -not -path '*/pharo-local/*' | grep -v PharoDebug | sort) <(cd "$hl" && find . -not -path '*/pharo-local/*' | grep -v PharoDebug | sort)
  for f in prepare.log neojson.log pharo/stlive.image pharo/neojson.ok; do check "real init: $f exists (stl)" test -s "$hl/$f"; done
  check "real init: neojson.ok agrees" cmp -s "$hr/pharo/neojson.ok" "$hl/pharo/neojson.ok"
  for side in r l; do
    h=$T/h/${n}$side; sd=$T/state-$side; mkdir -p "$sd"
    if STLIVE_HOME=$h STLIVE_DIR=$sd "$R" -i "runi-real-$side" start >"$T/start.$side" 2>&1; then
      started_homes+=("$sd|runi-real-$side")
      STLIVE_DIR=$sd NAME="real init ($side home): ping" both -i "runi-real-$side" ping
      STLIVE_DIR=$sd NAME="real init ($side home): installed hash" both -i "runi-real-$side" raw eval 'code=StLiveServer installedHash'
      if [ "$side" = l ]; then
        STLIVE_DIR=$sd _run l "$L" -i "runi-real-$side" package list --limit 1000000
        check "real init: the installed work image lists its packages" \
          jq -e '.ok and (.result.truncated | not) and any(.result.packages[]; .name == "StLive")' "$_tmp/l.out.raw"
        check "real init: inventory matches the installed work image" diff \
          <(LC_ALL=C sort "$h/system-packages.txt") \
          <(jq -r '.result.packages[].name' "$_tmp/l.out.raw" | LC_ALL=C sort)
      fi
      STLIVE_HOME=$h STLIVE_DIR=$sd NAME="real init ($side home): run" both run --eval "(NeoJSONWriter toString: #(1 2)) , ' ✓'"
      check "real init ($side home): NeoJSON works in a run" test "$(last_out l)" = "[1,2] ✓"
    else no "real init ($side home): start" "$(head -5 "$T/start.$side")"; fi
  done
fi

# ------------------------------------------------------------------ init with a real download (network, ~100 MB per CLI)
if [ -n "${RUNINIT_DOWNLOAD:-}" ]; then
  echo "== init (real download from get.pharo.org)"
  n=$((n+1)); hr=$T/h/${n}r; hl=$T/h/${n}l; mkdir -p "$hr" "$hl"
  ( STLIVE_HOME=$hr "$R" init >"$T/dl.r.out" 2>"$T/dl.r.err"; echo $? >"$T/dl.r.rc" ) &
  ( STLIVE_HOME=$hl "$L" init >"$T/dl.l.out" 2>"$T/dl.l.err"; echo $? >"$T/dl.l.rc" ) &
  wait
  for t in out err; do sed "s#$hr#HOME#g" "$T/dl.r.$t" >"$T/dl.r.$t.n"; sed "s#$hl#HOME#g" "$T/dl.l.$t" >"$T/dl.l.$t.n"; done
  if cmp -s "$T/dl.r.out.n" "$T/dl.l.out.n" && cmp -s "$T/dl.r.err.n" "$T/dl.l.err.n" && cmp -s "$T/dl.r.rc" "$T/dl.l.rc"; then ok "download init: same output"
  else no "download init: same output" "$(cat "$T/dl.r.rc" "$T/dl.l.rc"; diff "$T/dl.r.out.n" "$T/dl.l.out.n" | head -20; diff "$T/dl.r.err.n" "$T/dl.l.err.n" | head -20)"; fi
  check "download init: exit 0" test "$(cat "$T/dl.l.rc")" = 0
  check "download init: same file list" diff <(cd "$hr" && find . -not -path '*/pharo-local/*' | grep -v PharoDebug | sort) <(cd "$hl" && find . -not -path '*/pharo-local/*' | grep -v PharoDebug | sort)
  STLIVE_HOME=$hl NAME="download init: run with the stl-built template" both run --eval "'downloaded ✓'"
  STLIVE_HOME=$hr NAME="download init: run with the Rust-built template" both run --eval "'downloaded ✓'"
fi

summary
