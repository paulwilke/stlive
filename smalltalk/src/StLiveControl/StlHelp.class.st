"
The help texts and the version line, and per command path the subcommands, options and positionals with the facts
clap checked while it read a command line (value type, repeatable, hyphen values); StlClap uses them.

Generated once from the help of the Rust CLI 0.10.0 (clap); now the source of truth, edited by hand. A
level's `hidden` subcommands (ctl) are read like the others but not listed in its help.
"
Class {
	#name : 'StlHelp',
	#superclass : 'Object',
	#classInstVars : [
		'data'
	],
	#package : 'StLiveControl'
}

{ #category : 'accessing' }
StlHelp class >> data [
	"The parsed spec (ordered maps), read once."
	^ data ifNil: [ data := StlJson read: self json ]
]

{ #category : 'spec' }
StlHelp class >> json [
	"JSON keeps its line breaks as \n escapes, so the CR line ends of a loaded literal do not matter."
	^ '{
 "version": "stlive 0.12.0\n",
 "texts": {
  "": "Work inside a live Pharo image: eval, inspect, debug, fix, re-run.\n\nUsage: stlive [OPTIONS] <COMMAND>\n\nCommands:\n  init       One-time setup: download Pharo (14 by default, or --pharo 13) and build an image with the StLive server\n  attach     Load the StLive server into an image that is ALREADY running (another stlive/pharoctl server on --port)\n  instances  List instances known in the state directory. Temporary ones (from `test run --fresh`) are marked, and so are the orphaned ones: their run is gone, or their image died\n  start      Start the image headless in the background\n  stop       Stop the image (destructive: unsaved state and debug sessions are lost)\n  status     Image identity and status\n  ping       Check reachability\n  eval       Evaluate Smalltalk code: the argument, ''-'' (or no argument) for stdin, or --file. Exceptions become debug sessions\n  obj        Inspect objects by reference\n  find       Search the system\n  class      Classes\n  method     Methods\n  changes    Recorded changes made through this CLI\n  test       Tests\n  package    Packages\n  ui         Windows of a GUI image (start it with `start --gui`): list, screenshot, press buttons\n  open-ui    Open a URL in a chromeless app window (Chrome/Edge --app), e.g. the web UI of your application\n  debug      Debug sessions\n  image      Image persistence, info and cloning\n  save       Write changes made through this CLI back to Tonel files (minimal per-method diffs)\n  run        One-shot headless run of a program from Tonel sources in a FRESH image; stdout carries only the program''s result\n  drift      Compare the image with the Tonel files of a package: methods or classes that exist only on one side, or differ\n  load       Load a Metacello baseline; reports the packages that appeared, stale_packages (dropped by the baseline, still loaded) and not_reloaded_packages (loaded, but outside the requested groups)\n  raw        Send a raw command: stlive raw debug.frames session=dbg-1 limit=3\n  help       Print this message or the help of the given subcommand(s)\n\nOptions:\n  -i, --instance <INSTANCE>    Instance name (several images can run side by side) [env: STLIVE_INSTANCE=] [default: default]\n      --state-dir <STATE_DIR>  Directory holding instance state (port file, pid, log, config) [env: STLIVE_DIR=]\n      --pretty                 Pretty-print JSON\n      --log <LOG>              Append one JSON line per call (time, command, duration, output size, ok, key result fields) to this file [env: STLIVE_LOG=]\n      --tag <TAG>              Free-form marker written to the call log (scene, task, ...) [env: STLIVE_TAG=]\n      --text                   Human-readable indented text instead of JSON (exit codes are unchanged)\n  -h, --help                   Print help\n  -V, --version                Print version\n",
  "init": "One-time setup: download Pharo (14 by default, or --pharo 13) and build an image with the StLive server\n\nUsage: stlive init [OPTIONS]\n\nOptions:\n  -i, --instance <INSTANCE>    Instance name (several images can run side by side) [env: STLIVE_INSTANCE=] [default: default]\n      --pharo <PHARO>          Pharo major version to download and build: 13 or 14 (default: the version of the existing default template, else 14). A second version is installed beside the default one\n      --force                  Re-download and rebuild even if present\n      --state-dir <STATE_DIR>  Directory holding instance state (port file, pid, log, config) [env: STLIVE_DIR=]\n      --pretty                 Pretty-print JSON\n      --vm <VM>                Use this local Pharo VM instead of downloading (needs --image)\n      --image <IMAGE>          Use this pristine Pharo image as the base instead of downloading (needs --vm)\n      --log <LOG>              Append one JSON line per call (time, command, duration, output size, ok, key result fields) to this file [env: STLIVE_LOG=]\n      --tag <TAG>              Free-form marker written to the call log (scene, task, ...) [env: STLIVE_TAG=]\n      --text                   Human-readable indented text instead of JSON (exit codes are unchanged)\n  -h, --help                   Print help\n",
  "attach": "Load the StLive server into an image that is ALREADY running (another stlive/pharoctl server on --port)\n\nUsage: stlive attach [OPTIONS] --port <PORT>\n\nOptions:\n  -i, --instance <INSTANCE>    Instance name (several images can run side by side) [env: STLIVE_INSTANCE=] [default: default]\n      --port <PORT>            Port of the running server (its state file: <dir>/<instance>.port.json)\n      --pid <PID>              Process id of that image (found automatically if omitted (lsof or netstat))\n      --state-dir <STATE_DIR>  Directory holding instance state (port file, pid, log, config) [env: STLIVE_DIR=]\n      --pharo <PHARO>          Pharo major version of that image (default: asked from the running image)\n      --pretty                 Pretty-print JSON\n      --log <LOG>              Append one JSON line per call (time, command, duration, output size, ok, key result fields) to this file [env: STLIVE_LOG=]\n      --tag <TAG>              Free-form marker written to the call log (scene, task, ...) [env: STLIVE_TAG=]\n      --text                   Human-readable indented text instead of JSON (exit codes are unchanged)\n  -h, --help                   Print help\n",
  "instances": "List instances known in the state directory. Temporary ones (from `test run --fresh`) are marked, and so are the orphaned ones: their run is gone, or their image died\n\nUsage: stlive instances [OPTIONS]\n\nOptions:\n  -i, --instance <INSTANCE>    Instance name (several images can run side by side) [env: STLIVE_INSTANCE=] [default: default]\n      --prune-temporary        Stop and delete the orphaned temporary instances\n      --state-dir <STATE_DIR>  Directory holding instance state (port file, pid, log, config) [env: STLIVE_DIR=]\n      --pretty                 Pretty-print JSON\n      --log <LOG>              Append one JSON line per call (time, command, duration, output size, ok, key result fields) to this file [env: STLIVE_LOG=]\n      --tag <TAG>              Free-form marker written to the call log (scene, task, ...) [env: STLIVE_TAG=]\n      --text                   Human-readable indented text instead of JSON (exit codes are unchanged)\n  -h, --help                   Print help\n",
  "start": "Start the image headless in the background\n\nUsage: stlive start [OPTIONS]\n\nOptions:\n  -i, --instance <INSTANCE>    Instance name (several images can run side by side) [env: STLIVE_INSTANCE=] [default: default]\n      --vm <VM>                Pharo VM executable (remembered per instance) [env: STLIVE_VM=]\n      --image <IMAGE>          Image prepared with the StLive package (remembered per instance) [env: STLIVE_IMAGE=]\n      --state-dir <STATE_DIR>  Directory holding instance state (port file, pid, log, config) [env: STLIVE_DIR=]\n      --gui                    Start Pharo WITH its window (Morphic/Spec/Bloc development) instead of headless; everything else is the same\n      --pretty                 Pretty-print JSON\n      --gtk                    Start with `--worker --headless` (worker-process mode, for Spec-Gtk style development). Opt-in and unverified; plain headless keeps the image alive on Pharo 13 and 14\n      --log <LOG>              Append one JSON line per call (time, command, duration, output size, ok, key result fields) to this file [env: STLIVE_LOG=]\n      --tag <TAG>              Free-form marker written to the call log (scene, task, ...) [env: STLIVE_TAG=]\n      --vm-arg <VM_ARGS>       Extra VM option placed before the image (repeatable), e.g. --vm-arg=--worker. Not remembered\n      --pharo <PHARO>          Use the template of this Pharo major version (installed with `init --pharo N`). Default: the version this instance remembers, else the default template\n      --text                   Human-readable indented text instead of JSON (exit codes are unchanged)\n  -h, --help                   Print help\n",
  "stop": "Stop the image (destructive: unsaved state and debug sessions are lost)\n\nUsage: stlive stop [OPTIONS]\n\nOptions:\n      --force                  Stop even when the image holds suspended sessions, unsaved changes or object references (without it, such an instance is not stopped and the error says what would be lost)\n  -i, --instance <INSTANCE>    Instance name (several images can run side by side) [env: STLIVE_INSTANCE=] [default: default]\n      --state-dir <STATE_DIR>  Directory holding instance state (port file, pid, log, config) [env: STLIVE_DIR=]\n      --pretty                 Pretty-print JSON\n      --log <LOG>              Append one JSON line per call (time, command, duration, output size, ok, key result fields) to this file [env: STLIVE_LOG=]\n      --tag <TAG>              Free-form marker written to the call log (scene, task, ...) [env: STLIVE_TAG=]\n      --text                   Human-readable indented text instead of JSON (exit codes are unchanged)\n  -h, --help                   Print help\n",
  "status": "Image identity and status\n\nUsage: stlive status [OPTIONS]\n\nOptions:\n  -i, --instance <INSTANCE>    Instance name (several images can run side by side) [env: STLIVE_INSTANCE=] [default: default]\n      --state-dir <STATE_DIR>  Directory holding instance state (port file, pid, log, config) [env: STLIVE_DIR=]\n      --pretty                 Pretty-print JSON\n      --log <LOG>              Append one JSON line per call (time, command, duration, output size, ok, key result fields) to this file [env: STLIVE_LOG=]\n      --tag <TAG>              Free-form marker written to the call log (scene, task, ...) [env: STLIVE_TAG=]\n      --text                   Human-readable indented text instead of JSON (exit codes are unchanged)\n  -h, --help                   Print help\n",
  "ping": "Check reachability\n\nUsage: stlive ping [OPTIONS]\n\nOptions:\n  -i, --instance <INSTANCE>    Instance name (several images can run side by side) [env: STLIVE_INSTANCE=] [default: default]\n      --state-dir <STATE_DIR>  Directory holding instance state (port file, pid, log, config) [env: STLIVE_DIR=]\n      --pretty                 Pretty-print JSON\n      --log <LOG>              Append one JSON line per call (time, command, duration, output size, ok, key result fields) to this file [env: STLIVE_LOG=]\n      --tag <TAG>              Free-form marker written to the call log (scene, task, ...) [env: STLIVE_TAG=]\n      --text                   Human-readable indented text instead of JSON (exit codes are unchanged)\n  -h, --help                   Print help\n",
  "eval": "Evaluate Smalltalk code: the argument, ''-'' (or no argument) for stdin, or --file. Exceptions become debug sessions\n\nUsage: stlive eval [OPTIONS] [CODE]\n\nArguments:\n  [CODE]  \n\nOptions:\n      --file <FILE>                Read the code from this file (''-'' reads stdin); for code of several lines\n  -i, --instance <INSTANCE>        Instance name (several images can run side by side) [env: STLIVE_INSTANCE=] [default: default]\n      --print-limit <PRINT_LIMIT>  Characters of the value''s printString to show in `print` (default 120; --full gives the whole text as well) [env: STLIVE_PRINT_LIMIT=]\n      --state-dir <STATE_DIR>      Directory holding instance state (port file, pid, log, config) [env: STLIVE_DIR=]\n      --in <RECEIVER>              Object reference used as `self`\n      --pretty                     Pretty-print JSON\n      --log <LOG>                  Append one JSON line per call (time, command, duration, output size, ok, key result fields) to this file [env: STLIVE_LOG=]\n      --timeout <TIMEOUT>          Milliseconds before the running code is interrupted into a debug session\n      --full                       Also return the complete printString of the value as `text` (capped at 100000 chars)\n      --tag <TAG>                  Free-form marker written to the call log (scene, task, ...) [env: STLIVE_TAG=]\n      --no-session                 On failure report the error but do not keep a suspended debug session\n      --text                       Human-readable indented text instead of JSON (exit codes are unchanged)\n      --no-source                  Leave the statement text out of error frames\n      --ui                         Run in the GUI image''s UI process (safe for Spec/Morphic changes; needs `start --gui`)\n  -h, --help                       Print help\n",
  "obj": "Inspect objects by reference\n\nUsage: stlive obj [OPTIONS] <COMMAND>\n\nCommands:\n  show       Summary with instance variables (paginated)\n  items      Elements of a collection (paginated)\n  text       Full text of a string (or printString of any object), paginated by characters\n  var        One instance variable\n  compare    Compare two objects (identity, equality, class)\n  referrers  Objects that point to this one (registry and tool frames filtered out)\n  graph      Reachable graph: nodes with identity, edges with labels, cycles (back edges) and shared nodes\n  release    Forget a reference (or --all)\n  help       Print this message or the help of the given subcommand(s)\n\nOptions:\n  -i, --instance <INSTANCE>    Instance name (several images can run side by side) [env: STLIVE_INSTANCE=] [default: default]\n      --state-dir <STATE_DIR>  Directory holding instance state (port file, pid, log, config) [env: STLIVE_DIR=]\n      --pretty                 Pretty-print JSON\n      --log <LOG>              Append one JSON line per call (time, command, duration, output size, ok, key result fields) to this file [env: STLIVE_LOG=]\n      --tag <TAG>              Free-form marker written to the call log (scene, task, ...) [env: STLIVE_TAG=]\n      --text                   Human-readable indented text instead of JSON (exit codes are unchanged)\n  -h, --help                   Print help\n",
  "obj show": "Summary with instance variables (paginated)\n\nUsage: stlive obj show [OPTIONS] <REF>\n\nArguments:\n  <REF>  \n\nOptions:\n  -i, --instance <INSTANCE>    Instance name (several images can run side by side) [env: STLIVE_INSTANCE=] [default: default]\n      --offset <OFFSET>        \n      --limit <LIMIT>          \n      --state-dir <STATE_DIR>  Directory holding instance state (port file, pid, log, config) [env: STLIVE_DIR=]\n      --pretty                 Pretty-print JSON\n      --raw                    Also show internals of system collections\n      --log <LOG>              Append one JSON line per call (time, command, duration, output size, ok, key result fields) to this file [env: STLIVE_LOG=]\n      --tag <TAG>              Free-form marker written to the call log (scene, task, ...) [env: STLIVE_TAG=]\n      --text                   Human-readable indented text instead of JSON (exit codes are unchanged)\n  -h, --help                   Print help\n",
  "obj items": "Elements of a collection (paginated)\n\nUsage: stlive obj items [OPTIONS] <REF>\n\nArguments:\n  <REF>  \n\nOptions:\n  -i, --instance <INSTANCE>    Instance name (several images can run side by side) [env: STLIVE_INSTANCE=] [default: default]\n      --offset <OFFSET>        \n      --limit <LIMIT>          \n      --state-dir <STATE_DIR>  Directory holding instance state (port file, pid, log, config) [env: STLIVE_DIR=]\n      --pretty                 Pretty-print JSON\n      --log <LOG>              Append one JSON line per call (time, command, duration, output size, ok, key result fields) to this file [env: STLIVE_LOG=]\n      --tag <TAG>              Free-form marker written to the call log (scene, task, ...) [env: STLIVE_TAG=]\n      --text                   Human-readable indented text instead of JSON (exit codes are unchanged)\n  -h, --help                   Print help\n",
  "obj text": "Full text of a string (or printString of any object), paginated by characters\n\nUsage: stlive obj text [OPTIONS] <REF>\n\nArguments:\n  <REF>  \n\nOptions:\n  -i, --instance <INSTANCE>    Instance name (several images can run side by side) [env: STLIVE_INSTANCE=] [default: default]\n      --offset <OFFSET>        \n      --limit <LIMIT>          \n      --state-dir <STATE_DIR>  Directory holding instance state (port file, pid, log, config) [env: STLIVE_DIR=]\n      --pretty                 Pretty-print JSON\n      --log <LOG>              Append one JSON line per call (time, command, duration, output size, ok, key result fields) to this file [env: STLIVE_LOG=]\n      --tag <TAG>              Free-form marker written to the call log (scene, task, ...) [env: STLIVE_TAG=]\n      --text                   Human-readable indented text instead of JSON (exit codes are unchanged)\n  -h, --help                   Print help\n",
  "obj var": "One instance variable\n\nUsage: stlive obj var [OPTIONS] <REF> <NAME>\n\nArguments:\n  <REF>   \n  <NAME>  \n\nOptions:\n  -i, --instance <INSTANCE>    Instance name (several images can run side by side) [env: STLIVE_INSTANCE=] [default: default]\n      --state-dir <STATE_DIR>  Directory holding instance state (port file, pid, log, config) [env: STLIVE_DIR=]\n      --pretty                 Pretty-print JSON\n      --log <LOG>              Append one JSON line per call (time, command, duration, output size, ok, key result fields) to this file [env: STLIVE_LOG=]\n      --tag <TAG>              Free-form marker written to the call log (scene, task, ...) [env: STLIVE_TAG=]\n      --text                   Human-readable indented text instead of JSON (exit codes are unchanged)\n  -h, --help                   Print help\n",
  "obj compare": "Compare two objects (identity, equality, class)\n\nUsage: stlive obj compare [OPTIONS] <A> <B>\n\nArguments:\n  <A>  \n  <B>  \n\nOptions:\n  -i, --instance <INSTANCE>    Instance name (several images can run side by side) [env: STLIVE_INSTANCE=] [default: default]\n      --state-dir <STATE_DIR>  Directory holding instance state (port file, pid, log, config) [env: STLIVE_DIR=]\n      --pretty                 Pretty-print JSON\n      --log <LOG>              Append one JSON line per call (time, command, duration, output size, ok, key result fields) to this file [env: STLIVE_LOG=]\n      --tag <TAG>              Free-form marker written to the call log (scene, task, ...) [env: STLIVE_TAG=]\n      --text                   Human-readable indented text instead of JSON (exit codes are unchanged)\n  -h, --help                   Print help\n",
  "obj referrers": "Objects that point to this one (registry and tool frames filtered out)\n\nUsage: stlive obj referrers [OPTIONS] <REF>\n\nArguments:\n  <REF>  \n\nOptions:\n  -i, --instance <INSTANCE>    Instance name (several images can run side by side) [env: STLIVE_INSTANCE=] [default: default]\n      --limit <LIMIT>          \n      --state-dir <STATE_DIR>  Directory holding instance state (port file, pid, log, config) [env: STLIVE_DIR=]\n      --pretty                 Pretty-print JSON\n      --log <LOG>              Append one JSON line per call (time, command, duration, output size, ok, key result fields) to this file [env: STLIVE_LOG=]\n      --tag <TAG>              Free-form marker written to the call log (scene, task, ...) [env: STLIVE_TAG=]\n      --text                   Human-readable indented text instead of JSON (exit codes are unchanged)\n  -h, --help                   Print help\n",
  "obj graph": "Reachable graph: nodes with identity, edges with labels, cycles (back edges) and shared nodes\n\nUsage: stlive obj graph [OPTIONS] <REF>\n\nArguments:\n  <REF>  \n\nOptions:\n      --depth <DEPTH>          \n  -i, --instance <INSTANCE>    Instance name (several images can run side by side) [env: STLIVE_INSTANCE=] [default: default]\n      --max-nodes <MAX_NODES>  \n      --state-dir <STATE_DIR>  Directory holding instance state (port file, pid, log, config) [env: STLIVE_DIR=]\n      --pretty                 Pretty-print JSON\n      --log <LOG>              Append one JSON line per call (time, command, duration, output size, ok, key result fields) to this file [env: STLIVE_LOG=]\n      --tag <TAG>              Free-form marker written to the call log (scene, task, ...) [env: STLIVE_TAG=]\n      --text                   Human-readable indented text instead of JSON (exit codes are unchanged)\n  -h, --help                   Print help\n",
  "obj release": "Forget a reference (or --all)\n\nUsage: stlive obj release [OPTIONS] [REF]\n\nArguments:\n  [REF]  \n\nOptions:\n      --all                    \n  -i, --instance <INSTANCE>    Instance name (several images can run side by side) [env: STLIVE_INSTANCE=] [default: default]\n      --state-dir <STATE_DIR>  Directory holding instance state (port file, pid, log, config) [env: STLIVE_DIR=]\n      --pretty                 Pretty-print JSON\n      --log <LOG>              Append one JSON line per call (time, command, duration, output size, ok, key result fields) to this file [env: STLIVE_LOG=]\n      --tag <TAG>              Free-form marker written to the call log (scene, task, ...) [env: STLIVE_TAG=]\n      --text                   Human-readable indented text instead of JSON (exit codes are unchanged)\n  -h, --help                   Print help\n",
  "obj help": "Print this message or the help of the given subcommand(s)\n\nUsage: stlive obj help [COMMAND]...\n\nArguments:\n  [COMMAND]...  Print help for the subcommand(s)\n",
  "find": "Search the system\n\nUsage: stlive find [OPTIONS] <COMMAND>\n\nCommands:\n  class         \n  package       \n  implementors  \n  senders       \n  help          Print this message or the help of the given subcommand(s)\n\nOptions:\n  -i, --instance <INSTANCE>    Instance name (several images can run side by side) [env: STLIVE_INSTANCE=] [default: default]\n      --state-dir <STATE_DIR>  Directory holding instance state (port file, pid, log, config) [env: STLIVE_DIR=]\n      --pretty                 Pretty-print JSON\n      --log <LOG>              Append one JSON line per call (time, command, duration, output size, ok, key result fields) to this file [env: STLIVE_LOG=]\n      --tag <TAG>              Free-form marker written to the call log (scene, task, ...) [env: STLIVE_TAG=]\n      --text                   Human-readable indented text instead of JSON (exit codes are unchanged)\n  -h, --help                   Print help\n",
  "find class": "Usage: stlive find class [OPTIONS] <PATTERN>\n\nArguments:\n  <PATTERN>  \n\nOptions:\n  -i, --instance <INSTANCE>    Instance name (several images can run side by side) [env: STLIVE_INSTANCE=] [default: default]\n      --limit <LIMIT>          \n      --state-dir <STATE_DIR>  Directory holding instance state (port file, pid, log, config) [env: STLIVE_DIR=]\n      --pretty                 Pretty-print JSON\n      --log <LOG>              Append one JSON line per call (time, command, duration, output size, ok, key result fields) to this file [env: STLIVE_LOG=]\n      --tag <TAG>              Free-form marker written to the call log (scene, task, ...) [env: STLIVE_TAG=]\n      --text                   Human-readable indented text instead of JSON (exit codes are unchanged)\n  -h, --help                   Print help\n",
  "find package": "Usage: stlive find package [OPTIONS] <PATTERN>\n\nArguments:\n  <PATTERN>  \n\nOptions:\n  -i, --instance <INSTANCE>    Instance name (several images can run side by side) [env: STLIVE_INSTANCE=] [default: default]\n      --limit <LIMIT>          \n      --state-dir <STATE_DIR>  Directory holding instance state (port file, pid, log, config) [env: STLIVE_DIR=]\n      --pretty                 Pretty-print JSON\n      --log <LOG>              Append one JSON line per call (time, command, duration, output size, ok, key result fields) to this file [env: STLIVE_LOG=]\n      --tag <TAG>              Free-form marker written to the call log (scene, task, ...) [env: STLIVE_TAG=]\n      --text                   Human-readable indented text instead of JSON (exit codes are unchanged)\n  -h, --help                   Print help\n",
  "find implementors": "Usage: stlive find implementors [OPTIONS] <SELECTOR>\n\nArguments:\n  <SELECTOR>  \n\nOptions:\n  -i, --instance <INSTANCE>    Instance name (several images can run side by side) [env: STLIVE_INSTANCE=] [default: default]\n      --limit <LIMIT>          \n      --state-dir <STATE_DIR>  Directory holding instance state (port file, pid, log, config) [env: STLIVE_DIR=]\n      --pretty                 Pretty-print JSON\n      --log <LOG>              Append one JSON line per call (time, command, duration, output size, ok, key result fields) to this file [env: STLIVE_LOG=]\n      --tag <TAG>              Free-form marker written to the call log (scene, task, ...) [env: STLIVE_TAG=]\n      --text                   Human-readable indented text instead of JSON (exit codes are unchanged)\n  -h, --help                   Print help\n",
  "find senders": "Usage: stlive find senders [OPTIONS] <SELECTOR>\n\nArguments:\n  <SELECTOR>  \n\nOptions:\n  -i, --instance <INSTANCE>    Instance name (several images can run side by side) [env: STLIVE_INSTANCE=] [default: default]\n      --limit <LIMIT>          \n      --state-dir <STATE_DIR>  Directory holding instance state (port file, pid, log, config) [env: STLIVE_DIR=]\n      --pretty                 Pretty-print JSON\n      --log <LOG>              Append one JSON line per call (time, command, duration, output size, ok, key result fields) to this file [env: STLIVE_LOG=]\n      --tag <TAG>              Free-form marker written to the call log (scene, task, ...) [env: STLIVE_TAG=]\n      --text                   Human-readable indented text instead of JSON (exit codes are unchanged)\n  -h, --help                   Print help\n",
  "find help": "Print this message or the help of the given subcommand(s)\n\nUsage: stlive find help [COMMAND]...\n\nArguments:\n  [COMMAND]...  Print help for the subcommand(s)\n",
  "class": "Classes\n\nUsage: stlive class [OPTIONS] <COMMAND>\n\nCommands:\n  show    Hierarchy, variables, methods (''Foo'' or ''Foo class'')\n  create  Create (or redefine) a class, or a trait with --trait\n  help    Print this message or the help of the given subcommand(s)\n\nOptions:\n  -i, --instance <INSTANCE>    Instance name (several images can run side by side) [env: STLIVE_INSTANCE=] [default: default]\n      --state-dir <STATE_DIR>  Directory holding instance state (port file, pid, log, config) [env: STLIVE_DIR=]\n      --pretty                 Pretty-print JSON\n      --log <LOG>              Append one JSON line per call (time, command, duration, output size, ok, key result fields) to this file [env: STLIVE_LOG=]\n      --tag <TAG>              Free-form marker written to the call log (scene, task, ...) [env: STLIVE_TAG=]\n      --text                   Human-readable indented text instead of JSON (exit codes are unchanged)\n  -h, --help                   Print help\n",
  "class show": "Hierarchy, variables, methods (''Foo'' or ''Foo class'')\n\nUsage: stlive class show [OPTIONS] <NAME>\n\nArguments:\n  <NAME>  \n\nOptions:\n  -i, --instance <INSTANCE>    Instance name (several images can run side by side) [env: STLIVE_INSTANCE=] [default: default]\n      --offset <OFFSET>        \n      --limit <LIMIT>          \n      --state-dir <STATE_DIR>  Directory holding instance state (port file, pid, log, config) [env: STLIVE_DIR=]\n      --pretty                 Pretty-print JSON\n      --log <LOG>              Append one JSON line per call (time, command, duration, output size, ok, key result fields) to this file [env: STLIVE_LOG=]\n      --tag <TAG>              Free-form marker written to the call log (scene, task, ...) [env: STLIVE_TAG=]\n      --text                   Human-readable indented text instead of JSON (exit codes are unchanged)\n  -h, --help                   Print help\n",
  "class create": "Create (or redefine) a class, or a trait with --trait\n\nUsage: stlive class create [OPTIONS] <NAME>\n\nArguments:\n  <NAME>  \n\nOptions:\n  -i, --instance <INSTANCE>        Instance name (several images can run side by side) [env: STLIVE_INSTANCE=] [default: default]\n      --superclass <SUPERCLASS>    \n      --ivars <IVARS>              Space separated instance variable names\n      --state-dir <STATE_DIR>      Directory holding instance state (port file, pid, log, config) [env: STLIVE_DIR=]\n      --package <PACKAGE>          \n      --pretty                     Pretty-print JSON\n      --log <LOG>                  Append one JSON line per call (time, command, duration, output size, ok, key result fields) to this file [env: STLIVE_LOG=]\n      --trait                      Create a trait instead of a class (Tonel: Name.trait.st)\n      --tag <TAG>                  Free-form marker written to the call log (scene, task, ...) [env: STLIVE_TAG=]\n      --traits <TRAITS>            Trait composition the class uses, e.g. ''TFoo + TBar''\n      --class-ivars <CLASS_IVARS>  Instance variables on the class side (space separated)\n      --text                       Human-readable indented text instead of JSON (exit codes are unchanged)\n      --class-vars <CLASS_VARS>    Class variables (space separated)\n      --comment <COMMENT>          Class comment\n  -h, --help                       Print help\n",
  "class help": "Print this message or the help of the given subcommand(s)\n\nUsage: stlive class help [COMMAND]...\n\nArguments:\n  [COMMAND]...  Print help for the subcommand(s)\n",
  "method": "Methods\n\nUsage: stlive method [OPTIONS] <COMMAND>\n\nCommands:\n  show     Source of Class>>selector\n  compile  Compile a method into a class (source from --source, --file or stdin)\n  remove   Remove a method (destructive)\n  help     Print this message or the help of the given subcommand(s)\n\nOptions:\n  -i, --instance <INSTANCE>    Instance name (several images can run side by side) [env: STLIVE_INSTANCE=] [default: default]\n      --state-dir <STATE_DIR>  Directory holding instance state (port file, pid, log, config) [env: STLIVE_DIR=]\n      --pretty                 Pretty-print JSON\n      --log <LOG>              Append one JSON line per call (time, command, duration, output size, ok, key result fields) to this file [env: STLIVE_LOG=]\n      --tag <TAG>              Free-form marker written to the call log (scene, task, ...) [env: STLIVE_TAG=]\n      --text                   Human-readable indented text instead of JSON (exit codes are unchanged)\n  -h, --help                   Print help\n",
  "method show": "Source of Class>>selector\n\nUsage: stlive method show [OPTIONS] <TARGET>\n\nArguments:\n  <TARGET>  \n\nOptions:\n  -i, --instance <INSTANCE>    Instance name (several images can run side by side) [env: STLIVE_INSTANCE=] [default: default]\n      --state-dir <STATE_DIR>  Directory holding instance state (port file, pid, log, config) [env: STLIVE_DIR=]\n      --pretty                 Pretty-print JSON\n      --log <LOG>              Append one JSON line per call (time, command, duration, output size, ok, key result fields) to this file [env: STLIVE_LOG=]\n      --tag <TAG>              Free-form marker written to the call log (scene, task, ...) [env: STLIVE_TAG=]\n      --text                   Human-readable indented text instead of JSON (exit codes are unchanged)\n  -h, --help                   Print help\n",
  "method compile": "Compile a method into a class (source from --source, --file or stdin)\n\nUsage: stlive method compile [OPTIONS] <CLASS> [SOURCE_ARG]\n\nArguments:\n  <CLASS>       \n  [SOURCE_ARG]  Method source; ''-'' reads stdin (same as omitting it)\n\nOptions:\n  -i, --instance <INSTANCE>    Instance name (several images can run side by side) [env: STLIVE_INSTANCE=] [default: default]\n      --source <SOURCE>        \n      --file <FILE>            Read the source from a file (''-'' = stdin)\n      --state-dir <STATE_DIR>  Directory holding instance state (port file, pid, log, config) [env: STLIVE_DIR=]\n      --pretty                 Pretty-print JSON\n      --protocol <PROTOCOL>    \n      --log <LOG>              Append one JSON line per call (time, command, duration, output size, ok, key result fields) to this file [env: STLIVE_LOG=]\n      --ui                     Compile in the UI process (open Spec/Morphic windows are rebuilt safely; needs `start --gui`)\n      --tag <TAG>              Free-form marker written to the call log (scene, task, ...) [env: STLIVE_TAG=]\n      --text                   Human-readable indented text instead of JSON (exit codes are unchanged)\n  -h, --help                   Print help\n",
  "method remove": "Remove a method (destructive)\n\nUsage: stlive method remove [OPTIONS] <CLASS> <SELECTOR>\n\nArguments:\n  <CLASS>     \n  <SELECTOR>  \n\nOptions:\n      --force                  \n  -i, --instance <INSTANCE>    Instance name (several images can run side by side) [env: STLIVE_INSTANCE=] [default: default]\n      --state-dir <STATE_DIR>  Directory holding instance state (port file, pid, log, config) [env: STLIVE_DIR=]\n      --pretty                 Pretty-print JSON\n      --log <LOG>              Append one JSON line per call (time, command, duration, output size, ok, key result fields) to this file [env: STLIVE_LOG=]\n      --tag <TAG>              Free-form marker written to the call log (scene, task, ...) [env: STLIVE_TAG=]\n      --text                   Human-readable indented text instead of JSON (exit codes are unchanged)\n  -h, --help                   Print help\n",
  "method help": "Print this message or the help of the given subcommand(s)\n\nUsage: stlive method help [COMMAND]...\n\nArguments:\n  [COMMAND]...  Print help for the subcommand(s)\n",
  "changes": "Recorded changes made through this CLI\n\nUsage: stlive changes [OPTIONS] <COMMAND>\n\nCommands:\n  list   Recorded changes (also those made by eval or the IDE); --since N lists entries after index N\n  watch  Stream new changes as JSON lines until interrupted (polls every --interval ms)\n  show   \n  help   Print this message or the help of the given subcommand(s)\n\nOptions:\n  -i, --instance <INSTANCE>    Instance name (several images can run side by side) [env: STLIVE_INSTANCE=] [default: default]\n      --state-dir <STATE_DIR>  Directory holding instance state (port file, pid, log, config) [env: STLIVE_DIR=]\n      --pretty                 Pretty-print JSON\n      --log <LOG>              Append one JSON line per call (time, command, duration, output size, ok, key result fields) to this file [env: STLIVE_LOG=]\n      --tag <TAG>              Free-form marker written to the call log (scene, task, ...) [env: STLIVE_TAG=]\n      --text                   Human-readable indented text instead of JSON (exit codes are unchanged)\n  -h, --help                   Print help\n",
  "changes list": "Recorded changes (also those made by eval or the IDE); --since N lists entries after index N\n\nUsage: stlive changes list [OPTIONS]\n\nOptions:\n  -i, --instance <INSTANCE>    Instance name (several images can run side by side) [env: STLIVE_INSTANCE=] [default: default]\n      --offset <OFFSET>        \n      --limit <LIMIT>          \n      --state-dir <STATE_DIR>  Directory holding instance state (port file, pid, log, config) [env: STLIVE_DIR=]\n      --pretty                 Pretty-print JSON\n      --since <SINCE>          \n      --log <LOG>              Append one JSON line per call (time, command, duration, output size, ok, key result fields) to this file [env: STLIVE_LOG=]\n      --tag <TAG>              Free-form marker written to the call log (scene, task, ...) [env: STLIVE_TAG=]\n      --text                   Human-readable indented text instead of JSON (exit codes are unchanged)\n  -h, --help                   Print help\n",
  "changes watch": "Stream new changes as JSON lines until interrupted (polls every --interval ms)\n\nUsage: stlive changes watch [OPTIONS]\n\nOptions:\n  -i, --instance <INSTANCE>    Instance name (several images can run side by side) [env: STLIVE_INSTANCE=] [default: default]\n      --interval <INTERVAL>    [default: 500]\n      --state-dir <STATE_DIR>  Directory holding instance state (port file, pid, log, config) [env: STLIVE_DIR=]\n      --pretty                 Pretty-print JSON\n      --log <LOG>              Append one JSON line per call (time, command, duration, output size, ok, key result fields) to this file [env: STLIVE_LOG=]\n      --tag <TAG>              Free-form marker written to the call log (scene, task, ...) [env: STLIVE_TAG=]\n      --text                   Human-readable indented text instead of JSON (exit codes are unchanged)\n  -h, --help                   Print help\n",
  "changes show": "Usage: stlive changes show [OPTIONS] <INDEX>\n\nArguments:\n  <INDEX>  \n\nOptions:\n  -i, --instance <INSTANCE>    Instance name (several images can run side by side) [env: STLIVE_INSTANCE=] [default: default]\n      --state-dir <STATE_DIR>  Directory holding instance state (port file, pid, log, config) [env: STLIVE_DIR=]\n      --pretty                 Pretty-print JSON\n      --log <LOG>              Append one JSON line per call (time, command, duration, output size, ok, key result fields) to this file [env: STLIVE_LOG=]\n      --tag <TAG>              Free-form marker written to the call log (scene, task, ...) [env: STLIVE_TAG=]\n      --text                   Human-readable indented text instead of JSON (exit codes are unchanged)\n  -h, --help                   Print help\n",
  "changes help": "Print this message or the help of the given subcommand(s)\n\nUsage: stlive changes help [COMMAND]...\n\nArguments:\n  [COMMAND]...  Print help for the subcommand(s)\n",
  "test": "Tests\n\nUsage: stlive test [OPTIONS] <COMMAND>\n\nCommands:\n  list  List test classes (substring or glob on class or package name)\n  run   Run tests: classes, packages, ''Class>>selector'' or glob patterns (`*`, `?`); --fresh runs them in a new image\n  help  Print this message or the help of the given subcommand(s)\n\nOptions:\n  -i, --instance <INSTANCE>    Instance name (several images can run side by side) [env: STLIVE_INSTANCE=] [default: default]\n      --state-dir <STATE_DIR>  Directory holding instance state (port file, pid, log, config) [env: STLIVE_DIR=]\n      --pretty                 Pretty-print JSON\n      --log <LOG>              Append one JSON line per call (time, command, duration, output size, ok, key result fields) to this file [env: STLIVE_LOG=]\n      --tag <TAG>              Free-form marker written to the call log (scene, task, ...) [env: STLIVE_TAG=]\n      --text                   Human-readable indented text instead of JSON (exit codes are unchanged)\n  -h, --help                   Print help\n",
  "test list": "List test classes (substring or glob on class or package name)\n\nUsage: stlive test list [OPTIONS] [PATTERN]\n\nArguments:\n  [PATTERN]  \n\nOptions:\n  -i, --instance <INSTANCE>    Instance name (several images can run side by side) [env: STLIVE_INSTANCE=] [default: default]\n      --limit <LIMIT>          \n      --state-dir <STATE_DIR>  Directory holding instance state (port file, pid, log, config) [env: STLIVE_DIR=]\n      --pretty                 Pretty-print JSON\n      --log <LOG>              Append one JSON line per call (time, command, duration, output size, ok, key result fields) to this file [env: STLIVE_LOG=]\n      --tag <TAG>              Free-form marker written to the call log (scene, task, ...) [env: STLIVE_TAG=]\n      --text                   Human-readable indented text instead of JSON (exit codes are unchanged)\n  -h, --help                   Print help\n",
  "test run": "Run tests: classes, packages, ''Class>>selector'' or glob patterns (`*`, `?`); --fresh runs them in a new image\n\nUsage: stlive test run [OPTIONS] [TARGETS]...\n\nArguments:\n  [TARGETS]...  Targets, e.g. ''Orbit-*-Tests'' Other-Tests ''Foo>>testBar''. With --fresh, the default is the test packages of the baseline''s group Tests; without such a group, every package the load added that ends in -Tests\n\nOptions:\n  -i, --instance <INSTANCE>          Instance name (several images can run side by side) [env: STLIVE_INSTANCE=] [default: default]\n      --timeout <TIMEOUT>            Milliseconds per test\n      --keep-sessions                Keep every failing test''s debug session (default: one per failure group, the rest are ended)\n      --state-dir <STATE_DIR>        Directory holding instance state (port file, pid, log, config) [env: STLIVE_DIR=]\n      --discard-sessions             End all sessions of this run, including the representative one per group\n      --pretty                       Pretty-print JSON\n      --log <LOG>                    Append one JSON line per call (time, command, duration, output size, ok, key result fields) to this file [env: STLIVE_LOG=]\n      --skips-fail                   Exit with 1 when tests were skipped (`self skip`), for projects whose policy treats skips as failures\n      --fresh                        Run in a FRESH temporary instance: start it from the template, load --load with --repository, run the targets, then stop it and delete its files. Exit 6 when the load fails (error or warnings). Your own instance (-i) is never touched\n      --tag <TAG>                    Free-form marker written to the call log (scene, task, ...) [env: STLIVE_TAG=]\n      --load <LOAD>                  With --fresh: baseline to load, without the BaselineOf prefix (e.g. Orbit)\n      --text                         Human-readable indented text instead of JSON (exit codes are unchanged)\n      --repository <REPOSITORY>      With --fresh: repository of the baseline, e.g. tonel:///abs/path/src\n      --group <GROUPS>               With --fresh: groups to load (repeatable); default group if none\n      --keep                         With --fresh: keep the instance running after the run (its name is in the output) to debug the failing tests with `stlive -i NAME debug ...`; stop it with `stlive -i NAME stop --force`\n      --load-timeout <LOAD_TIMEOUT>  With --fresh: milliseconds the baseline load may take (default 600000)\n      --pharo <PHARO>                With --fresh: Pharo major version of the template to use (default: the default template)\n  -h, --help                         Print help\n",
  "test help": "Print this message or the help of the given subcommand(s)\n\nUsage: stlive test help [COMMAND]...\n\nArguments:\n  [COMMAND]...  Print help for the subcommand(s)\n",
  "package": "Packages\n\nUsage: stlive package [OPTIONS] <COMMAND>\n\nCommands:\n  list  List packages (substring or glob like ''Mapless*''; default all)\n  help  Print this message or the help of the given subcommand(s)\n\nOptions:\n  -i, --instance <INSTANCE>    Instance name (several images can run side by side) [env: STLIVE_INSTANCE=] [default: default]\n      --state-dir <STATE_DIR>  Directory holding instance state (port file, pid, log, config) [env: STLIVE_DIR=]\n      --pretty                 Pretty-print JSON\n      --log <LOG>              Append one JSON line per call (time, command, duration, output size, ok, key result fields) to this file [env: STLIVE_LOG=]\n      --tag <TAG>              Free-form marker written to the call log (scene, task, ...) [env: STLIVE_TAG=]\n      --text                   Human-readable indented text instead of JSON (exit codes are unchanged)\n  -h, --help                   Print help\n",
  "package list": "List packages (substring or glob like ''Mapless*''; default all)\n\nUsage: stlive package list [OPTIONS] [PATTERN]\n\nArguments:\n  [PATTERN]  \n\nOptions:\n  -i, --instance <INSTANCE>    Instance name (several images can run side by side) [env: STLIVE_INSTANCE=] [default: default]\n      --limit <LIMIT>          \n      --state-dir <STATE_DIR>  Directory holding instance state (port file, pid, log, config) [env: STLIVE_DIR=]\n      --pretty                 Pretty-print JSON\n      --log <LOG>              Append one JSON line per call (time, command, duration, output size, ok, key result fields) to this file [env: STLIVE_LOG=]\n      --tag <TAG>              Free-form marker written to the call log (scene, task, ...) [env: STLIVE_TAG=]\n      --text                   Human-readable indented text instead of JSON (exit codes are unchanged)\n  -h, --help                   Print help\n",
  "package help": "Print this message or the help of the given subcommand(s)\n\nUsage: stlive package help [COMMAND]...\n\nArguments:\n  [COMMAND]...  Print help for the subcommand(s)\n",
  "ui": "Windows of a GUI image (start it with `start --gui`): list, screenshot, press buttons\n\nUsage: stlive ui [OPTIONS] <COMMAND>\n\nCommands:\n  windows     Open windows with title, presenter class, bounds and an object reference\n  screenshot  PNG of the whole world or one window (index from `ui windows` or part of the title)\n  press       Press a button by its label (or the presenter variable name) inside the UI process\n  help        Print this message or the help of the given subcommand(s)\n\nOptions:\n  -i, --instance <INSTANCE>    Instance name (several images can run side by side) [env: STLIVE_INSTANCE=] [default: default]\n      --state-dir <STATE_DIR>  Directory holding instance state (port file, pid, log, config) [env: STLIVE_DIR=]\n      --pretty                 Pretty-print JSON\n      --log <LOG>              Append one JSON line per call (time, command, duration, output size, ok, key result fields) to this file [env: STLIVE_LOG=]\n      --tag <TAG>              Free-form marker written to the call log (scene, task, ...) [env: STLIVE_TAG=]\n      --text                   Human-readable indented text instead of JSON (exit codes are unchanged)\n  -h, --help                   Print help\n",
  "ui windows": "Open windows with title, presenter class, bounds and an object reference\n\nUsage: stlive ui windows [OPTIONS]\n\nOptions:\n  -i, --instance <INSTANCE>    Instance name (several images can run side by side) [env: STLIVE_INSTANCE=] [default: default]\n      --state-dir <STATE_DIR>  Directory holding instance state (port file, pid, log, config) [env: STLIVE_DIR=]\n      --pretty                 Pretty-print JSON\n      --log <LOG>              Append one JSON line per call (time, command, duration, output size, ok, key result fields) to this file [env: STLIVE_LOG=]\n      --tag <TAG>              Free-form marker written to the call log (scene, task, ...) [env: STLIVE_TAG=]\n      --text                   Human-readable indented text instead of JSON (exit codes are unchanged)\n  -h, --help                   Print help\n",
  "ui screenshot": "PNG of the whole world or one window (index from `ui windows` or part of the title)\n\nUsage: stlive ui screenshot [OPTIONS]\n\nOptions:\n  -i, --instance <INSTANCE>    Instance name (several images can run side by side) [env: STLIVE_INSTANCE=] [default: default]\n      --window <WINDOW>        \n      --out <OUT>              Output file (default: <state dir>/screenshots/<instance>-<time>.png)\n      --state-dir <STATE_DIR>  Directory holding instance state (port file, pid, log, config) [env: STLIVE_DIR=]\n      --pretty                 Pretty-print JSON\n      --log <LOG>              Append one JSON line per call (time, command, duration, output size, ok, key result fields) to this file [env: STLIVE_LOG=]\n      --tag <TAG>              Free-form marker written to the call log (scene, task, ...) [env: STLIVE_TAG=]\n      --text                   Human-readable indented text instead of JSON (exit codes are unchanged)\n  -h, --help                   Print help\n",
  "ui press": "Press a button by its label (or the presenter variable name) inside the UI process\n\nUsage: stlive ui press [OPTIONS] <TARGET>\n\nArguments:\n  <TARGET>  \n\nOptions:\n  -i, --instance <INSTANCE>    Instance name (several images can run side by side) [env: STLIVE_INSTANCE=] [default: default]\n      --window <WINDOW>        \n      --state-dir <STATE_DIR>  Directory holding instance state (port file, pid, log, config) [env: STLIVE_DIR=]\n      --timeout <TIMEOUT>      \n      --pretty                 Pretty-print JSON\n      --log <LOG>              Append one JSON line per call (time, command, duration, output size, ok, key result fields) to this file [env: STLIVE_LOG=]\n      --tag <TAG>              Free-form marker written to the call log (scene, task, ...) [env: STLIVE_TAG=]\n      --text                   Human-readable indented text instead of JSON (exit codes are unchanged)\n  -h, --help                   Print help\n",
  "ui help": "Print this message or the help of the given subcommand(s)\n\nUsage: stlive ui help [COMMAND]...\n\nArguments:\n  [COMMAND]...  Print help for the subcommand(s)\n",
  "open-ui": "Open a URL in a chromeless app window (Chrome/Edge --app), e.g. the web UI of your application\n\nUsage: stlive open-ui [OPTIONS] <URL>\n\nArguments:\n  <URL>  \n\nOptions:\n      --browser <BROWSER>      Browser executable or app name (default: Chrome on macOS, Edge on Windows, first Chrome/Chromium found on Linux)\n  -i, --instance <INSTANCE>    Instance name (several images can run side by side) [env: STLIVE_INSTANCE=] [default: default]\n      --state-dir <STATE_DIR>  Directory holding instance state (port file, pid, log, config) [env: STLIVE_DIR=]\n      --pretty                 Pretty-print JSON\n      --log <LOG>              Append one JSON line per call (time, command, duration, output size, ok, key result fields) to this file [env: STLIVE_LOG=]\n      --tag <TAG>              Free-form marker written to the call log (scene, task, ...) [env: STLIVE_TAG=]\n      --text                   Human-readable indented text instead of JSON (exit codes are unchanged)\n  -h, --help                   Print help\n",
  "debug": "Debug sessions\n\nUsage: stlive debug [OPTIONS] <COMMAND>\n\nCommands:\n  list       Sessions (ended ones only with --all)\n  inspect    Compact description of a session\n  frames     A page of frames (default 5)\n  frame      One frame in detail (source, receiver, variables)\n  locals     Arguments and temporaries of a frame\n  receiver   Receiver of a frame as an inspectable object\n  eval       Evaluate code in a frame (temporaries visible; --frame N, default 0 = top frame)\n  resume     CONTINUE the suspended execution (does not re-run; does not prove a fix)\n  restart    Unwind to a frame and RESTART it with the current method code\n  return     Make a frame return a value and continue\n  rerun      RE-RUN the original operation from scratch with current code\n  terminate  Terminate a session (runs unwind blocks) or --all\n  help       Print this message or the help of the given subcommand(s)\n\nOptions:\n  -i, --instance <INSTANCE>    Instance name (several images can run side by side) [env: STLIVE_INSTANCE=] [default: default]\n      --state-dir <STATE_DIR>  Directory holding instance state (port file, pid, log, config) [env: STLIVE_DIR=]\n      --pretty                 Pretty-print JSON\n      --log <LOG>              Append one JSON line per call (time, command, duration, output size, ok, key result fields) to this file [env: STLIVE_LOG=]\n      --tag <TAG>              Free-form marker written to the call log (scene, task, ...) [env: STLIVE_TAG=]\n      --text                   Human-readable indented text instead of JSON (exit codes are unchanged)\n  -h, --help                   Print help\n",
  "debug list": "Sessions (ended ones only with --all)\n\nUsage: stlive debug list [OPTIONS]\n\nOptions:\n      --all                    \n  -i, --instance <INSTANCE>    Instance name (several images can run side by side) [env: STLIVE_INSTANCE=] [default: default]\n      --state-dir <STATE_DIR>  Directory holding instance state (port file, pid, log, config) [env: STLIVE_DIR=]\n      --pretty                 Pretty-print JSON\n      --log <LOG>              Append one JSON line per call (time, command, duration, output size, ok, key result fields) to this file [env: STLIVE_LOG=]\n      --tag <TAG>              Free-form marker written to the call log (scene, task, ...) [env: STLIVE_TAG=]\n      --text                   Human-readable indented text instead of JSON (exit codes are unchanged)\n  -h, --help                   Print help\n",
  "debug inspect": "Compact description of a session\n\nUsage: stlive debug inspect [OPTIONS] <SESSION>\n\nArguments:\n  <SESSION>  \n\nOptions:\n  -i, --instance <INSTANCE>    Instance name (several images can run side by side) [env: STLIVE_INSTANCE=] [default: default]\n      --state-dir <STATE_DIR>  Directory holding instance state (port file, pid, log, config) [env: STLIVE_DIR=]\n      --pretty                 Pretty-print JSON\n      --log <LOG>              Append one JSON line per call (time, command, duration, output size, ok, key result fields) to this file [env: STLIVE_LOG=]\n      --tag <TAG>              Free-form marker written to the call log (scene, task, ...) [env: STLIVE_TAG=]\n      --text                   Human-readable indented text instead of JSON (exit codes are unchanged)\n  -h, --help                   Print help\n",
  "debug frames": "A page of frames (default 5)\n\nUsage: stlive debug frames [OPTIONS] <SESSION>\n\nArguments:\n  <SESSION>  \n\nOptions:\n  -i, --instance <INSTANCE>    Instance name (several images can run side by side) [env: STLIVE_INSTANCE=] [default: default]\n      --offset <OFFSET>        \n      --limit <LIMIT>          \n      --state-dir <STATE_DIR>  Directory holding instance state (port file, pid, log, config) [env: STLIVE_DIR=]\n      --pretty                 Pretty-print JSON\n      --log <LOG>              Append one JSON line per call (time, command, duration, output size, ok, key result fields) to this file [env: STLIVE_LOG=]\n      --tag <TAG>              Free-form marker written to the call log (scene, task, ...) [env: STLIVE_TAG=]\n      --text                   Human-readable indented text instead of JSON (exit codes are unchanged)\n  -h, --help                   Print help\n",
  "debug frame": "One frame in detail (source, receiver, variables)\n\nUsage: stlive debug frame [OPTIONS] <SESSION> [INDEX]\n\nArguments:\n  <SESSION>  \n  [INDEX]    \n\nOptions:\n      --frame <FRAME>          \n  -i, --instance <INSTANCE>    Instance name (several images can run side by side) [env: STLIVE_INSTANCE=] [default: default]\n      --no-source              Omit the method source\n      --state-dir <STATE_DIR>  Directory holding instance state (port file, pid, log, config) [env: STLIVE_DIR=]\n      --pretty                 Pretty-print JSON\n      --log <LOG>              Append one JSON line per call (time, command, duration, output size, ok, key result fields) to this file [env: STLIVE_LOG=]\n      --tag <TAG>              Free-form marker written to the call log (scene, task, ...) [env: STLIVE_TAG=]\n      --text                   Human-readable indented text instead of JSON (exit codes are unchanged)\n  -h, --help                   Print help\n",
  "debug locals": "Arguments and temporaries of a frame\n\nUsage: stlive debug locals [OPTIONS] <SESSION> [FRAME_POS]\n\nArguments:\n  <SESSION>    \n  [FRAME_POS]  \n\nOptions:\n      --frame <FRAME>          \n  -i, --instance <INSTANCE>    Instance name (several images can run side by side) [env: STLIVE_INSTANCE=] [default: default]\n      --state-dir <STATE_DIR>  Directory holding instance state (port file, pid, log, config) [env: STLIVE_DIR=]\n      --pretty                 Pretty-print JSON\n      --log <LOG>              Append one JSON line per call (time, command, duration, output size, ok, key result fields) to this file [env: STLIVE_LOG=]\n      --tag <TAG>              Free-form marker written to the call log (scene, task, ...) [env: STLIVE_TAG=]\n      --text                   Human-readable indented text instead of JSON (exit codes are unchanged)\n  -h, --help                   Print help\n",
  "debug receiver": "Receiver of a frame as an inspectable object\n\nUsage: stlive debug receiver [OPTIONS] <SESSION> [FRAME_POS]\n\nArguments:\n  <SESSION>    \n  [FRAME_POS]  \n\nOptions:\n      --frame <FRAME>          \n  -i, --instance <INSTANCE>    Instance name (several images can run side by side) [env: STLIVE_INSTANCE=] [default: default]\n      --state-dir <STATE_DIR>  Directory holding instance state (port file, pid, log, config) [env: STLIVE_DIR=]\n      --pretty                 Pretty-print JSON\n      --log <LOG>              Append one JSON line per call (time, command, duration, output size, ok, key result fields) to this file [env: STLIVE_LOG=]\n      --tag <TAG>              Free-form marker written to the call log (scene, task, ...) [env: STLIVE_TAG=]\n      --text                   Human-readable indented text instead of JSON (exit codes are unchanged)\n  -h, --help                   Print help\n",
  "debug eval": "Evaluate code in a frame (temporaries visible; --frame N, default 0 = top frame)\n\nUsage: stlive debug eval [OPTIONS] <SESSION> [CODE]\n\nArguments:\n  <SESSION>  \n  [CODE]     \n\nOptions:\n      --file <FILE>                Read the code from this file (''-'' reads stdin)\n  -i, --instance <INSTANCE>        Instance name (several images can run side by side) [env: STLIVE_INSTANCE=] [default: default]\n      --print-limit <PRINT_LIMIT>  Characters of the value''s printString to show in `print` (default 120) [env: STLIVE_PRINT_LIMIT=]\n      --state-dir <STATE_DIR>      Directory holding instance state (port file, pid, log, config) [env: STLIVE_DIR=]\n      --frame <FRAME>              [default: 0]\n      --pretty                     Pretty-print JSON\n      --log <LOG>                  Append one JSON line per call (time, command, duration, output size, ok, key result fields) to this file [env: STLIVE_LOG=]\n      --timeout <TIMEOUT>          \n      --full                       \n      --tag <TAG>                  Free-form marker written to the call log (scene, task, ...) [env: STLIVE_TAG=]\n      --no-session                 \n      --text                       Human-readable indented text instead of JSON (exit codes are unchanged)\n      --ui                         \n  -h, --help                       Print help\n",
  "debug resume": "CONTINUE the suspended execution (does not re-run; does not prove a fix)\n\nUsage: stlive debug resume [OPTIONS] <SESSION>\n\nArguments:\n  <SESSION>  \n\nOptions:\n  -i, --instance <INSTANCE>    Instance name (several images can run side by side) [env: STLIVE_INSTANCE=] [default: default]\n      --value <VALUE>          Smalltalk expression whose value the failed send answers\n      --state-dir <STATE_DIR>  Directory holding instance state (port file, pid, log, config) [env: STLIVE_DIR=]\n      --timeout <TIMEOUT>      \n      --pretty                 Pretty-print JSON\n      --log <LOG>              Append one JSON line per call (time, command, duration, output size, ok, key result fields) to this file [env: STLIVE_LOG=]\n      --tag <TAG>              Free-form marker written to the call log (scene, task, ...) [env: STLIVE_TAG=]\n      --text                   Human-readable indented text instead of JSON (exit codes are unchanged)\n  -h, --help                   Print help\n",
  "debug restart": "Unwind to a frame and RESTART it with the current method code\n\nUsage: stlive debug restart [OPTIONS] <SESSION> [FRAME_POS]\n\nArguments:\n  <SESSION>    \n  [FRAME_POS]  \n\nOptions:\n      --frame <FRAME>          \n  -i, --instance <INSTANCE>    Instance name (several images can run side by side) [env: STLIVE_INSTANCE=] [default: default]\n      --state-dir <STATE_DIR>  Directory holding instance state (port file, pid, log, config) [env: STLIVE_DIR=]\n      --timeout <TIMEOUT>      \n      --pretty                 Pretty-print JSON\n      --log <LOG>              Append one JSON line per call (time, command, duration, output size, ok, key result fields) to this file [env: STLIVE_LOG=]\n      --tag <TAG>              Free-form marker written to the call log (scene, task, ...) [env: STLIVE_TAG=]\n      --text                   Human-readable indented text instead of JSON (exit codes are unchanged)\n  -h, --help                   Print help\n",
  "debug return": "Make a frame return a value and continue\n\nUsage: stlive debug return [OPTIONS] <SESSION> <VALUE> [FRAME_POS]\n\nArguments:\n  <SESSION>    \n  <VALUE>      \n  [FRAME_POS]  \n\nOptions:\n      --frame <FRAME>          \n  -i, --instance <INSTANCE>    Instance name (several images can run side by side) [env: STLIVE_INSTANCE=] [default: default]\n      --state-dir <STATE_DIR>  Directory holding instance state (port file, pid, log, config) [env: STLIVE_DIR=]\n      --timeout <TIMEOUT>      \n      --pretty                 Pretty-print JSON\n      --log <LOG>              Append one JSON line per call (time, command, duration, output size, ok, key result fields) to this file [env: STLIVE_LOG=]\n      --tag <TAG>              Free-form marker written to the call log (scene, task, ...) [env: STLIVE_TAG=]\n      --text                   Human-readable indented text instead of JSON (exit codes are unchanged)\n  -h, --help                   Print help\n",
  "debug rerun": "RE-RUN the original operation from scratch with current code\n\nUsage: stlive debug rerun [OPTIONS] <SESSION>\n\nArguments:\n  <SESSION>  \n\nOptions:\n  -i, --instance <INSTANCE>    Instance name (several images can run side by side) [env: STLIVE_INSTANCE=] [default: default]\n      --state-dir <STATE_DIR>  Directory holding instance state (port file, pid, log, config) [env: STLIVE_DIR=]\n      --pretty                 Pretty-print JSON\n      --log <LOG>              Append one JSON line per call (time, command, duration, output size, ok, key result fields) to this file [env: STLIVE_LOG=]\n      --tag <TAG>              Free-form marker written to the call log (scene, task, ...) [env: STLIVE_TAG=]\n      --text                   Human-readable indented text instead of JSON (exit codes are unchanged)\n  -h, --help                   Print help\n",
  "debug terminate": "Terminate a session (runs unwind blocks) or --all\n\nUsage: stlive debug terminate [OPTIONS] [SESSION]\n\nArguments:\n  [SESSION]  \n\nOptions:\n      --all                    \n  -i, --instance <INSTANCE>    Instance name (several images can run side by side) [env: STLIVE_INSTANCE=] [default: default]\n      --state-dir <STATE_DIR>  Directory holding instance state (port file, pid, log, config) [env: STLIVE_DIR=]\n      --pretty                 Pretty-print JSON\n      --log <LOG>              Append one JSON line per call (time, command, duration, output size, ok, key result fields) to this file [env: STLIVE_LOG=]\n      --tag <TAG>              Free-form marker written to the call log (scene, task, ...) [env: STLIVE_TAG=]\n      --text                   Human-readable indented text instead of JSON (exit codes are unchanged)\n  -h, --help                   Print help\n",
  "debug help": "Print this message or the help of the given subcommand(s)\n\nUsage: stlive debug help [COMMAND]...\n\nArguments:\n  [COMMAND]...  Print help for the subcommand(s)\n",
  "image": "Image persistence, info and cloning\n\nUsage: stlive image [OPTIONS] <COMMAND>\n\nCommands:\n  save    Snapshot the image to disk\n  export  Save a copy of the image for delivery WITHOUT the stlive server (no open evaluation port), then stop this instance\n  info    Version, image file, loaded non-system packages, unsaved changes, sessions\n  clone   Save this instance''s image and register a copy as a new instance (shares VM and sources file)\n  help    Print this message or the help of the given subcommand(s)\n\nOptions:\n  -i, --instance <INSTANCE>    Instance name (several images can run side by side) [env: STLIVE_INSTANCE=] [default: default]\n      --state-dir <STATE_DIR>  Directory holding instance state (port file, pid, log, config) [env: STLIVE_DIR=]\n      --pretty                 Pretty-print JSON\n      --log <LOG>              Append one JSON line per call (time, command, duration, output size, ok, key result fields) to this file [env: STLIVE_LOG=]\n      --tag <TAG>              Free-form marker written to the call log (scene, task, ...) [env: STLIVE_TAG=]\n      --text                   Human-readable indented text instead of JSON (exit codes are unchanged)\n  -h, --help                   Print help\n",
  "image save": "Snapshot the image to disk\n\nUsage: stlive image save [OPTIONS]\n\nOptions:\n  -i, --instance <INSTANCE>    Instance name (several images can run side by side) [env: STLIVE_INSTANCE=] [default: default]\n      --state-dir <STATE_DIR>  Directory holding instance state (port file, pid, log, config) [env: STLIVE_DIR=]\n      --pretty                 Pretty-print JSON\n      --log <LOG>              Append one JSON line per call (time, command, duration, output size, ok, key result fields) to this file [env: STLIVE_LOG=]\n      --tag <TAG>              Free-form marker written to the call log (scene, task, ...) [env: STLIVE_TAG=]\n      --text                   Human-readable indented text instead of JSON (exit codes are unchanged)\n  -h, --help                   Print help\n",
  "image export": "Save a copy of the image for delivery WITHOUT the stlive server (no open evaluation port), then stop this instance\n\nUsage: stlive image export [OPTIONS] <OUT>\n\nArguments:\n  <OUT>  Target image file, e.g. dist/MyApp.image (.changes and the sources file are written/copied next to it)\n\nOptions:\n  -i, --instance <INSTANCE>    Instance name (several images can run side by side) [env: STLIVE_INSTANCE=] [default: default]\n      --keep-server            Keep the stlive server in the exported image\n      --force                  Required: the instance ends after exporting\n      --state-dir <STATE_DIR>  Directory holding instance state (port file, pid, log, config) [env: STLIVE_DIR=]\n      --pretty                 Pretty-print JSON\n      --log <LOG>              Append one JSON line per call (time, command, duration, output size, ok, key result fields) to this file [env: STLIVE_LOG=]\n      --tag <TAG>              Free-form marker written to the call log (scene, task, ...) [env: STLIVE_TAG=]\n      --text                   Human-readable indented text instead of JSON (exit codes are unchanged)\n  -h, --help                   Print help\n",
  "image info": "Version, image file, loaded non-system packages, unsaved changes, sessions\n\nUsage: stlive image info [OPTIONS]\n\nOptions:\n  -i, --instance <INSTANCE>    Instance name (several images can run side by side) [env: STLIVE_INSTANCE=] [default: default]\n      --state-dir <STATE_DIR>  Directory holding instance state (port file, pid, log, config) [env: STLIVE_DIR=]\n      --pretty                 Pretty-print JSON\n      --log <LOG>              Append one JSON line per call (time, command, duration, output size, ok, key result fields) to this file [env: STLIVE_LOG=]\n      --tag <TAG>              Free-form marker written to the call log (scene, task, ...) [env: STLIVE_TAG=]\n      --text                   Human-readable indented text instead of JSON (exit codes are unchanged)\n  -h, --help                   Print help\n",
  "image clone": "Save this instance''s image and register a copy as a new instance (shares VM and sources file)\n\nUsage: stlive image clone [OPTIONS] <NAME>\n\nArguments:\n  <NAME>  Name of the new instance\n\nOptions:\n  -i, --instance <INSTANCE>    Instance name (several images can run side by side) [env: STLIVE_INSTANCE=] [default: default]\n      --start                  Start it right away\n      --state-dir <STATE_DIR>  Directory holding instance state (port file, pid, log, config) [env: STLIVE_DIR=]\n      --pretty                 Pretty-print JSON\n      --log <LOG>              Append one JSON line per call (time, command, duration, output size, ok, key result fields) to this file [env: STLIVE_LOG=]\n      --tag <TAG>              Free-form marker written to the call log (scene, task, ...) [env: STLIVE_TAG=]\n      --text                   Human-readable indented text instead of JSON (exit codes are unchanged)\n  -h, --help                   Print help\n",
  "image help": "Print this message or the help of the given subcommand(s)\n\nUsage: stlive image help [COMMAND]...\n\nArguments:\n  [COMMAND]...  Print help for the subcommand(s)\n",
  "save": "Write changes made through this CLI back to Tonel files (minimal per-method diffs)\n\nUsage: stlive save [OPTIONS] --dir <DIR>\n\nOptions:\n  -i, --instance <INSTANCE>    Instance name (several images can run side by side) [env: STLIVE_INSTANCE=] [default: default]\n      --package <PACKAGE>      Package whose changes are written\n      --all                    Write the changes of every package (one folder each)\n      --state-dir <STATE_DIR>  Directory holding instance state (port file, pid, log, config) [env: STLIVE_DIR=]\n      --dir <DIR>              Source directory containing one folder per package (e.g. the repo''s src/)\n      --pretty                 Pretty-print JSON\n      --dry-run                Show what would be written\n      --log <LOG>              Append one JSON line per call (time, command, duration, output size, ok, key result fields) to this file [env: STLIVE_LOG=]\n      --tag <TAG>              Free-form marker written to the call log (scene, task, ...) [env: STLIVE_TAG=]\n      --verify                 After writing, compare image and files and fail if they still differ\n      --force                  Write even when a file was changed since the image last saw it (`save_conflict`): the image''s version replaces the file''s\n      --text                   Human-readable indented text instead of JSON (exit codes are unchanged)\n  -h, --help                   Print help\n",
  "run": "One-shot headless run of a program from Tonel sources in a FRESH image; stdout carries only the program''s result\n\nUsage: stlive run [OPTIONS] [-- <ARGS>...]\n\nArguments:\n  [ARGS]...  Arguments for the program: read them with `StLiveRun arguments`\n\nOptions:\n  -i, --instance <INSTANCE>    Instance name (several images can run side by side) [env: STLIVE_INSTANCE=] [default: default]\n      --load <LOAD>            Tonel source directory to load (one folder per package; repeatable)\n      --package <PACKAGES>     Only these packages, in this order (default: every package folder)\n      --state-dir <STATE_DIR>  Directory holding instance state (port file, pid, log, config) [env: STLIVE_DIR=]\n      --prepare <PREPARE>      Smalltalk file evaluated after loading (e.g. to load a Metacello dependency)\n      --pretty                 Pretty-print JSON\n      --eval <EVAL>            Expression to evaluate; its value is printed (Strings raw, others printString)\n      --log <LOG>              Append one JSON line per call (time, command, duration, output size, ok, key result fields) to this file [env: STLIVE_LOG=]\n      --file <FILE>            Smalltalk file to evaluate instead of --eval\n      --tag <TAG>              Free-form marker written to the call log (scene, task, ...) [env: STLIVE_TAG=]\n      --text                   Human-readable indented text instead of JSON (exit codes are unchanged)\n      --timeout <TIMEOUT>      Seconds before the run is killed (exit code 124) [default: 300]\n      --keep                   Keep the work directory (image, logs) for inspection\n      --pharo <PHARO>          Use the template of this Pharo major version (default: the default template)\n  -h, --help                   Print help\n",
  "drift": "Compare the image with the Tonel files of a package: methods or classes that exist only on one side, or differ\n\nUsage: stlive drift [OPTIONS] --dir <DIR>\n\nOptions:\n  -i, --instance <INSTANCE>    Instance name (several images can run side by side) [env: STLIVE_INSTANCE=] [default: default]\n      --package <PACKAGE>      Package to compare (or --all for every package folder in --dir that is loaded in the image)\n      --all                    Every package folder in --dir; also the packages the BaselineOf* folders in --dir list that are loaded without a folder (packages_missing_in_files)\n      --state-dir <STATE_DIR>  Directory holding instance state (port file, pid, log, config) [env: STLIVE_DIR=]\n      --dir <DIR>              Source directory with one folder per package\n      --pretty                 Pretty-print JSON\n      --log <LOG>              Append one JSON line per call (time, command, duration, output size, ok, key result fields) to this file [env: STLIVE_LOG=]\n      --tag <TAG>              Free-form marker written to the call log (scene, task, ...) [env: STLIVE_TAG=]\n      --text                   Human-readable indented text instead of JSON (exit codes are unchanged)\n  -h, --help                   Print help\n",
  "load": "Load a Metacello baseline; reports the packages that appeared, stale_packages (dropped by the baseline, still loaded) and not_reloaded_packages (loaded, but outside the requested groups)\n\nUsage: stlive load [OPTIONS] --repository <REPOSITORY> <BASELINE>\n\nArguments:\n  <BASELINE>  Baseline name without the BaselineOf prefix, e.g. Mapless\n\nOptions:\n  -i, --instance <INSTANCE>      Instance name (several images can run side by side) [env: STLIVE_INSTANCE=] [default: default]\n      --repository <REPOSITORY>  Repository, e.g. tonel:///abs/path/src or github://user/repo:master/src\n      --group <GROUPS>           Groups to load (repeatable); default group if none\n      --state-dir <STATE_DIR>    Directory holding instance state (port file, pid, log, config) [env: STLIVE_DIR=]\n      --pretty                   Pretty-print JSON\n      --prune                    Also unload the stale packages; ones with unsaved changes or listed by another loaded baseline are kept (prune_skipped)\n      --log <LOG>                Append one JSON line per call (time, command, duration, output size, ok, key result fields) to this file [env: STLIVE_LOG=]\n      --protect-unsaved          Refuse (nothing is loaded, error `unsaved_changes`) when the image has unsaved changes in the baseline''s packages. Default: the files win and those changes are reported as superseded\n      --tag <TAG>                Free-form marker written to the call log (scene, task, ...) [env: STLIVE_TAG=]\n      --timeout <TIMEOUT>        \n      --text                     Human-readable indented text instead of JSON (exit codes are unchanged)\n  -h, --help                     Print help\n",
  "raw": "Send a raw command: stlive raw debug.frames session=dbg-1 limit=3\n\nUsage: stlive raw [OPTIONS] <CMD> [ARGS]...\n\nArguments:\n  <CMD>      \n  [ARGS]...  \n\nOptions:\n  -i, --instance <INSTANCE>    Instance name (several images can run side by side) [env: STLIVE_INSTANCE=] [default: default]\n      --state-dir <STATE_DIR>  Directory holding instance state (port file, pid, log, config) [env: STLIVE_DIR=]\n      --pretty                 Pretty-print JSON\n      --log <LOG>              Append one JSON line per call (time, command, duration, output size, ok, key result fields) to this file [env: STLIVE_LOG=]\n      --tag <TAG>              Free-form marker written to the call log (scene, task, ...) [env: STLIVE_TAG=]\n      --text                   Human-readable indented text instead of JSON (exit codes are unchanged)\n  -h, --help                   Print help\n",
  "help": "Print this message or the help of the given subcommand(s)\n\nUsage: stlive help [COMMAND]...\n\nArguments:\n  [COMMAND]...  Print help for the subcommand(s)\n",
  "ctl": "The control image itself (not listed in the help)\n\nUsage: stlive ctl [OPTIONS] <COMMAND>\n\nCommands:\n  status  Process, port, Pharo version, uptime and requests of the control image\n  stop    Quit the control image (the next command starts a new one)\n\nOptions:\n  -i, --instance <INSTANCE>    Instance name (several images can run side by side) [env: STLIVE_INSTANCE=] [default: default]\n      --state-dir <STATE_DIR>  Directory holding instance state (port file, pid, log, config) [env: STLIVE_DIR=]\n      --pretty                 Pretty-print JSON\n      --log <LOG>              Append one JSON line per call (time, command, duration, output size, ok, key result fields) to this file [env: STLIVE_LOG=]\n      --tag <TAG>              Free-form marker written to the call log (scene, task, ...) [env: STLIVE_TAG=]\n      --text                   Human-readable indented text instead of JSON (exit codes are unchanged)\n  -h, --help                   Print help\n",
  "ctl status": "Process, port, Pharo version, uptime and requests of the control image\n\nUsage: stlive ctl status [OPTIONS]\n\nOptions:\n  -i, --instance <INSTANCE>    Instance name (several images can run side by side) [env: STLIVE_INSTANCE=] [default: default]\n      --state-dir <STATE_DIR>  Directory holding instance state (port file, pid, log, config) [env: STLIVE_DIR=]\n      --pretty                 Pretty-print JSON\n      --log <LOG>              Append one JSON line per call (time, command, duration, output size, ok, key result fields) to this file [env: STLIVE_LOG=]\n      --tag <TAG>              Free-form marker written to the call log (scene, task, ...) [env: STLIVE_TAG=]\n      --text                   Human-readable indented text instead of JSON (exit codes are unchanged)\n  -h, --help                   Print help\n",
  "ctl stop": "Quit the control image (the next command starts a new one)\n\nUsage: stlive ctl stop [OPTIONS]\n\nOptions:\n  -i, --instance <INSTANCE>    Instance name (several images can run side by side) [env: STLIVE_INSTANCE=] [default: default]\n      --state-dir <STATE_DIR>  Directory holding instance state (port file, pid, log, config) [env: STLIVE_DIR=]\n      --pretty                 Pretty-print JSON\n      --log <LOG>              Append one JSON line per call (time, command, duration, output size, ok, key result fields) to this file [env: STLIVE_LOG=]\n      --tag <TAG>              Free-form marker written to the call log (scene, task, ...) [env: STLIVE_TAG=]\n      --text                   Human-readable indented text instead of JSON (exit codes are unchanged)\n  -h, --help                   Print help\n"
 },
 "commands": {
  "": {
   "subcommands": [
    "init",
    "attach",
    "instances",
    "start",
    "stop",
    "status",
    "ping",
    "eval",
    "obj",
    "find",
    "class",
    "method",
    "changes",
    "test",
    "package",
    "ui",
    "open-ui",
    "debug",
    "image",
    "save",
    "run",
    "drift",
    "load",
    "raw",
    "help"
   ],
   "options": [
    {
     "long": "instance",
     "short": "i",
     "value": "INSTANCE",
     "env": "STLIVE_INSTANCE",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "state-dir",
     "short": null,
     "value": "STATE_DIR",
     "env": "STLIVE_DIR",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "pretty",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "log",
     "short": null,
     "value": "LOG",
     "env": "STLIVE_LOG",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "tag",
     "short": null,
     "value": "TAG",
     "env": "STLIVE_TAG",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "text",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "help",
     "short": "h",
     "value": null,
     "env": null,
     "action": "help",
     "global": false
    },
    {
     "long": "version",
     "short": "V",
     "value": null,
     "env": null,
     "action": "version",
     "global": false
    }
   ],
   "positionals": [],
   "hidden": [
    "ctl"
   ]
  },
  "init": {
   "subcommands": [],
   "options": [
    {
     "long": "instance",
     "short": "i",
     "value": "INSTANCE",
     "env": "STLIVE_INSTANCE",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "pharo",
     "short": null,
     "value": "PHARO",
     "env": null,
     "action": "value",
     "type": "u32",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "force",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": false
    },
    {
     "long": "state-dir",
     "short": null,
     "value": "STATE_DIR",
     "env": "STLIVE_DIR",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "pretty",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "vm",
     "short": null,
     "value": "VM",
     "env": null,
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "image",
     "short": null,
     "value": "IMAGE",
     "env": null,
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "log",
     "short": null,
     "value": "LOG",
     "env": "STLIVE_LOG",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "tag",
     "short": null,
     "value": "TAG",
     "env": "STLIVE_TAG",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "text",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "help",
     "short": "h",
     "value": null,
     "env": null,
     "action": "help",
     "global": false
    }
   ],
   "positionals": []
  },
  "attach": {
   "subcommands": [],
   "options": [
    {
     "long": "instance",
     "short": "i",
     "value": "INSTANCE",
     "env": "STLIVE_INSTANCE",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "port",
     "short": null,
     "value": "PORT",
     "env": null,
     "action": "value",
     "type": "u16",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "pid",
     "short": null,
     "value": "PID",
     "env": null,
     "action": "value",
     "type": "i32",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "state-dir",
     "short": null,
     "value": "STATE_DIR",
     "env": "STLIVE_DIR",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "pharo",
     "short": null,
     "value": "PHARO",
     "env": null,
     "action": "value",
     "type": "u32",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "pretty",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "log",
     "short": null,
     "value": "LOG",
     "env": "STLIVE_LOG",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "tag",
     "short": null,
     "value": "TAG",
     "env": "STLIVE_TAG",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "text",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "help",
     "short": "h",
     "value": null,
     "env": null,
     "action": "help",
     "global": false
    }
   ],
   "positionals": []
  },
  "instances": {
   "subcommands": [],
   "options": [
    {
     "long": "instance",
     "short": "i",
     "value": "INSTANCE",
     "env": "STLIVE_INSTANCE",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "prune-temporary",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": false
    },
    {
     "long": "state-dir",
     "short": null,
     "value": "STATE_DIR",
     "env": "STLIVE_DIR",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "pretty",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "log",
     "short": null,
     "value": "LOG",
     "env": "STLIVE_LOG",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "tag",
     "short": null,
     "value": "TAG",
     "env": "STLIVE_TAG",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "text",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "help",
     "short": "h",
     "value": null,
     "env": null,
     "action": "help",
     "global": false
    }
   ],
   "positionals": []
  },
  "start": {
   "subcommands": [],
   "options": [
    {
     "long": "instance",
     "short": "i",
     "value": "INSTANCE",
     "env": "STLIVE_INSTANCE",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "vm",
     "short": null,
     "value": "VM",
     "env": "STLIVE_VM",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "image",
     "short": null,
     "value": "IMAGE",
     "env": "STLIVE_IMAGE",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "state-dir",
     "short": null,
     "value": "STATE_DIR",
     "env": "STLIVE_DIR",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "gui",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": false
    },
    {
     "long": "pretty",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "gtk",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": false
    },
    {
     "long": "log",
     "short": null,
     "value": "LOG",
     "env": "STLIVE_LOG",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "tag",
     "short": null,
     "value": "TAG",
     "env": "STLIVE_TAG",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "vm-arg",
     "short": null,
     "value": "VM_ARGS",
     "env": null,
     "action": "value",
     "type": "string",
     "multiple": true,
     "hyphen": true,
     "global": false
    },
    {
     "long": "pharo",
     "short": null,
     "value": "PHARO",
     "env": null,
     "action": "value",
     "type": "u32",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "text",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "help",
     "short": "h",
     "value": null,
     "env": null,
     "action": "help",
     "global": false
    }
   ],
   "positionals": []
  },
  "stop": {
   "subcommands": [],
   "options": [
    {
     "long": "force",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": false
    },
    {
     "long": "instance",
     "short": "i",
     "value": "INSTANCE",
     "env": "STLIVE_INSTANCE",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "state-dir",
     "short": null,
     "value": "STATE_DIR",
     "env": "STLIVE_DIR",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "pretty",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "log",
     "short": null,
     "value": "LOG",
     "env": "STLIVE_LOG",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "tag",
     "short": null,
     "value": "TAG",
     "env": "STLIVE_TAG",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "text",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "help",
     "short": "h",
     "value": null,
     "env": null,
     "action": "help",
     "global": false
    }
   ],
   "positionals": []
  },
  "status": {
   "subcommands": [],
   "options": [
    {
     "long": "instance",
     "short": "i",
     "value": "INSTANCE",
     "env": "STLIVE_INSTANCE",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "state-dir",
     "short": null,
     "value": "STATE_DIR",
     "env": "STLIVE_DIR",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "pretty",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "log",
     "short": null,
     "value": "LOG",
     "env": "STLIVE_LOG",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "tag",
     "short": null,
     "value": "TAG",
     "env": "STLIVE_TAG",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "text",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "help",
     "short": "h",
     "value": null,
     "env": null,
     "action": "help",
     "global": false
    }
   ],
   "positionals": []
  },
  "ping": {
   "subcommands": [],
   "options": [
    {
     "long": "instance",
     "short": "i",
     "value": "INSTANCE",
     "env": "STLIVE_INSTANCE",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "state-dir",
     "short": null,
     "value": "STATE_DIR",
     "env": "STLIVE_DIR",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "pretty",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "log",
     "short": null,
     "value": "LOG",
     "env": "STLIVE_LOG",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "tag",
     "short": null,
     "value": "TAG",
     "env": "STLIVE_TAG",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "text",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "help",
     "short": "h",
     "value": null,
     "env": null,
     "action": "help",
     "global": false
    }
   ],
   "positionals": []
  },
  "eval": {
   "subcommands": [],
   "options": [
    {
     "long": "file",
     "short": null,
     "value": "FILE",
     "env": null,
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "instance",
     "short": "i",
     "value": "INSTANCE",
     "env": "STLIVE_INSTANCE",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "print-limit",
     "short": null,
     "value": "PRINT_LIMIT",
     "env": "STLIVE_PRINT_LIMIT",
     "action": "value",
     "type": "u64",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "state-dir",
     "short": null,
     "value": "STATE_DIR",
     "env": "STLIVE_DIR",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "in",
     "short": null,
     "value": "RECEIVER",
     "env": null,
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "pretty",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "log",
     "short": null,
     "value": "LOG",
     "env": "STLIVE_LOG",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "timeout",
     "short": null,
     "value": "TIMEOUT",
     "env": null,
     "action": "value",
     "type": "u64",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "full",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": false
    },
    {
     "long": "tag",
     "short": null,
     "value": "TAG",
     "env": "STLIVE_TAG",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "no-session",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": false
    },
    {
     "long": "text",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "no-source",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": false
    },
    {
     "long": "ui",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": false
    },
    {
     "long": "help",
     "short": "h",
     "value": null,
     "env": null,
     "action": "help",
     "global": false
    }
   ],
   "positionals": [
    {
     "name": "CODE",
     "required": false,
     "multiple": false,
     "last": false
    }
   ]
  },
  "obj": {
   "subcommands": [
    "show",
    "items",
    "text",
    "var",
    "compare",
    "referrers",
    "graph",
    "release",
    "help"
   ],
   "options": [
    {
     "long": "instance",
     "short": "i",
     "value": "INSTANCE",
     "env": "STLIVE_INSTANCE",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "state-dir",
     "short": null,
     "value": "STATE_DIR",
     "env": "STLIVE_DIR",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "pretty",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "log",
     "short": null,
     "value": "LOG",
     "env": "STLIVE_LOG",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "tag",
     "short": null,
     "value": "TAG",
     "env": "STLIVE_TAG",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "text",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "help",
     "short": "h",
     "value": null,
     "env": null,
     "action": "help",
     "global": false
    }
   ],
   "positionals": []
  },
  "obj show": {
   "subcommands": [],
   "options": [
    {
     "long": "instance",
     "short": "i",
     "value": "INSTANCE",
     "env": "STLIVE_INSTANCE",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "offset",
     "short": null,
     "value": "OFFSET",
     "env": null,
     "action": "value",
     "type": "u64",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "limit",
     "short": null,
     "value": "LIMIT",
     "env": null,
     "action": "value",
     "type": "u64",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "state-dir",
     "short": null,
     "value": "STATE_DIR",
     "env": "STLIVE_DIR",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "pretty",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "raw",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": false
    },
    {
     "long": "log",
     "short": null,
     "value": "LOG",
     "env": "STLIVE_LOG",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "tag",
     "short": null,
     "value": "TAG",
     "env": "STLIVE_TAG",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "text",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "help",
     "short": "h",
     "value": null,
     "env": null,
     "action": "help",
     "global": false
    }
   ],
   "positionals": [
    {
     "name": "REF",
     "required": true,
     "multiple": false,
     "last": false
    }
   ]
  },
  "obj items": {
   "subcommands": [],
   "options": [
    {
     "long": "instance",
     "short": "i",
     "value": "INSTANCE",
     "env": "STLIVE_INSTANCE",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "offset",
     "short": null,
     "value": "OFFSET",
     "env": null,
     "action": "value",
     "type": "u64",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "limit",
     "short": null,
     "value": "LIMIT",
     "env": null,
     "action": "value",
     "type": "u64",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "state-dir",
     "short": null,
     "value": "STATE_DIR",
     "env": "STLIVE_DIR",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "pretty",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "log",
     "short": null,
     "value": "LOG",
     "env": "STLIVE_LOG",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "tag",
     "short": null,
     "value": "TAG",
     "env": "STLIVE_TAG",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "text",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "help",
     "short": "h",
     "value": null,
     "env": null,
     "action": "help",
     "global": false
    }
   ],
   "positionals": [
    {
     "name": "REF",
     "required": true,
     "multiple": false,
     "last": false
    }
   ]
  },
  "obj text": {
   "subcommands": [],
   "options": [
    {
     "long": "instance",
     "short": "i",
     "value": "INSTANCE",
     "env": "STLIVE_INSTANCE",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "offset",
     "short": null,
     "value": "OFFSET",
     "env": null,
     "action": "value",
     "type": "u64",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "limit",
     "short": null,
     "value": "LIMIT",
     "env": null,
     "action": "value",
     "type": "u64",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "state-dir",
     "short": null,
     "value": "STATE_DIR",
     "env": "STLIVE_DIR",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "pretty",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "log",
     "short": null,
     "value": "LOG",
     "env": "STLIVE_LOG",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "tag",
     "short": null,
     "value": "TAG",
     "env": "STLIVE_TAG",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "text",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "help",
     "short": "h",
     "value": null,
     "env": null,
     "action": "help",
     "global": false
    }
   ],
   "positionals": [
    {
     "name": "REF",
     "required": true,
     "multiple": false,
     "last": false
    }
   ]
  },
  "obj var": {
   "subcommands": [],
   "options": [
    {
     "long": "instance",
     "short": "i",
     "value": "INSTANCE",
     "env": "STLIVE_INSTANCE",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "state-dir",
     "short": null,
     "value": "STATE_DIR",
     "env": "STLIVE_DIR",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "pretty",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "log",
     "short": null,
     "value": "LOG",
     "env": "STLIVE_LOG",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "tag",
     "short": null,
     "value": "TAG",
     "env": "STLIVE_TAG",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "text",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "help",
     "short": "h",
     "value": null,
     "env": null,
     "action": "help",
     "global": false
    }
   ],
   "positionals": [
    {
     "name": "REF",
     "required": true,
     "multiple": false,
     "last": false
    },
    {
     "name": "NAME",
     "required": true,
     "multiple": false,
     "last": false
    }
   ]
  },
  "obj compare": {
   "subcommands": [],
   "options": [
    {
     "long": "instance",
     "short": "i",
     "value": "INSTANCE",
     "env": "STLIVE_INSTANCE",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "state-dir",
     "short": null,
     "value": "STATE_DIR",
     "env": "STLIVE_DIR",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "pretty",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "log",
     "short": null,
     "value": "LOG",
     "env": "STLIVE_LOG",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "tag",
     "short": null,
     "value": "TAG",
     "env": "STLIVE_TAG",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "text",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "help",
     "short": "h",
     "value": null,
     "env": null,
     "action": "help",
     "global": false
    }
   ],
   "positionals": [
    {
     "name": "A",
     "required": true,
     "multiple": false,
     "last": false
    },
    {
     "name": "B",
     "required": true,
     "multiple": false,
     "last": false
    }
   ]
  },
  "obj referrers": {
   "subcommands": [],
   "options": [
    {
     "long": "instance",
     "short": "i",
     "value": "INSTANCE",
     "env": "STLIVE_INSTANCE",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "limit",
     "short": null,
     "value": "LIMIT",
     "env": null,
     "action": "value",
     "type": "u64",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "state-dir",
     "short": null,
     "value": "STATE_DIR",
     "env": "STLIVE_DIR",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "pretty",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "log",
     "short": null,
     "value": "LOG",
     "env": "STLIVE_LOG",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "tag",
     "short": null,
     "value": "TAG",
     "env": "STLIVE_TAG",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "text",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "help",
     "short": "h",
     "value": null,
     "env": null,
     "action": "help",
     "global": false
    }
   ],
   "positionals": [
    {
     "name": "REF",
     "required": true,
     "multiple": false,
     "last": false
    }
   ]
  },
  "obj graph": {
   "subcommands": [],
   "options": [
    {
     "long": "depth",
     "short": null,
     "value": "DEPTH",
     "env": null,
     "action": "value",
     "type": "u64",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "instance",
     "short": "i",
     "value": "INSTANCE",
     "env": "STLIVE_INSTANCE",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "max-nodes",
     "short": null,
     "value": "MAX_NODES",
     "env": null,
     "action": "value",
     "type": "u64",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "state-dir",
     "short": null,
     "value": "STATE_DIR",
     "env": "STLIVE_DIR",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "pretty",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "log",
     "short": null,
     "value": "LOG",
     "env": "STLIVE_LOG",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "tag",
     "short": null,
     "value": "TAG",
     "env": "STLIVE_TAG",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "text",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "help",
     "short": "h",
     "value": null,
     "env": null,
     "action": "help",
     "global": false
    }
   ],
   "positionals": [
    {
     "name": "REF",
     "required": true,
     "multiple": false,
     "last": false
    }
   ]
  },
  "obj release": {
   "subcommands": [],
   "options": [
    {
     "long": "all",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": false
    },
    {
     "long": "instance",
     "short": "i",
     "value": "INSTANCE",
     "env": "STLIVE_INSTANCE",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "state-dir",
     "short": null,
     "value": "STATE_DIR",
     "env": "STLIVE_DIR",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "pretty",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "log",
     "short": null,
     "value": "LOG",
     "env": "STLIVE_LOG",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "tag",
     "short": null,
     "value": "TAG",
     "env": "STLIVE_TAG",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "text",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "help",
     "short": "h",
     "value": null,
     "env": null,
     "action": "help",
     "global": false
    }
   ],
   "positionals": [
    {
     "name": "REF",
     "required": false,
     "multiple": false,
     "last": false
    }
   ]
  },
  "obj help": {
   "subcommands": [],
   "options": [],
   "positionals": [],
   "help_command": true
  },
  "find": {
   "subcommands": [
    "class",
    "package",
    "implementors",
    "senders",
    "help"
   ],
   "options": [
    {
     "long": "instance",
     "short": "i",
     "value": "INSTANCE",
     "env": "STLIVE_INSTANCE",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "state-dir",
     "short": null,
     "value": "STATE_DIR",
     "env": "STLIVE_DIR",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "pretty",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "log",
     "short": null,
     "value": "LOG",
     "env": "STLIVE_LOG",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "tag",
     "short": null,
     "value": "TAG",
     "env": "STLIVE_TAG",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "text",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "help",
     "short": "h",
     "value": null,
     "env": null,
     "action": "help",
     "global": false
    }
   ],
   "positionals": []
  },
  "find class": {
   "subcommands": [],
   "options": [
    {
     "long": "instance",
     "short": "i",
     "value": "INSTANCE",
     "env": "STLIVE_INSTANCE",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "limit",
     "short": null,
     "value": "LIMIT",
     "env": null,
     "action": "value",
     "type": "u64",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "state-dir",
     "short": null,
     "value": "STATE_DIR",
     "env": "STLIVE_DIR",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "pretty",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "log",
     "short": null,
     "value": "LOG",
     "env": "STLIVE_LOG",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "tag",
     "short": null,
     "value": "TAG",
     "env": "STLIVE_TAG",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "text",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "help",
     "short": "h",
     "value": null,
     "env": null,
     "action": "help",
     "global": false
    }
   ],
   "positionals": [
    {
     "name": "PATTERN",
     "required": true,
     "multiple": false,
     "last": false
    }
   ]
  },
  "find package": {
   "subcommands": [],
   "options": [
    {
     "long": "instance",
     "short": "i",
     "value": "INSTANCE",
     "env": "STLIVE_INSTANCE",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "limit",
     "short": null,
     "value": "LIMIT",
     "env": null,
     "action": "value",
     "type": "u64",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "state-dir",
     "short": null,
     "value": "STATE_DIR",
     "env": "STLIVE_DIR",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "pretty",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "log",
     "short": null,
     "value": "LOG",
     "env": "STLIVE_LOG",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "tag",
     "short": null,
     "value": "TAG",
     "env": "STLIVE_TAG",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "text",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "help",
     "short": "h",
     "value": null,
     "env": null,
     "action": "help",
     "global": false
    }
   ],
   "positionals": [
    {
     "name": "PATTERN",
     "required": true,
     "multiple": false,
     "last": false
    }
   ]
  },
  "find implementors": {
   "subcommands": [],
   "options": [
    {
     "long": "instance",
     "short": "i",
     "value": "INSTANCE",
     "env": "STLIVE_INSTANCE",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "limit",
     "short": null,
     "value": "LIMIT",
     "env": null,
     "action": "value",
     "type": "u64",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "state-dir",
     "short": null,
     "value": "STATE_DIR",
     "env": "STLIVE_DIR",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "pretty",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "log",
     "short": null,
     "value": "LOG",
     "env": "STLIVE_LOG",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "tag",
     "short": null,
     "value": "TAG",
     "env": "STLIVE_TAG",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "text",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "help",
     "short": "h",
     "value": null,
     "env": null,
     "action": "help",
     "global": false
    }
   ],
   "positionals": [
    {
     "name": "SELECTOR",
     "required": true,
     "multiple": false,
     "last": false
    }
   ]
  },
  "find senders": {
   "subcommands": [],
   "options": [
    {
     "long": "instance",
     "short": "i",
     "value": "INSTANCE",
     "env": "STLIVE_INSTANCE",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "limit",
     "short": null,
     "value": "LIMIT",
     "env": null,
     "action": "value",
     "type": "u64",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "state-dir",
     "short": null,
     "value": "STATE_DIR",
     "env": "STLIVE_DIR",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "pretty",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "log",
     "short": null,
     "value": "LOG",
     "env": "STLIVE_LOG",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "tag",
     "short": null,
     "value": "TAG",
     "env": "STLIVE_TAG",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "text",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "help",
     "short": "h",
     "value": null,
     "env": null,
     "action": "help",
     "global": false
    }
   ],
   "positionals": [
    {
     "name": "SELECTOR",
     "required": true,
     "multiple": false,
     "last": false
    }
   ]
  },
  "find help": {
   "subcommands": [],
   "options": [],
   "positionals": [],
   "help_command": true
  },
  "class": {
   "subcommands": [
    "show",
    "create",
    "help"
   ],
   "options": [
    {
     "long": "instance",
     "short": "i",
     "value": "INSTANCE",
     "env": "STLIVE_INSTANCE",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "state-dir",
     "short": null,
     "value": "STATE_DIR",
     "env": "STLIVE_DIR",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "pretty",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "log",
     "short": null,
     "value": "LOG",
     "env": "STLIVE_LOG",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "tag",
     "short": null,
     "value": "TAG",
     "env": "STLIVE_TAG",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "text",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "help",
     "short": "h",
     "value": null,
     "env": null,
     "action": "help",
     "global": false
    }
   ],
   "positionals": []
  },
  "class show": {
   "subcommands": [],
   "options": [
    {
     "long": "instance",
     "short": "i",
     "value": "INSTANCE",
     "env": "STLIVE_INSTANCE",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "offset",
     "short": null,
     "value": "OFFSET",
     "env": null,
     "action": "value",
     "type": "u64",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "limit",
     "short": null,
     "value": "LIMIT",
     "env": null,
     "action": "value",
     "type": "u64",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "state-dir",
     "short": null,
     "value": "STATE_DIR",
     "env": "STLIVE_DIR",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "pretty",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "log",
     "short": null,
     "value": "LOG",
     "env": "STLIVE_LOG",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "tag",
     "short": null,
     "value": "TAG",
     "env": "STLIVE_TAG",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "text",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "help",
     "short": "h",
     "value": null,
     "env": null,
     "action": "help",
     "global": false
    }
   ],
   "positionals": [
    {
     "name": "NAME",
     "required": true,
     "multiple": false,
     "last": false
    }
   ]
  },
  "class create": {
   "subcommands": [],
   "options": [
    {
     "long": "instance",
     "short": "i",
     "value": "INSTANCE",
     "env": "STLIVE_INSTANCE",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "superclass",
     "short": null,
     "value": "SUPERCLASS",
     "env": null,
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "ivars",
     "short": null,
     "value": "IVARS",
     "env": null,
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "state-dir",
     "short": null,
     "value": "STATE_DIR",
     "env": "STLIVE_DIR",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "package",
     "short": null,
     "value": "PACKAGE",
     "env": null,
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "pretty",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "log",
     "short": null,
     "value": "LOG",
     "env": "STLIVE_LOG",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "trait",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": false
    },
    {
     "long": "tag",
     "short": null,
     "value": "TAG",
     "env": "STLIVE_TAG",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "traits",
     "short": null,
     "value": "TRAITS",
     "env": null,
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "class-ivars",
     "short": null,
     "value": "CLASS_IVARS",
     "env": null,
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "text",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "class-vars",
     "short": null,
     "value": "CLASS_VARS",
     "env": null,
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "comment",
     "short": null,
     "value": "COMMENT",
     "env": null,
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "help",
     "short": "h",
     "value": null,
     "env": null,
     "action": "help",
     "global": false
    }
   ],
   "positionals": [
    {
     "name": "NAME",
     "required": true,
     "multiple": false,
     "last": false
    }
   ]
  },
  "class help": {
   "subcommands": [],
   "options": [],
   "positionals": [],
   "help_command": true
  },
  "method": {
   "subcommands": [
    "show",
    "compile",
    "remove",
    "help"
   ],
   "options": [
    {
     "long": "instance",
     "short": "i",
     "value": "INSTANCE",
     "env": "STLIVE_INSTANCE",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "state-dir",
     "short": null,
     "value": "STATE_DIR",
     "env": "STLIVE_DIR",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "pretty",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "log",
     "short": null,
     "value": "LOG",
     "env": "STLIVE_LOG",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "tag",
     "short": null,
     "value": "TAG",
     "env": "STLIVE_TAG",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "text",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "help",
     "short": "h",
     "value": null,
     "env": null,
     "action": "help",
     "global": false
    }
   ],
   "positionals": []
  },
  "method show": {
   "subcommands": [],
   "options": [
    {
     "long": "instance",
     "short": "i",
     "value": "INSTANCE",
     "env": "STLIVE_INSTANCE",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "state-dir",
     "short": null,
     "value": "STATE_DIR",
     "env": "STLIVE_DIR",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "pretty",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "log",
     "short": null,
     "value": "LOG",
     "env": "STLIVE_LOG",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "tag",
     "short": null,
     "value": "TAG",
     "env": "STLIVE_TAG",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "text",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "help",
     "short": "h",
     "value": null,
     "env": null,
     "action": "help",
     "global": false
    }
   ],
   "positionals": [
    {
     "name": "TARGET",
     "required": true,
     "multiple": false,
     "last": false
    }
   ]
  },
  "method compile": {
   "subcommands": [],
   "options": [
    {
     "long": "instance",
     "short": "i",
     "value": "INSTANCE",
     "env": "STLIVE_INSTANCE",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "source",
     "short": null,
     "value": "SOURCE",
     "env": null,
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "file",
     "short": null,
     "value": "FILE",
     "env": null,
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "state-dir",
     "short": null,
     "value": "STATE_DIR",
     "env": "STLIVE_DIR",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "pretty",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "protocol",
     "short": null,
     "value": "PROTOCOL",
     "env": null,
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "log",
     "short": null,
     "value": "LOG",
     "env": "STLIVE_LOG",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "ui",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": false
    },
    {
     "long": "tag",
     "short": null,
     "value": "TAG",
     "env": "STLIVE_TAG",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "text",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "help",
     "short": "h",
     "value": null,
     "env": null,
     "action": "help",
     "global": false
    }
   ],
   "positionals": [
    {
     "name": "CLASS",
     "required": true,
     "multiple": false,
     "last": false
    },
    {
     "name": "SOURCE_ARG",
     "required": false,
     "multiple": false,
     "last": false
    }
   ]
  },
  "method remove": {
   "subcommands": [],
   "options": [
    {
     "long": "force",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": false
    },
    {
     "long": "instance",
     "short": "i",
     "value": "INSTANCE",
     "env": "STLIVE_INSTANCE",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "state-dir",
     "short": null,
     "value": "STATE_DIR",
     "env": "STLIVE_DIR",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "pretty",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "log",
     "short": null,
     "value": "LOG",
     "env": "STLIVE_LOG",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "tag",
     "short": null,
     "value": "TAG",
     "env": "STLIVE_TAG",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "text",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "help",
     "short": "h",
     "value": null,
     "env": null,
     "action": "help",
     "global": false
    }
   ],
   "positionals": [
    {
     "name": "CLASS",
     "required": true,
     "multiple": false,
     "last": false
    },
    {
     "name": "SELECTOR",
     "required": true,
     "multiple": false,
     "last": false
    }
   ]
  },
  "method help": {
   "subcommands": [],
   "options": [],
   "positionals": [],
   "help_command": true
  },
  "changes": {
   "subcommands": [
    "list",
    "watch",
    "show",
    "help"
   ],
   "options": [
    {
     "long": "instance",
     "short": "i",
     "value": "INSTANCE",
     "env": "STLIVE_INSTANCE",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "state-dir",
     "short": null,
     "value": "STATE_DIR",
     "env": "STLIVE_DIR",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "pretty",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "log",
     "short": null,
     "value": "LOG",
     "env": "STLIVE_LOG",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "tag",
     "short": null,
     "value": "TAG",
     "env": "STLIVE_TAG",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "text",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "help",
     "short": "h",
     "value": null,
     "env": null,
     "action": "help",
     "global": false
    }
   ],
   "positionals": []
  },
  "changes list": {
   "subcommands": [],
   "options": [
    {
     "long": "instance",
     "short": "i",
     "value": "INSTANCE",
     "env": "STLIVE_INSTANCE",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "offset",
     "short": null,
     "value": "OFFSET",
     "env": null,
     "action": "value",
     "type": "u64",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "limit",
     "short": null,
     "value": "LIMIT",
     "env": null,
     "action": "value",
     "type": "u64",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "state-dir",
     "short": null,
     "value": "STATE_DIR",
     "env": "STLIVE_DIR",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "pretty",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "since",
     "short": null,
     "value": "SINCE",
     "env": null,
     "action": "value",
     "type": "u64",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "log",
     "short": null,
     "value": "LOG",
     "env": "STLIVE_LOG",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "tag",
     "short": null,
     "value": "TAG",
     "env": "STLIVE_TAG",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "text",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "help",
     "short": "h",
     "value": null,
     "env": null,
     "action": "help",
     "global": false
    }
   ],
   "positionals": []
  },
  "changes watch": {
   "subcommands": [],
   "options": [
    {
     "long": "instance",
     "short": "i",
     "value": "INSTANCE",
     "env": "STLIVE_INSTANCE",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "interval",
     "short": null,
     "value": "INTERVAL",
     "env": null,
     "action": "value",
     "type": "u64",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "state-dir",
     "short": null,
     "value": "STATE_DIR",
     "env": "STLIVE_DIR",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "pretty",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "log",
     "short": null,
     "value": "LOG",
     "env": "STLIVE_LOG",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "tag",
     "short": null,
     "value": "TAG",
     "env": "STLIVE_TAG",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "text",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "help",
     "short": "h",
     "value": null,
     "env": null,
     "action": "help",
     "global": false
    }
   ],
   "positionals": []
  },
  "changes show": {
   "subcommands": [],
   "options": [
    {
     "long": "instance",
     "short": "i",
     "value": "INSTANCE",
     "env": "STLIVE_INSTANCE",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "state-dir",
     "short": null,
     "value": "STATE_DIR",
     "env": "STLIVE_DIR",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "pretty",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "log",
     "short": null,
     "value": "LOG",
     "env": "STLIVE_LOG",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "tag",
     "short": null,
     "value": "TAG",
     "env": "STLIVE_TAG",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "text",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "help",
     "short": "h",
     "value": null,
     "env": null,
     "action": "help",
     "global": false
    }
   ],
   "positionals": [
    {
     "name": "INDEX",
     "required": true,
     "multiple": false,
     "last": false
    }
   ]
  },
  "changes help": {
   "subcommands": [],
   "options": [],
   "positionals": [],
   "help_command": true
  },
  "test": {
   "subcommands": [
    "list",
    "run",
    "help"
   ],
   "options": [
    {
     "long": "instance",
     "short": "i",
     "value": "INSTANCE",
     "env": "STLIVE_INSTANCE",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "state-dir",
     "short": null,
     "value": "STATE_DIR",
     "env": "STLIVE_DIR",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "pretty",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "log",
     "short": null,
     "value": "LOG",
     "env": "STLIVE_LOG",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "tag",
     "short": null,
     "value": "TAG",
     "env": "STLIVE_TAG",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "text",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "help",
     "short": "h",
     "value": null,
     "env": null,
     "action": "help",
     "global": false
    }
   ],
   "positionals": []
  },
  "test list": {
   "subcommands": [],
   "options": [
    {
     "long": "instance",
     "short": "i",
     "value": "INSTANCE",
     "env": "STLIVE_INSTANCE",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "limit",
     "short": null,
     "value": "LIMIT",
     "env": null,
     "action": "value",
     "type": "u64",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "state-dir",
     "short": null,
     "value": "STATE_DIR",
     "env": "STLIVE_DIR",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "pretty",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "log",
     "short": null,
     "value": "LOG",
     "env": "STLIVE_LOG",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "tag",
     "short": null,
     "value": "TAG",
     "env": "STLIVE_TAG",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "text",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "help",
     "short": "h",
     "value": null,
     "env": null,
     "action": "help",
     "global": false
    }
   ],
   "positionals": [
    {
     "name": "PATTERN",
     "required": false,
     "multiple": false,
     "last": false
    }
   ]
  },
  "test run": {
   "subcommands": [],
   "options": [
    {
     "long": "instance",
     "short": "i",
     "value": "INSTANCE",
     "env": "STLIVE_INSTANCE",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "timeout",
     "short": null,
     "value": "TIMEOUT",
     "env": null,
     "action": "value",
     "type": "u64",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "keep-sessions",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": false
    },
    {
     "long": "state-dir",
     "short": null,
     "value": "STATE_DIR",
     "env": "STLIVE_DIR",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "discard-sessions",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": false
    },
    {
     "long": "pretty",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "log",
     "short": null,
     "value": "LOG",
     "env": "STLIVE_LOG",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "skips-fail",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": false
    },
    {
     "long": "fresh",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": false
    },
    {
     "long": "tag",
     "short": null,
     "value": "TAG",
     "env": "STLIVE_TAG",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "load",
     "short": null,
     "value": "LOAD",
     "env": null,
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "text",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "repository",
     "short": null,
     "value": "REPOSITORY",
     "env": null,
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "group",
     "short": null,
     "value": "GROUPS",
     "env": null,
     "action": "value",
     "type": "string",
     "multiple": true,
     "hyphen": false,
     "global": false
    },
    {
     "long": "keep",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": false
    },
    {
     "long": "load-timeout",
     "short": null,
     "value": "LOAD_TIMEOUT",
     "env": null,
     "action": "value",
     "type": "u64",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "pharo",
     "short": null,
     "value": "PHARO",
     "env": null,
     "action": "value",
     "type": "u32",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "help",
     "short": "h",
     "value": null,
     "env": null,
     "action": "help",
     "global": false
    }
   ],
   "positionals": [
    {
     "name": "TARGETS",
     "required": false,
     "multiple": true,
     "last": false
    }
   ]
  },
  "test help": {
   "subcommands": [],
   "options": [],
   "positionals": [],
   "help_command": true
  },
  "package": {
   "subcommands": [
    "list",
    "help"
   ],
   "options": [
    {
     "long": "instance",
     "short": "i",
     "value": "INSTANCE",
     "env": "STLIVE_INSTANCE",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "state-dir",
     "short": null,
     "value": "STATE_DIR",
     "env": "STLIVE_DIR",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "pretty",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "log",
     "short": null,
     "value": "LOG",
     "env": "STLIVE_LOG",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "tag",
     "short": null,
     "value": "TAG",
     "env": "STLIVE_TAG",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "text",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "help",
     "short": "h",
     "value": null,
     "env": null,
     "action": "help",
     "global": false
    }
   ],
   "positionals": []
  },
  "package list": {
   "subcommands": [],
   "options": [
    {
     "long": "instance",
     "short": "i",
     "value": "INSTANCE",
     "env": "STLIVE_INSTANCE",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "limit",
     "short": null,
     "value": "LIMIT",
     "env": null,
     "action": "value",
     "type": "u64",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "state-dir",
     "short": null,
     "value": "STATE_DIR",
     "env": "STLIVE_DIR",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "pretty",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "log",
     "short": null,
     "value": "LOG",
     "env": "STLIVE_LOG",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "tag",
     "short": null,
     "value": "TAG",
     "env": "STLIVE_TAG",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "text",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "help",
     "short": "h",
     "value": null,
     "env": null,
     "action": "help",
     "global": false
    }
   ],
   "positionals": [
    {
     "name": "PATTERN",
     "required": false,
     "multiple": false,
     "last": false
    }
   ]
  },
  "package help": {
   "subcommands": [],
   "options": [],
   "positionals": [],
   "help_command": true
  },
  "ui": {
   "subcommands": [
    "windows",
    "screenshot",
    "press",
    "help"
   ],
   "options": [
    {
     "long": "instance",
     "short": "i",
     "value": "INSTANCE",
     "env": "STLIVE_INSTANCE",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "state-dir",
     "short": null,
     "value": "STATE_DIR",
     "env": "STLIVE_DIR",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "pretty",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "log",
     "short": null,
     "value": "LOG",
     "env": "STLIVE_LOG",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "tag",
     "short": null,
     "value": "TAG",
     "env": "STLIVE_TAG",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "text",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "help",
     "short": "h",
     "value": null,
     "env": null,
     "action": "help",
     "global": false
    }
   ],
   "positionals": []
  },
  "ui windows": {
   "subcommands": [],
   "options": [
    {
     "long": "instance",
     "short": "i",
     "value": "INSTANCE",
     "env": "STLIVE_INSTANCE",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "state-dir",
     "short": null,
     "value": "STATE_DIR",
     "env": "STLIVE_DIR",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "pretty",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "log",
     "short": null,
     "value": "LOG",
     "env": "STLIVE_LOG",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "tag",
     "short": null,
     "value": "TAG",
     "env": "STLIVE_TAG",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "text",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "help",
     "short": "h",
     "value": null,
     "env": null,
     "action": "help",
     "global": false
    }
   ],
   "positionals": []
  },
  "ui screenshot": {
   "subcommands": [],
   "options": [
    {
     "long": "instance",
     "short": "i",
     "value": "INSTANCE",
     "env": "STLIVE_INSTANCE",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "window",
     "short": null,
     "value": "WINDOW",
     "env": null,
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "out",
     "short": null,
     "value": "OUT",
     "env": null,
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "state-dir",
     "short": null,
     "value": "STATE_DIR",
     "env": "STLIVE_DIR",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "pretty",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "log",
     "short": null,
     "value": "LOG",
     "env": "STLIVE_LOG",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "tag",
     "short": null,
     "value": "TAG",
     "env": "STLIVE_TAG",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "text",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "help",
     "short": "h",
     "value": null,
     "env": null,
     "action": "help",
     "global": false
    }
   ],
   "positionals": []
  },
  "ui press": {
   "subcommands": [],
   "options": [
    {
     "long": "instance",
     "short": "i",
     "value": "INSTANCE",
     "env": "STLIVE_INSTANCE",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "window",
     "short": null,
     "value": "WINDOW",
     "env": null,
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "state-dir",
     "short": null,
     "value": "STATE_DIR",
     "env": "STLIVE_DIR",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "timeout",
     "short": null,
     "value": "TIMEOUT",
     "env": null,
     "action": "value",
     "type": "u64",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "pretty",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "log",
     "short": null,
     "value": "LOG",
     "env": "STLIVE_LOG",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "tag",
     "short": null,
     "value": "TAG",
     "env": "STLIVE_TAG",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "text",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "help",
     "short": "h",
     "value": null,
     "env": null,
     "action": "help",
     "global": false
    }
   ],
   "positionals": [
    {
     "name": "TARGET",
     "required": true,
     "multiple": false,
     "last": false
    }
   ]
  },
  "ui help": {
   "subcommands": [],
   "options": [],
   "positionals": [],
   "help_command": true
  },
  "open-ui": {
   "subcommands": [],
   "options": [
    {
     "long": "browser",
     "short": null,
     "value": "BROWSER",
     "env": null,
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "instance",
     "short": "i",
     "value": "INSTANCE",
     "env": "STLIVE_INSTANCE",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "state-dir",
     "short": null,
     "value": "STATE_DIR",
     "env": "STLIVE_DIR",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "pretty",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "log",
     "short": null,
     "value": "LOG",
     "env": "STLIVE_LOG",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "tag",
     "short": null,
     "value": "TAG",
     "env": "STLIVE_TAG",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "text",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "help",
     "short": "h",
     "value": null,
     "env": null,
     "action": "help",
     "global": false
    }
   ],
   "positionals": [
    {
     "name": "URL",
     "required": true,
     "multiple": false,
     "last": false
    }
   ]
  },
  "debug": {
   "subcommands": [
    "list",
    "inspect",
    "frames",
    "frame",
    "locals",
    "receiver",
    "eval",
    "resume",
    "restart",
    "return",
    "rerun",
    "terminate",
    "help"
   ],
   "options": [
    {
     "long": "instance",
     "short": "i",
     "value": "INSTANCE",
     "env": "STLIVE_INSTANCE",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "state-dir",
     "short": null,
     "value": "STATE_DIR",
     "env": "STLIVE_DIR",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "pretty",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "log",
     "short": null,
     "value": "LOG",
     "env": "STLIVE_LOG",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "tag",
     "short": null,
     "value": "TAG",
     "env": "STLIVE_TAG",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "text",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "help",
     "short": "h",
     "value": null,
     "env": null,
     "action": "help",
     "global": false
    }
   ],
   "positionals": []
  },
  "debug list": {
   "subcommands": [],
   "options": [
    {
     "long": "all",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": false
    },
    {
     "long": "instance",
     "short": "i",
     "value": "INSTANCE",
     "env": "STLIVE_INSTANCE",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "state-dir",
     "short": null,
     "value": "STATE_DIR",
     "env": "STLIVE_DIR",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "pretty",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "log",
     "short": null,
     "value": "LOG",
     "env": "STLIVE_LOG",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "tag",
     "short": null,
     "value": "TAG",
     "env": "STLIVE_TAG",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "text",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "help",
     "short": "h",
     "value": null,
     "env": null,
     "action": "help",
     "global": false
    }
   ],
   "positionals": []
  },
  "debug inspect": {
   "subcommands": [],
   "options": [
    {
     "long": "instance",
     "short": "i",
     "value": "INSTANCE",
     "env": "STLIVE_INSTANCE",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "state-dir",
     "short": null,
     "value": "STATE_DIR",
     "env": "STLIVE_DIR",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "pretty",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "log",
     "short": null,
     "value": "LOG",
     "env": "STLIVE_LOG",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "tag",
     "short": null,
     "value": "TAG",
     "env": "STLIVE_TAG",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "text",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "help",
     "short": "h",
     "value": null,
     "env": null,
     "action": "help",
     "global": false
    }
   ],
   "positionals": [
    {
     "name": "SESSION",
     "required": true,
     "multiple": false,
     "last": false
    }
   ]
  },
  "debug frames": {
   "subcommands": [],
   "options": [
    {
     "long": "instance",
     "short": "i",
     "value": "INSTANCE",
     "env": "STLIVE_INSTANCE",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "offset",
     "short": null,
     "value": "OFFSET",
     "env": null,
     "action": "value",
     "type": "u64",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "limit",
     "short": null,
     "value": "LIMIT",
     "env": null,
     "action": "value",
     "type": "u64",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "state-dir",
     "short": null,
     "value": "STATE_DIR",
     "env": "STLIVE_DIR",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "pretty",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "log",
     "short": null,
     "value": "LOG",
     "env": "STLIVE_LOG",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "tag",
     "short": null,
     "value": "TAG",
     "env": "STLIVE_TAG",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "text",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "help",
     "short": "h",
     "value": null,
     "env": null,
     "action": "help",
     "global": false
    }
   ],
   "positionals": [
    {
     "name": "SESSION",
     "required": true,
     "multiple": false,
     "last": false
    }
   ]
  },
  "debug frame": {
   "subcommands": [],
   "options": [
    {
     "long": "frame",
     "short": null,
     "value": "FRAME",
     "env": null,
     "action": "value",
     "type": "u64",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "instance",
     "short": "i",
     "value": "INSTANCE",
     "env": "STLIVE_INSTANCE",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "no-source",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": false
    },
    {
     "long": "state-dir",
     "short": null,
     "value": "STATE_DIR",
     "env": "STLIVE_DIR",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "pretty",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "log",
     "short": null,
     "value": "LOG",
     "env": "STLIVE_LOG",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "tag",
     "short": null,
     "value": "TAG",
     "env": "STLIVE_TAG",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "text",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "help",
     "short": "h",
     "value": null,
     "env": null,
     "action": "help",
     "global": false
    }
   ],
   "positionals": [
    {
     "name": "SESSION",
     "required": true,
     "multiple": false,
     "last": false
    },
    {
     "name": "INDEX",
     "required": false,
     "multiple": false,
     "last": false
    }
   ]
  },
  "debug locals": {
   "subcommands": [],
   "options": [
    {
     "long": "frame",
     "short": null,
     "value": "FRAME",
     "env": null,
     "action": "value",
     "type": "u64",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "instance",
     "short": "i",
     "value": "INSTANCE",
     "env": "STLIVE_INSTANCE",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "state-dir",
     "short": null,
     "value": "STATE_DIR",
     "env": "STLIVE_DIR",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "pretty",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "log",
     "short": null,
     "value": "LOG",
     "env": "STLIVE_LOG",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "tag",
     "short": null,
     "value": "TAG",
     "env": "STLIVE_TAG",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "text",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "help",
     "short": "h",
     "value": null,
     "env": null,
     "action": "help",
     "global": false
    }
   ],
   "positionals": [
    {
     "name": "SESSION",
     "required": true,
     "multiple": false,
     "last": false
    },
    {
     "name": "FRAME_POS",
     "required": false,
     "multiple": false,
     "last": false
    }
   ]
  },
  "debug receiver": {
   "subcommands": [],
   "options": [
    {
     "long": "frame",
     "short": null,
     "value": "FRAME",
     "env": null,
     "action": "value",
     "type": "u64",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "instance",
     "short": "i",
     "value": "INSTANCE",
     "env": "STLIVE_INSTANCE",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "state-dir",
     "short": null,
     "value": "STATE_DIR",
     "env": "STLIVE_DIR",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "pretty",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "log",
     "short": null,
     "value": "LOG",
     "env": "STLIVE_LOG",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "tag",
     "short": null,
     "value": "TAG",
     "env": "STLIVE_TAG",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "text",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "help",
     "short": "h",
     "value": null,
     "env": null,
     "action": "help",
     "global": false
    }
   ],
   "positionals": [
    {
     "name": "SESSION",
     "required": true,
     "multiple": false,
     "last": false
    },
    {
     "name": "FRAME_POS",
     "required": false,
     "multiple": false,
     "last": false
    }
   ]
  },
  "debug eval": {
   "subcommands": [],
   "options": [
    {
     "long": "file",
     "short": null,
     "value": "FILE",
     "env": null,
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "instance",
     "short": "i",
     "value": "INSTANCE",
     "env": "STLIVE_INSTANCE",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "print-limit",
     "short": null,
     "value": "PRINT_LIMIT",
     "env": "STLIVE_PRINT_LIMIT",
     "action": "value",
     "type": "u64",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "state-dir",
     "short": null,
     "value": "STATE_DIR",
     "env": "STLIVE_DIR",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "frame",
     "short": null,
     "value": "FRAME",
     "env": null,
     "action": "value",
     "type": "u64",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "pretty",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "log",
     "short": null,
     "value": "LOG",
     "env": "STLIVE_LOG",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "timeout",
     "short": null,
     "value": "TIMEOUT",
     "env": null,
     "action": "value",
     "type": "u64",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "full",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": false
    },
    {
     "long": "tag",
     "short": null,
     "value": "TAG",
     "env": "STLIVE_TAG",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "no-session",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": false
    },
    {
     "long": "text",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "ui",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": false
    },
    {
     "long": "help",
     "short": "h",
     "value": null,
     "env": null,
     "action": "help",
     "global": false
    }
   ],
   "positionals": [
    {
     "name": "SESSION",
     "required": true,
     "multiple": false,
     "last": false
    },
    {
     "name": "CODE",
     "required": false,
     "multiple": false,
     "last": false
    }
   ]
  },
  "debug resume": {
   "subcommands": [],
   "options": [
    {
     "long": "instance",
     "short": "i",
     "value": "INSTANCE",
     "env": "STLIVE_INSTANCE",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "value",
     "short": null,
     "value": "VALUE",
     "env": null,
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "state-dir",
     "short": null,
     "value": "STATE_DIR",
     "env": "STLIVE_DIR",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "timeout",
     "short": null,
     "value": "TIMEOUT",
     "env": null,
     "action": "value",
     "type": "u64",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "pretty",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "log",
     "short": null,
     "value": "LOG",
     "env": "STLIVE_LOG",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "tag",
     "short": null,
     "value": "TAG",
     "env": "STLIVE_TAG",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "text",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "help",
     "short": "h",
     "value": null,
     "env": null,
     "action": "help",
     "global": false
    }
   ],
   "positionals": [
    {
     "name": "SESSION",
     "required": true,
     "multiple": false,
     "last": false
    }
   ]
  },
  "debug restart": {
   "subcommands": [],
   "options": [
    {
     "long": "frame",
     "short": null,
     "value": "FRAME",
     "env": null,
     "action": "value",
     "type": "u64",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "instance",
     "short": "i",
     "value": "INSTANCE",
     "env": "STLIVE_INSTANCE",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "state-dir",
     "short": null,
     "value": "STATE_DIR",
     "env": "STLIVE_DIR",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "timeout",
     "short": null,
     "value": "TIMEOUT",
     "env": null,
     "action": "value",
     "type": "u64",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "pretty",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "log",
     "short": null,
     "value": "LOG",
     "env": "STLIVE_LOG",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "tag",
     "short": null,
     "value": "TAG",
     "env": "STLIVE_TAG",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "text",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "help",
     "short": "h",
     "value": null,
     "env": null,
     "action": "help",
     "global": false
    }
   ],
   "positionals": [
    {
     "name": "SESSION",
     "required": true,
     "multiple": false,
     "last": false
    },
    {
     "name": "FRAME_POS",
     "required": false,
     "multiple": false,
     "last": false
    }
   ]
  },
  "debug return": {
   "subcommands": [],
   "options": [
    {
     "long": "frame",
     "short": null,
     "value": "FRAME",
     "env": null,
     "action": "value",
     "type": "u64",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "instance",
     "short": "i",
     "value": "INSTANCE",
     "env": "STLIVE_INSTANCE",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "state-dir",
     "short": null,
     "value": "STATE_DIR",
     "env": "STLIVE_DIR",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "timeout",
     "short": null,
     "value": "TIMEOUT",
     "env": null,
     "action": "value",
     "type": "u64",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "pretty",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "log",
     "short": null,
     "value": "LOG",
     "env": "STLIVE_LOG",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "tag",
     "short": null,
     "value": "TAG",
     "env": "STLIVE_TAG",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "text",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "help",
     "short": "h",
     "value": null,
     "env": null,
     "action": "help",
     "global": false
    }
   ],
   "positionals": [
    {
     "name": "SESSION",
     "required": true,
     "multiple": false,
     "last": false
    },
    {
     "name": "VALUE",
     "required": true,
     "multiple": false,
     "last": false
    },
    {
     "name": "FRAME_POS",
     "required": false,
     "multiple": false,
     "last": false
    }
   ]
  },
  "debug rerun": {
   "subcommands": [],
   "options": [
    {
     "long": "instance",
     "short": "i",
     "value": "INSTANCE",
     "env": "STLIVE_INSTANCE",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "state-dir",
     "short": null,
     "value": "STATE_DIR",
     "env": "STLIVE_DIR",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "pretty",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "log",
     "short": null,
     "value": "LOG",
     "env": "STLIVE_LOG",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "tag",
     "short": null,
     "value": "TAG",
     "env": "STLIVE_TAG",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "text",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "help",
     "short": "h",
     "value": null,
     "env": null,
     "action": "help",
     "global": false
    }
   ],
   "positionals": [
    {
     "name": "SESSION",
     "required": true,
     "multiple": false,
     "last": false
    }
   ]
  },
  "debug terminate": {
   "subcommands": [],
   "options": [
    {
     "long": "all",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": false
    },
    {
     "long": "instance",
     "short": "i",
     "value": "INSTANCE",
     "env": "STLIVE_INSTANCE",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "state-dir",
     "short": null,
     "value": "STATE_DIR",
     "env": "STLIVE_DIR",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "pretty",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "log",
     "short": null,
     "value": "LOG",
     "env": "STLIVE_LOG",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "tag",
     "short": null,
     "value": "TAG",
     "env": "STLIVE_TAG",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "text",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "help",
     "short": "h",
     "value": null,
     "env": null,
     "action": "help",
     "global": false
    }
   ],
   "positionals": [
    {
     "name": "SESSION",
     "required": false,
     "multiple": false,
     "last": false
    }
   ]
  },
  "debug help": {
   "subcommands": [],
   "options": [],
   "positionals": [],
   "help_command": true
  },
  "image": {
   "subcommands": [
    "save",
    "export",
    "info",
    "clone",
    "help"
   ],
   "options": [
    {
     "long": "instance",
     "short": "i",
     "value": "INSTANCE",
     "env": "STLIVE_INSTANCE",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "state-dir",
     "short": null,
     "value": "STATE_DIR",
     "env": "STLIVE_DIR",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "pretty",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "log",
     "short": null,
     "value": "LOG",
     "env": "STLIVE_LOG",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "tag",
     "short": null,
     "value": "TAG",
     "env": "STLIVE_TAG",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "text",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "help",
     "short": "h",
     "value": null,
     "env": null,
     "action": "help",
     "global": false
    }
   ],
   "positionals": []
  },
  "image save": {
   "subcommands": [],
   "options": [
    {
     "long": "instance",
     "short": "i",
     "value": "INSTANCE",
     "env": "STLIVE_INSTANCE",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "state-dir",
     "short": null,
     "value": "STATE_DIR",
     "env": "STLIVE_DIR",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "pretty",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "log",
     "short": null,
     "value": "LOG",
     "env": "STLIVE_LOG",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "tag",
     "short": null,
     "value": "TAG",
     "env": "STLIVE_TAG",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "text",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "help",
     "short": "h",
     "value": null,
     "env": null,
     "action": "help",
     "global": false
    }
   ],
   "positionals": []
  },
  "image export": {
   "subcommands": [],
   "options": [
    {
     "long": "instance",
     "short": "i",
     "value": "INSTANCE",
     "env": "STLIVE_INSTANCE",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "keep-server",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": false
    },
    {
     "long": "force",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": false
    },
    {
     "long": "state-dir",
     "short": null,
     "value": "STATE_DIR",
     "env": "STLIVE_DIR",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "pretty",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "log",
     "short": null,
     "value": "LOG",
     "env": "STLIVE_LOG",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "tag",
     "short": null,
     "value": "TAG",
     "env": "STLIVE_TAG",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "text",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "help",
     "short": "h",
     "value": null,
     "env": null,
     "action": "help",
     "global": false
    }
   ],
   "positionals": [
    {
     "name": "OUT",
     "required": true,
     "multiple": false,
     "last": false
    }
   ]
  },
  "image info": {
   "subcommands": [],
   "options": [
    {
     "long": "instance",
     "short": "i",
     "value": "INSTANCE",
     "env": "STLIVE_INSTANCE",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "state-dir",
     "short": null,
     "value": "STATE_DIR",
     "env": "STLIVE_DIR",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "pretty",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "log",
     "short": null,
     "value": "LOG",
     "env": "STLIVE_LOG",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "tag",
     "short": null,
     "value": "TAG",
     "env": "STLIVE_TAG",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "text",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "help",
     "short": "h",
     "value": null,
     "env": null,
     "action": "help",
     "global": false
    }
   ],
   "positionals": []
  },
  "image clone": {
   "subcommands": [],
   "options": [
    {
     "long": "instance",
     "short": "i",
     "value": "INSTANCE",
     "env": "STLIVE_INSTANCE",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "start",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": false
    },
    {
     "long": "state-dir",
     "short": null,
     "value": "STATE_DIR",
     "env": "STLIVE_DIR",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "pretty",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "log",
     "short": null,
     "value": "LOG",
     "env": "STLIVE_LOG",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "tag",
     "short": null,
     "value": "TAG",
     "env": "STLIVE_TAG",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "text",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "help",
     "short": "h",
     "value": null,
     "env": null,
     "action": "help",
     "global": false
    }
   ],
   "positionals": [
    {
     "name": "NAME",
     "required": true,
     "multiple": false,
     "last": false
    }
   ]
  },
  "image help": {
   "subcommands": [],
   "options": [],
   "positionals": [],
   "help_command": true
  },
  "save": {
   "subcommands": [],
   "options": [
    {
     "long": "instance",
     "short": "i",
     "value": "INSTANCE",
     "env": "STLIVE_INSTANCE",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "package",
     "short": null,
     "value": "PACKAGE",
     "env": null,
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "all",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": false
    },
    {
     "long": "state-dir",
     "short": null,
     "value": "STATE_DIR",
     "env": "STLIVE_DIR",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "dir",
     "short": null,
     "value": "DIR",
     "env": null,
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "pretty",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "dry-run",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": false
    },
    {
     "long": "log",
     "short": null,
     "value": "LOG",
     "env": "STLIVE_LOG",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "tag",
     "short": null,
     "value": "TAG",
     "env": "STLIVE_TAG",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "verify",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": false
    },
    {
     "long": "force",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": false
    },
    {
     "long": "text",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "help",
     "short": "h",
     "value": null,
     "env": null,
     "action": "help",
     "global": false
    }
   ],
   "positionals": []
  },
  "run": {
   "subcommands": [],
   "options": [
    {
     "long": "instance",
     "short": "i",
     "value": "INSTANCE",
     "env": "STLIVE_INSTANCE",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "load",
     "short": null,
     "value": "LOAD",
     "env": null,
     "action": "value",
     "type": "path",
     "multiple": true,
     "hyphen": false,
     "global": false
    },
    {
     "long": "package",
     "short": null,
     "value": "PACKAGES",
     "env": null,
     "action": "value",
     "type": "string",
     "multiple": true,
     "hyphen": false,
     "global": false
    },
    {
     "long": "state-dir",
     "short": null,
     "value": "STATE_DIR",
     "env": "STLIVE_DIR",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "prepare",
     "short": null,
     "value": "PREPARE",
     "env": null,
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "pretty",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "eval",
     "short": null,
     "value": "EVAL",
     "env": null,
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "log",
     "short": null,
     "value": "LOG",
     "env": "STLIVE_LOG",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "file",
     "short": null,
     "value": "FILE",
     "env": null,
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "tag",
     "short": null,
     "value": "TAG",
     "env": "STLIVE_TAG",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "text",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "timeout",
     "short": null,
     "value": "TIMEOUT",
     "env": null,
     "action": "value",
     "type": "u64",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "keep",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": false
    },
    {
     "long": "pharo",
     "short": null,
     "value": "PHARO",
     "env": null,
     "action": "value",
     "type": "u32",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "help",
     "short": "h",
     "value": null,
     "env": null,
     "action": "help",
     "global": false
    }
   ],
   "positionals": [
    {
     "name": "ARGS",
     "required": false,
     "multiple": true,
     "last": true
    }
   ]
  },
  "drift": {
   "subcommands": [],
   "options": [
    {
     "long": "instance",
     "short": "i",
     "value": "INSTANCE",
     "env": "STLIVE_INSTANCE",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "package",
     "short": null,
     "value": "PACKAGE",
     "env": null,
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "all",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": false
    },
    {
     "long": "state-dir",
     "short": null,
     "value": "STATE_DIR",
     "env": "STLIVE_DIR",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "dir",
     "short": null,
     "value": "DIR",
     "env": null,
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "pretty",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "log",
     "short": null,
     "value": "LOG",
     "env": "STLIVE_LOG",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "tag",
     "short": null,
     "value": "TAG",
     "env": "STLIVE_TAG",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "text",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "help",
     "short": "h",
     "value": null,
     "env": null,
     "action": "help",
     "global": false
    }
   ],
   "positionals": []
  },
  "load": {
   "subcommands": [],
   "options": [
    {
     "long": "instance",
     "short": "i",
     "value": "INSTANCE",
     "env": "STLIVE_INSTANCE",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "repository",
     "short": null,
     "value": "REPOSITORY",
     "env": null,
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "group",
     "short": null,
     "value": "GROUPS",
     "env": null,
     "action": "value",
     "type": "string",
     "multiple": true,
     "hyphen": false,
     "global": false
    },
    {
     "long": "state-dir",
     "short": null,
     "value": "STATE_DIR",
     "env": "STLIVE_DIR",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "pretty",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "prune",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": false
    },
    {
     "long": "log",
     "short": null,
     "value": "LOG",
     "env": "STLIVE_LOG",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "protect-unsaved",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": false
    },
    {
     "long": "tag",
     "short": null,
     "value": "TAG",
     "env": "STLIVE_TAG",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "timeout",
     "short": null,
     "value": "TIMEOUT",
     "env": null,
     "action": "value",
     "type": "u64",
     "multiple": false,
     "hyphen": false,
     "global": false
    },
    {
     "long": "text",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "help",
     "short": "h",
     "value": null,
     "env": null,
     "action": "help",
     "global": false
    }
   ],
   "positionals": [
    {
     "name": "BASELINE",
     "required": true,
     "multiple": false,
     "last": false
    }
   ]
  },
  "raw": {
   "subcommands": [],
   "options": [
    {
     "long": "instance",
     "short": "i",
     "value": "INSTANCE",
     "env": "STLIVE_INSTANCE",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "state-dir",
     "short": null,
     "value": "STATE_DIR",
     "env": "STLIVE_DIR",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "pretty",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "log",
     "short": null,
     "value": "LOG",
     "env": "STLIVE_LOG",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "tag",
     "short": null,
     "value": "TAG",
     "env": "STLIVE_TAG",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "text",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "help",
     "short": "h",
     "value": null,
     "env": null,
     "action": "help",
     "global": false
    }
   ],
   "positionals": [
    {
     "name": "CMD",
     "required": true,
     "multiple": false,
     "last": false
    },
    {
     "name": "ARGS",
     "required": false,
     "multiple": true,
     "last": false
    }
   ]
  },
  "help": {
   "subcommands": [],
   "options": [],
   "positionals": [],
   "help_command": true
  },
  "ctl": {
   "subcommands": [
    "status",
    "stop"
   ],
   "options": [
    {
     "long": "instance",
     "short": "i",
     "value": "INSTANCE",
     "env": "STLIVE_INSTANCE",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "state-dir",
     "short": null,
     "value": "STATE_DIR",
     "env": "STLIVE_DIR",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "pretty",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "log",
     "short": null,
     "value": "LOG",
     "env": "STLIVE_LOG",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "tag",
     "short": null,
     "value": "TAG",
     "env": "STLIVE_TAG",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "text",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "help",
     "short": "h",
     "value": null,
     "env": null,
     "action": "help",
     "global": false
    }
   ],
   "positionals": []
  },
  "ctl status": {
   "subcommands": [],
   "options": [
    {
     "long": "instance",
     "short": "i",
     "value": "INSTANCE",
     "env": "STLIVE_INSTANCE",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "state-dir",
     "short": null,
     "value": "STATE_DIR",
     "env": "STLIVE_DIR",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "pretty",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "log",
     "short": null,
     "value": "LOG",
     "env": "STLIVE_LOG",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "tag",
     "short": null,
     "value": "TAG",
     "env": "STLIVE_TAG",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "text",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "help",
     "short": "h",
     "value": null,
     "env": null,
     "action": "help",
     "global": false
    }
   ],
   "positionals": []
  },
  "ctl stop": {
   "subcommands": [],
   "options": [
    {
     "long": "instance",
     "short": "i",
     "value": "INSTANCE",
     "env": "STLIVE_INSTANCE",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "state-dir",
     "short": null,
     "value": "STATE_DIR",
     "env": "STLIVE_DIR",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "pretty",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "log",
     "short": null,
     "value": "LOG",
     "env": "STLIVE_LOG",
     "action": "value",
     "type": "path",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "tag",
     "short": null,
     "value": "TAG",
     "env": "STLIVE_TAG",
     "action": "value",
     "type": "string",
     "multiple": false,
     "hyphen": false,
     "global": true
    },
    {
     "long": "text",
     "short": null,
     "value": null,
     "env": null,
     "action": "flag",
     "global": true
    },
    {
     "long": "help",
     "short": "h",
     "value": null,
     "env": null,
     "action": "help",
     "global": false
    }
   ],
   "positionals": []
  }
 }
}'
]
