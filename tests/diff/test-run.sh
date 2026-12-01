#!/bin/bash
# Differential tests of `test run` (StlCmdTestRun): targets with glob expansion, every option, the error paths, the
# fresh run (--fresh, --keep, load problems, default targets) and an interrupted fresh run; plus the unit tests of
# src/testrun.rs, evaluated on StlCmdTestRun / StlLifecycle in the control image (through its debug port).
#   tests/diff/test-run.sh                  everything (about 5 min)
#   TESTRUN_FRESH=0 tests/diff/test-run.sh  skip the fresh runs (each starts two temporary images)
#   TESTRUN_UNIT=0                    skip the unit checks (they restart the control image with a debug port)
# Work images: testrun-w (the fixture TrDemo loaded), testrun-e (empty). Temporary instances fresh-<pid>-<ms> live in
# their own state directories $W/fr and $W/fl, so the Rust and the stl run never see each other's instance.
. "$(dirname "$0")/lib.sh"
PY="python3 -I"
W=$_tmp/w
mkdir -p "$W"

# Volatile values: the names of temporary instances, session and object ids (counted per image, with the image's
# epoch), durations, and output_chars in the call log (it varies with the length of those ids; stdout, from which it
# is counted, is compared in full).
export NORM_EXTRA='fresh-[0-9]+-[0-9]+=>fresh-P-T
"(dbg|session)-[0-9]+"=>"SID"
\bdbg-[0-9a-z]+-[0-9]+\b=>SID
\bdbg-[0-9]+\b=>SID
\bobj-[0-9a-z]+-[0-9]+\b=>OID
("output_chars"\s*:\s*)[0-9]+=>\1N
("(?:duration|took|elapsed)[a-z_]*"\s*:\s*)[0-9.]+=>\1N
/private/var/=>/var/'

# ------------------------------------------------------------------------------------------------ fixtures (Tonel)

pkg() { mkdir -p "$1/$2"; printf "Package { #name : '%s' }\n" "$2" >"$1/$2/package.st"; }

# cls DIR PACKAGE CLASS SUPERCLASS METHOD... : a class with methods ("selector|body" each)
cls() {
  local dir=$1 package=$2 name=$3 super=$4; shift 4
  pkg "$dir" "$package"
  {
    printf "Class {\n\t#name : '%s',\n\t#superclass : '%s',\n\t#package : '%s'\n}\n" "$name" "$super" "$package"
    local m
    for m in "$@"; do printf "\n{ #category : 'x' }\n%s >> %s [\n\t%s\n]\n" "$name" "${m%%|*}" "${m#*|}"; done
  } >"$dir/$package/$name.class.st"
}

# baseline DIR NAME SPEC-BODY
baseline() {
  pkg "$1" "BaselineOf$2"
  printf "Class {\n\t#name : 'BaselineOf%s',\n\t#superclass : 'BaselineOf',\n\t#package : 'BaselineOf%s'\n}\n\n{ #category : 'baselines' }\nBaselineOf%s >> baseline: spec [\n\t<baseline>\n\tspec for: #common do: [\n%s ]\n]\n" \
    "$2" "$2" "$2" "$3" >"$1/BaselineOf$2/BaselineOf$2.class.st"
}

make_fixtures() {
  # TrDemo: a group Tests (TrDemo-Tests) and a test package outside it (TrDemo-Extra-Tests, with a slow test). At
  # most one failing test per class: the image runs the selectors of a class in no fixed order.
  baseline "$W/trdemo" TrDemo "		spec package: 'TrDemo'.
		spec package: 'TrDemo-Tests' with: [ spec requires: #('TrDemo') ].
		spec package: 'TrDemo-Extra-Tests' with: [ spec requires: #('TrDemo') ].
		spec group: 'Core' with: #('TrDemo').
		spec group: 'Tests' with: #('TrDemo-Tests')"
  cls "$W/trdemo" TrDemo TrDemoThing Object 'answer|^ 42' 'boom|^ 1 / 0'
  cls "$W/trdemo" TrDemo-Tests TrDemoTest TestCase 'testPass|self assert: TrDemoThing new answer equals: 42' \
    'testFail|self assert: TrDemoThing new answer equals: 0' 'testSkip|self skip'
  cls "$W/trdemo" TrDemo-Tests TrDemoOtherTest TestCase 'testAlsoPasses|self assert: true'
  cls "$W/trdemo" TrDemo-Extra-Tests TrExtraTest TestCase 'testQuick|self assert: true' \
    'testSlow|(Delay forMilliseconds: 1500) wait. self assert: true'
  cls "$W/trdemo" TrDemo-Extra-Tests TrExtraBrokenTest TestCase 'testError|^ TrDemoThing new boom'
  # TrSfx: no group Tests; the -Tests package is found by its suffix; one skipped test
  baseline "$W/trsfx" TrSfx "		spec package: 'TrSfx'.
		spec package: 'TrSfx-Tests' with: [ spec requires: #('TrSfx') ]"
  cls "$W/trsfx" TrSfx TrSfxThing Object 'answer|^ 7'
  cls "$W/trsfx" TrSfx-Tests TrSfxTest TestCase 'testPass|self assert: TrSfxThing new answer equals: 7' 'testSkip|self skip'
  # TrNone: no tests at all
  baseline "$W/trnone" TrNone "		spec package: 'TrNone'"
  cls "$W/trnone" TrNone TrNoneThing Object 'answer|^ 1'
  # TrBad: a compile error (load_failed with load_error)
  baseline "$W/trbad" TrBad "		spec package: 'TrBad'"
  cls "$W/trbad" TrBad TrBadThing Object 'broken|^ ( 1 +'
  # TrUndecl: a reference to a global nobody defines (load_failed without load_error)
  baseline "$W/trundecl" TrUndecl "		spec package: 'TrUndecl'"
  cls "$W/trundecl" TrUndecl TrUndeclThing Object 'answer|^ TrNoSuchThingXyz new' 'other|^ TrNoSuchOtherXyz'
}
make_fixtures
# TrHang: a test that runs for 30 s (for the interrupt)
baseline "$W/trhang" TrHang "		spec package: 'TrHang-Tests'"
cls "$W/trhang" TrHang-Tests TrHangTest TestCase 'testHang|(Delay forSeconds: 30) wait'
# TrStub: overrides find.package once it is loaded (packages_unavailable after the load)
baseline "$W/trstub" TrStub "		spec package: 'TrStub-Tests'"
cls "$W/trstub" TrStub-Tests TrStubTest TestCase 'testPass|self assert: true'
printf "Extension { #name : 'StLiveCommands' }\n\n{ #category : '*TrStub-Tests' }\nStLiveCommands >> cmdFindPackage: args [\n\t^ self fail: 'stubbed' message: 'find.package fails here'\n]\n" \
  >"$W/trstub/TrStub-Tests/StLiveCommands.extension.st"

# ------------------------------------------------------------------------------------------------ helpers

# both_log ARGS...: like `both`, each CLI with its own --log file; the call logs must agree too
both_log() {
  local name="${NAME:-log: $*}" t
  rm -f "$_tmp/r.log" "$_tmp/l.log"
  _run r "$R" --log "$_tmp/r.log" "$@"; _run l "$L" --log "$_tmp/l.log" "$@"
  for t in r l; do touch "$_tmp/$t.log"; $PY "$TESTS/norm.py" <"$_tmp/$t.log" >"$_tmp/$t.lognorm"; done
  if cmp -s "$_tmp/r.out" "$_tmp/l.out" && cmp -s "$_tmp/r.err" "$_tmp/l.err" && cmp -s "$_tmp/r.rc" "$_tmp/l.rc" \
     && cmp -s "$_tmp/r.lognorm" "$_tmp/l.lognorm" && [ -s "$_tmp/r.lognorm" ]; then ok "$name"
  else no "$name" "$(echo "exit rust=$(cat "$_tmp/r.rc") stl=$(cat "$_tmp/l.rc")"; diff "$_tmp/r.out" "$_tmp/l.out" | head -${DIFF_LINES:-8}; diff "$_tmp/r.err" "$_tmp/l.err" | head -4; diff "$_tmp/r.lognorm" "$_tmp/l.lognorm" | head -6)"; fi
}

# listing DIR: the files of a state directory (names normalised), with modes
listing() { (cd "$1" 2>/dev/null && ls -la | awk 'NR>1 && $NF!="." && $NF!=".." {print $1, $NF}' | sed -E 's/fresh-[0-9]+-[0-9]+/fresh-P-T/g' | sort); }

# fresh ARGS...: a fresh run through both CLIs, each in its own state directory ($W/fr, $W/fl); outputs, call logs and
# the state directories afterwards must agree. FRESH_LOG=0: without --log.
fresh() {
  local name="${NAME:-fresh: $*}" t
  rm -f "$_tmp/r.log" "$_tmp/l.log"
  if [ "${FRESH_LOG:-1}" = 1 ]; then
    _run r "$R" --state-dir "$W/fr" --log "$_tmp/r.log" "$@"; _run l "$L" --state-dir "$W/fl" --log "$_tmp/l.log" "$@"
  else
    _run r "$R" --state-dir "$W/fr" "$@"; _run l "$L" --state-dir "$W/fl" "$@"
  fi
  for t in r l; do touch "$_tmp/$t.log"; $PY "$TESTS/norm.py" <"$_tmp/$t.log" >"$_tmp/$t.lognorm"; done
  listing "$W/fr" >"$_tmp/r.ls"; listing "$W/fl" >"$_tmp/l.ls"
  if cmp -s "$_tmp/r.out" "$_tmp/l.out" && cmp -s "$_tmp/r.err" "$_tmp/l.err" && cmp -s "$_tmp/r.rc" "$_tmp/l.rc" \
     && cmp -s "$_tmp/r.lognorm" "$_tmp/l.lognorm" && cmp -s "$_tmp/r.ls" "$_tmp/l.ls"; then ok "$name (exit $(cat "$_tmp/r.rc"))"
  else no "$name" "$(echo "exit rust=$(cat "$_tmp/r.rc") stl=$(cat "$_tmp/l.rc")"; diff "$_tmp/r.out" "$_tmp/l.out" | head -${DIFF_LINES:-8}; diff "$_tmp/r.err" "$_tmp/l.err" | head -4; diff "$_tmp/r.lognorm" "$_tmp/l.lognorm" | head -6; diff "$_tmp/r.ls" "$_tmp/l.ls")"; fi
}

quiet() { "$@" >/dev/null 2>&1; }

# temporaries DIR: names of the fresh-* instances that have files in DIR
temporaries() { ls "$1" 2>/dev/null | sed -nE 's/^(fresh-[0-9]+-[0-9]+)\..*/\1/p' | sort -u; }

# stop_kept DIR: stop the kept temporary instances in DIR (stop deletes their files)
stop_kept() { local n; for n in $(temporaries "$1"); do "$R" --state-dir "$1" -i "$n" stop --force >/dev/null 2>&1; done; }

stub() { local src=${2//\'/\'\'}; "$R" -i "$1" eval "StLiveCommands compile: '$src' classified: 'stub'" | grep -q '"ok":true' || echo "stub failed: $2"; }

# ------------------------------------------------------------------------------------------------ usage and arguments

both_exit 2 test run --timeout abc X
both_exit 2 test run --timeout -5 X
both_exit 2 test run --bogus X
both_exit 2 test run --load TrDemo X
both_exit 2 test run --repository tonel:///x X
both_exit 2 test run --group Tests X
both_exit 2 test run --keep X
both_exit 2 test run --load-timeout 5 X
both_exit 2 test run --pharo 14 X
both_exit 2 test run --fresh --pharo 99999999999 --load A --repository B
both_exit 2 test run --fresh --load -x --repository B
both_exit 2 test run --fresh --load A --repository
both_exit 2 test run --skips-fail --skips-fail X
both_exit 2 test run --timeout 5 --timeout=6 X
both_exit 2 test run --fresh --fresh --load A --repository B
both_exit 2 test run --fresh --load=A --load B --repository B
both_exit 2 test run --fresh --keep --keep --load A --repository B
both_exit 2 test run --keep-sessions X --keep-sessions
both_exit 2 test run --fresh --load A --repository B --pharo 13 --pharo 14
both -i testrun-none test run
both_log -i testrun-none test run
both -i testrun-none test run --fresh
both -i testrun-none test run --fresh --load TrDemo
both -i testrun-none test run --fresh --repository tonel:///x --keep
both_log -i testrun-none test run --fresh --load TrDemo --timeout 5 X
both -i testrun-none --pretty test run --fresh --repository tonel:///x
both -i testrun-none --text test run

# ------------------------------------------------------------------------------------------------ instance not running

both -i testrun-none test run TrDemoTest
both_log -i testrun-none test run TrDemoTest 'A>>b'
both -i testrun-none test run 'TrDemo*'
both_log -i testrun-none test run 'TrDemo*' X
both_log -i testrun-none --tag t1 test run --skips-fail 'TrDemo?' X

# ------------------------------------------------------------------------------------------------ testrun-w: TrDemo loaded

start_rust_instance testrun-w
"$R" -i testrun-w load TrDemo --repository "tonel://$W/trdemo" | grep -q '"ok":true' || echo "loading TrDemo into testrun-w failed"

both -i testrun-w test run TrDemo-Tests
both -i testrun-w test run TrDemoTest
both -i testrun-w test run 'TrDemoTest>>testPass'
both -i testrun-w test run 'TrDemoTest>>testFail'
both -i testrun-w test run TrDemoOtherTest 'TrDemoTest>>testSkip'
both -i testrun-w test run --skips-fail TrDemoOtherTest 'TrDemoTest>>testSkip'
both -i testrun-w test run --skips-fail TrDemoOtherTest
both -i testrun-w test run --skips-fail TrDemoTest
both -i testrun-w test run 'TrDemo*'
both -i testrun-w test run 'trdemo-?xtra-tests'
both -i testrun-w test run 'TrDemoO*'
both -i testrun-w test run 'TrDemo-*-Tests' TrDemoOtherTest 'TrDemo-*-Tests'
both -i testrun-w test run TrDemo-Tests TrDemoTest TrDemo-Tests
both -i testrun-w test run 'Tr*Other*' '*OtherTest' TrDemoOtherTest
both -i testrun-w test run 'TrNothing*'
both -i testrun-w test run TrDemoOtherTest 'TrNothing?'
both -i testrun-w test run 'TrDemo' 'TrDemo-Test?'
both -i testrun-w test run 'TrDemoTest>>test*'
both -i testrun-w test run NoSuchTargetXyz
both -i testrun-w test run TrDemoOtherTest NoSuchTargetXyz
both -i testrun-w test run -- TrDemoOtherTest
both -i testrun-w test run --timeout 300 TrExtraTest
both -i testrun-w test run --timeout 5000 TrExtraTest
both -i testrun-w test run --keep-sessions TrDemoTest
both -i testrun-w test run --discard-sessions TrDemoTest
both -i testrun-w test run --keep-sessions --discard-sessions TrDemoTest
both -i testrun-w --pretty test run TrDemoTest
both -i testrun-w --pretty test run 'TrNothing*'
both -i testrun-w --text test run TrDemoTest
both -i testrun-w --text test run --skips-fail 'TrDemo-Te*'
both -i testrun-w --text test run 'TrNothing*'
both_log -i testrun-w test run TrDemoTest
both_log -i testrun-w test run 'TrDemo*' 'TrDemoOtherTest>>testAlsoPasses'
both_log -i testrun-w test run --skips-fail 'TrDemoTest>>testSkip'
both_log -i testrun-w test run 'TrNothing*'
both_log -i testrun-w --tag x test run 'TrDemoTest>>testPass' NoSuchTargetXyz
both_log -i testrun-w test run "$(printf 'TrDemo  Other\tTest %.0s' 1 2 3 4 5 6)"

# ------------------------------------------------------------------------------------------------ testrun-s: stubbed answers

start_rust_instance testrun-s
stub testrun-s "cmdTestNames: args
	^ self fail: 'stubbed' message: 'test.names fails here'"
both -i testrun-s test run 'A*'
both_log -i testrun-s test run 'A*' B
stub testrun-s "cmdTestNames: args
	^ Dictionary new at: 'ok' put: false; yourself"
both -i testrun-s test run 'A*'
stub testrun-s "cmdTestNames: args
	^ self ok: (self m: { 'packages' -> { self m: { 'name' -> 'Ab-Tests'. 'test_classes' -> 2 }. self m: { 'name' -> 42. 'test_classes' -> 1 }. self m: { 'name' -> 'Ac-Tests'. 'test_classes' -> 1.5 }. self m: { 'name' -> 'Ad-Tests' }. self m: { 'name' -> 'Ae-Tests'. 'test_classes' -> -1 }. 'x' }. 'test_classes' -> { 'AxTest'. 7. nil. 'AbTest' } })"
both -i testrun-s test run 'A*'
both -i testrun-s test run 'a?-tests' 'ax*'
both -i testrun-s test run 'Ac*'
stub testrun-s "cmdTestNames: args
	^ self ok: (self m: { 'packages' -> 'none'. 'test_classes' -> nil })"
both -i testrun-s test run 'A*'
stub testrun-s "cmdTestNames: args
	^ self ok: 'not an object'"
both -i testrun-s test run 'A*'
# test.run answers
stub testrun-s "cmdTestRun: args
	^ self ok: (self m: { 'targets' -> 'first'. 'ran' -> 2. 'passed' -> 1. 'failed' -> 0. 'skipped' -> 1. 'echo' -> args })"
both -i testrun-s test run X Y X
both -i testrun-s test run --skips-fail --timeout 7 --keep-sessions --discard-sessions X
both_log -i testrun-s test run --skips-fail X
stub testrun-s "cmdTestRun: args
	^ self ok: (self m: { 'ran' -> 2.0. 'failed' -> 1.0. 'skipped' -> 2.5 })"
both -i testrun-s test run --skips-fail X
stub testrun-s "cmdTestRun: args
	^ self ok: (self m: { 'ran' -> 'two'. 'failed' -> 0. 'skipped' -> 3 })"
both -i testrun-s test run --skips-fail X
both -i testrun-s test run X
stub testrun-s "cmdTestRun: args
	^ self ok: nil"
both -i testrun-s test run X
both -i testrun-s --text test run X
stub testrun-s "cmdTestRun: args
	^ Dictionary new at: 'ok' put: true; yourself"
both -i testrun-s test run --skips-fail X
stub testrun-s "cmdTestRun: args
	^ self fail: 'stubbed' message: 'test.run fails here'"
both -i testrun-s test run X
both_log -i testrun-s test run --skips-fail 'X>>y'

# ------------------------------------------------------------------------------------------------ fresh runs

if [ "${TESTRUN_FRESH:-1}" = 1 ]; then
  T="tonel://$W"
  fresh test run --fresh --load TrDemo --repository "$T/trdemo"
  NAME="fresh --pretty: default targets from the group Tests" FRESH_LOG=0 fresh --pretty test run --fresh --load TrDemo --repository "$T/trdemo"
  NAME="fresh --text" FRESH_LOG=0 fresh --text test run --fresh --load TrDemo --repository "$T/trdemo" --discard-sessions
  fresh test run --fresh --load TrDemo --repository "$T/trdemo" 'TrDemo-*-Tests' 'TrDemoOther?est' --timeout 5000 --keep-sessions
  fresh test run --fresh --load TrDemo --repository "$T/trdemo" 'TrNothing*'
  fresh test run --fresh --load TrDemo --repository "$T/trdemo" --group Core
  fresh test run --fresh --load TrDemo --repository "$T/trdemo" --group Core --group Tests --skips-fail
  fresh test run --fresh --load TrSfx --repository "$T/trsfx"
  fresh test run --fresh --load TrSfx --repository "$T/trsfx" --skips-fail
  fresh test run --fresh --load TrNone --repository "$T/trnone"
  fresh test run --fresh --load TrBad --repository "$T/trbad"
  fresh test run --fresh --load TrUndecl --repository "$T/trundecl" TrUndeclThing
  fresh test run --fresh --load TrDemo --repository "tonel://$W/does-not-exist"
  # Hold the baseline open long enough to make the timeout independent of load speed.
  baseline "$W/trslow" TrSlow "        (Delay forSeconds: 10) wait.
        spec package: 'TrSlow-Tests'"
  cls "$W/trslow" TrSlow-Tests TrSlowTest TestCase 'testPass|self assert: true'
  timeout_dir="$W/load-timeout"
  _run l "$L" --state-dir "$timeout_dir" test run --fresh --load TrSlow --repository "$T/trslow" --load-timeout 500
  check "fresh load timeout exits 6" [ "$(cat "$_tmp/l.rc")" = 6 ]
  check "fresh load timeout reports load_failed with a timeout" \
    jq -e '.ok == false and .error.code == "load_failed" and .error.load_error.kind == "timeout"' "$_tmp/l.out.raw"
  check "fresh load timeout removes the temporary image" [ -z "$(temporaries "$timeout_dir")" ]
  fresh test run --fresh --load TrStub --repository "$T/trstub"
  fresh test run --fresh --load TrStub --repository "$T/trstub" TrStubTest
  fresh test run --fresh --load TrSfx --repository "$T/trsfx" --pharo 14 'TrSfx-Tests'
  fresh test run --fresh --load TrSfx --repository "$T/trsfx" --pharo 12
  NAME="fresh --pharo 12 --text" FRESH_LOG=0 fresh --text test run --fresh --load TrSfx --repository "$T/trsfx" --pharo 12

  # --keep: the instance stays running, marked temporary and kept; stop deletes its files
  fresh test run --fresh --keep --load TrDemo --repository "$T/trdemo"
  kr=$(temporaries "$W/fr"); kl=$(temporaries "$W/fl")
  check "fresh --keep: one kept instance each" [ -n "$kr" -a -n "$kl" -a "$(echo "$kr" | wc -l)" -eq 1 -a "$(echo "$kl" | wc -l)" -eq 1 ]
  check "fresh --keep: the instance runs" quiet "$R" --state-dir "$W/fl" -i "$kl" ping
  check "fresh --keep: its config is marked like Rust's" [ "$(sed -E 's/fresh-[0-9]+-[0-9]+/N/g; s#/fr/#/F/#' "$W/fr/$kr.config.json")" = "$(sed -E 's/fresh-[0-9]+-[0-9]+/N/g; s#/fl/#/F/#' "$W/fl/$kl.config.json")" ]
  check "fresh --keep: config has temporary and kept" grep -q '"temporary":true,"kept":true' "$W/fl/$kl.config.json"
  check "fresh --keep: the instance's owner is the launcher (pid in its name)" [ -n "$(echo "$kl" | sed -nE 's/^fresh-([0-9]+)-.*/\1/p')" ]
  NAME="fresh --keep: debug list in the kept instance" both --state-dir "$W/fl" -i "$kl" debug list
  stop_kept "$W/fr"; stop_kept "$W/fl"
  check "fresh --keep: stop removes the kept instance" [ -z "$(temporaries "$W/fr")$(temporaries "$W/fl")" ]
  # --keep and a failed load: kept as well (Rust's end with keep)
  fresh test run --fresh --keep --load TrBad --repository "$T/trbad"
  check "fresh --keep with a failed load: the instance is kept" [ -n "$(temporaries "$W/fl")" ]
  stop_kept "$W/fr"; stop_kept "$W/fl"
  NAME="fresh --keep --pretty: no default targets" FRESH_LOG=0 fresh --pretty test run --fresh --keep --load TrNone --repository "$T/trnone"
  stop_kept "$W/fr"; stop_kept "$W/fl"
  # a relative state directory (as the user gives it)
  (cd "$W" && "$R" --state-dir fr test run --fresh --load TrSfx --repository "$T/trsfx" >"$_tmp/rel.r" 2>&1; echo "rc=$?" >>"$_tmp/rel.r")
  (cd "$W" && "$L" --state-dir fl test run --fresh --load TrSfx --repository "$T/trsfx" >"$_tmp/rel.l" 2>&1; echo "rc=$?" >>"$_tmp/rel.l")
  check "fresh with a relative --state-dir" cmp -s <($PY "$TESTS/norm.py" <"$_tmp/rel.r") <($PY "$TESTS/norm.py" <"$_tmp/rel.l")
  check "fresh: nothing left behind" [ -z "$(temporaries "$W/fr")$(temporaries "$W/fl")" ]
fi

# ------------------------------------------------------------------------------------------------ interrupt

# kill_image PID NAME: kill a temporary image that is still running (only when that pid runs NAME's image)
kill_image() { [ -n "$1" ] && ps -o command= -p "$1" 2>/dev/null | grep -q "$2.image" && kill -9 "$1"; return 0; }

# dfl PROGRAM ARGS... &: run it with SIGINT at its default action (a background job of a script ignores SIGINT); the
# exec keeps $! the program's pid
dfl() { exec $PY -c 'import os, signal, sys; signal.signal(signal.SIGINT, signal.SIG_DFL); os.execvp(sys.argv[1], sys.argv[1:])' "$@"; }

# interrupt SIGNAL [ARGS...]: start a fresh run of TrHang through the launcher, send SIGNAL to it once the
# temporary instance answers; the launcher exits with 128+n, the instance must be gone and its files deleted.
interrupt() {
  local sig=$1 want=$2; shift 2
  local dir="$W/fi-$sig" pid n i inst vmpid
  rm -rf "$dir"; mkdir -p "$dir"; rm -f "$_tmp/int.log"
  dfl "$L" --state-dir "$dir" --log "$_tmp/int.log" test run --fresh --load TrHang --repository "tonel://$W/trhang" --timeout 60000 "$@" \
    >"$_tmp/int.out" 2>"$_tmp/int.err" </dev/null &
  pid=$!
  for i in $(seq 1 600); do
    inst=$(temporaries "$dir")
    [ -n "$inst" ] && "$R" --state-dir "$dir" -i "$inst" ping >/dev/null 2>&1 && break
    sleep 0.1
  done
  vmpid=$(cat "$dir/$inst.pid" 2>/dev/null)
  sleep 2   # load and run under way
  kill -"$sig" "$pid"
  wait "$pid"; local rc=$?
  check "interrupt $sig $*: launcher exits $want" [ "$rc" = "$want" ]
  check "interrupt $sig $*: nothing on stderr (as Rust)" [ ! -s "$_tmp/int.err" ]
  # checked right after the exit, as with Rust (end() stops and deletes before process::exit)
  check "interrupt $sig $*: the temporary instance's files are deleted" [ -n "$inst" -a -z "$(temporaries "$dir")" ]
  check "interrupt $sig $*: the temporary image process is gone" [ -n "$vmpid" ] && ! kill -0 "$vmpid" 2>/dev/null
  kill_image "$vmpid" "$inst"   # in case it is not
  # Rust for comparison: it prints the interrupted answer itself and also deletes the instance
  rm -rf "$dir"; mkdir -p "$dir"
  rm -f "$_tmp/int.rlog"
  dfl "$R" --state-dir "$dir" --log "$_tmp/int.rlog" test run --fresh --load TrHang --repository "tonel://$W/trhang" --timeout 60000 "$@" \
    >"$_tmp/int.rout" 2>"$_tmp/int.rerr" </dev/null &
  pid=$!
  for i in $(seq 1 600); do
    inst=$(temporaries "$dir")
    [ -n "$inst" ] && "$R" --state-dir "$dir" -i "$inst" ping >/dev/null 2>&1 && break
    sleep 0.1
  done
  sleep 2
  vmpid=$(cat "$dir/$inst.pid" 2>/dev/null)
  kill -"$sig" "$pid"; wait "$pid"; rc=$?
  check "interrupt $sig $* (Rust): exits $want, its files deleted" [ "$rc" = "$want" -a -z "$(temporaries "$dir")" ]
  kill_image "$vmpid" "$inst"
  # the same answer on stdout, the same stderr and the same call log line (fresh names, state dirs, durations normalised)
  check "interrupt $sig $*: stdout as Rust's" cmp -s <(sed "s#$W/fi-$sig#D#g" "$_tmp/int.rout" | $PY "$TESTS/norm.py") <(sed "s#$W/fi-$sig#D#g" "$_tmp/int.out" | $PY "$TESTS/norm.py")
  check "interrupt $sig $*: stderr as Rust's" cmp -s "$_tmp/int.rerr" "$_tmp/int.err"
  check "interrupt $sig $*: call log as Rust's" cmp -s <($PY "$TESTS/norm.py" <"$_tmp/int.rlog") <($PY "$TESTS/norm.py" <"$_tmp/int.log")
}
[ "${TESTRUN_INT:-1}" = 1 ] && interrupt TERM 143
[ "${TESTRUN_INT:-1}" = 1 ] && interrupt INT 130 --keep

# ------------------------------------------------------------------------------------------------ unit tests of testrun.rs

# Rust's #[test]s of src/testrun.rs, evaluated on the port in the control image (its debug port: instance ctl).
if [ "${TESTRUN_UNIT:-1}" = 1 ]; then
  if ! "$R" -i ctl ping >/dev/null 2>&1; then
    "$L" ctl stop >/dev/null 2>&1
    STL_DEBUG_PORTFILE="$STLIVE_DIR/ctl.port.json" "$L" ctl status >/dev/null
  fi
  cat >"$_tmp/unit.st" <<'ST'
| T L fails check names json |
T := Smalltalk globals at: #StlCmdTestRun.
L := Smalltalk globals at: #StlLifecycle.
json := [ :s | (Smalltalk globals at: #StlJson) read: s ].
fails := OrderedCollection new.
check := [ :label :actual :expected | actual = expected ifFalse: [ fails add: label , ': got ' , actual printString ] ].
"glob_matches_names_case_insensitively"
#( #('Orbit-*-Tests' 'Orbit-Core-Tests' true) #('orbit-*-tests' 'Orbit-Web-Tests' true) #('Orbit-*-Tests' 'Orbit-Core' false)
   #('Orbit-?ore-Tests' 'Orbit-Core-Tests' true) #('Orbit-?-Tests' 'Orbit-Core-Tests' false) #('*Test' 'OrbitStrayTest' true)
   #('*' '' true) #('a*b*c' 'aXXbYYc' true) #('a*b*c' 'aXXbYY' false) #('*-*-*' 'a-b-c-d' true) #('Foo' 'Foo' true)
   #('Foo' 'Foo2' false) #('?' '' false) ) do: [ :c |
	check value: 'glob ' , c first , ' ' , c second value: (T glob: c first matches: c second) value: c third ].
"only_patterns_without_selector_are_globs"
#( #('Orbit-*-Tests' true) #('Foo?' true) #('Plain-Tests' false) #('Foo>>test*' false) ) do: [ :c |
	check value: 'is_glob ' , c first value: (T isGlob: c first) value: c second ].
names := { { 'Orbit-Core' -> 0. 'Orbit-Core-Tests' -> 4. 'Orbit-Web-Tests' -> 2. 'Other-Tests' -> 1 }. #('OrbitStrayTest' 'Unrelated') }.
"expansion_keeps_target_order_and_each_name_once"
[ | r | r := T expand: #('Orbit-*-Tests' 'Other-Tests' 'Orbit-Web-Tests') names: names.
  check value: 'expansion order' value: r first value: #('Orbit-Core-Tests' 'Orbit-Web-Tests' 'Other-Tests').
  check value: 'expansion map' value: (r second at: 'Orbit-*-Tests') value: #('Orbit-Core-Tests' 'Orbit-Web-Tests').
  check value: 'expansion literal not in map' value: (r second includesKey: 'Other-Tests') value: false ] value.
"a_pattern_also_matches_test_class_names"
check value: 'class names' value: (T expand: #('Orbit*') names: names) first value: #('Orbit-Core-Tests' 'Orbit-Web-Tests' 'OrbitStrayTest').
"literal_targets_pass_through_without_a_name_list"
[ | r | r := T expand: #('Foo>>bar' 'Plain') names: { #(). #() }.
  check value: 'literal' value: r first value: #('Foo>>bar' 'Plain').
  check value: 'literal map' value: r second isEmpty value: true ] value.
"a_pattern_matching_nothing_is_an_error_with_the_pattern"
#( 'Nope-*' 'Orbit-Cor?' ) do: [ :p |
	check value: 'no match ' , p
		value: ([ T expand: { p } names: names. nil ] on: Error do: [ :e | e return: { e code. e extra at: 'pattern' } ])
		value: { 'no_tests_matched'. p } ].
"default_targets_are_the_tests_group_or_the_added_test_packages"
[ | added | added := #('Orbit-Core' 'Orbit-Core-Tests' 'Orbit-Web-Tests' 'Other-Tests-Support').
  check value: 'default no group' value: (T defaultTargets: nil added: added) value: #( #('Orbit-Core-Tests' 'Orbit-Web-Tests') 'packages the load added that end in -Tests' ).
  check value: 'default nothing' value: (T defaultTargets: nil added: #('Orbit')) first value: #().
  check value: 'default group' value: (T defaultTargets: (json value: '{"packages": ["Orbit-Core", "Orbit-Checks"], "test_packages": ["Orbit-Checks"]}') added: added)
	value: #( #('Orbit-Checks') 'group Tests of the baseline' ).
  check value: 'default unloaded group' value: (T defaultTargets: (json value: '{"packages": ["Orbit-Checks"], "test_packages": []}') added: added) first
	value: #('Orbit-Core-Tests' 'Orbit-Web-Tests') ] value.
"a_run_that_took_place_says_whether_it_passed"
[ | cli green red none |
  cli := (Smalltalk globals at: #StlCli) new setControl: nil connection: nil.
  green := json value: '{"ok": true, "result": {"ran": 3, "passed": 3, "failed": 0, "skipped": 0}}'.
  T setOutcome: green cli: cli.
  check value: 'outcome passed' value: ((green at: 'result') at: 'outcome') value: 'passed'.
  red := json value: '{"ok": true, "result": {"ran": 3, "passed": 2, "failed": 1, "skipped": 0}}'.
  T setOutcome: red cli: cli.
  check value: 'outcome failed' value: { red at: 'ok'. (red at: 'result') at: 'outcome' } value: #(true 'failed').
  none := json value: '{"ok": false, "error": {"code": "no_tests_matched"}}'.
  T setOutcome: none cli: cli.
  check value: 'no outcome' value: (T dig: #('result' 'outcome') in: none) value: nil ] value.
"names_are_read_from_the_image_answer"
[ | n | n := T testNamesFrom: (json value: '{"packages": [{"name": "A-Tests", "test_classes": 2}, {"name": "A", "test_classes": 0}], "test_classes": ["ATest"]}').
  check value: 'names packages' value: (n first collect: [ :a | { a key. a value } ]) asArray value: #( #('A-Tests' 2) #('A' 0) ).
  check value: 'names classes' value: n second asArray value: #('ATest') ] value.
"a_clean_load_is_no_problem"
check value: 'clean load' value: (T loadProblem: 'Orbit' response: (json value: '{"ok": true, "result": {"loaded": {"warnings": [], "undeclared": []}}}')) value: nil.
check value: 'warned load' value: (T loadProblem: 'Orbit' response: (json value: '{"ok": true, "result": {"loaded": {"warnings": [{"message": "Undeclared variable: x", "count": 1}]}}}'))
	value: 'Loading Orbit reported 1 warning(s), first: Undeclared variable: x'.
check value: 'failed load' value: (T loadProblem: 'Orbit' response: (json value: '{"ok": false, "error": {"code": "exception", "message": "boom"}}')) value: 'Loading Orbit failed: boom'.
"an_undeclared_name_is_a_load_problem_that_names_it"
check value: 'undeclared' value: (T loadProblem: 'Orbit' response: (json value: '{"ok": true, "result": {"loaded": {"warnings": [], "undeclared": [{"name": "NoSuchThingXyz", "methods": ["Thing>>answer"], "method_count": 1}], "undeclared_count": 1}}}'))
	value: 'Loading Orbit left 1 undeclared name(s): NoSuchThingXyz (first used by Thing>>answer)'.
check value: 'undeclared empty' value: (T loadProblem: 'Orbit' response: (json value: '{"ok": true, "result": {"loaded": {"warnings": [], "undeclared": [], "undeclared_count": 0}}}')) value: nil.
"undeclared_names_in_a_load_problem_are_at_most_five"
check value: 'undeclared five' value: (T loadProblem: 'Orbit' response: (json value: '{"ok": true, "result": {"loaded": {"undeclared": [', (', ' join: ((1 to: 6) collect: [ :i | '{"name": "N', i printString, '", "methods": ["A>>b"], "method_count": 1}' ])), '], "undeclared_count": 6}}}'))
	value: 'Loading Orbit left 6 undeclared name(s): N1, N2, N3, N4, N5, ... (first used by A>>b)'.
"more edges: a count larger than the list, names that are not strings, no methods"
check value: 'undeclared count' value: (T loadProblem: 'O' response: (json value: '{"ok": true, "result": {"loaded": {"undeclared": [{"name": 3}, {"name": "B", "methods": []}], "undeclared_count": 2}}}'))
	value: 'Loading O left 2 undeclared name(s): B, ... (first used by ?)'.
check value: 'warning without message' value: (T loadProblem: 'O' response: (json value: '{"ok": true, "result": {"loaded": {"undeclared": "x", "warnings": [7, {"message": "m"}]}}}'))
	value: 'Loading O reported 2 warning(s), first: ?'.
check value: 'failed without message' value: (T loadProblem: 'O' response: (json value: '{"ok": "yes"}')) value: 'Loading O failed: unknown error'.
"the_owner_of_a_temporary_instance_is_the_pid_in_its_name"
#( #('fresh-4242-1700000000000' 4242) #('default' nil) #('fresh-x-1' nil) #('fresh-' nil) ) do: [ :c |
	check value: 'owner ' , c first value: (L ownerPid: c first) value: c second ].
"a_temporary_instance_is_orphaned_when_nobody_can_use_it"
#( #(true false true true false) #(true false true false true) #(true true true false false) #(true true false true true)
   #(true false false true true) #(false false false false false) ) do: [ :c |
	check value: 'orphaned ' , c printString value: (L orphanedTemporary: c first kept: c second instanceAlive: c third ownerAlive: c fourth) value: c fifth ].
"test_run_arguments_carry_the_targets"
check value: 'test args' value: ((Smalltalk globals at: #StlJson) string: (T testArgs: #('A-Tests') timeout: nil keepSessions: false discardSessions: false)) value: '{"targets":["A-Tests"]}'.
check value: 'test args all' value: ((Smalltalk globals at: #StlJson) string: (T testArgs: #('A') timeout: 500 keepSessions: true discardSessions: false)) value: '{"targets":["A"],"timeout":500,"keep_sessions":true}'.
"the_socket_budget_covers_a_large_run"
check value: 'budget default' value: (T readTimeoutMs: nil) value: 615000.
check value: 'budget 60s' value: (T readTimeoutMs: 60000) value: 1215000.
fails isEmpty ifTrue: [ 'UNIT OK' ] ifFalse: [ String lf join: fails ]
ST
  "$R" -i ctl eval --timeout 60000 --file "$_tmp/unit.st" >"$_tmp/unit.out" 2>&1
  if grep -q 'UNIT OK' "$_tmp/unit.out"; then ok "unit tests of testrun.rs (glob, expansion, default targets, load_problem, owner_pid, orphaned, args, budget)"
  else no "unit tests of testrun.rs" "$(head -c 2000 "$_tmp/unit.out")"; fi
fi

# the work images of this script are stopped by lib.sh; the fresh state directories are under $_tmp
summary
