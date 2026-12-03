#!/bin/bash
# Differential test of save/drift: two identical work images get the same changes; the Rust CLI saves one into
# R/src, the control image (stl) saves the other into S/src. Files must be byte-identical and the JSON answers equal.
# Needs: built control image (tools/build-dev.sh), the Rust reference (tools/build-reference.sh), a Pharo 14 template.
# Usage: tests/diff/save.sh   (PASS/FAIL per step; exit 1 on any difference)
. "$(dirname "$0")/lib.sh"   # R, L, STL_HOME, STLIVE_HOME; its own counters and EXIT trap are replaced below
w=$(mktemp -d "${TMPDIR:-/tmp}/stl-e2e-save.XXXXXX")
export STLIVE_DIR=$w/state
pass=0; fail=0
cleanup() { "$R" -i svR stop --force >/dev/null 2>&1; "$R" -i svS stop --force >/dev/null 2>&1; rm -rf "$_tmp"; [ -n "$KEEP" ] && echo "kept $w" || rm -rf "$w"; }
trap cleanup EXIT
norm() { python3 -I -c 'import json,sys; print(json.dumps(json.load(sys.stdin), sort_keys=True, indent=1))'; }
same() { # name, rust json, stl json, rust rc, stl rc
  if [ "$4" = "$5" ] && diff <(echo "$2" | norm) <(echo "$3" | norm) >"$w/diff.txt"; then [ "$2" = "$3" ] && b=", byte-identical" || b=", equal after sorting keys"; echo "PASS $1 (rc $4$b)"; pass=$((pass+1));
  else echo "FAIL $1 (rc rust=$4 stl=$5)"; head -40 "$w/diff.txt"; fail=$((fail+1)); fi
}
modes() { (cd "$1" && find . \( -type f -o -type d -o -type l \) -print0 | xargs -0 bash -c 'stat_name_text "$@"' _ | sort); }
files() {
  if diff -r "$w/R/src" "$w/S/src" >"$w/fdiff.txt" && diff <(modes "$w/R/src") <(modes "$w/S/src") >>"$w/fdiff.txt"; then
    echo "PASS $1: files and modes identical"; pass=$((pass+1));
  else echo "FAIL $1: files differ"; head -40 "$w/fdiff.txt"; fail=$((fail+1)); fi
}
both() { # run the same setup command on both images
  "$R" -i svR "$@" >/dev/null || { echo "setup failed: $*"; exit 2; }
  "$R" -i svS "$@" >/dev/null || { echo "setup failed: $*"; exit 2; }
}
cmp_cmd() { # name, args... : the same command through Rust (cwd R) and stl (cwd S)
  local name=$1; shift
  r=$(cd "$w/R" && "$R" -i svR "$@"); rr=$?
  s=$(cd "$w/S" && "$L" -i svS "$@"); sr=$?
  same "$name" "$r" "$s" "$rr" "$sr"
  [ -n "$KEEP" ] && printf '%s\n' "$s" > "$w/out-$(echo "$name" | tr ' /' '__').json"
}

# --- a small Tonel project, loaded into two fresh images ----------------------------------------------------------
mkdir -p "$w/R/src/Demo" "$w/R/src/BaselineOfDemo"
cat > "$w/R/src/BaselineOfDemo/package.st" <<'EOF'
Package { #name : 'BaselineOfDemo' }
EOF
cat > "$w/R/src/BaselineOfDemo/BaselineOfDemo.class.st" <<'EOF'
Class {
	#name : 'BaselineOfDemo',
	#superclass : 'BaselineOf',
	#package : 'BaselineOfDemo'
}

{ #category : 'baselines' }
BaselineOfDemo >> baseline: spec [
	<baseline>
	spec for: #common do: [ spec package: 'Demo' ]
]
EOF
cat > "$w/R/src/Demo/package.st" <<'EOF'
Package { #name : 'Demo' }
EOF
cat > "$w/R/src/Demo/DemoFoo.class.st" <<'EOF'
"
A demo class.
"
Class {
	#name : 'DemoFoo',
	#superclass : 'Object',
	#instVars : [
		'a'
	],
	#package : 'Demo'
}

{ #category : 'instance creation' }
DemoFoo class >> make [
	^ self new
]

{ #category : 'accessing' }
DemoFoo >> one [
	^ 1
]

{ #category : 'accessing' }
DemoFoo >> two [ ^ 2 ]

{ #category : 'accessing' }
DemoFoo >> three [ ^ [ 3 ] value
]
EOF
cat > "$w/R/src/Demo/TDemo.trait.st" <<'EOF'
Trait {
	#name : 'TDemo',
	#package : 'Demo'
}

{ #category : 'x' }
TDemo >> t1 [
	^ #t1
]
EOF
cp -R "$w/R" "$w/S"
for i in svR svS; do "$R" start --pharo 14 -i $i >/dev/null || { echo "cannot start $i"; exit 2; }; done
both load Demo --repository "tonel://$w/R/src"

# --- drift before any change: both clean ---------------------------------------------------------------------------
cmp_cmd "drift clean" drift --package Demo --dir src

# --- the same changes in both images -------------------------------------------------------------------------------
both method compile DemoFoo --protocol accessing --source $'one\n\t"changed"\n\t^ 11'
both method compile DemoFoo --protocol accessing --source $'four\n\t^ 4'
both method compile 'DemoFoo class' --protocol 'instance creation' --source $'make\n\t^ self basicNew'
both method remove DemoFoo two --force
both class create DemoFoo --superclass Object --ivars 'a b' --package Demo --comment 'A demo class, now with "b".'
both class create DemoBar --superclass DemoFoo --ivars 'x' --class-vars 'Registry' --package Demo --traits TDemo
both method compile DemoBar --protocol x --source $'bar\n\t^ #bar'
both method compile TDemo --protocol x --source $'t2\n\t^ #t2'
both method compile String --protocol '*Demo' --source $'demoShout\n\t^ self asUppercase , \'!\''

cmp_cmd "drift with changes" drift --package Demo --dir src
cmp_cmd "save --dry-run" save --package Demo --dir src --dry-run
files "after dry-run (nothing written)"
cmp_cmd "save --verify" save --package Demo --dir src --verify
files "after save"
cmp_cmd "drift after save" drift --package Demo --dir src
cmp_cmd "save with nothing pending" save --package Demo --dir src

# --- conflict: the file changes after the image read it --------------------------------------------------------------
both method compile DemoFoo --protocol accessing --source $'four\n\t^ 44'
for d in R S; do sed -i '' 's/\^ 4$/^ 40/' "$w/$d/src/Demo/DemoFoo.class.st"; done
cmp_cmd "save conflict" save --package Demo --dir src
files "after refused save"
cmp_cmd "save --force" save --package Demo --dir src --force
files "after forced save"

# --- --all, with a baseline listing a loaded package that has no folder ------------------------------------------------
both eval "(Smalltalk at: #DemoFoo) package name"
for d in R S; do sed -i '' "s/spec package: 'Demo' ]/spec package: 'Demo'. spec package: 'Kernel' ]/" "$w/$d/src/BaselineOfDemo/BaselineOfDemo.class.st"; done
cmp_cmd "drift --all" drift --all --dir src

# --- byte order mark and U+FEFF inside a literal are kept -------------------------------------------------------------
for d in R S; do
  f="$w/$d/src/Demo/DemoFoo.class.st"
  { printf '\xef\xbb\xbf'; cat "$f"; printf '\n{ #category : '"'"'x'"'"' }\nDemoFoo >> bom [ ^ '"'"'a\xef\xbb\xbfb'"'"' ]\n'; } > "$f.new" && mv "$f.new" "$f"
done
both method compile DemoFoo --protocol accessing --source $'five\n\t^ 5'
cmp_cmd "save into a file with BOM" save --package Demo --dir=src
files "BOM and U+FEFF kept"

# --- a read-only file: refused, nothing deleted ---------------------------------------------------------------------
for d in R S; do chmod 444 "$w/$d/src/Demo/TDemo.trait.st"; done
both method compile TDemo --protocol x --source $'t3\n\t^ #t3'
cmp_cmd "save into a read-only file" save --package Demo --dir src
files "after refused write"
for d in R S; do chmod 644 "$w/$d/src/Demo/TDemo.trait.st"; done
cmp_cmd "save after making it writable" save --package Demo --dir src
files "after the retry"

# --- a symlinked file is written through, the link stays --------------------------------------------------------------
for d in R S; do
  mkdir -p "$w/$d/shadow" && mv "$w/$d/src/Demo/DemoBar.class.st" "$w/$d/shadow/" && ln -s ../../shadow/DemoBar.class.st "$w/$d/src/Demo/DemoBar.class.st"
done
both method compile DemoBar --protocol x --source $'baz\n\t^ #baz'
cmp_cmd "save through a symlink" save --package Demo --dir src
files "symlink kept"
if diff "$w/R/shadow/DemoBar.class.st" "$w/S/shadow/DemoBar.class.st" >/dev/null && grep -q baz "$w/S/shadow/DemoBar.class.st"; then echo "PASS link target updated"; pass=$((pass+1)); else echo "FAIL link target"; fail=$((fail+1)); fi

# --- a new package folder gets the caller's umask --------------------------------------------------------------------
both class create DemoNew --superclass Object --package DemoTwo
(umask 027; cmp_cmd "save a new package (umask 027)" save --package DemoTwo --dir src)
files "modes of new files and folders"
# usage errors: Rust prints clap's text on stderr, stl a JSON error on stdout (a deliberate difference); same exit code
(cd "$w/R" && "$R" -i svR save --package Demo --dir '' >/dev/null 2>&1); rr=$?
(cd "$w/S" && "$L" -i svS save --package Demo --dir '' >/dev/null 2>&1); sr=$?
if [ $rr = 2 -a $sr = 2 ]; then echo "PASS empty --dir is a usage error (rc 2)"; pass=$((pass+1)); else echo "FAIL empty --dir rc $rr/$sr"; fail=$((fail+1)); fi

# --- usage errors ----------------------------------------------------------------------------------------------------
cmp_cmd "save without package" save --dir src
cmp_cmd "drift without package" drift --dir src

# --- a large package: time, and other commands are served while it saves ----------------------------------------------
both eval "1 to: 1500 do: [ :i | (Smalltalk at: #DemoFoo) compile: 'm' , i printString , String cr , '	^ ' , i printString classified: 'bulk' ]. 1500"
t0=$(python3 -c 'import time;print(time.time())')
(cd "$w/R" && "$R" -i svR save --package Demo --dir src >/dev/null); t1=$(python3 -c 'import time;print(time.time())')
(cd "$w/S" && "$L" -i svS save --package Demo --dir src >/dev/null) & sp=$!
sleep 0.3; t2=$(python3 -c 'import time;print(time.time())'); "$L" ctl status >/dev/null; t3=$(python3 -c 'import time;print(time.time())')
wait $sp; t4=$(python3 -c 'import time;print(time.time())')
echo "INFO 1500 new methods: Rust save $(python3 -c "print(round(($t1-$t0)*1000))") ms, stl save $(python3 -c "print(round(($t4-$t1)*1000))") ms"
st=$(python3 -c "print(round(($t3-$t2)*1000))")
if [ "$st" -lt 500 ]; then echo "PASS ctl status during a long save: $st ms"; pass=$((pass+1)); else echo "FAIL ctl status during a long save: $st ms"; fail=$((fail+1)); fi
files "after the large save"

echo "---- $pass passed, $fail failed"
[ $fail = 0 ]
