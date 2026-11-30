#!/bin/bash
# Differential tests of the "protocol" commands (one request built from the command line, the answer printed):
# eval, obj *, find *, class show|create, method show|compile|remove, test list, package list, debug *, image
# save|info, load, ui windows|screenshot|press.
#
# Two kinds of work image:
#   prot1      a real headless work image (started with the Rust CLI)
#   protecho   a fake one (a small Python server in this script) that answers every request with the request
#              itself, so the exact arguments each CLI sends are compared, also for commands a headless image
#              refuses (ui). protslow never answers (read timeouts), protempty closes without an answer,
#              protbad answers no JSON, protfail answers ok:false.
. "$(dirname "$0")/lib.sh"

WORK=$_tmp/work
mkdir -p "$WORK"
cd "$WORK" || exit 1

# ---------------------------------------------------------------- helpers

# _same NAME: compare the last runs of both CLIs (as lib.sh's both does)
_same() {
  if cmp -s "$_tmp/r.out" "$_tmp/l.out" && cmp -s "$_tmp/r.err" "$_tmp/l.err" && cmp -s "$_tmp/r.rc" "$_tmp/l.rc"; then ok "$1"
  else no "$1" "$(echo "exit rust=$(cat "$_tmp/r.rc") stl=$(cat "$_tmp/l.rc")"; diff "$_tmp/r.out" "$_tmp/l.out" | head -${DIFF_LINES:-12}; diff "$_tmp/r.err" "$_tmp/l.err" | head -6)"; fi
}

# pair ARGS...: like both, but every '@P' in a word is $PR for Rust and $PL for stl, so that each CLI acts on its
# own object (a debug session that is resumed, a reference that is released). BEFORE (shell code) runs before each.
pair() {
  local name="${NAME:-$*}" ra=() la=() w
  for w in "$@"; do ra+=("${w//@P/$PR}"); la+=("${w//@P/$PL}"); done
  [ -n "${BEFORE:-}" ] && eval "$BEFORE"
  _run r "$R" "${ra[@]}"
  [ -n "${BEFORE:-}" ] && eval "$BEFORE"
  _run l "$L" "${la[@]}"
  _same "$name"
}

# again ARGS...: like both, with BEFORE (shell code) run before each of the two commands (resets the image state)
again() { PR= PL= pair "$@"; }

# with_log ARGS...: both, and the call log lines (--log) must agree too
with_log() {
  local name="log: $*"
  local epochs
  rm -f "$_tmp/r.log" "$_tmp/l.log"
  [ -n "${BEFORE:-}" ] && eval "$BEFORE"
  _run r "$R" --log "$_tmp/r.log" "$@"
  [ -n "${BEFORE:-}" ] && eval "$BEFORE"
  _run l "$L" --log "$_tmp/l.log" "$@"
  # the log has no epoch field of its own: take the image's epoch from the outputs (session ids, references)
  epochs=$(cat "$_tmp/r.out.raw" "$_tmp/l.out.raw" | grep -o '"epoch":"[0-9a-z]*"' | sed 's/.*:"//; s/"//' | sort -u | tr '\n' ' ')
  NORM_EPOCHS=$epochs python3 -I "$TESTS/norm.py" <"$_tmp/r.log" >"$_tmp/r.lognorm" 2>/dev/null
  NORM_EPOCHS=$epochs python3 -I "$TESTS/norm.py" <"$_tmp/l.log" >"$_tmp/l.lognorm" 2>/dev/null
  # output_chars counts the CLI's own stdout, whose session ids may differ in length: compare it relative to that
  for s in r l; do
    python3 -I -c 'import re,sys; n=len(open(sys.argv[1],encoding="utf-8").read()); t=open(sys.argv[2]).read(); open(sys.argv[2],"w").write(re.sub(r"\"output_chars\":(\d+)", lambda m: "\"output_chars\":stdout%+d" % (int(m.group(1))-n), t))' "$_tmp/$s.out.raw" "$_tmp/$s.lognorm"
  done
  if ! cmp -s "$_tmp/r.lognorm" "$_tmp/l.lognorm"; then
    no "$name" "$(diff "$_tmp/r.lognorm" "$_tmp/l.lognorm" | head -6)"; return; fi
  _same "$name"
}

# parallel ARGS...: both CLIs at the same time (for read timeouts: each run waits for seconds). FAST=1 skips them.
parallel() {
  [ -n "${FAST:-}" ] && return
  local name="${NAME:-$*}"
  local a b
  _run r "$R" "$@" & a=$!
  _run l "$L" "$@" & b=$!
  wait "$a" "$b"
  _same "$name"
}

rust() { "$R" -i prot1 "$@" </dev/null; }
# a new suspended debug session of CODE in prot1
session() { rust eval "$1" | json "d['error']['session']"; }
ref_of() { rust eval "$1" | json "d['result']['value']['ref']"; }

# ---------------------------------------------------------------- work images

start_rust_instance prot1

cat >"$_tmp/fake.py" <<'PY'
import json, os, socket, sys, threading
state_dir = sys.argv[1]
def serve(mode, conn):
    try:
        f = conn.makefile('rb')
        line = f.readline()
        if mode == 'slow':
            while conn.recv(1024):
                pass
            return
        if mode == 'empty':
            return
        if mode == 'bad':
            conn.sendall(b'this is not json\n'); return
        req = json.loads(line)
        if mode == 'fail':
            resp = {"ok": False, "error": {"code": "echo_failed", "message": "failing on purpose", "request": req}}
        else:
            resp = {"ok": True, "result": {"request": req}}
        conn.sendall(json.dumps(resp, sort_keys=True, separators=(',', ':'), ensure_ascii=False).encode() + b'\n')
    except Exception:
        pass
    finally:
        conn.close()
def listen(name, mode):
    s = socket.socket(); s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    s.bind(('127.0.0.1', 0)); s.listen(16)
    with open(os.path.join(state_dir, name + '.port.json'), 'w') as f:
        json.dump({"port": s.getsockname()[1], "epoch": "fake"}, f)
    def loop():
        while True:
            c, _ = s.accept()
            threading.Thread(target=serve, args=(mode, c), daemon=True).start()
    threading.Thread(target=loop, daemon=True).start()
for n, m in [('protecho', 'echo'), ('protslow', 'slow'), ('protempty', 'empty'), ('protbad', 'bad'), ('protfail', 'fail')]:
    listen(n, m)
print('ready', flush=True)
threading.Event().wait()
PY
mkdir -p "$STLIVE_DIR"
python3 -I "$_tmp/fake.py" "$STLIVE_DIR" >"$_tmp/fake.out" 2>&1 &
FAKE=$!
disown "$FAKE"
_protocol_cleanup() {
  kill "$FAKE" 2>/dev/null
  for n in protecho protslow protempty protbad protfail; do rm -f "${STLIVE_DIR:?}/${n:?}.port.json"; done
  _cleanup
}
trap _protocol_cleanup EXIT
for _ in $(seq 50); do grep -q ready "$_tmp/fake.out" 2>/dev/null && break; sleep 0.1; done

printf 'Smalltalk at: #ProtFromFile put: 6 * 7' >"$WORK/code.st"
printf 'protBar\n\t^ 43' >"$WORK/bar.st"
printf '\xff\xfe' >"$WORK/latin.st"
mkdir -p "$WORK/adir"
export NORM_EXTRA='("age_seconds":\s*)[0-9]+=>\1N
(age_seconds: )[0-9]+=>\1N
(screenshots/prot[a-z0-9]+-)[0-9]+(\.png)=>\1MS\2'

# ---------------------------------------------------------------- request arguments (echo image)

E="-i protecho"
both $E eval '3 + 4'
both $E eval '3 + 4' --print-limit 7 --in obj-1-2 --timeout 900 --full --no-session --no-source --ui
both $E eval --print-limit=+8 '3'
both $E eval --file code.st
both $E eval --file "$WORK/code.st" --in=-x
BOTH_STDIN='1 + 2' both $E eval
BOTH_STDIN='1 + 2' both $E eval -
BOTH_STDIN='1 + 2' both $E eval --file -
BOTH_STDIN='1 + 2' both $E eval -- -
both $E eval -- '-3 abs'
STLIVE_PRINT_LIMIT=5 both $E eval 3
STLIVE_PRINT_LIMIT=5 both $E eval 3 --print-limit 9
both $E eval 'x' --print-limit 18446744073709551615
both $E obj show obj-1-2
both $E obj show obj-1-2 --offset 3 --limit 4 --raw
both $E obj show - --limit=05
both $E obj items obj-1-2 --offset 1 --limit 2
both $E obj text obj-1-2 --offset 1 --limit 2
both $E obj var obj-1-2 firstIndex
both $E obj compare obj-1-2 obj-1-3
both $E obj referrers obj-1-2 --limit 3
both $E obj graph obj-1-2 --depth 2 --max-nodes 9
both $E obj release obj-1-2
both $E obj release --all
both $E obj release
both $E find class 'Ordered*' --limit 3
both $E find package Collections
both $E find implementors printOn: --limit 1
both $E find senders printOn:
both $E class show Object --offset 2 --limit 3
both $E class show 'Object class'
both $E class create ProtFoo
both $E class create ProtFoo --superclass Object --ivars 'a b' --package Prot-Demo --trait --traits 'TFoo + TBar' --class-ivars c --class-vars D --comment 'A comment'
both $E class create ProtFoo --comment=
both $E method show 'Object>>printOn:'
both $E method compile ProtFoo 'protBar ^ 42'
both $E method compile ProtFoo 'protBar ^ 42' --source 'protBar ^ 41' --protocol accessing --ui
both $E method compile ProtFoo --file bar.st
both $E method compile ProtFoo 'protBar ^ 1' --file bar.st
both $E method compile ProtFoo --source 'protBar ^ 2' --file adir
BOTH_STDIN='protBar ^ 3' both $E method compile ProtFoo
BOTH_STDIN='protBar ^ 3' both $E method compile ProtFoo -
BOTH_STDIN='protBar ^ 3' both $E method compile ProtFoo --source -
BOTH_STDIN='protBar ^ 3' both $E method compile ProtFoo --source - 'protBar ^ 4'
BOTH_STDIN='protBar ^ 3' both $E method compile ProtFoo --file -
BOTH_STDIN='protBar ^ 3' both $E method compile ProtFoo - --file bar.st
both $E method remove ProtFoo protBar
both $E method remove ProtFoo protBar --force
both $E test list
both $E test list 'Ordered*' --limit 2
both $E package list
both $E package list 'Coll*' --limit 2
both $E debug list
both $E debug list --all
both $E debug inspect dbg-1-1
both $E debug frames dbg-1-1 --offset 1 --limit 2
both $E debug frame dbg-1-1
both $E debug frame dbg-1-1 3
both $E debug frame dbg-1-1 --frame 2 --no-source
both $E debug frame dbg-1-1 3 --frame 2
both $E debug locals dbg-1-1
both $E debug locals dbg-1-1 2
both $E debug locals dbg-1-1 --frame 4
both $E debug locals dbg-1-1 2 --frame 4
both $E debug receiver dbg-1-1
both $E debug receiver dbg-1-1 --frame 1
both $E debug receiver dbg-1-1 +1 --frame 4
both $E debug eval dbg-1-1 'x + 1'
both $E debug eval dbg-1-1 'x' --frame 2 --print-limit 3 --timeout 500 --full --no-session --ui
both $E debug eval dbg-1-1 --file code.st
BOTH_STDIN='y' both $E debug eval dbg-1-1
BOTH_STDIN='y' both $E debug eval dbg-1-1 - --frame 1
STLIVE_PRINT_LIMIT=4 both $E debug eval dbg-1-1 z
both $E debug resume dbg-1-1
both $E debug resume dbg-1-1 --value '3 + 4' --timeout 100
both $E debug restart dbg-1-1
both $E debug restart dbg-1-1 2 --timeout 7
both $E debug restart dbg-1-1 --frame 3
both $E debug restart dbg-1-1 2 --frame 3
both $E debug return dbg-1-1 nil
both $E debug return dbg-1-1 42 1 --timeout 8
both $E debug return dbg-1-1 42 --frame 2
both $E debug return dbg-1-1 42 1 --frame 2
both $E debug rerun dbg-1-1
both $E debug terminate dbg-1-1
both $E debug terminate --all
both $E debug terminate
both $E image save
both $E image info
both $E load Demo --repository tonel:///tmp/x
both $E load Demo --repository tonel:///tmp/x --group Core --group Tests --prune --protect-unsaved --timeout 1000
both $E load Demo --group=Core --repository=r
both $E ui windows
both $E ui screenshot
both $E ui screenshot --window 2 --out shot.png
both $E ui screenshot --out ./sub/../shot.png
both $E ui screenshot --out "$WORK/abs.png" --window 'My title'
both --state-dir "$STLIVE_DIR/" $E ui screenshot
both $E ui press OK
both $E ui press OK --window 1 --timeout 2000

# output formats and the call log
both $E --pretty eval '3 + 4' --full
both $E --text method compile ProtFoo 'protBar
	^ 42'
both $E obj show obj-1-2 --text --pretty
with_log $E eval '3 +    4   "a long comment that is cut off after sixty characters in the log summary"'
with_log $E method compile ProtFoo '  protBar
	^ 42'
with_log $E method compile ProtFoo --source ''
with_log $E load Demo --repository r
with_log $E package list
with_log $E test list
with_log $E ui screenshot
with_log $E debug frame dbg-1-1 2
with_log $E obj compare a b
with_log --tag t1 $E find senders foo
with_log -i protfail obj show obj-1-2
with_log -i protfail eval 1
with_log $E eval --file nosuch.st
with_log $E method compile ProtFoo --file nosuch.st
with_log $E debug eval dbg-1-1 --file adir

# ---------------------------------------------------------------- argument errors (clap)

both $E eval --file nosuch.st
both $E eval --file adir
both $E eval --file latin.st
both $E debug eval dbg-1-1 --file nosuch.st
both $E method compile ProtFoo --file adir
both $E method compile ProtFoo --file latin.st
both_exit 2 $E eval 3 --file code.st
both_exit 2 $E eval - --file code.st
both_exit 2 $E eval --file=
both_exit 2 $E eval 3 4
both_exit 2 $E eval --in -x 3
both_exit 2 $E eval -3
both_exit 2 $E eval 3 --full --full
both_exit 2 $E eval 3 --timeout 1 --timeout 2
both_exit 2 $E eval 3 --timeout abc
both_exit 2 $E eval 3 --timeout -1
both_exit 2 $E eval 3 --timeout=-1
both_exit 2 $E eval 3 --timeout ''
both_exit 2 $E eval 3 --print-limit 99999999999999999999
both_exit 2 $E eval 3 --bogus
both_exit 2 $E eval 3 --timeout
STLIVE_PRINT_LIMIT= both_exit 2 $E eval 3
STLIVE_PRINT_LIMIT=abc both_exit 2 $E eval 3
STLIVE_PRINT_LIMIT=' 3' both_exit 2 $E debug eval s 3
both_exit 2 $E obj show
both_exit 2 $E obj show -x
both_exit 2 $E obj show a b
both_exit 2 $E obj show a --limit x
both_exit 2 $E obj show a --raw --raw
both_exit 2 $E obj items a --raw
both_exit 2 $E obj var a
both_exit 2 $E obj compare a
both_exit 2 $E obj graph a --max_nodes 3
both_exit 2 $E obj release a b
both_exit 2 $E find class
both_exit 2 $E find methods x
both_exit 2 $E class show
both_exit 2 $E class create
both_exit 2 $E class create Foo --comment -x
both_exit 2 $E class create Foo --ivars
both_exit 2 $E method show
both_exit 2 $E method compile
both_exit 2 $E method compile Foo a b
both_exit 2 $E method compile Foo --file=
both_exit 2 $E method remove Foo
both_exit 2 $E method remove Foo bar --force --force
both_exit 2 $E test list a b
both_exit 2 $E package list a b
both_exit 2 $E debug list x
both_exit 2 $E debug inspect
both_exit 2 $E debug frame s x
both_exit 2 $E debug frame s -1
both_exit 2 $E debug frame s 1 2
both_exit 2 $E debug locals s 1 --frame x
both_exit 2 $E debug eval
both_exit 2 $E debug eval s 3 --file code.st
both_exit 2 $E debug eval s 3 --frame -1
both_exit 2 $E debug return s
both_exit 2 $E debug return s -1
both_exit 2 $E debug resume s --value
both_exit 2 $E debug rerun
both_exit 2 $E debug terminate a b
both_exit 2 $E image save now
both_exit 2 $E image info --all
both_exit 2 $E load
both_exit 2 $E load Demo
both_exit 2 $E load Demo --repository r --group -x
both_exit 2 $E load Demo --repository r --prune --prune
both_exit 2 $E load Demo --repository r --repository s
both_exit 2 $E ui screenshot --out ''
both_exit 2 $E ui screenshot x
both_exit 2 $E ui press
both_exit 2 $E ui press OK --timeout 1.5
both_exit 2 $E ui windows --all

# ---------------------------------------------------------------- failing answers and transport errors

both -i nosuch eval 3
both -i nosuch obj show x --pretty
both -i nosuch load Demo --repository r
both -i protfail eval 1
both -i protfail debug list --text
both -i protempty image info
NAME='read timeout: eval --timeout 1 (15.001s)' parallel -i protslow eval 3 --timeout 1
NAME='read timeout: load --timeout 0 (15s)' parallel -i protslow load Demo --repository r --timeout 0
NAME='read timeout: debug eval --timeout 2' parallel -i protslow debug eval s 3 --timeout 2
NAME='read timeout: debug resume --timeout 3' parallel -i protslow debug resume s --timeout 3
NAME='read timeout: debug restart --timeout 4' parallel -i protslow debug restart s --timeout 4
NAME='read timeout: debug return --timeout 5' parallel -i protslow debug return s nil --timeout 5
NAME='read timeout: ui press --timeout 6' parallel -i protslow ui press OK --timeout 6
NAME='read timeout: obj show (default 45s)' parallel -i protslow obj show x

# ---------------------------------------------------------------- a real work image

P="-i prot1"
both $P eval '3 + 4'
both $P eval '3 + 4' --pretty
both $P --text eval 'Object'
both $P eval '(1 to: 300) asArray' --print-limit 20
both $P eval '(1 to: 30) asArray' --full
STLIVE_PRINT_LIMIT=10 both $P eval '(1 to: 30) asArray'
both $P eval 'self' --in "$(ref_of 'OrderedCollection new add: 5; yourself')"
both $P eval 'self' --in obj-nosuch-1
both $P eval '1/0' --no-session
both $P eval '1/0' --no-session --no-source
both $P eval 'nil foo' --no-session
both $P eval '3 +' --no-session
both $P eval '(Delay forMilliseconds: 300) wait' --timeout 50 --no-session
both $P eval 'Object new' --ui
with_log $P eval '1/0'
both $P eval --file code.st
BOTH_STDIN='2 raisedTo: 100' both $P eval
with_log $P eval '3 + 4'

O=$(ref_of 'OrderedCollection new add: 3; add: 4; add: 5; yourself')
S=$(ref_of "Array with: 'hello world' with: 3")
both $P obj show "$O"
both $P obj show "$O" --offset 1 --limit 1
both $P obj show "$O" --raw
both $P obj show obj-nosuch-1
both $P obj items "$O" --offset 1 --limit 1
both $P obj items "$S"
both $P obj text "$S" --offset 2 --limit 4
both $P obj var "$O" firstIndex
both $P obj var "$O" nosuch
both $P obj compare "$O" "$S"
both $P obj compare "$O" "$O"
both $P obj referrers "$O" --limit 2
both $P obj graph "$O" --depth 1 --max-nodes 3
PR=$(ref_of 'Object new') PL=$(ref_of 'Object new') pair $P obj release @P
both $P obj release
both $P obj release obj-nosuch-1

both $P find class 'OrderedColl*' --limit 2
both $P find class zzzNothing
both $P find package 'Collections-Seq*' --limit 3
both $P find implementors 'addFirst:' --limit 3
both $P find senders 'addFirst:' --limit 2
both $P find senders 'zzzNothing'

both $P class show OrderedCollection --limit 3
both $P class show 'OrderedCollection class' --offset 1 --limit 2
both $P class show NoSuchClass
BEFORE='rust eval "(Smalltalk globals at: #ProtThing ifAbsent: [ nil ]) ifNotNil: [ :c | c removeFromSystem ]" >/dev/null' \
  again $P class create ProtThing --superclass Object --ivars 'a b' --package Prot-Demo --class-ivars c --class-vars D --comment 'A thing'
BEFORE='rust eval "(Smalltalk globals at: #TProtThing ifAbsent: [ nil ]) ifNotNil: [ :c | c removeFromSystem ]" >/dev/null' \
  again $P class create TProtThing --trait --package Prot-Demo
both $P class create ProtBad --superclass NoSuchSuper --package Prot-Demo
rust class create ProtThing --superclass Object --ivars 'a b' --package Prot-Demo >/dev/null

both $P method show 'OrderedCollection>>addFirst:'
both $P method show 'OrderedCollection>>zzz'
both $P method show 'NoSuchClass>>foo'
REMOVE='rust eval "ProtThing removeSelector: #protBar" >/dev/null'
# each compile is a new change: its index differs between the two runs
NORM_EXTRA_SAVED=$NORM_EXTRA
export NORM_EXTRA="$NORM_EXTRA
(\"change_index\":)[0-9]+=>\1N"
BEFORE=$REMOVE again $P method compile ProtThing 'protBar ^ 42' --protocol accessing
BEFORE=$REMOVE again $P method compile ProtThing --file bar.st
BEFORE=$REMOVE BOTH_STDIN='protBar ^ 7' again $P method compile ProtThing
BEFORE=$REMOVE again $P method compile ProtThing 'protBar ^ ' --protocol accessing
BEFORE=$REMOVE again $P method compile ProtThing 'protBar ^ 1' --ui
BEFORE=$REMOVE again $P method compile NoSuchClass 'protBar ^ 1'
BEFORE=$REMOVE with_log $P method compile ProtThing 'protBar ^ 42'
COMPILE='rust method compile ProtThing "protBaz ^ 1" >/dev/null'
BEFORE=$COMPILE again $P method remove ProtThing protBaz --force
BEFORE=$COMPILE again $P method remove ProtThing protBaz
both $P method remove ProtThing zzz --force
export NORM_EXTRA=$NORM_EXTRA_SAVED

both $P test list 'OrderedCollection*' --limit 2
both $P test list zzzNothing
both $P test list --limit 1
both $P package list --limit 2
both $P package list 'Collections-S*'
both $P package list zzzNothing

# debug sessions
D=$(session '| x | x := 3. [ :y | y / 0 ] value: x')
both $P debug list
both $P debug list --all
both $P --text debug list
both $P debug inspect "$D"
both $P debug inspect dbg-nosuch-1
both $P debug frames "$D"
both $P debug frames "$D" --offset 1 --limit 2
both $P debug frame "$D"
both $P debug frame "$D" 1
both $P debug frame "$D" --frame 1
both $P debug frame "$D" 2 --frame 1
both $P debug frame "$D" 1 --no-source
both $P debug frame "$D" 999
both $P debug locals "$D" 1
both $P debug locals "$D" --frame 2
both $P debug receiver "$D"
both $P debug receiver "$D" 2
both $P debug eval "$D" 'y + 1' --frame 1
both $P debug eval "$D" 'thisContext printString' --frame 2 --print-limit 5
both $P debug eval "$D" '(1 to: 40) asArray' --frame 1 --full
both $P debug eval "$D" 'y foo' --frame 1 --no-session
both $P debug eval "$D" --file code.st
BOTH_STDIN='y * 2' both $P debug eval "$D" --frame 1
both $P debug eval dbg-nosuch-1 '3'

CODE='| x | x := 1/0. x + 1'
PR=$(session "$CODE") PL=$(session "$CODE") pair $P debug resume @P --value 5
PR=$(session "$CODE") PL=$(session "$CODE") pair $P debug resume @P
PR=$(session "$CODE") PL=$(session "$CODE") pair $P debug restart @P 1
PR=$(session "$CODE") PL=$(session "$CODE") pair $P debug restart @P --frame 0 --timeout 2000
PR=$(session "$CODE") PL=$(session "$CODE") pair $P debug return @P 7
PR=$(session "$CODE") PL=$(session "$CODE") pair $P debug return @P 7 1 --timeout 3000
PR=$(session "$CODE") PL=$(session "$CODE") pair $P debug return @P '3 +' 0
PR=$(session "$CODE") PL=$(session "$CODE") pair $P debug rerun @P
PR=$(session "$CODE") PL=$(session "$CODE") pair $P debug terminate @P
both $P debug resume dbg-nosuch-1
both $P debug rerun dbg-nosuch-1
both $P debug terminate dbg-nosuch-1
both $P debug terminate
session "$CODE" >/dev/null
BEFORE='rust debug terminate --all >/dev/null; session "$CODE" >/dev/null' again $P debug terminate --all
both $P debug list --all

# image and ui (headless: the image refuses ui)
both $P image info
both $P image save
both $P ui windows
both $P ui screenshot
both $P ui screenshot --out shot.png --window 1
both $P ui press OK --window 1 --timeout 1000

# load: two copies of a tiny baseline, one for each CLI (a second load of the same one answers differently)
mk_baseline() {
  local dir=$WORK/$1 b=$1
  mkdir -p "$dir/BaselineOf$b" "$dir/$b"
  printf "Package { #name : 'BaselineOf%s' }\n" "$b" >"$dir/BaselineOf$b/package.st"
  cat >"$dir/BaselineOf$b/BaselineOf$b.class.st" <<EOF
Class {
	#name : 'BaselineOf$b',
	#superclass : 'BaselineOf',
	#package : 'BaselineOf$b'
}

{ #category : 'baselines' }
BaselineOf$b >> baseline: spec [
	<baseline>
	spec for: #common do: [ spec package: '$b'. spec group: 'Core' with: #( '$b' ) ]
]
EOF
  printf "Package { #name : '%s' }\n" "$b" >"$dir/$b/package.st"
  printf "Class {\n\t#name : '%sThing',\n\t#superclass : 'Object',\n\t#package : '%s'\n}\n" "$b" "$b" >"$dir/$b/${b}Thing.class.st"
}
mk_baseline ProtLoadR; mk_baseline ProtLoadL
NORM_EXTRA="$NORM_EXTRA
ProtLoad[RL]=>ProtLoadX" PR=ProtLoadR PL=ProtLoadL pair $P load @P --repository "tonel://$WORK/@P" --group Core
both $P load ProtNothing --repository "tonel://$WORK/nosuch"
NORM_EXTRA="$NORM_EXTRA
ProtLoad[RL]=>ProtLoadX" PR=ProtLoadR PL=ProtLoadL pair $P load @P --repository "tonel://$WORK/@P" --protect-unsaved --prune --timeout 60000

summary
