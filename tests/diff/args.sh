#!/bin/bash
# Differential checks for the command-line reading (theme "args"): clap's help and version output, global options
# per command level, option values that look like options, flag words in value positions, clap's value parsers
# (PathBuf not empty, u32 range), repeatable options and hyphen values. Most checks need no work image: they end in
# help, a usage error or not_running. Work-image names used: fa*.
. "$(dirname "$0")/lib.sh"

# clap prints the file name of argv[0] in its usage lines; the installed binary is called stlive.
mkdir -p "$_tmp/bin" "$_tmp/home" "$_tmp/logs"
ln -sf "$R" "$_tmp/bin/stlive"
R=$_tmp/bin/stlive
HOME_TMP=$_tmp/home   # init checks never touch ~/.stlive
# `stlive` or a group alone prints the help on stderr, but only when no global option comes from the environment
# (clap counts STLIVE_DIR & co. as given arguments; then it is a usage error).
both_bare() { local d=$STLIVE_DIR; unset STLIVE_DIR; both "$@"; export STLIVE_DIR=$d; }

echo "== version (findings 6, 29)"
both --version
both -V
both --version ping
both -Vx
both -V=1
both_exit 2 ping --version
both_exit 2 ping -V
both_exit 2 --version=1

echo "== help texts of every command path (findings 6, 27)"
both --help
both -h
both help
NAME='(no command): help on stderr' both_bare
both_exit 2                            # STLIVE_DIR set: a usage error
paths=$("$R" --help | awk '/^Commands:/{f=1;next} /^$/{f=0} f{print $1}' | grep -v '^help$')
for p in $paths; do
  subs=$("$R" "$p" --help | awk '/^Commands:/{f=1;next} /^$/{f=0} f{print $1}' | grep -v '^help$')
  NAME="$p --help" both "$p" --help
  NAME="help $p" both help "$p"
  if [ -n "$subs" ]; then
    NAME="$p (bare: help on stderr)" both_bare "$p"
    NAME="$p (bare, STLIVE_DIR set)" both_exit 2 "$p"
    NAME="$p help help" both "$p" help help
    for s in $subs; do
      NAME="$p $s --help" both "$p" "$s" --help
      NAME="$p $s -h" both "$p" "$s" -h
      NAME="help $p $s" both help "$p" "$s"
      NAME="$p help $s" both "$p" help "$s"
    done
  fi
done
both help help
NAME='empty STLIVE_INSTANCE is the instance empty' STLIVE_INSTANCE= both ping
NAME='empty STLIVE_DIR: usage' STLIVE_DIR= both_exit 2 ping
NAME='empty STLIVE_LOG: usage' STLIVE_LOG= both_exit 2 ping
NAME='empty STLIVE_LOG and --log: usage' STLIVE_LOG= both_exit 2 --log "$_tmp/logs/e.log" ping
NAME='empty STLIVE_DIR: help still works' STLIVE_DIR= both ping --help
NAME='empty STLIVE_PRINT_LIMIT: usage' STLIVE_PRINT_LIMIT= both_exit 2 eval 1
NAME='bad STLIVE_PRINT_LIMIT: usage' STLIVE_PRINT_LIMIT=abc both_exit 2 eval 1
NAME='bad STLIVE_PRINT_LIMIT, --print-limit given' STLIVE_PRINT_LIMIT=abc both eval --print-limit 5 1
NAME='empty STLIVE_VM, --vm given' STLIVE_VM= both start --vm x --pharo 99
NAME='empty STLIVE_VM: usage' STLIVE_VM= both_exit 2 start --pharo 99
NAME='help with env values' STLIVE_INSTANCE=fa-env STLIVE_LOG=/x/y.log STLIVE_TAG='a b' STLIVE_PRINT_LIMIT=7 both eval --help
NAME='start help with env values' STLIVE_VM=/v STLIVE_IMAGE= both start --help

echo "== where help counts"
both list --help
both help list
both -i fa1 obj -i fa2 show -i fa3 --help
both obj --pretty --help
both raw x --help
both raw x -h
both raw --help --
both eval --help --bogus
both eval -h -- x
both obj show - --help
both obj show x --help extra
both ping -hi
both eval x --file y --help
both test run --load x --help
both init --vm x --help
both --help bogus
both -V --help
both --help -V
both --instance= --help
both -i= --help
both attach --pid=-1 --help
both eval -- --help                   # after '--' it is code (not_running)
both obj show -- --help
both_exit 2 eval --bogus --help
both_exit 2 eval a b --help
both_exit 2 obj show x y --help
both_exit 2 eval --in --help
both_exit 2 -i --help ping
both_exit 2 --log --help
both_exit 2 --help=foo
both_exit 2 ping --help=foo
both_exit 2 obj show --limit abc --help
both_exit 2 obj show --limit 1 --limit 2 --help
both_exit 2 obj show --pretty=1 --help
both_exit 2 --pretty --pretty --help
both_exit 2 -i fa1 -i fa2 --help
both_exit 2 help bogus
both_exit 2 help obj bogus
both_exit 2 help ping extra
both_exit 2 help obj show extra
both_exit 2 help help help
both_exit 2 help --help
both_exit 2 help -i x ping
both_exit 2 obj help --help
both_exit 2 bogus --help
both_exit 2 obj bogus --help
both_exit 2 obj --pretty
both_exit 2 --pretty
both_exit 2 -i fa1
both_exit 2 obj -- show
both_exit 2 -i fa1 -- ping
both_exit 2 ping -ih -x
both ping -ifah

echo "== global options: last level wins, once per level, values (finding 4)"
both --instance fa1 ping -i fa2
both -i fa1 ping --instance fa2
both -i fa1 obj -i fa2 show x
both -i fa1 obj show -i fa2 x
both -i fa1 obj -i fa2 show -i fa3 x
both obj -i fa2 show x
both --state-dir "$_tmp/A" obj --state-dir "$_tmp/B" show x
both --pretty ping --pretty -i fa1
both --text obj --text show x -i fa1
both -ifa1 ping
both -i=fa1 ping
both --instance=fa1 ping
both_exit 2 -i fa1 -i fa2 ping
both_exit 2 -i fa1 --instance fa2 ping
both_exit 2 ping -i fa1 -i fa2
both_exit 2 --pretty --pretty -i fa1 ping
both_exit 2 --text --text -i fa1 ping
both_exit 2 --tag a --tag b -i fa1 ping
both_exit 2 --log "$_tmp/logs/a" --log "$_tmp/logs/b" -i fa1 ping
both_exit 2 -i --pretty ping
both_exit 2 --log --pretty -i fa1 ping
both_exit 2 --state-dir= -i fa1 ping
both_exit 2 --link -i fa1 ping
both_exit 2 --fresh-conn -i fa1 ping
check 'no log file named --pretty' test ! -e ./--pretty
NAME='STL_LINK is not an option of the Rust CLI' STL_LINK=1 both -i fa1 ping

echo "== start --vm-arg takes a value that looks like an option (findings 5, 57)"
# --pharo 99: both stop at the template check, before a VM starts
log_pair() {  # log_pair NAME ARGS...: same output and exit code, and the same log line (without time and duration)
  local name=$1; shift
  rm -f "$_tmp/logs/r.log" "$_tmp/logs/l.log"
  _run r "$R" --log "$_tmp/logs/r.log" "$@"; _run l "$L" --log "$_tmp/logs/l.log" "$@"
  local lr ll
  lr=$(python3 -I -c 'import json,sys; [print({k:v for k,v in json.loads(l).items() if k not in ("ts","duration_ms")}) for l in open(sys.argv[1])]' "$_tmp/logs/r.log" 2>&1)
  ll=$(python3 -I -c 'import json,sys; [print({k:v for k,v in json.loads(l).items() if k not in ("ts","duration_ms")}) for l in open(sys.argv[1])]' "$_tmp/logs/l.log" 2>&1)
  if cmp -s "$_tmp/r.out" "$_tmp/l.out" && cmp -s "$_tmp/r.err" "$_tmp/l.err" && cmp -s "$_tmp/r.rc" "$_tmp/l.rc" && [ "$lr" = "$ll" ]; then ok "$name"
  else no "$name" "exit rust=$(cat "$_tmp/r.rc") stl=$(cat "$_tmp/l.rc"); $(head -c 300 "$_tmp/l.out.raw")
rust log: $lr
stl log:  $ll"; fi
}
NAME='empty STLIVE_TAG' STLIVE_TAG= log_pair 'empty STLIVE_TAG in the log' ping
log_pair 'start --vm-arg -iX' -i fa4 start --pharo 99 --vm-arg -iX
log_pair 'start --vm-arg --text' -i fa4 start --pharo 99 --vm-arg --text
log_pair 'start --vm-arg --pretty' -i fa4 start --pharo 99 --vm-arg --pretty
log_pair 'start --vm-arg -iY --vm-arg y (instance default)' start --pharo 99 --vm-arg -ifa5 --vm-arg y
log_pair 'start --vm-arg --gui --vm-arg --log' -i fa4 start --pharo 99 --vm-arg --gui --vm-arg --log
log_pair 'start --vm-arg=--worker --vm-arg -h' -i fa4 start --pharo 99 --vm-arg=--worker --vm-arg -h
both_exit 2 -i fa4 start --pharo 99 --vm-arg
# a real start: the VM gets '-ifa7' and rejects it; the instance is fa6, not fa7
for who in r l; do
  if [ $who = r ]; then prog=$R; else prog=$L; fi
  "$prog" -i fa6 stop --force >/dev/null 2>&1
  "$prog" -i fa6 start --vm-arg -ifa7 >/dev/null 2>&1; echo $? >"$_tmp/$who.start.rc"
  ls "$STLIVE_DIR" | grep -q '^fa7\.' && echo yes >"$_tmp/$who.fa7" || echo no >"$_tmp/$who.fa7"
  ls "$STLIVE_DIR" | grep -q '^fa6\.' && echo yes >"$_tmp/$who.fa6" || echo no >"$_tmp/$who.fa6"
  "$R" -i fa6 stop --force >/dev/null 2>&1; "$R" -i fa7 stop --force >/dev/null 2>&1
  rm -f "$STLIVE_DIR"/fa6.* "$STLIVE_DIR"/fa7.*
done
check 'start --vm-arg -ifa7: same exit code' test "$(cat "$_tmp/r.start.rc")" = "$(cat "$_tmp/l.start.rc")"
check 'start --vm-arg -ifa7: no instance fa7 (stl)' test "$(cat "$_tmp/l.fa7")" = no
check 'start --vm-arg -ifa7: instance fa6 (as rust)' test "$(cat "$_tmp/r.fa6")" = "$(cat "$_tmp/l.fa6")"

echo "== flag words in value positions (finding 63)"
both_exit 2 test run --load --fresh Orbit --repository tonel:///nonexistent-fa
both_exit 2 test run --fresh --load-timeout --skips-fail 5 X
both_exit 2 test run --pharo --fresh 13 X
both_exit 2 test run --fresh --repository --keep-sessions tonel:///nonexistent-fa --load X
both_exit 2 test run --fresh --group --fresh X
both_exit 2 eval --in --full 1
both_exit 2 obj show --limit --raw 3 x

echo "== run/init option values (findings 36, 37, 38)"
both_exit 2 run --file ''
both_exit 2 run --prepare '' --eval 1
both_exit 2 run --load '' --eval 1
both_exit 2 run --load=  --eval 1
both_exit 2 run --load -x --eval 1
both_exit 2 run --package -x --eval 1
both_exit 2 run --pharo 4294967296 --eval 1
both_exit 2 run x --eval 1
STLIVE_HOME=$HOME_TMP both_exit 2 init --vm '' --image x
STLIVE_HOME=$HOME_TMP both_exit 2 init --vm x --image ''
STLIVE_HOME=$HOME_TMP both_exit 2 init --pharo 4294967296
rm -f "$_tmp/logs/p.log"
STLIVE_HOME=$HOME_TMP "$L" --log "$_tmp/logs/p.log" init --pharo 4294967296 >/dev/null 2>&1
check 'init --pharo 4294967296: no log line' test ! -e "$_tmp/logs/p.log"
NAME='init --pharo 4294967295 (in range)' STLIVE_HOME=$HOME_TMP both init --pharo 4294967295
both_exit 2 attach --port 65536
both_exit 2 attach --port 1 --pid 2147483648
both_exit 2 attach --port 1 --pid -1

echo "== ctl (only in the control image)"
check 'ctl status' sh -c "'$L' ctl status >/dev/null"

summary
