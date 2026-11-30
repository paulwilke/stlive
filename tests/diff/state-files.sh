#!/bin/bash
# Differential checks (Rust vs stl) of state files and children: pid/port/config files that
# are directories, the child environment (no shell between the control image and a child), the PATH search of a
# spawn, io::Error texts when the server sources cannot be written, the umask of init's sources links, removal of a
# temporary instance's files, clone's copy errors, and run's Instant overflow panic.
#   tests/diff/state-files.sh                  everything (about 1 min)
#   FIX2CMDS_SLOW=0 tests/diff/state-files.sh  skip the checks that need work images or a real VM
# Work image: fix2-cmds-c1 (clone). Everything else in state dirs and homes below a temporary directory.
. "$(dirname "$0")/lib.sh"
mkdir -p "$_tmp/w"
W=$(cd "$_tmp/w" && pwd)   # without the double slash of TMPDIR/: paths compare with the canonical ones
SLOW=${FIX2CMDS_SLOW:-1}
PY="python3 -I"
export NORM_EXTRA="thread 'main' \\([0-9]+\\)=>thread 'main' (TID)
run-[0-9]+-[0-9]+=>run-P-T
\\.tmp-[0-9]+=>.tmp-P
\\(pid [0-9]+\\)=>(pid N)
\"pid\":[0-9]+=>\"pid\":N
/private/var/=>/var/"

# both_in DIR_R DIR_L NAME ARGS...: like `both`, the Rust CLI run in DIR_R, stl in DIR_L (both written as D)
both_in() {
  local dr=$1 dl=$2 name=$3; shift 3
  (cd "$dr" && _run r "$R" "$@"); (cd "$dl" && _run l "$L" "$@")
  for t in out err; do sed "s#$dr#D#g" "$_tmp/r.$t" >"$_tmp/r.$t.n"; sed "s#$dl#D#g" "$_tmp/l.$t" >"$_tmp/l.$t.n"; done
  if cmp -s "$_tmp/r.out.n" "$_tmp/l.out.n" && cmp -s "$_tmp/r.err.n" "$_tmp/l.err.n" && cmp -s "$_tmp/r.rc" "$_tmp/l.rc"; then ok "$name"
  else no "$name" "$(echo "exit rust=$(cat "$_tmp/r.rc") stl=$(cat "$_tmp/l.rc")"; diff "$_tmp/r.out.n" "$_tmp/l.out.n" | head -8; diff "$_tmp/r.err.n" "$_tmp/l.err.n" | head -8)"; fi
}
# listing DIR: the entries below DIR (relative names, the target of each symlink), tmp-<pid> names normalised
listing() { (cd "$1" && find . -mindepth 1 | sort | while read -r f; do if [ -L "$f" ]; then echo "$f -> $(readlink "$f")"; else echo "$f"; fi; done) | sed -E 's/\.tmp-[0-9]+/.tmp-P/'; }
# modes DIR: name and ls-style mode of each entry (links not followed)
modes() { (cd "$1" && for f in $(ls -A | sort); do echo "$f $(stat -f %Sp "$f" 2>/dev/null || stat -c %A "$f")"; done); }
# perl (not sh) as a fake program: it keeps the environment it gets as it is
PERL=/usr/bin/perl

# ------------------------------------------------------------------ commands-1: pid, port or config file is a directory
echo "== a pid, port or config file that is a directory (read_to_string fails; the request must not hang)"
for t in r l; do mkdir -p "$W/d1$t/sd/fix2-cmds-a.pid" "$W/d1$t/sd/fix2-cmds-b.port.json" "$W/d1$t/sd/fix2-cmds-c.config.json"; done
both_in "$W/d1r" "$W/d1l" "stop --force: pid file is a directory" --state-dir sd -i fix2-cmds-a stop --force
both_in "$W/d1r" "$W/d1l" "ping: port file is a directory" --state-dir sd -i fix2-cmds-b ping
both_in "$W/d1r" "$W/d1l" "instances: config file is a directory" --state-dir sd instances
both_in "$W/d1r" "$W/d1l" "eval: port file is a directory (not_running)" --state-dir sd -i fix2-cmds-b eval 1
check "the directories stay, as in Rust" [ "$(listing "$W/d1r")" = "$(listing "$W/d1l")" ]

# ------------------------------------------------------------------ commands-3: PATH search of a spawn
echo "== start --vm NAME: the PATH search reports what Command::spawn reports"
for t in r l; do mkdir -p "$W/p3$t/bin"; printf '#!/bin/sh\nexit 0\n' >"$W/p3$t/bin/fakevm"; chmod 644 "$W/p3$t/bin/fakevm"
  printf '#!/bin/sh\nexit 0\n' >"$W/p3$t/cwdvm"; chmod 644 "$W/p3$t/cwdvm"; touch "$W/p3$t/x.image"; done
PATH="$W/p3r/bin:$PATH" both_in "$W/p3r" "$W/p3l" "start: a non-executable VM in PATH (Permission denied)" \
  --state-dir sd -i fix2-cmds-p start --vm fakevm --image x.image --pharo 14
PATH=":$PATH" both_in "$W/p3r" "$W/p3l" "start: an empty PATH entry is the working directory (non-executable ./cwdvm)" \
  --state-dir sd -i fix2-cmds-q start --vm cwdvm --image x.image --pharo 14
PATH="/nonexistent:$PATH" both_in "$W/p3r" "$W/p3l" "start: a VM found nowhere (No such file)" \
  --state-dir sd -i fix2-cmds-n start --vm fix2-cmds-novm --image x.image --pharo 14

# ------------------------------------------------------------------ commands-2: the environment of a child
echo "== the child gets the caller's environment unchanged (OLDPWD and _ kept, no PWD or SHLVL added)"
for t in r l; do mkdir -p "$W/e2$t"; touch "$W/e2$t/x.image"
  cat >"$W/e2$t/envvm" <<EOF
#!$PERL
open(my \$f, '>', "$W/e2$t/env.txt"); print \$f map { "\$_=\$ENV{\$_}\n" } grep { !/^(STLIVE_PORTFILE)\$/ } sort keys %ENV; exit 0
EOF
  chmod +x "$W/e2$t/envvm"; done
(cd "$W/e2r" && env -u SHLVL -u PWD OLDPWD=/usr _=/fix2/underscore FIX2_ENV=1 "$R" --state-dir sd -i fix2-cmds-e start --vm ./envvm --image x.image --pharo 14 >/dev/null 2>&1)
(cd "$W/e2l" && env -u SHLVL -u PWD OLDPWD=/usr _=/fix2/underscore FIX2_ENV=1 "$L" --state-dir sd -i fix2-cmds-e start --vm ./envvm --image x.image --pharo 14 >/dev/null 2>&1)
check "start: the VM's environment is the Rust CLI's (OLDPWD, _, no PWD/SHLVL)" \
  [ -s "$W/e2l/env.txt" -a "$(sed "s#$W/e2r#D#g" "$W/e2r/env.txt")" = "$(sed "s#$W/e2l#D#g" "$W/e2l/env.txt")" ]
check "start: OLDPWD and _ reach the VM" grep -q '^OLDPWD=/usr$' "$W/e2l/env.txt"
check "start: no SHLVL added" bash -c "! grep -q '^SHLVL=' '$W/e2l/env.txt'"

# ------------------------------------------------------------------ init: sources links (umask), children's environment, write errors
echo "== init with a local VM: links with the caller's umask, children's environment, sources write errors"
T=$W/init; mkdir -p "$T/fake" "$T/img"
cat >"$T/fake/vm" <<'EOF'
#!/usr/bin/perl
open(my $c, '>>', "$ENV{FAKE_CALLS}");
print $c "VM $ARGV[2] ", ($ARGV[3] // '') =~ s#.*/##r, " OLDPWD=", ($ENV{OLDPWD} // 'none'), " SHLVL=", ($ENV{SHLVL} // 'none'), " PWD=", (exists $ENV{PWD} ? 'set' : 'none'), "\n";
close $c;
if ($ARGV[2] eq 'printVersion') { print "14.0\n"; exit 0 }
if (($ARGV[3] // '') =~ /neojson\.st$/) { open(my $f, '>>', $ARGV[1]); print $f 'NEO'; print "MetacelloNotification: fake\n"; exit 0 }
if (($ARGV[3] // '') =~ /prepare\.st$/) { open(my $f, '>', $ENV{STLIVE_PACKAGES_FILE}); print $f "Kernel\nStLive\n"; print "Loaded\n"; exit 0 }
exit 0
EOF
chmod +x "$T/fake/vm"
printf 'image bytes' >"$T/img/Pharo.image"; printf 'changes' >"$T/img/Pharo.changes"; printf 'src' >"$T/img/Pharo14.0-64bit-aaa.sources"
# init_case NAME UMASK SETUP: fresh homes hr/hl prepared by the shell code SETUP (with $H the home), then init in both
init_case() {
  local name=$1 mask=$2 setup=$3 t
  for t in r l; do chmod -R u+w "$T/h$t" 2>/dev/null; rm -rf "$T/h$t" "$T/calls-$t.txt"; mkdir -p "$T/h$t"; H=$T/h$t; eval "$setup"; done
  (umask "$mask"; cd "$T" && _run r env -u SHLVL -u PWD OLDPWD=/usr _=/fix2/u FAKE_CALLS="$T/calls-r.txt" STLIVE_HOME="$T/hr" "$R" init --vm "$T/fake/vm" --image "$T/img/Pharo.image")
  (umask "$mask"; cd "$T" && _run l env -u SHLVL -u PWD OLDPWD=/usr _=/fix2/u FAKE_CALLS="$T/calls-l.txt" STLIVE_HOME="$T/hl" "$L" init --vm "$T/fake/vm" --image "$T/img/Pharo.image")
  for t in out err; do sed "s#$T/hr#HOME#g" "$_tmp/r.$t" >"$_tmp/r.$t.n"; sed "s#$T/hl#HOME#g" "$_tmp/l.$t" >"$_tmp/l.$t.n"; done
  if cmp -s "$_tmp/r.out.n" "$_tmp/l.out.n" && cmp -s "$_tmp/r.err.n" "$_tmp/l.err.n" && cmp -s "$_tmp/r.rc" "$_tmp/l.rc"; then ok "init: $name"
  else no "init: $name" "$(echo "exit rust=$(cat "$_tmp/r.rc") stl=$(cat "$_tmp/l.rc")"; diff "$_tmp/r.out.n" "$_tmp/l.out.n" | head -6; diff "$_tmp/r.err.n" "$_tmp/l.err.n" | head -6)"; fi
  check "init: $name: the same VM runs, with the same environment" [ "$(cat "$T/calls-r.txt" 2>/dev/null)" = "$(cat "$T/calls-l.txt" 2>/dev/null)" ]
}
init_case "umask 027: the sources link" 027 ':'
check "init (umask 027): the sources link has the mode Rust gives it" [ "$(modes "$T/hr/pharo")" = "$(modes "$T/hl/pharo")" ]
check "init: OLDPWD reaches the VM, no SHLVL (calls: $(head -1 "$T/calls-l.txt" 2>/dev/null))" grep -q 'OLDPWD=/usr SHLVL=none PWD=none' "$T/calls-l.txt"
init_case "umask 022: the sources link" 022 ':'
check "init (umask 022): the sources link has the mode Rust gives it" [ "$(modes "$T/hr/pharo")" = "$(modes "$T/hl/pharo")" ]
init_case "a sources file cannot be written (Permission denied)" 022 'mkdir -p "$H/src/StLive"; echo x >"$H/src/StLive/package.st"; chmod 444 "$H/src/StLive/package.st"'
init_case "a sources folder cannot be written (Permission denied)" 022 'mkdir -p "$H/src/StLive"; chmod 555 "$H/src/StLive"'
init_case "a sources folder is a file (Not a directory)" 022 'mkdir -p "$H/src"; echo x >"$H/src/StLive"'
for t in r l; do chmod -R u+w "$T/h$t" 2>/dev/null; done

# ------------------------------------------------------------------ attach: the sources tree cannot be renamed into place
echo "== attach: write_sources fails (rename onto a file; a folder that cannot be written)"
mkdir -p "$W/a4/probe"; echo Kernel >"$W/a4/probe/system-packages.txt"
(cd "$W/a4" && STLIVE_HOME=probe "$R" --state-dir sd -i fix2-cmds-at attach --port 1 --pharo 13 >/dev/null 2>&1)
SRC=$(cd "$W/a4/probe" && ls -d src-* 2>/dev/null | head -1)
check "attach: the Rust CLI wrote its sources ($SRC)" [ -n "$SRC" ]
for t in r l; do mkdir -p "$W/a4$t/h2" "$W/a4$t/h3"; echo Kernel >"$W/a4$t/h2/system-packages.txt"; echo Kernel >"$W/a4$t/h3/system-packages.txt"
  echo file >"$W/a4$t/h2/$SRC"; chmod 555 "$W/a4$t/h3"; done
STLIVE_HOME=h2 both_in "$W/a4r" "$W/a4l" "attach: src-<hash> is a file (write_failed, Not a directory)" --state-dir sd -i fix2-cmds-at attach --port 1 --pharo 13
check "attach: the same files are left in the home (the temporary tree)" [ "$(listing "$W/a4r/h2")" = "$(listing "$W/a4l/h2")" ]
STLIVE_HOME=h3 both_in "$W/a4r" "$W/a4l" "attach: the home cannot be written (write_failed, Permission denied)" --state-dir sd -i fix2-cmds-at attach --port 1 --pharo 13
for t in r l; do chmod 755 "$W/a4$t/h3"; done

# ------------------------------------------------------------------ commands-6: removal of a temporary instance's files
echo "== instances --prune-temporary: every <name>.* entry is removed (a symlink to a folder too)"
for t in r l; do
  mkdir -p "$W/t6$t/sd" "$W/t6$t/adir"
  printf '{"temporary":true}' >"$W/t6$t/sd/fresh-1-2.config.json"; echo 999999 >"$W/t6$t/sd/fresh-1-2.pid"
  ln -s ../adir "$W/t6$t/sd/fresh-1-2.dirlink"; ln -s nowhere "$W/t6$t/sd/fresh-1-2.dangling"; mkdir -p "$W/t6$t/sd/fresh-1-2.realdir"
  echo x >"$W/t6$t/sd/fresh-1-2.log"; echo keep >"$W/t6$t/sd/fresh-1-22.log"
done
both_in "$W/t6r" "$W/t6l" "instances --prune-temporary" --state-dir sd instances --prune-temporary
check "prune: the same entries are left (Rust removes the link to a folder, keeps the folder)" [ "$(listing "$W/t6r")" = "$(listing "$W/t6l")" ]

# ------------------------------------------------------------------ commands-7 / run, commands-2 / run, commands-6 / clone
if [ "$SLOW" = 1 ]; then
echo "== run: the VM's environment; --timeout so large that Instant overflows (Rust panics, exit 101)"
mkdir -p "$W/r7r" "$W/r7l"
(cd "$W/r7r" && OLDPWD=/usr _run r "$R" --state-dir sd run --eval "Smalltalk os environment at: 'OLDPWD' ifAbsent: ['none']")
(cd "$W/r7l" && OLDPWD=/usr _run l "$L" --state-dir sd run --eval "Smalltalk os environment at: 'OLDPWD' ifAbsent: ['none']")
check "run: OLDPWD reaches the program ($(cat "$_tmp/l.out"))" [ "$(cat "$_tmp/r.out")" = "/usr" -a "$(cat "$_tmp/l.out")" = "/usr" ]
for to in 9223372036854775807 18446744073709551615; do
  rm -rf "$W/r7r/sd" "$W/r7l/sd" "$W/r7r/c.log" "$W/r7l/c.log"
  both_in "$W/r7r" "$W/r7l" "run --timeout $to: the panic (exit 101)" --log c.log --state-dir sd run --eval 1 --timeout "$to"
  check "run --timeout $to: the work directory is left, as in Rust" [ "$(listing "$W/r7r/sd" | sed -E 's/run-[0-9]+-[0-9]+/run-P-T/' | grep -c run-P-T)" -ge 1 -a "$(listing "$W/r7l/sd" | sed -E 's/run-[0-9]+-[0-9]+/run-P-T/' | grep -c run-P-T)" -ge 1 ]
  check "run --timeout $to: nothing logged, as in Rust" [ ! -e "$W/r7r/c.log" -a ! -e "$W/r7l/c.log" ]
done
rm -rf "$W/r7r/sd" "$W/r7l/sd"
both_in "$W/r7r" "$W/r7l" "run --timeout 9000000000000000000: no overflow, runs" --state-dir sd run --eval 1 --timeout 9000000000000000000
sleep 3   # the VMs left running by the panics end by themselves (eval 1, then quit)

echo "== image clone: fs::copy's errors for the source"
start_rust_instance fix2-cmds-c1
CFG=$STLIVE_DIR/fix2-cmds-c1.config.json
cp "$CFG" "$W/c1.config.json"
mkdir -p "$W/c6/adir.image"
for img in "$W/c6/adir.image" "$W/c6/missing.image"; do
  $PY -c "import json,sys; d=json.load(open('$W/c1.config.json')); d['image']=sys.argv[1]; open('$CFG','w').write(json.dumps(d))" "$img"
  NAME="image clone: source $(basename "$img")" both -i fix2-cmds-c1 image clone fix2-cmds-c1b
done
cp "$W/c1.config.json" "$CFG"
fi

summary
