#!/bin/bash
# install.sh: installs stlive (pure Pharo: a control image plus a small launcher) from this release archive.
#
#   ./install.sh                      into ~/.stl; Pharo 14 is downloaded from get.pharo.org (needs curl and unzip)
#   ./install.sh --vm VM --image IMG  build the control image from a local Pharo 14 instead (no download)
#   ./install.sh --bin DIR            also link DIR/stlive (e.g. ~/.local/bin, a directory on your PATH)
#   ./install.sh --uninstall          stop the control image and remove what install.sh put into ~/.stl (and the --bin link)
#
# Afterwards `~/.stl/bin/stlive` is the CLI (put ~/.stl/bin on your PATH, before ~/.cargo/bin if the Rust stlive is
# installed too). Work images and their templates stay where stlive keeps them (~/.stlive, ./.stlive): run
# `stlive init` once if you have none yet. Running this script again updates the installation in place.
# Needs: bash, /usr/bin/perl, and for the download curl and unzip. A C compiler only when the bundled launcher does not run here.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
home=$HOME/.stl
bindir= vm= image= uninstall=
die() { echo "install.sh: $*" >&2; exit 1; }
while [ $# -gt 0 ]; do
  case $1 in
    --vm) vm=${2:?--vm needs a path}; shift 2 ;;
    --image) image=${2:?--image needs a path}; shift 2 ;;
    --bin) bindir=${2:?--bin needs a directory}; shift 2 ;;
    --uninstall) uninstall=1; shift ;;
    -h|--help) sed -n '2,12p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) die "unknown option $1 (see --help)" ;;
  esac
done
# The launcher finds its home in STL_HOME (default ~/.stl); an installation elsewhere is used with that variable set.
[ -n "${STL_HOME:-}" ] && home=$STL_HOME
case $home in /*) ;; *) die "STL_HOME must be an absolute path: $home" ;; esac

json_string() { # $1 as a JSON string
  local s=$1; s=${s//\\/\\\\}; s=${s//\"/\\\"}; s=${s//$'\n'/\\n}; s=${s//$'\t'/\\t}; s=${s//$'\r'/\\r}
  printf '"%s"' "$s"
}
resolve() { # the file $1 really is: symbolic links followed, an absolute path (nothing when it does not exist)
  local f=$1 d l n=0
  while [ -L "$f" ] && [ $n -lt 40 ]; do
    l=$(readlink "$f"); case $l in /*) f=$l ;; *) f=$(dirname "$f")/$l ;; esac; n=$((n + 1))
  done
  [ -e "$f" ] || return 0
  d=$(cd -P "$(dirname "$f")" 2>/dev/null && pwd) || return 0
  echo "$d/$(basename "$f")"
}
installed_link() {
  [ -f "$home/INSTALL.json" ] || return 0
  /usr/bin/perl -MJSON::PP -0777 -ne 'print decode_json($_)->{bin_link} // ""' "$home/INSTALL.json"
}
remove_link() {
  local link=$1
  if [ -L "$link" ] && [ "$(readlink "$link")" = "$home/bin/stl" ]; then rm -f "$link"; fi
}
# What install.sh puts into the home (the uninstall removes exactly these).
ours=(bin pharo control.image control.changes server-src vm build.st build.log serve-control.st start-control.sh
  control.log ctl.json start.lock proc pharo-local PharoDebug.log .next INSTALL.json RC.json)

if [ -n "$uninstall" ]; then
  [ -f "$home/INSTALL.json" ] || die "$home was not made by install.sh; not removing it"
  STL_HOME=$home "$home/bin/stl" ctl stop >/dev/null 2>&1 || true
  link=$(installed_link)
  remove_link "$link"
  for e in "${ours[@]}"; do rm -rf "${home:?}/$e"; done
  rm -f "$home"/Pharo*.sources
  rmdir "$home" 2>/dev/null && echo "removed $home" || echo "removed stlive from $home (other files there are kept)"
  echo "work images and templates in ~/.stlive and ./.stlive are untouched"
  exit 0
fi

[ -f "$here/VERSION" ] && [ -d "$here/share/src/StLiveControl" ] || die "run install.sh from an unpacked release archive"
[ -x /usr/bin/perl ] || die "/usr/bin/perl is missing: stlive starts its processes through perl (macOS and the usual Linux systems have it)"
version=$(sed -n 's/.*"version":"\([^"]*\)".*/\1/p' "$here/VERSION")
[ -n "$vm" ] && [ -z "$image" ] && die "--vm needs --image too"
[ -n "$image" ] && [ -z "$vm" ] && die "--image needs --vm too"
# A home that already holds other things (not an earlier installation) is not taken over.
if [ -d "$home" ] && [ -n "$(ls -A "$home" 2>/dev/null)" ] && [ ! -f "$home/INSTALL.json" ] && [ ! -f "$home/control.image" ]; then
  die "$home exists and holds other files: choose another home with STL_HOME=/path"
fi
if [ -n "$bindir" ]; then
  case $bindir in /*) ;; *) bindir=$PWD/$bindir ;; esac
  if [ -e "$bindir/stlive" ] || [ -L "$bindir/stlive" ]; then
    [ -L "$bindir/stlive" ] && [ "$(readlink "$bindir/stlive")" = "$home/bin/stl" ] ||
      die "$bindir/stlive exists already ($(resolve "$bindir/stlive")): not replacing it; choose another --bin directory"
  fi
fi
umask 077
mkdir -p "$home"

pharo_vm_in() { # the VM binary of a get.pharo.org download in directory $1
  local d=$1
  for c in "$d/pharo-vm/Pharo.app/Contents/MacOS/Pharo" "$d/pharo-vm/pharo" "$d/pharo-vm/lib/pharo"; do
    [ -x "$c" ] && { echo "$c"; return 0; }
  done
  return 1
}
pharo_major() { # the major version of image $2 run by VM $1, asked of a copy (nothing when it cannot tell)
  local t r; t=$(mktemp -d "${TMPDIR:-/tmp}/stl-version.XXXXXX")
  cp -c "$2" "$t/v.image" 2>/dev/null || cp "$2" "$t/v.image"
  cp "$(dirname "$2")"/Pharo*.sources "$t/" 2>/dev/null || true
  r=$("$1" --headless "$t/v.image" eval 'SystemVersion current major' 2>/dev/null | tr -d "'\r" | tail -1) || true
  rm -rf "$t"; echo "$r"
}

# 1. Pharo 14: given, already downloaded by an earlier run, or downloaded now
if [ -n "$image" ]; then
  [ -x "$vm" ] || die "no VM at $vm"
  [ -f "$image" ] || die "no image at $image"
  vm=$(cd "$(dirname "$vm")" && pwd)/$(basename "$vm")
  image=$(cd "$(dirname "$image")" && pwd)/$(basename "$image")
  # the control image is built from a copy; the given image is only read
  base=$image
else
  pd=$home/pharo
  if ! { vm=$(pharo_vm_in "$pd") && [ -f "$pd/Pharo.image" ]; }; then
    command -v curl >/dev/null || die "curl is needed to download Pharo 14 (or pass --vm and --image)"
    command -v unzip >/dev/null || die "unzip is needed to download Pharo 14 (or pass --vm and --image)"
    echo "install.sh: downloading Pharo 14 (VM + image, ~100 MB) from get.pharo.org ..."
    rm -rf "$pd.tmp"; mkdir -p "$pd.tmp"
    curl -fsSL -o "$pd.tmp/get-pharo.sh" https://get.pharo.org/64/140+vm || die "download of the get.pharo.org script failed"
    (cd "$pd.tmp" && bash get-pharo.sh >"$pd.tmp/download.log" 2>&1) || { tail -5 "$pd.tmp/download.log" >&2; die "Pharo download failed"; }
    rm -rf "$pd"; mv "$pd.tmp" "$pd"
    vm=$(pharo_vm_in "$pd") || die "the Pharo download has no VM"
  fi
  base=$pd/Pharo.image
fi
major=$(pharo_major "$vm" "$base")
[ "$major" = 14 ] || die "the control image needs Pharo 14; $base is Pharo ${major:-of unknown version}"

# 2. the launcher: the bundled binary when it runs here, else compiled, else the bash launcher
mkdir -p "$home/bin"
trap 'rm -f "$home/bin/stl.new"' EXIT
probe=$(mktemp -d "${TMPDIR:-/tmp}/stl-probe.XXXXXX")
runs() { # does launcher $1 run on this machine? (with an empty home it stops at once: no control image)
  local rc=0; STL_HOME=$probe "$1" --version >/dev/null 2>&1 </dev/null || rc=$?
  [ "$rc" -ne 126 ] && [ "$rc" -ne 127 ] && [ "$rc" -lt 128 ]
}
launcher=
if runs "$here/bin/stl"; then
  cp "$here/bin/stl" "$home/bin/stl.new"; launcher="bundled binary"
elif command -v cc >/dev/null && cc -O2 -o "$home/bin/stl.new" "$here/share/launcher/stl.c" 2>/dev/null && runs "$home/bin/stl.new"; then
  launcher="compiled here"
else
  cp "$here/bin/stl.sh" "$home/bin/stl.new"; launcher="bash launcher (no working binary, no C compiler)"
fi
rm -rf "$probe"
chmod 755 "$home/bin/stl.new"

# 3. the control image
echo "install.sh: building the control image (loads the StLiveControl package; about a minute) ..."
"$here/share/launcher/build-image.sh" "$home" "$base" "$vm" "$here/share/src" "$here/share/server-src"
mv -f "$home/bin/stl.new" "$home/bin/stl"
cp "$here/bin/stl.sh" "$home/bin/stl.sh"
chmod 755 "$home/bin/stl" "$home/bin/stl.sh"
ln -sfn stl "$home/bin/stlive"
rm -f "$home/RC.json"   # left by pre-release installations

# 4. check: the control image starts and answers
STL_HOME=$home "$home/bin/stl" ctl status >/dev/null 2>&1 || die "the control image does not start (see $home/control.log)"
STL_HOME=$home "$home/bin/stl" ctl stop >/dev/null 2>&1 || true
old_link=$(installed_link)
link=$old_link
if [ -n "$bindir" ]; then
  link=$bindir/stlive
  mkdir -p "$bindir"; ln -sfn "$home/bin/stl" "$link"
fi
{ sed 's/}$//' "$here/VERSION"
  printf ',"launcher":%s,"pharo_vm":%s,"bin_link":%s,"installed":"%s"}\n' "$(json_string "$launcher")" "$(json_string "$vm")" \
    "$(json_string "$link")" "$(date -u +%Y-%m-%dT%H:%M:%SZ)"; } > "$home/INSTALL.json"
[ "$old_link" = "$link" ] || remove_link "$old_link"

echo "installed stlive $version into $home (launcher: $launcher)"
[ "$home" = "$HOME/.stl" ] || echo "  this home is not the default: set STL_HOME=$home wherever stlive runs"
# Which stlive does a shell run now? (the first on PATH, its links followed)
first=$(command -v stlive 2>/dev/null || true)
if [ -n "$first" ] && [ "$(resolve "$first")" = "$(resolve "$home/bin/stl")" ]; then
  echo "  \`stlive\` on your PATH is this installation"
else
  [ -n "$first" ] && echo "  \`stlive\` on your PATH is still another one: $first"
  echo "  to use this one, put $home/bin first:  export PATH=\"$home/bin:\$PATH\""
fi
[ -d "$HOME/.stlive" ] || echo "  no Pharo templates yet: run \`stlive init\` once"
exit 0
