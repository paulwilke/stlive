#!/bin/bash
# stl - pure-bash fallback launcher of stlive (no compiler needed). Same protocol as stl.c (STL1).
# Slow for large outputs (bash reads byte by byte) and drops NUL bytes from stdin; fine for normal commands.
# The socket is fd 199, not 3: a caller's low descriptors (e.g. --file /dev/fd/3 3<...) stay its own.
# Files named on the command line ('r' and 'l' records) are read with perl when it is there (exact io::Error texts).
# The environment sent is the caller's, except what bash itself sets and cannot give back: PWD (bash sets it to the
# cwd and exports it) and SHLVL when the caller had it unset or 0 (bash's increment is undone, a 1 is dropped).
# Other limits of the fallback: in a removed working directory bash itself first prints a `shell-init` error, and a
# write blocked on a full stdout pipe is restarted by bash after a trapped SIGINT/SIGTERM (stl.c dies at once).
_stl_u=$_   # the caller's $_ (first: every command changes it)
if [ -n "${_STL_SH_IGN+x}" ]; then # re-executed with SIGINT/SIGTERM reset (see below): the caller's values come along
  _stl_ign=$_STL_SH_IGN _stl_u=$_STL_SH_U _stl_lc=$_STL_SH_LC _stl_shlvl=$_STL_SH_SHLVL
  unset _STL_SH_IGN _STL_SH_U _STL_SH_LC _STL_SH_SHLVL
  [ "$_stl_lc" = - ] && unset LC_ALL || LC_ALL=${_stl_lc#=}
else
  _stl_ign= _stl_lc=- _stl_shlvl=
  [ -n "${LC_ALL+x}" ] && _stl_lc="=$LC_ALL"
  case $SHLVL in [1-9]*) [ "$SHLVL" -gt 1 ] 2>/dev/null && _stl_shlvl=$((SHLVL - 1)) ;; esac
fi
LC_ALL=C   # byte-wise ${#..} and substrings (the caller's value is what is sent)
STL_HOME=${STL_HOME:-$HOME/.stl}
state=$STL_HOME/ctl.json
# A closed 0, 1 or 2 gets /dev/null (as stl.c): reads see EOF, writes vanish, as with the Rust CLI (std treats EBADF
# on them as empty/sink); a closed 0 would otherwise be taken by the pipe of a command substitution.
[ -e /dev/fd/0 ] || exec 0</dev/null
[ -e /dev/fd/1 ] || exec 1>/dev/null
[ -e /dev/fd/2 ] || exec 2>/dev/null

not_private() { echo "stl: ctl.json is not private to this user; refusing to use it" >&2; exit 3; }
file_mode() { # stat in the form of this system: BSD/macOS `-f %Lp`, GNU `-c %a`
  case $OSTYPE in darwin*|*bsd*) stat -f %Lp "$state" 2>/dev/null ;; *) stat -c %a "$state" 2>/dev/null ;; esac
}
read_state() {
  [ -e "$state" ] || return 1
  # as stl.c: owned by us, no group or other permission bits (it holds the token)
  [ -O "$state" ] || not_private
  # the mode: from the command substitution below on the first call (no fork of its own), else one stat
  if [ -n "${pre_mode+x}" ]; then mode=$pre_mode; unset pre_mode; else mode=$(file_mode); fi
  case $mode in
    [0-7]00) ;;
    *) not_private ;;
  esac
  [ -r "$state" ] || return 1
  local s; IFS= read -r -d '' s <"$state"   # no fork (bash 3.2 forks for $(<file)); status 1 at EOF
  port=${s#*\"port\":}; port=${port%%[,\}]*}
  token=${s#*\"token\":\"}; token=${token%%\"*}
  pid=${s#*\"pid\":}; pid=${pid%%[,\}]*}
  [ -n "$port" ] && [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null
}
connect() { # read_state's refusal must reach stderr: only the connect itself is quiet
  read_state || return 1
  { exec 199<>"/dev/tcp/127.0.0.1/$port"; } 2>/dev/null || return 1
  local greeting
  IFS= read -r -t 3 greeting <&199 2>/dev/null && [ "$greeting" = "g$pid" ] || { exec 199>&-; return 1; }
}

# A command that sent 'h' handles SIGINT/SIGTERM itself (test run --fresh): forward them as 'C<n>' and read on.
# Otherwise: cancel, then die from the signal itself (as the Rust CLI does), so a calling shell loop stops too.
graceful=; forwarded=
kid=
die_by() { # die_by SIGNAME CODE
  printf "c\n" >&199 2>/dev/null
  [ -n "$kid" ] && kill "$kid" 2>/dev/null
  trap - "$1"; kill -s "$1" $$
  exit "$2"   # only when the signal was ignored on entry (it cannot be reset then)
}
on_signal() {
  if [ -n "$graceful" ] && [ "$1" != HUP ]; then
    [ -n "$forwarded" ] || { forwarded=1; printf 'C%s\n' "$2" >&199; }
    return
  fi
  case " $_stl_ign" in *" $1 "*) return ;; esac # ignored on entry: as the Rust CLI, which keeps SIG_IGN
  die_by "$1" $((128 + $2))
}
trap 'on_signal INT 2' INT
trap 'on_signal TERM 15' TERM
trap 'on_signal HUP 1' HUP

# A command that sent 'h' catches SIGINT/SIGTERM even when they were ignored on entry (a background job of a script),
# as Rust's signal_hook does; bash cannot trap a signal ignored on entry, so then the script runs again with them reset
# (perl) and ignores them itself until the 'h'. One command substitution: umask, the traps, the exported functions.
info=$(umask; trap -p INT TERM; declare -F; [ -e "$state" ] && { printf 'M'; file_mode; })
if [ -z "$_stl_ign" ]; then
  case $info in *SIGINT*) ;; *) _stl_ign="INT " ;; esac
  case $info in *SIGTERM*) ;; *) _stl_ign="${_stl_ign}TERM " ;; esac
  if [ -n "$_stl_ign" ] && command -v perl >/dev/null; then
    _STL_SH_IGN=$_stl_ign _STL_SH_U=$_stl_u _STL_SH_LC=$_stl_lc _STL_SH_SHLVL=$_stl_shlvl \
      exec perl -e '$SIG{INT} = $SIG{TERM} = "DEFAULT"; exec { $ARGV[0] } @ARGV or exit 3' "$BASH" "$0" "$@"
  fi
  _stl_ign= # no perl: ignored they stay
fi
um=${info%%$'\n'*}
case $info in *$'\n'M*) pre_mode=${info##*$'\n'M} ;; esac   # empty when stat failed: refused as not private

if ! connect; then
  if [ "$*" = "ctl stop" ]; then echo '{"ok":true,"result":{"stopping":false,"running":false}}'; exit 0; fi
  bash "$STL_HOME/start-control.sh" >&2 || exit 3
  connect || { echo "stl: cannot reach the control image" >&2; exit 3; }
fi
# the physical working directory (getcwd), as Rust's current_dir() and stl.c send it; $PWD may contain symlinks
# none (removed): an empty 'd' record, as stl.c sends it (the image then follows Rust's fallbacks)
# `cd -P .` is a builtin (no fork, unlike $(pwd -P)); it changes PWD and OLDPWD, which are given back right after
_stl_pwd=$PWD _stl_oldset=${OLDPWD+x} _stl_old=${OLDPWD-}
if cd -P . 2>/dev/null; then cwd=$PWD; else cwd=; fi
case $cwd in /*) ;; *) cwd= ;; esac   # in a removed directory bash gives '.': no working directory
PWD=$_stl_pwd
if [ -n "$_stl_oldset" ]; then OLDPWD=$_stl_old; else unset OLDPWD; fi

{
  printf 'STL1\0t%s\0' "$token"
  for a in "$@"; do printf 'a%s\0' "$a"; done
  printf 'd%s\0' "$cwd"
  # the whole environment (exported variables), as the C launcher sends it: the caller's LC_ALL, SHLVL and $_
  for v in $(compgen -e); do
    case $v in
      STL_UMASK|STL_CLIENT_PID|_|SHLVL) continue ;;
      LC_ALL) printf 'eLC_ALL=%s\0' "${_stl_lc#=}"; continue ;;
    esac
    printf 'e%s=%s\0' "$v" "${!v}"
  done
  [ -n "$_stl_shlvl" ] && printf 'eSHLVL=%s\0' "$_stl_shlvl"
  printf 'e_=%s\0' "$_stl_u"
  case $info in *"declare -fx "*) # exported functions, as bash passes them on (BASH_FUNC_name%%=...)
    while IFS= read -r -d '' kv; do
      case $kv in BASH_FUNC_*|__BASH_FUNC*) printf 'e%s\0' "$kv" ;; esac
    done < <(env -0 2>/dev/null) ;;
  esac
  printf 'eSTL_UMASK=%s\0' "$um"
  printf 'eSTL_CLIENT_PID=%s\0' "$$"
  printf '\0'
} >&199


unhex() { # unhex HEX -> $path
  local h=$1 e= i
  for ((i = 0; i < ${#h}; i += 2)); do e+="\\x${h:i:2}"; done
  printf -v path '%b' "$e"
}
# 'r<hex path>': the file's bytes ('<count>' LF <bytes>) or '!' + Rust's io::Error text, from the caller's process
send_file() {
  unhex "$1"
  if command -v perl >/dev/null; then
    perl -e 'my $p = shift; my $d; sub fail { my $e = $! + 0; print "!$! (os error $e)\n"; exit 0 }
      open(my $f, "<", $p) or fail(); binmode $f; local $/; $d = <$f>; defined $d or fail(); print length($d), "\n", $d' -- "$path" >&199 0<&0 &
    kid=$!; wait $kid; kid=   # `wait` is interrupted by a trapped signal (a FIFO without writer must not block Ctrl-C)
    return
  fi
  local data
  if [ -d "$path" ]; then printf '!Is a directory (os error 21)\n' >&199
  elif [ ! -e "$path" ]; then printf '!No such file or directory (os error 2)\n' >&199
  elif [ ! -r "$path" ]; then printf '!Permission denied (os error 13)\n' >&199
  else data=$(cat -- "$path"; printf x); data=${data%x}; printf '%d\n%s' "${#data}" "$data" >&199
  fi
}
# 'l<hex path> <line>': append a call-log line (create_dir_all of the parent; errors ignored, as Rust's write_log)
append_log() {
  unhex "${1%% *}"
  case $path in */*) mkdir -p -- "${path%/*}" 2>/dev/null ;; esac
  if command -v perl >/dev/null; then # no redirection of our stderr: --log /dev/stderr must reach it
    # in the background: `wait` is interrupted by a trapped signal (a FIFO without a reader must not block Ctrl-C)
    perl -e 'open(my $f, ">>", $ARGV[0]) or exit 0; print $f "$ARGV[1]\n"' -- "$path" "${1#* }" &
    kid=$!; wait $kid
    while [ $? -gt 128 ] && kill -0 $kid 2>/dev/null; do wait $kid; done
    kid=
  else
    printf '%s\n' "${1#* }" >>"$path"
  fi
}

# stdout failed: as Rust's std, EBADF (e.g. opened read-only) is a sink, EPIPE kills by SIGPIPE, any other error is
# println!'s panic (exit 101). The write is retried with perl, which tells the error.
sink=
out_failed() { # TEXT
  command -v perl >/dev/null || die_by PIPE 141
  perl -e '$SIG{PIPE} = "IGNORE"; defined(syswrite(STDOUT, $ARGV[0])) and exit 0; my $e = $! + 0;
    exit $e if $e == 9 || $e == 32;
    print STDERR "\nthread '"'main'"' ($ARGV[1]) panicked at library/std/src/io/stdio.rs:1165:9:\n",
      "failed printing to stdout: $! (os error $e)\n",
      "note: run with `RUST_BACKTRACE=1` environment variable to display a backtrace\n";
    exit 101' -- "$1" "$$"
  case $? in
    0) ;;
    9) sink=1 ;;
    32) die_by PIPE 141 ;;
    *) printf 'c\n' >&199 2>/dev/null; exit 101 ;;
  esac
}

while :; do
  if ! IFS= read -r line <&199; then
    [ $? -gt 128 ] && continue   # a signal interrupted the read
    break
  fi
  case $line in
    o*) [ -n "$sink" ] || printf '%s\n' "${line:1}" 2>/dev/null || out_failed "${line:1}"$'\n' ;;
    p*) [ -n "$sink" ] || printf '%s' "${line:1}" 2>/dev/null || out_failed "${line:1}" ;;
    e*) printf '%s\n' "${line:1}" >&2 ;;
    E*) printf '%s' "${line:1}" >&2 ;;
    i*) data=$(cat 2>/dev/null; printf x); data=${data%x}; printf '%d\n%s' "${#data}" "$data" >&199 ;;
    r*) send_file "${line:1}" ;;
    l*) append_log "${line:1}" ;;
    h*) graceful=1 ;;
    x*) exit "${line:2}" ;;
  esac
done
echo "stl: the control image closed the connection before the exit code" >&2
exit 3
