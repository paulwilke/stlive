# Changelog

## 0.12.0 – Linux
stlive in Pharo now runs on Linux as well as on macOS.

- **Upgrading from 0.11.0**: unpack the new archive and run its `./install.sh`; it updates `~/.stl` in place and keeps a `--bin` link.
- **Release archives for Linux.** `stlive-VERSION-linux-x86_64.tar.gz` and `stlive-VERSION-linux-aarch64.tar.gz` install the same way (`./install.sh`). Their launcher is statically linked, so it runs whatever glibc the distribution has.
- **Fix (Linux): a work image that resets the connection is `connection_lost`** (exit 3), as with the Rust CLI, no longer `empty_response` (exit 4) or `bad_response`. The Linux socket plugin takes the reset off the socket without recording it; the control image now reads the TCP state instead.
- **Fix (bash launcher, bash 5): `test run --fresh` in a background job catches SIGINT/SIGTERM.** bash 5 lists a signal ignored on entry as `trap -- '' SIGINT`, which `stl.sh` took for its own handler, so the run was not interrupted.
- **CI and release** build and test on macOS and Linux: differential suites and end-to-end tests on Pharo 13 and 14, and the installation scenarios. The test scripts no longer need BSD `stat`, `nc` or `lsof`, nor a `/bin` without curl.
- Tested on Linux x86_64 (Arch, bash 5.3, Wayland): the 17 differential suites on Pharo 13 and 14, `tests/e2e.sh` on Pharo 13 and 14 (275 checks each), `tests/e2e-gui.sh` (19 checks) and `tests/install-test.sh` (29 checks). Known: `StLiveServerTest>>testAcceptWaitsAgainAtOnceAfterATimeout` (in the work image's own tests) fails now and then on Linux with Pharo 14: it allows 5 ms between the listener's timeout and the next wait, and the scheduler sometimes holds the process up for about 16 ms. The server is not slower for it.

## 0.11.0 – stlive in Pharo
The Rust CLI is replaced by a reimplementation written entirely in Pharo Smalltalk. The day-to-day commands continue to work with existing templates and projects.

**What changes for users**
- **Install from a release archive.** Download `stlive-0.11.0-macos.tar.gz` from the [GitHub release](https://github.com/paulwilke/stlive/releases), unpack it and run `./install.sh`. It downloads Pharo 14 into `~/.stl/pharo` (or uses a local one with `--vm VM --image IMG`), builds the control image (about a minute) and installs `~/.stl/bin/stlive`. `--bin DIR` also links `DIR/stlive` (a foreign `stlive` there is never replaced); `--uninstall` removes only what it installed; `STL_HOME=/path` installs elsewhere. Running it again updates in place, and a failed image build leaves the old installation working. Put `~/.stl/bin` on your PATH.
- **No Rust toolchain needed.** The installer needs bash, perl (`/usr/bin/perl`), curl and unzip. A C compiler is used only when the bundled universal launcher does not run.
- **A control image in `~/.stl`** (`STL_HOME`). `stlive` is a small C launcher (with a bash fallback) that passes each command over loopback TCP, authenticated with a token in `~/.stl/ctl.json` (umask 077), to one long-running Pharo 14 image. That image runs every command and talks to your work images as before. The first command starts it (about 0.2 s); it uses about 240 MB RAM while it runs. `stlive ctl status` shows it, `stlive ctl stop` stops it; its log is `~/.stl/control.log`.
- **Work images are unchanged.** Templates in `~/.stlive`, project `.stlive` directories, `stlive init`, Pharo 13 and 14 work images and the server protocol are those of 0.10.0. Work images still listen on 127.0.0.1 without authentication; the token protects only the control image.
- **macOS only.** Linux is planned but untested. Windows, where 0.10.0 ran the core commands, is not supported by 0.11.0.
- **Upgrading from 0.10.0**: install, then put `~/.stl/bin` before `~/.cargo/bin` on your PATH or run `cargo uninstall stlive`. Existing homes and project directories keep working; no new `init` is needed.

**Compatibility**
- The differential suites compare the two CLIs on Pharo 13 and 14. They cover command results, exit codes, call logs, and state files. The end-to-end suites exercise the installed CLI.
- Changes to CLI behavior:
  - Usage errors print one JSON line with `code: "usage"` on stdout. The Rust CLI printed text on stderr. Both exit 2.
  - Environment variables whose value is not valid UTF-8 are not passed to child processes.
  - A full non-blocking output pipe reports a write error and exits 1.
  - Very large valid `run --timeout` values work without an overflow panic.
  - `--version` prints `stlive 0.11.0`.

**Speed**: as 0.10.0. Light commands (`ping`, `eval`, `status`, `method show`, `changes list`, `test list`) take 0.1–0.2 ms more for the hop through the control image. `run --eval` takes 343 ms against 346 ms (Pharo 14); `start` and `stop` together 721 ms against 755 ms.

**Fixes in the CLI**
- **`test run --fresh` no longer waits 10 s at the end.** 0.10.0 waited for a child process it had not reaped itself.

**Licences**: stlive stays MIT. Two parts are ports of Rust crates: the JSON parser (serde_json, MIT) and the unified diff (similar, Apache-2.0). See THIRD-PARTY-NOTICES.

**Fixes in the server and in save/drift**. Six bugs found while porting stlive to Pharo and fuzzing both implementations against each other. Each has a test that failed before the fix. A work image gets the server fixes at its next `start`.

**Server**
- **Requests over 100 kB are served.** `serve:` read the request line with `SocketStream>>upTo:`, which stops at 100 000 bytes and answers the part read: `eval --file` with a large file ended in `connection_lost`. Requests may now be up to 64 MB; a longer one is answered with `request_too_large`.
- **No extra wait after the acceptor's timeout.** The acceptor paused 10 ms after every 1 s accept timeout, so a request arriving in that pause waited for it (p50 4.9 ms against 0.5 ms now for requests one second apart). The pause is kept only when the listener answers before its timeout, so the loop still cannot spin.
- **Requests are parsed as JSON only.** `STON fromString:` built instances of any class a request named (`Point[1,2]`, `ZnUrl{…}`, `FileReference{…}`). A class tag in a request is now refused with `bad_request`.
- **A restarted image gets a new epoch.** The epoch was set only when the server was created, so an image started from a snapshot (or a copy of it) kept the epoch of the run that saved it, and references from that run did not report `stale_ref`. The epoch is now renewed at every start from a saved image; a snapshot within a running session keeps it.

**save, drift**
- **An extension file that cannot be read fails the save** (`save_failed`, nothing written). A `*.extension.st` that is not valid UTF-8 (for example Latin-1) was taken for absent and replaced by a fresh `Extension { … }` file, losing its other methods.
- **Directory order no longer changes results.** `save` (style of new files in a repository that mixes symbol and string style) and `drift` (order of `classes_missing_in_image`, which definition wins when `Foo.class.st` and `Foo.trait.st` both exist) read directories in the file system's order, which on APFS is hash-like. Entries are now sorted by name.

## 0.10.0 – clearer answers, safer save
The meaning of `ok`, of the exit codes and of a plain `load` is unchanged; everything here adds fields, options or refusals that did not exist. Sources of this round: a review against Pharo 14's own command line, and what agents working in three projects ran into.

**Answers**
- **`test run` names its outcome**: `result.outcome` is `passed` or `failed`, as the exit code counts it (failures; skips with `--skips-fail`). `ok: true` keeps meaning "the run took place".
- **The two timeouts can be told apart by a field.** The client giving up (`error.code: "timeout"`, exit 5) now carries `client_timeout: true` and `may_still_run: true`; the image interrupting code (`error.kind: "timeout"`, a debug session) carries `may_still_run: false`.
- **`eval` marks an exception answered as a value**: `value_is_exception: true` and a `warning` when the code returns an exception object (for example from `on: Error do: [ :e | e ]`). `ok` stays true.
- **`not_running` says where the instance is**: the state directory in which an instance of that name runs (every `.stlive` above the current directory, and the directories `start` has used, kept in `<home>/state-dirs.txt`), and the instances running in the directory that was searched.

**eval**
- `eval --file PATH` and `debug eval --file PATH` read the code from a file; without an argument the code is read from stdin (`-` still works).
- `--print-limit N` / `STLIVE_PRINT_LIMIT=N` set how many characters of the value's printString `print` shows (default 120, as before).

**save, drift, load**
- **`save` detects conflicts and then writes nothing.** Per method it compares the source the image started from (the `old_source` of the first unsaved change), the image's current source and the file. A file that is neither was changed after the image read it: `save` fails with `save_conflict` (exit 1), lists method, file and problem, and leaves every file of every package untouched. `--dry-run` runs the same check. `save --force` writes anyway and reports `conflicts_overwritten`. Differences in whitespace alone are no conflict.
- `save` plans all packages before it writes the first file, so an error in one package no longer leaves the others half written.
- **`save` writes a changed superclass and trait composition** of an existing class. Before, they were dropped silently and `--verify` still reported agreement. A slot definition (`'x => SomeSlot'`) is kept when the variable names did not change.
- **`drift` / `save --verify` compare class definitions** (superclass, trait composition, variable names) and report `definitions_different`. Each package report lists `compared` and `not_compared`. An image started by an older stlive sends no definitions; then `compared` lists only methods and names.
- **`load --protect-unsaved`** refuses the load (`unsaved_changes`, nothing loaded) while the baseline's packages have unsaved changes in the image. Without the option the files win, as before.

**test run --fresh**
- Without targets it runs the test packages of the baseline's **group `Tests`** (its loaded packages that define a `TestCase` subclass, whatever their names). A baseline without the group, or a load without its test packages, keeps the old rule (added packages ending in `-Tests`). `result.targets_from` names the rule, `result.load.tests_group` the group; when the group exists but was not loaded, `no_tests_matched` says to add `--group Tests`.

**Small things**
- The server's epoch mixes in the clock, so an image restarted from the same snapshot does not come up with the epoch it had before (seen once on Linux with Pharo 13: a reference from before the restart was reported as `unknown_ref` instead of `stale_ref`).
- `stlive ... | head` no longer ends in a Rust panic ("failed printing to stdout: Broken pipe"): SIGPIPE ends the process quietly.
- `stlive list` is an alias of `stlive instances`.
- **`stop` without `--force` stops an instance that has nothing to lose**: no suspended debug session, no unsaved recorded change, no object reference (`status` reports all three; `unsaved_changes` is new there). Otherwise it refuses as before (`confirmation_required`, exit 2), now naming what would be lost (`error.would_lose`) and the complete command to run. State stlive cannot see (objects held only by the image's globals, a server running inside it) is not counted; an image somebody evaluated in has object references and still needs `--force`. An instance started by an older stlive always needs `--force`.
- **A hint for the class-definition messages of older Pharo versions**: when a class does not understand `subclass:instanceVariableNames:classVariableNames:package:` or one of its relatives, the error carries a `hint` with the fluid builder (`Object << #Foo slots: { … }; package: '…'; install`) and `stlive class create`.
- The comment on `--no-quit` in `src/init.rs` was wrong: Pharo 13's `st` keeps the image running by default and ignores the flag. The flag stays until a start without it is tested on Pharo 13.

**Not in this release**: step into / step over for debug sessions. A session can only be parked where an error occurred, and a step would run in the request process without a watchdog; both need solving first.

## 0.9.0 – Pharo 13 and Pharo 14 with one binary
- **The Pharo version is detected and remembered.** Template configs (`config.json`, `config-N.json`) and instance configs carry `"pharo": N`. A config without the key (every home made by 0.8.x) is detected when needed from the `PharoNN.x-….sources` file next to the image or the VM, else from `printVersion --release`; it is never assumed. `status`, `image info`, the `start` result (`pharo_major`) and `instances` report it.
- **Launch arguments follow the version.** Pharo 14 replaced the command-line handlers (Clap): `st script.st --no-quit` fails there, and `st` keeps the image running by default. `start` (headless and `--gui`) therefore runs `st serve.st --no-quit` before Pharo 14 and `st serve.st` from 14 on. `run` (`--quit`) and the init scripts (which end with `snapshot:andQuit:`) work on both.
- **`init --pharo 13|14`.** A fresh home gets Pharo 14 (downloaded from get.pharo.org into `pharo/`, the default template). If the home already has a default template of another version, `init --pharo N` installs N beside it (`pharoN/`, `config-N.json`, `system-packages-N.txt`) and keeps the default. `init --vm/--image` detects the version of the given image and refuses a contradicting `--pharo`.
- **`start --pharo N`, `run --pharo N`, `test run --fresh --pharo N`** use that version's template. An instance remembers its version; without the flag it keeps it, a new instance takes the default template. `--pharo` against an instance whose image is another version fails with `pharo_mismatch` (use another instance name).
- **`start --vm-arg X`** (repeatable) puts extra VM options before the image. **`start --gtk`** is an explicit opt-in for `--worker --headless` (Spec-Gtk style work); it is unverified and never selected automatically – plain headless keeps the image alive on 13 and 14.
- **Server fixes for Pharo 14** (all written to work on 13 as well, by capability checks):
  - the background error handler uses `ErrorHandler default`/`default:` (`defaultErrorHandler` is gone); a GUI image is recognised by `MorphicErrorHandler`/`InteractiveErrorHandler` as well as `MorphicUIManager`;
  - frame variables use `Context>>temporaryVariableNames` (`tempNames` is gone);
  - `method compile` compiles once without installing, so undeclared names and syntax errors arrive as `OCCodeError` on both versions (Pharo 14's `compile:classified:` raises `OCCompilationError` for them); the undeclared-variable report (`compile_error` with `variable`, line, column) is unchanged;
  - `load` expands baseline groups itself when the version is a `MetacelloVersionSpec` (`packagesForSpecNamed:` is gone), so `stale_packages`, `not_reloaded_packages` and the group hints work on 14;
  - Pharo 14's Tonel loader installs a method that does not compile instead of failing the load; `load` now fails (as on 13) when a load leaves new faulty methods, naming the first one;
  - `OSEnvironment current` instead of the deprecated `Smalltalk os environment`.
- The init scripts and `tests/e2e.sh` run on both versions; the e2e suite gained checks for the version reporting, `--pharo`, `--vm-arg`, and a template without the `pharo` key, and no longer needs GNU `timeout`/`stat` (macOS).

## 0.8.3 – runnable documentation and live-object guidance
- Reorganize the README around installation, first use and a documentation map; move project workflows, lifecycle, compatibility and recovery details into dedicated guides.
- Add a complete counter repair tutorial and a method-addition example on the same existing object, including actual shortened responses, identity/state checks, regression testing and exported-source verification. The tutorial was executed with Pharo 13 in a disposable instance.
- Clarify attach prerequisites, template dependencies, output exceptions, timeout units and test results where `ok: true` can coexist with failing tests.
- Incorporate observed agent pitfalls: inspect real selectors, do not assume getters for instance variables, check original and edge cases, preserve supplied objects, and change strategy after failed calls. No general improvement in model success rate is claimed.
- Make command-reference generation fail clearly when the release binary is missing. Runtime commands and response schemas are unchanged.

## 0.8.2 – compact skill and honest verification wording
Documentation and skill only; commands, options and response formats are unchanged.
- **The skill is split**: `skill/SKILL.md` is a compact entry point (a small command set, instance vs class side, a repair loop, an evidence-based finish); setup, reload behaviour, objects, traits, GUI work, export, exit codes and troubleshooting moved to `skill/references/workflows.md`, read only when needed. **Install the whole directory**: `cp -R skill/. ~/.claude/skills/stlive/` – copying only `SKILL.md` loses the reference.
- **What a check proves is stated precisely**: `debug rerun` (`fresh_execution: true`) runs again in the *same* image – earlier object mutations and side effects remain, it is no rollback and no verified repair; `save --verify` / `drift` check that image and files agree, they run no tests; behaviour of the saved sources is checked with `test run --fresh --load … --repository …` (inspect targets, counts and skips). README, `docs/architecture.md` and the skill say so.
- Agents are told to keep other tasks' live sessions and shared images alone and not to weaken acceptance tests to get a green result.
- README: the outdated claim that there are no SUnit tests for the Smalltalk side is gone (`StLive-Tests`, group `Tests`); `docs/architecture.md` names STON as the protocol format; `docs/cli-vs-mcp.md` qualifies the context-cost and adapter-size claims.

## 0.8.1 – Windows fixes from the first Windows run
First successful runs of `init`, `start`, `load` and `test run` on Windows 11 (Pharo 13, VM 10.3.9), done by the Orbit project. Both fixes are Windows-only; Unix behaviour is unchanged.
- **Fix (Windows): `stlive start` hands the VM plain paths.** `std::fs::canonicalize` answers the extended-length form (`\\?\C:\...`) on Windows, which the Pharo VM does not open ("Image file not found"), so `start` ended with "the image ended before it published its port". `start`, `run` and `init --vm` now use `platform::absolute`, which strips the `\\?\` and `\\?\UNC\` prefixes.
- **Fix (Windows): the detached image no longer inherits stlive's own stdio handles.** A child created with redirected stdio inherited stlive's stdin/stdout/stderr when they were pipes, so a script reading the answer of `stlive start` through a pipe hung until the image ended. The standard handles are now made non-inheritable before the spawn.
- README: the Windows caveat now says what was verified (Windows 11 by the Orbit project: `init`, `start`, `load`, `eval`, tests) and what was not: GUI mode, the `ui` commands and `open-ui`, and the end-to-end suite on Windows.

## 0.8.0 – feedback from the Orbit rebuild
**Fresh runs and test sets**
- **`stlive test run` takes several targets and glob patterns**: `stlive test run 'Orbit-*-Tests' Other-Tests 'Foo>>testBar'` runs them as one run (each test once); `*`/`?` match packages and test class names; no match → `no_tests_matched`. The result lists `targets` and `expanded`.
- **`stlive test run --fresh --load <Baseline> --repository tonel://… [--group G] [targets]`**: a temporary instance from the template, the baseline loaded, the tests run, the instance stopped and deleted – the user's own instance is never touched. Without targets it runs the `*-Tests` packages the load added. A failed load (error, warnings or undeclared names) exits **6** (`load_failed`); `--keep` leaves the instance running to debug red tests (`result.instance`). Ctrl-C / SIGTERM stop and delete the temporary instance (exit **130** / **143**); `stlive instances` shows `temporary` / `orphaned`, `stlive instances --prune-temporary` removes orphans.
- **`load` reports undeclared names**: `undeclared` lists names that methods of the loaded packages reference but nothing defines, with the referencing methods (Pharo 13 registers them silently; they fail only at run time). Plain `load` still exits 0.

**Saved images**
- **Fix: a saved image did not come up again** (seen on macOS: 100 % CPU, no port file, even `Pharo saved.image eval "1+1"` hung). The acceptor process was saved with the image and, after the next start, looped on the dead listener at priority 50, starving the startup. The server now hooks into `SessionManager`: the acceptor ends before every snapshot (`image save`, `image export --keep-server`, a plain `Smalltalk snapshot:`), the earlier session's listener and processes are dropped after a restart, and the accept loop never spins. An image saved by stlive ≤ 0.7.x may already contain a spinning acceptor that no start can repair: delete that instance's image (`.stlive/<instance>.image`), `start` rebuilds it from the template.
- The instance log says what happened: `stlive: server starting`, `stlive: port file written …`, `stlive: server did not start: …`; when `start` times out it appends `port file not written within 60 s` and shows the last log lines.

**Reloading, saving and drift** (planned as 0.7.1, released here)
- **`save` writes a changed class comment** of an existing class back to its Tonel file (replaced, added or removed); comment changes made through `eval` (`Foo comment: '…'`) are recorded.
- **`method compile` compiles with CR line endings**, like the Tonel loader: a multi-line string literal now holds the same characters whether the method was compiled through stlive or loaded from files. Recorded source, diffs, `method show` and error positions stay LF.
- **Fix: a method whose body starts on its header line** (`Foo >> baseline: spec [ <baseline>`) was read with a wrong selector (`baseline:[`): `drift` reported drift without any change and `save` appended a duplicate instead of replacing it.
- **`load` reports what it does not touch**: `stale_packages` (loaded packages the baseline no longer lists), `not_reloaded_packages` (loaded packages outside the requested groups, with a `--group` hint). `load --prune` unloads the stale ones; packages with unsaved changes or listed by another loaded baseline stay (`prune_skipped`). `drift --all` reports packages a baseline in `--dir` lists that are loaded but have no folder (`packages_missing_in_files`).
- `drift` and `save` read methods written on one line (`Foo >> one [ ^ 1 ]`); before, drift reported them as missing in files and `save` could not replace them.
- A package a baseline dropped stays in `stale_packages` across `image save` and a restart until `load --prune` removes it.

**Internals and tests**
- Each stlive binary writes its embedded Smalltalk sources to its own `~/.stlive/src-<hash>` (reported by `start` as `sources`), so two stlive versions sharing one home no longer overwrite each other's sources. To load StLive's own `Tests` group into an instance, use that `sources` directory.
- **SUnit tests for the server** (`StLive-Tests`, 150 tests, group `Tests` of `BaselineOfStLive`, not loaded by `init`, removed by `image export`), run by the e2e suite through `stlive test run StLive-Tests`.
- New dependency: `signal-hook` (MIT/Apache-2.0).
- Skill: `Semaphore>>waitTimeoutSeconds:` answers `true` on timeout; string literals loaded from Tonel hold CR; `test run --fresh`, patterns, `undeclared`.
- 203 headless e2e checks and 36 Rust unit tests, run on Linux x86-64. The 19 GUI checks were not re-run for this release (no display in the build environment).

## 0.7.0 – gaps found while rebuilding a multi-module system with stlive
- **`STLIVE_DIR` is the home when `STLIVE_HOME` is unset.** An environment that only sets the state directory no longer clones from, or `init`s into, `~/.stlive` by accident; it gets `not_initialized` until `stlive init` runs there.
- **Traits** in `save` and `drift`: trait definitions (`Name.trait.st`), trait methods on both sides (`TFoo classSide >> sel`), classes using traits (`#traits`/`#classTraits` are written and kept when a definition is patched). A method a class gets from a trait is no longer reported as drift (`package.methods` lists local methods only). `class create --trait`, `class create --traits 'TFoo + TBar'`; `class show` reports `kind` and `traits`.
- **`test run` runs what SUnit runs**: the test cases of `buildSuite` – inherited test methods of an abstract superclass, an abstract class runs its concrete subclasses, and a `ParametrizedTestCase` runs once per parameter combination (previously only the first set): cases are reported as `Class>>selector (#param->value)`, `Class>>selector` runs every combination of that selector and `Class>>selector (#param->value)` one of them (also via `debug rerun`); `test list` counts the same way.
- **Skipped tests** (`self skip`) are reported as `skipped` / `skipped_tests`, neither passed nor failed; `test run --skips-fail` exits 1 when tests were skipped (for projects whose policy treats skips as failures).
- **Fix: `test run` failed with `unknown_session` when more than 60 tests failed.** The image keeps 60 sessions; the oldest were evicted while the run was still going and the final grouping tried to end them. Non-representative sessions now end as soon as their failure group is known, evicted ones are reported as `sessions_ended`. The socket budget of `test run` is at least 10 minutes (large suites).
- **`load` re-loads properly**: (1) a package modified in the image (methods compiled through stlive) is overwritten by the files – Monticello's merge-or-load question used to be answered with "cancel" silently; the result lists `modified_packages_overwritten` and marks the superseded recorded changes as saved (`changes_superseded`) so `save` cannot write old code back; (2) the `BaselineOf` package itself is reloaded from the repository when its class already exists (Metacello never does), so new packages, groups and dependencies in a changed baseline take effect (`baseline_package: reloaded`).
- **A headless image survives unhandled errors in forked processes.** Pharo's default handler for processes without their own (the NonInteractiveUIManager) quits the image. While the server runs, `StLiveBackgroundErrorHandler` logs the error with ten frames to the instance log, keeps the last 50 under `image info` → `background_errors` (`status` → count) and terminates only the failing process. GUI images keep their debugger. `image export` restores Pharo's handler.
- Rust unit tests (`cargo test`) for the home directory rule, the `init --image` self-copy fix, trait handling in `save`/`drift` and the exit code of skipped tests; e2e checks for every item above.

## 0.6.1
- **NeoJSON in the template image**: `stlive init` loads NeoJSON (core, pinned to v18, MIT licensed, from upstream – not bundled) so applications and `stlive run` have `NeoJSONWriter`/`NeoJSONReader` (it writes an `OrderedCollection`, and shared literals such as `#()` do not break it). `init` warns instead of failing when the download is not possible. Re-run `stlive init` to get it into an existing template.
- **Fetched once, then cached**: NeoJSON is loaded into a cached base image (`~/.stlive/pharo/neojson.image`) the first time; later `stlive init` runs (for example after an stlive update) reuse it and need no network. `run`, `start` and every instance only copy the template image – nothing is downloaded per call. `init --force` refreshes the cache.
- **Every command is logged** with `--log`: `run`, `save`, `drift`, `start`, `stop`, `init`, `attach`, `image export` … (not only the ones that talk to the image), including unreachable-instance failures.
- Skill: `save … --verify` is now the fixed last step; `stlive run` exit codes and a start-script example (`StLiveRun arguments`, `exit:`, `--prepare`); STON "shared reference" tip; wrong test expectation → fix the test, open a session only for unexpected behaviour.
- README: third-party notices (Pharo, NeoJSON).


## 0.6.0 – from pilot runs
- **Fix: changes made by `eval` were silently not recorded** after a test run that left a failing test suspended. Recording was suppressed globally while a job ran inside the suppressed block; the suppression is now per process.
- `stlive drift --package X|--all --dir src`: compares the image with the Tonel files (methods and classes missing on either side, methods whose source differs; exit code 1 on drift). `stlive save … --verify` runs it after writing. `save` now **warns** (and exits 1) about recorded changes it could not write (for example a class without a package) instead of staying silent.
- `stlive run --load <tonel dir> --eval '<expr>' -- <args>`: one-shot headless run of a program from Tonel sources in a **fresh image**. stdout carries only the result (Strings raw, UTF-8 intact; Pharo's own console noise never reaches it), errors and stack go to stderr, exit code is passed through (`StLiveRun exit: n`), arguments arrive via `StLiveRun arguments`, `StLiveRun stdout:`/`stderr:` for explicit output; `--file`, `--prepare`, `--package`, `--timeout`, `--keep`.
- Failed sends now carry `did_you_mean`: existing selectors of the receiver that look like the one that was not understood (typos, wrong keyword names, wrong arity).
- Truncated `print` values carry a `hint` how to get the full text (`eval --full`, `obj text <ref>`).
- The call log of `test run` now has `sessions` (the debug sessions of the red tests) and `groups` (cause, count, frame).
- `init` fails loudly when loading the StLive package into the image reports problems (it used to report success).


## 0.5.0
- **The server upgrades itself.** `stlive start` compares a hash of the embedded Smalltalk sources with the one recorded in the image and, if they differ (an image built by an older stlive – the template *and* the per-project copies), loads the current server into the image before starting it. Previously a new binary silently kept using an old server (for instance the old Transcript failure in GUI mode) until `stlive init --force`.
- `stlive image export <file.image> --force`: save a copy of the image **for delivery without the stlive server** (sessions ended, listener stopped, Transcript restored, `StLive` packages removed) – the delivered image has no open evaluation port; the `.changes` and `.sources` files are written next to it. This instance ends.
- `stlive --version` now matches the release.


## 0.4.0 – live development with a window
- `stlive start --gui`: Pharo starts **with** its window (Morphic/Spec now, Bloc/Toplo later) and stays connected; port file, pid, log, instance state and image copy work exactly as in headless mode.
- `eval --ui`, `debug eval --ui`, `method compile --ui`: run in Morphic's UI process, so Spec/Morphic changes are laid out and drawn safely.
- Errors in the UI process become stlive debug sessions, never a Pharo debugger window. Like Pharo's own debugger, stlive first starts a fresh UI process (so the GUI keeps running) and then suspends the failed one; after `resume` the old UI process ends itself.
- `ui windows`, `ui screenshot [--window n|title] [--out file]` (PNG), `ui press <button label|presenter variable>`: the loop "change → look → check" without external tools. `ui press` runs the click in the UI process under stlive's error handling.
- Transcript capture no longer breaks the server start: it adapts to the Transcript type (GUI images use a forwarding proxy) and can never prevent the server from starting.
- Warnings raised by stlive evaluations no longer open dialogs; they are reported under `output.warnings`.
- `image save` reports suspended sessions (they cannot survive a restart); `stop` needs no dialog in GUI mode.
- `stlive open-ui <url>`: chromeless app window (Chrome `--app` on macOS/Linux, Edge on Windows) for web UIs.
- Windows: process handling, links, home directory, `Pharo.exe` and the download were separated into `platform.rs` and compile for the Windows target; **not yet run on a Windows machine**.
- A deleted instance image is rebuilt from the template on the next `start`.


## 0.3.1
- `stlive start` writes `.stlive/.gitignore` (`*`) so the state directory – including Pharo's `pharo-local/ombu-sessions` – is never committed by accident.

## 0.3.0
- `stlive attach --port N`: load the server into an image that is already running (started by an older tool or any JSON-line server), no restart needed.
- `stlive init --vm <Pharo> --image <Pharo.image>`: use a local Pharo instead of downloading.
- Changes made by `eval` or the IDE (e.g. `compile:`, adding instance variables) are now recorded like CLI changes (`origin: "eval"`) and written by `save`; `save` also updates the variable lists of an existing class definition. Bulk loads and test runs are not recorded.
- `changes list --since N` and `changes watch` (JSON lines stream of new changes).
- Call log lines carry a 60-character `summary` of the call.
- `eval --no-source` drops statement text from error frames; frame statements are capped at 160 characters.
- Error messages for `method remove` and `stop` name `--force`.
- `stop` no longer gives up when the dying image does not answer.

## 0.2.0
- Call log: `--log` / `STLIVE_LOG`, `--tag` / `STLIVE_TAG` (metadata only).
- `method compile` errors carry the undeclared variable, line and column (previously an empty message).
- `load` reports `warnings`, `classes_per_package` and `empty_packages` (a package that loaded without classes).
- `eval --full`, `debug eval --full` (complete text), `eval --no-session` (no suspended debug state after a failure).
- `debug` commands accept the frame positionally or as `--frame` everywhere.
- `class create --class-ivars --class-vars --comment`; `save` writes `#classVars`, `#classInstVars` and the class comment.
- New `obj referrers` and `obj graph` (identity, shared nodes, cycles).
- `image info` shows `changes_by_package`.
- Fix: `changes.mark_saved` was never dispatched (underscore in command name), so saved changes stayed pending.

## 0.1.0
First public version.
- Persistent headless Pharo 13 image with a loopback JSON-line server; `stlive init/start/stop/status/instances/image clone`.
- `eval` with per-job Transcript/deprecation capture, timeouts that become sessions.
- Debug sessions that keep failed executions alive: frames, variables (argument/temporary/block kinds), receiver, evaluation inside a frame, `resume`/`restart`/`return`/`rerun`, stale-frame detection, recursion detection.
- Object inspection by reference with paging; code browsing; method compile/remove; recorded changes with unified diff.
- Tests with grouped failures; Metacello baseline loading.
- `save`: minimal-diff write-back to Tonel (classes, methods, class side, extensions, removals).
