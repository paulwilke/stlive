#!/bin/bash
# Starts the control image (run by a launcher that found none) and waits for its state file.
# Concurrent launchers are serialised with a lock directory; whoever gets the lock second finds the image running.
STL_HOME=${STL_HOME:-$HOME/.stl}
umask 077
mkdir -p "$STL_HOME"
state=$STL_HOME/ctl.json
lock=$STL_HOME/start.lock
vm=$(<"$STL_HOME/vm")
image=$STL_HOME/control.image
[ -x /usr/bin/perl ] || { echo "stl: /usr/bin/perl is missing (stlive starts its processes through perl)" >&2; exit 3; }
[ -x "$vm" ] && [ -f "$image" ] || { echo "stl: no control image in $STL_HOME (install it again with install.sh, or tools/build-dev.sh in a development checkout)" >&2; exit 3; }

alive() { # the state file names a running control image: its port greets with the pid of the state file
  [ -s "$state" ] || return 1
  local s pid port greeting; s=$(<"$state")
  pid=${s#*\"pid\":}; pid=${pid%%[,\}]*}
  port=${s#*\"port\":}; port=${port%%[,\}]*}
  [ -n "$pid" ] && [ -n "$port" ] && kill -0 "$pid" 2>/dev/null || return 1
  # a live pid is not enough: after a crash or a reboot it may belong to another process
  { exec 4<>"/dev/tcp/127.0.0.1/$port"; } 2>/dev/null || return 1
  IFS= read -r -t 10 greeting <&4   # generous: a busy image must not be replaced
  exec 4>&-
  [ "$greeting" = "g$pid" ]
}

lock_age() { # seconds since the lock directory was made (portable: BSD and GNU stat)
  local m; m=$(stat -c %Y "$lock" 2>/dev/null || stat -f %m "$lock" 2>/dev/null) || return 1
  echo $(( $(date +%s) - m ))
}

# Take the lock (a directory: mkdir is atomic). A lock older than 30 s is from a crashed starter; the wait (40 s) is
# longer than that, so a starter never goes on without the lock.
got=
for _ in $(seq 1 4000); do
  mkdir "$lock" 2>/dev/null && { got=1; break; }
  age=$(lock_age) && [ "$age" -gt 30 ] && rmdir "$lock" 2>/dev/null
  sleep 0.01
done
[ -n "$got" ] || { alive && exit 0; echo "stl: could not take $lock" >&2; exit 3; }
trap 'rmdir "$lock" 2>/dev/null' EXIT

alive && exit 0   # someone else started it while we waited
# The state file names a running control image of this home that did not greet in time (busy, or a loaded machine):
# wait for it rather than start a second one beside it, which would leave the first running unseen.
if [ -s "$state" ]; then
  s=$(<"$state"); pid=${s#*\"pid\":}; pid=${pid%%[,\}]*}
  if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null && ps -ww -o args= -p "$pid" 2>/dev/null | grep -qF -- "$image"; then
    for _ in $(seq 1 3); do alive && exit 0; done
    echo "stl: the control image (pid $pid) does not answer (see $STL_HOME/control.log); end it with: kill $pid" >&2
    exit 3
  fi
fi
rm -f "$state"

# A defined environment (not the caller's), cwd = STL_HOME, no descriptors besides 0-2, and its own session (through
# perl: macOS has no setsid(1)), so a job-control kill of the first launcher's group does not reach it.
cd "$STL_HOME" || exit 3
for fd in $(ls /dev/fd 2>/dev/null); do [ "$fd" -gt 2 ] 2>/dev/null && eval "exec $fd>&-" 2>/dev/null; done
debug=(); [ -n "${STL_DEBUG_PORTFILE:-}" ] && debug=(STLIVE_PORTFILE="$STL_DEBUG_PORTFILE")
start=(env -i HOME="$HOME" PATH="/usr/bin:/bin:/usr/sbin:/sbin" STL_HOME="$STL_HOME" "${debug[@]}" "$vm" --headless "$image" st "$STL_HOME/serve-control.st")
/usr/bin/perl -MPOSIX -e 'POSIX::setsid(); exec @ARGV or die' "${start[@]}" </dev/null >>"$STL_HOME/control.log" 2>&1 &
for _ in $(seq 1 500); do
  alive && exit 0
  sleep 0.01
done
echo "stl: the control image did not write $state (see $STL_HOME/control.log)" >&2
exit 3
