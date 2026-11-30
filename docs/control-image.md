# Inside the control image

How the commands of stlive are implemented in the control image (`smalltalk/src/StLiveControl`), and what to watch
out for when changing them. For the overall picture see [architecture](architecture.md#developing-stlive).

**The output is a contract.** stdout, stderr, exit codes, the call log (`--log`), `--pretty` and `--text` equal
those of the Rust CLI 0.10.0 byte for byte; the differential tests in `tests/diff/` check this against the Rust CLI
built by `tools/build-reference.sh`. The only accepted difference is the text of a *usage* error (clap printed
prose to stderr; the control image prints a JSON line with code `usage`; both exit 2). Its source is still in the
git history (`git show c9a681d:src/main.rs`, also `testrun.rs`, `init.rs`, `save.rs`, `platform.rs`) and is the
best explanation of a behaviour that looks odd.

## How a command line runs

launcher (`launcher/stl`, C) → STL1 over loopback → `StlControl` → `StlCli run` → global options →
`StlCommand lookup:` finds the command class by its words → `run`.

## Writing a command

One class per command (or per small family), subclass of `StlCommand`, in its own file
`smalltalk/src/StLiveControl/StlCmd<Name>.class.st`, package `StLiveControl`. Nothing needs registering. The help
text, the argument spec and the version (`stlive --version`, checked by `tools/make-dist.sh`) live in `StlHelp`
(edited by hand).

```smalltalk
Class {
	#name : 'StlCmdObjShow',
	#superclass : 'StlCommand',
	#package : 'StLiveControl'
}

{ #category : 'registry' }
StlCmdObjShow class >> paths [
	^ #( 'obj show' )            "the command words; several for aliases, e.g. #( 'instances' 'list' )"
]

{ #category : 'running' }
StlCmdObjShow >> request [
	| m |
	m := self dict.
	"options and flags FIRST, then positionals, then `args done`"
	self put: 'offset' value: (args integer: '--offset') in: m.
	self put: 'limit' value: (args integer: '--limit') in: m.
	(args flag: '--raw') ifTrue: [ m at: 'raw' put: true ].
	m at: 'ref' put: (args required: 'REF').
	args done.
	^ 'obj.show' -> m
]
```

* `request` answers `cmd -> args` for the common case: one request to the work image, its answer printed, the exit
  code taken from the answer. Override `timeoutMs` for a request with its own timeout (the wait is
  `timeout_ms + 15 s`, default 30 s + 15 s).
* Anything else overrides `run` (and may still use `cli forward:args:timeoutMs:` for its final request).
* `logLabel` is the command words joined by `.`; override it where the log uses another label. Commands that log a
  summary early call `cli logAs: self logLabel summary: '...'` in `run`.

### `args` (StlArgs)

`option: '--x'` (string or nil; `--x=v` works; repeated: last wins), `options: '--x'` (repeatable, array),
`integer: '--x'` (non-negative integer or nil, usage error otherwise), `flag: '--x'` (boolean),
then `next` / `required: 'LABEL'` / `nextInteger: 'LABEL'` / `rest`, then `done` (a leftover option or positional
is a usage error). Take every option before the first positional: `positionalList` rejects unknown `-x` words.
`rawWords` gives everything unparsed (for commands that pass a command line on).

Before a command sees its words, `StlClap` has read the whole line as clap did, with the spec in `StlHelp`: global
options per level, help (`-h`/`--help` anywhere, `help CMD`), `--version`, unknown options, missing or option-like
values, value types, repeats and surplus positionals. Each option reaches `args` as one word (`--name=value` or
`--name`), so a value is never taken for a flag; `--` and what follows stay as they are. Environment defaults:
`cli envAt: 'STLIVE_PRINT_LIMIT'` (nil when unset or empty); `cli rawEnvAt:` is nil only when unset.

### `cli` (StlCli)

* Work image: `cli target` (the `-i` instance, an StlTarget), `cli targetNamed: 'x'`,
  `cli call: 'cmd' args: dict timeoutMs: ms` → parsed answer (OrderedDictionary, key order kept),
  `cli callTarget: aTarget command: 'cmd' args: dict timeoutMs: ms`,
  `cli forward: 'cmd' args: dict timeoutMs: ms` (prints the answer unchanged, logs, exits – the normal path),
  `cli answerFrom: aTarget command: args: timeoutMs:` (the raw bytes, final LF included),
  `cli bytesFrom:...` (the same without the final LF). Transport failures are StlErrors with fixed codes and exit
  codes (not_running 3, unreachable 3, connection_lost 3, timeout 5, empty_response 4, bad_response 4 with the
  parser message of `StlJsonParser`).
* Output: `cli emit: response` (print and log, no exit), `cli finish: response` (print, log when it has `ok`, exit
  with `exitCodeFor:`), `cli finish: response exit: n` (print, log with n, exit n), `cli write: anObject` (print
  only, e.g. a JSON line of `changes watch`), `cli exitCodeFor: response`, `cli skipsFail: true` (test run).
  Printing honours `--pretty` / `--text` automatically.
* Errors: `StlError code: 'x' message: '...' exit: n` (or `... extra: anOrderedDictionary` for more fields, in
  order). Signalled, it is printed, logged with exit code 1, and the process exits with n. Usage errors:
  `StlError usage: '...'` (exit 2, not logged).
* Caller side: `cli env` (the caller's whole environment), `cli envAt:`, `cli cwd`, `cli absolute: path`,
  `cli readStdin`, `cli codeFrom: codeOrNil file: fileOrNil`, `cli readFile: path` (bad_file, exit 2),
  `cli connection` (raw protocol: `out:`, `err:`, `outLine:`, `exit:`, `cancellableDo:`).
* State: `cli stateDir` / `cli stateDirCreating: true`, `cli home` (StlHome), `cli instance`, `cli pretty`,
  `cli text`.
* Log: `cli logAs: command summary: s`, `cli logDone: ok exit: n extra: dict`, `StlCli summarize: cmd args: dict`,
  `StlCli short: s`.

### Other building blocks

* `StlTarget` (a work image): `name`, `stateDir` (as given), `dir` (absolute FileReference), `path: 'ext'`,
  `pathString: 'ext'`, `portInfo`, `pid`, `alive`, `aliveWithPort`, `config`, `writeConfig:`, `mark:value:`,
  `isTemporary`, `removeFiles`, `info`, `withName:`.
* `StlHome` (`STLIVE_HOME`, templates): `cli home dir`, `template: versionOrNil` (StlTemplate vm/image/version),
  `defaultTemplate`, `writeSources`, `sourcesDir`, `systemPackages:`, `rememberStateDir:`,
  `otherStateDirsThan:cwd:`; class side `sourcesHash`, `serveSt`, `runSt`, `detectVersionVm:image:`,
  `stServeArgs:script:`, `instanceImage:dir:name:`, `defaultPharo`, `supportedPharo`, `vmCandidates`.
  `StlSources` holds the scripts written into a home (`prepareSt`, `neojsonSt`, `upgradeSt`, `serveBodySt`,
  `runBodySt`) and the list of server source files; `sourcesHash` depends on it.
* `StlProcess` (child processes, through `/usr/bin/perl`; never blocks the VM for long):
  `spawn: argv env: dictOrNil cwd: dir output: logPath` → pid (detached; output appended),
  `start:env:cwd:output:` → StlChild (`pid`, `waitMs:`, `exitCode`, `kill`, `isDone`, `cleanUp`),
  `run:env:cwd:output:timeoutMs:` → exit code or nil (killed), `outputOf:env:timeoutMs:`, `runQuick:` (only for
  millisecond commands), `quote:`. Pass `cli env` (plus additions) as the environment so children get the caller's
  environment.
* `StlPosix`: `pidAlive:`, `killHard:` (SIGKILL), `kill:signal:`, `realpath:`, `absolute:`, `chmod:mode:`.
* `StlFiles` (files written with the caller's umask): `writeText:to:`, `writeBytes:to:`, `appendLine:to:`,
  `ensureDirectory:`, `readText:`, `copy:to:` (keeps the mode), `symlink:to:`, `deleteTree:`, `modeOf:`.
* `StlJson`: `read:` (ordered maps), `readStrict:` (strict, via `StlJsonParser`), `string:` / `bytes:` (compact),
  `prettyString:`, `textString:`, `rustLines:`.
* `StlUnifiedDiff` – the unified diffs of `drift` and `save`.
* `StlTonel before:than:` – byte order for sorting strings.

## Pharo pitfalls

* Line ends inside string literals of a method are CR after loading: use `String lf` / `withUnixLineEndings`.
* A comment ends at the next `"`: never write `\"` inside a comment.
* `OrderedCollection>>removeIndex:` is internal – use `removeAt:`. Assigning to a method argument is a compile
  error. A method with a compile error loads as a faulty stub; the build refuses such an image.
* `trimBoth`, `substrings`, `isDigit` differ from the notions the output depends on: use `stlTrim`, `stlWords`,
  `between: $0 and: $9`.
* `SocketStream upTo:` has a 100 KB limit (`upTo:limit: nil`). `ZnUTF8Encoder` drops U+FEFF (`StlUtf8`).
* `binaryWriteStream` does not truncate: use `StlFiles`. `Smalltalk os` is deprecated: `OSPlatform current`.
* A CPU-bound loop starves the socket acceptor: `(Delay forMilliseconds: 1) wait` every ~20 ms in long work.
* An unhandled error in a forked process quits a headless image: wrap forked blocks.
* Requests run side by side, each in its own process: per-request state (such as the caller's umask, StlUmask)
  never goes into a class variable. A process forked by a request does not see the request's dynamic variables.
* A relative path from the caller (STLIVE_HOME, a command-line path) resolves against `cli cwd`, never against the
  control image's own working directory (`asFileReference` on a relative string).
* Every expression in a `.st` script is compiled first: reference new classes as `(Smalltalk globals at: #X)`.

## Trying a change

```bash
tools/build-dev.sh                                  # builds .stl-home/ and launcher/stl (~10 s; needs a Pharo 14 template)
STL_HOME=$PWD/.stl-home launcher/stl ctl status     # starts the rebuilt control image
STL_HOME=$PWD/.stl-home launcher/stl --version
tests/diff/run.sh                                   # the differential suites (needs tools/build-reference.sh)
```

Always set `STL_HOME` when calling `launcher/stl` from a checkout: without it the launcher uses `~/.stl`, the
installed stlive. `STL_HOME=$PWD/.stl-home launcher/stl ctl stop` stops the development control image.
