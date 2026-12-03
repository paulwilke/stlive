#!/bin/bash
# tools/build-dev.sh: builds a development control image from this checkout into $STL_HOME (default .stl-home in
# the checkout, never ~/.stl): a copy of the stlive Pharo 14 template with the StLiveControl package
# (launcher/build-image.sh), plus the launcher binary launcher/stl. Run it again after changing smalltalk/src.
# Use it with  STL_HOME=<checkout>/.stl-home launcher/stl ...  (tests/diff/run.sh does that).
# Needs: a Pharo 14 template made by `stlive init` (~/.stlive/pharo14, or ~/.stlive/pharo when Pharo 14 is the
# default; STL_TEMPLATE / STL_VM to choose), cc, python3. Refuses a home made by install.sh.
# A release is installed with install.sh from an archive made by tools/make-dist.sh instead.
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
export STL_HOME=${STL_HOME:-$root/.stl-home}
[ ! -f "$STL_HOME/INSTALL.json" ] || { echo "build-dev: $STL_HOME is an installation made by install.sh; unset STL_HOME or choose another directory" >&2; exit 1; }
if [ -n "${STL_TEMPLATE:-}" ]; then tmpl=$STL_TEMPLATE
elif [ -f "$HOME/.stlive/pharo14/stlive.image" ]; then tmpl=$HOME/.stlive/pharo14
else tmpl=$HOME/.stlive/pharo; ls "$tmpl"/Pharo14*.sources >/dev/null 2>&1 || tmpl=$HOME/.stlive/pharo14
fi
vm=${STL_VM:-}
if [ -z "$vm" ]; then   # the VM of the template: macOS app bundle or the Linux layout of get.pharo.org
  for c in "$tmpl/pharo-vm/Pharo.app/Contents/MacOS/Pharo" "$tmpl/pharo-vm/pharo" "$tmpl/pharo-vm/lib/pharo"; do
    [ -x "$c" ] && { vm=$c; break; }
  done
fi
[ -f "$tmpl/stlive.image" ] || { echo "build-dev: no Pharo 14 template in $tmpl (run: stlive init --pharo 14, or set STL_TEMPLATE)" >&2; exit 1; }
serversrc=$(mktemp -d "${TMPDIR:-/tmp}/stl-server-src.XXXXXX")
trap 'rm -rf "$serversrc"' EXIT
# The StLive server sources listed in StlSources class >> fileNames.
python3 -I "$root/tools/server_src.py" "$root/smalltalk/src" "$serversrc"
[ "$root/launcher/stl" -nt "$root/launcher/stl.c" ] || cc -O2 -Wall -o "$root/launcher/stl" "$root/launcher/stl.c"
"$root/launcher/build-image.sh" "$STL_HOME" "$tmpl/stlive.image" "$vm" "$root/smalltalk/src" "$serversrc"
echo "built: $STL_HOME/control.image, launcher $root/launcher/stl"
