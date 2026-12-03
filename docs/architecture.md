# Architecture

[Documentation home](../README.md#documentation) · [Project workflows](workflows.md) · [Operations](operations.md)

```
agent / shell ──► stlive (C launcher, short-lived)
                    │  STL1 records + token, 127.0.0.1:<ctl port>
                    ▼
                  control image (Pharo 14, ~/.stl, long-running): runs every stlive command
                    │  JSON line per request/response, 127.0.0.1:<port>
                    ▼
                  work image (Pharo 13/14, long-lived)
                  StLiveServer
                  ├─ jobs      (one worker Process per evaluation)
                  ├─ sessions  (suspended executions = debug sessions)
                  └─ registry  (object references)
```

Since 0.11.0 stlive is written entirely in Pharo Smalltalk. There are two kinds of image:

- The **control image** runs the CLI: argument parsing, help, `init`, `start`/`stop`, `save`, `drift`, `test run --fresh`, `run` and the requests to work images. There is one per user, in `~/.stl` (`STL_HOME`).
- A **work image** is the image you develop in. It runs the StLive server described below, exactly as in 0.10.0. Templates live in `~/.stlive`, instances in `./.stlive`.

## Launcher and control image
`stlive` is a small C launcher (`bin/stl`; `stl.sh` is a bash fallback with the same behaviour). It reads port and token from `~/.stl/ctl.json`, connects to the control image over loopback TCP and speaks **STL1**, a stream of short records:

- **Request**: the token, the arguments, the working directory, the environment and the umask. The control image runs the command as if it were started in that directory with that environment.
- **Response**: stdout and stderr records, requests for stdin or for a file named on the command line (the launcher opens such files in the caller's process, so `/dev/stdin`, `<(…)` and FIFOs work), lines to append to a `--log` file, and finally the exit code. The launcher prints what it receives and exits with that code.
- **Signals**: SIGINT, SIGTERM and SIGHUP cancel the command in the control image; the launcher then dies from the signal, as the 0.10.0 CLI did, so a shell loop stops on Ctrl-C. `test run --fresh` handles them itself (it stops its temporary image first), so they are forwarded to it.

When no control image answers, the launcher starts one (about 0.2 s; a lock serialises concurrent starts). It keeps running, using about 240 MB RAM. `stlive ctl status` shows its pid, port, uptime and request count; `stlive ctl stop` stops it, and the next command starts a new one. When the control image cannot be reached at all, the launcher exits with 3.

The token in `~/.stl/ctl.json` (written with umask 077) keeps other local users out of the control image. It does not protect work images: their servers accept unauthenticated connections on 127.0.0.1, as before.

| File in `~/.stl` | Contents |
|---|---|
| `control.image`, `control.changes` | The control image |
| `ctl.json` | Port, token and pid of the running control image |
| `control.log` | The control image's log |
| `bin/` | `stlive` and the launcher (`stl`, `stl.sh`) |
| `pharo/` | The Pharo 14 VM downloaded by `install.sh` (absent with `--vm/--image`) |
| `INSTALL.json` | Version and options of the installation; marks the directory as made by `install.sh` |

## Transport
Between the control image and a work image: one JSON object per line over a fresh TCP connection to loopback; one JSON line back. The image parses and serializes the protocol with STON; NeoJSON is separately loaded by `init` for application use. The port and a per-run *epoch* are written by the image to `<state>/<instance>.port.json`. Every response carries the epoch. TCP on loopback was chosen over Unix domain sockets because Pharo's socket support for the latter is thin and loopback needs no setup.

## Keeping a failed execution alive
Each evaluation (`eval`, one test, `debug eval`, `load`) runs in its own `Process` (`StLiveJob`) whose `errorHandler` is a `StLiveErrorHandler`. Pharo calls `Process>>handleError:` *on top of the failing stack* before anything is unwound. The handler registers a `StLiveSession` (wrapping a `DebugSession`), wakes the waiting request, and suspends the process. The stack, receivers and temporaries therefore stay intact and are reached later from any connection. Notifications retain their default behavior; worker warnings are recorded and resumed, while deprecations are collected separately. Timeouts suspend the running worker in the same way; the command response reports `kind: timeout` (the internal session is created as `interrupted`).

## Resume, restart, re-run
- `debug resume` – resumes the suspended process: the handler returns and execution continues with the *existing* frames (optionally answering a value for the failed send).
- `debug restart --frame n` – unwinds to that frame and restarts it; if the method was recompiled since, the frame is rewound onto the new `CompiledMethod` (`DebugSession>>rewindContextToMethod:fromContext:`).
- `debug return` – makes a frame return a value.
- `debug rerun` – executes the stored origin (`cmd` + `args`) again as a fresh job.

Only `rerun` produces `fresh_execution: true`. It starts a new job in the **same image**, not a fresh image: object mutations, globals and external side effects from earlier runs remain. Neither rerun nor frame restart is a transaction or rollback. `resume`, `restart` and `return` report `fix_verified: false`; a successful rerun means the operation completed, not that its result met the requested contract.

`save --verify` and `drift` compare live code with Tonel sources; they do not run behavioral tests. After saving, `test run --fresh --load … --repository tonel://… --group …` can test the local sources in a temporary image based on the installed template. Its prepared dependencies still matter; inspect test counts and skips before claiming verification.

## Stale detection
A frame is `stale` when the method it runs is no longer the one installed in its class. `method compile` reports `stale_frames` across all suspended sessions.

## References
`obj-<epoch>-<n>`, `dbg-<epoch>-<n>`, `job-<epoch>-<n>`. Non-trivial objects are returned as summaries with a reference; strings up to 100 characters, numbers, booleans, nil, characters and symbols are inlined. At most 5000 object references and 60 sessions are kept (oldest evicted/terminated). Unknown or evicted references yield `unknown_ref`/`unknown_session`; references from earlier runs yield `stale_ref`.

## Output hygiene
A per-job `Transcript` tee captures text written by the worker; `Deprecation` warnings are collected and counted instead of cluttering output. Stacks are cut at the job boundary so tooling frames never appear; they are walked at most 100 000 deep.

## Writing back (`save`)
The image records every change made through the CLI (`changes.pending`). The CLI patches Tonel files per method (replace in place, append new, remove), detects the symbol/string Tonel style of the target directory, and marks changes as saved. Methods compiled with a `*Package` protocol become `Class.extension.st`. Traits go to `Name.trait.st` (class side as `Name classSide >> sel`); a method a class obtains from a trait belongs to the trait's file only, so `package.methods` (used by `drift`) lists locally defined methods and the recorder skips trait-propagated ones. Before writing, each method is checked three ways (the recorded `old_source` of its first unsaved change, the image's current source, the file): a file that matches neither is a conflict, and nothing is written (`save_conflict`, `--force` overrides).

## Tests
`test run` takes the TestCase objects of SUnit's `buildSuite` (inherited tests, abstract classes, one case per parameter combination of a `ParametrizedTestCase`), runs each in its own job and groups failures by signature (exception type, message without digits, first application frame). The image keeps at most 60 sessions, so a session that is not the representative of its group ends as soon as the test's record exists; `TestSkipped` is handled inside the job and reported as `skipped`.

## Loading (`load`)
Metacello is run in a job (failures become sessions). Two things Pharo would not do on its own: the `BaselineOf` package is reloaded from the repository first when its class already exists (Metacello skips it), and Monticello's "unsaved changes in the image – merge, load or cancel?" question is answered with *load* (the files win; the superseded recorded changes are marked saved).

## Background errors
Pharo's default error handler for processes without their own (`ErrorHandler defaultErrorHandler`, the NonInteractiveUIManager in a headless image) quits the image. While the server runs, `StLiveBackgroundErrorHandler` takes that place: it records the error (`StLiveServer>>backgroundErrors`, shown by `image info`), prints it with ten frames to the instance log and terminates only the failing process. Jobs are unaffected (their processes have `StLiveErrorHandler`), and a GUI image keeps the Morphic manager (debugger).

## Layout
`smalltalk/src/StLive` work-image server (Commands, Server, Job, Session, ErrorHandler, BackgroundErrorHandler, Describer, TranscriptTee, Failure) · the control image's package `StLiveControl` (one class per command, the JSON parser, the unified diff, `save`, `drift`, `init`, fresh test runs) · the launcher (`stl.c`, `stl.sh`) · `tests/` · `skill/` agent instructions.

Directories: `STL_HOME` holds the control image (default `~/.stl`). `STLIVE_HOME` holds the work-image template (VM, image, sources; default `~/.stlive`, or `STLIVE_DIR` when only that is set), `STLIVE_DIR`/`--state-dir` the instances (default `./.stlive`).

## Developing stlive
Everything runs on macOS and Linux from a checkout; a Pharo 14 template made by `stlive init` is the base of the development control image (`~/.stlive/pharo14`, or `~/.stlive/pharo` when Pharo 14 is the default; `STL_TEMPLATE` chooses another).

- **Development control image** (details of the code in [Inside the control image](control-image.md)): `tools/build-dev.sh` builds `smalltalk/src` (StLiveControl plus the server sources) into `.stl-home/` and compiles `launcher/stl`. Use it as `STL_HOME=$PWD/.stl-home launcher/stl ...`; run the script again after changing the sources.
- **Differential tests:** the suites compare command output, exit codes and state with the Rust reference, and check new behavior directly. `tools/build-reference.sh` builds that Rust CLI from the git history into `ref/stlive-rust` (needs cargo); `tests/diff/run.sh [LABEL] [PHARO]` then runs the 17 suites in `tests/diff/` against both (work images in `.stlive-test/`, templates from `STLIVE_HOME`, default `~/.stlive`). An intended change of output therefore needs a matching change in the suites and an entry in the changelog.
- **End-to-end:** `tests/e2e.sh [STLIVE]` (default `~/.stl/bin/stlive`, needs jq) and `tests/e2e-gui.sh` against an installed stlive.
- **Release archive:** `tools/make-dist.sh [VERSION]` writes `dist/stlive-VERSION-OS.tar.gz` (`macos`, `linux-x86_64`, `linux-aarch64`) (VERSION is the one in `StlHelp`; a different one is refused, so a tag must match it) (needs `cc` and `python3`); `tests/install-test.sh ARCHIVE` installs it into temporary homes (fresh, update, interrupted update, `--bin`, `--uninstall`).
- **Release:** pushing a tag `vX.Y.Z` runs `.github/workflows/release.yml`, which builds the archives (macOS, Linux x86_64, Linux arm64) and creates a draft GitHub release with them; CI (`ci.yml`) runs the differential, end-to-end and install tests on macOS and Linux, on Pharo 13 and 14.
- `scripts/gen-reference.sh` regenerates the [command reference](commands.md) from the help of the stlive on PATH (or `STLIVE_BIN`).

## GUI mode and the UI process
`start --gui` only omits `--headless`; the server is the same. What changes is who may touch live Morphic/Spec objects:

- **Threads.** Morphic draws and lays out in *one* UI process. Changing a presenter from another process can race with drawing, so `--ui` (`eval`, `debug eval`, `method compile`, `ui press`) hands the work to that process with `UIManager default defer:`. Without `--ui`, evaluations run in a worker process as in headless mode – fine for data, risky for widgets.
- **Errors in the UI process.** If the failing process *is* the UI process, merely suspending it (what headless mode does) would freeze the whole GUI. stlive therefore does what Pharo's own debugger does: it starts a new UI process (`UIManager default spawnNewProcess`) first and only then registers the session and suspends the old one. After `debug resume` the old UI process notices it was replaced and terminates instead of returning to the render loop. Errors that happen *outside* stlive requests (a user clicking, a timer) still open the normal Pharo debugger – stlive only takes over what it started.
- **Busy UI.** If the UI process does not pick up a deferred request in time (a modal dialog, a long computation) the request is cancelled and answered with `ui_unavailable`; nothing was run.
- **Transcript.** GUI images use an announcer-based Transcript without a replaceable stream, so the global `Transcript` is replaced by a forwarding proxy that captures text written by stlive jobs and passes everything else to the real Transcript (its window keeps working).
- **Screenshots** render a window (or the world) off its own morph tree with `imageForm`, so they work even when the window is obscured; the PNG is written by the image (default `./.stlive/screenshots/`).
- **Saving.** `image save` snapshots without dialogs; suspended sessions would be saved as dead processes, which is why the result reports them.
