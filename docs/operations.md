# Operations and troubleshooting

[Documentation home](../README.md#documentation) · [Project workflows](workflows.md) · [Command reference](commands.md)

## Installation

stlive 0.11.0 is installed from a release archive; it needs no Rust toolchain. On macOS you need bash, perl (`/usr/bin/perl`), and `curl` and `unzip` for the Pharo download. Download `stlive-0.11.0-macos.tar.gz` from the [releases page](https://github.com/paulwilke/stlive/releases), unpack it and run `./install.sh` in the unpacked directory.

`install.sh` downloads Pharo 14 from get.pharo.org into `~/.stl/pharo`, builds the control image (about a minute) and installs `~/.stl/bin/stlive`. A C compiler is used only when the bundled launcher does not run on your machine. Then put `~/.stl/bin` on your PATH and run `stlive init` once if you have no template yet.

| Option | Effect |
|---|---|
| `--vm VM --image IMG` | Build the control image from a local Pharo 14 instead of downloading one |
| `--bin DIR` | Also link `DIR/stlive`; an existing `stlive` there that is not ours is never replaced |
| `--uninstall` | Stop the control image and remove only what `install.sh` installed; `~/.stlive` and project `.stlive` directories are untouched |
| `STL_HOME=/path ./install.sh` | Install elsewhere; set `STL_HOME` to the same path when you run `stlive` |

Running `install.sh` of a newer archive updates the installation in place. An interrupted update leaves the old installation working.

**Upgrading from 0.10.0.** Install as above. If the Rust `stlive` is still installed, put `~/.stl/bin` before `~/.cargo/bin` on your PATH, or remove it with `cargo uninstall stlive`. Templates in `~/.stlive`, project `.stlive` directories and instances made by 0.10.0 keep working; there is no need to run `init` again.

## Storage and lifecycle

| Location | Contents | Configuration |
|---|---|---|
| Control image, default `~/.stl` | The control image that runs every command, its token (`ctl.json`), log and `bin/stlive` | `STL_HOME` |
| Home, default `~/.stlive` | VM, template image, embedded source trees, setup logs | `STLIVE_HOME` |
| Project state, default `./.stlive` | Instance images, PID/port files, logs and screenshots | `--state-dir` / `STLIVE_DIR` |
| Your source directory, often `src` | Tonel files you review and commit | `save --dir`, `load --repository` |

If only `STLIVE_DIR` is set, it also becomes the home. Set **both** when sharing an existing template with an isolated state directory. If neither is set, the defaults apply. State directories receive a `.gitignore` so their generated files are not committed.

| Command | What it preserves or changes |
|---|---|
| `save --package P --dir src` | Writes recorded source changes to Tonel; does not snapshot runtime objects |
| `image save` | Snapshots the development image; does not write your source repository |
| `stop --force` | Ends the instance; changes since its last snapshot are lost unless separately exported as source |
| `image export PATH --force` | Saves an application image, removes the server by default and ends the current instance |

Suspended debugger sessions are not a supported way to preserve an execution across image restarts. Object/session IDs carry a run epoch and are rejected after restart. At most 5,000 object references and 60 sessions are kept; older entries may be evicted or terminated.

Use `--instance NAME` on every command for a nondefault instance. `stlive instances` lists known instances. `stlive image clone --help` describes cloning options. Coordinate before reloading, stopping or clearing sessions in an image used by someone else.

## Attach to an existing image

`attach` requires an image already exposing a compatible JSON-line `eval` endpoint, such as an older ST-Live server. It cannot discover or control an arbitrary uninstrumented Pharo process by PID, and a NeoConsole Telnet or HTTP port is not interchangeable with this protocol.

```sh
stlive init --vm /absolute/path/to/Pharo --image /absolute/path/to/Pharo.image
stlive attach --port 12345
```

Replace `12345` with the existing compatible endpoint's port. Setup uses a local image copy; attach loads the current server into the running image. The old endpoint remains running. Use this only on a development image you intend to modify.

## Output and exit codes

Most request commands print JSON containing `ok`, plus `result` or `error`. Use `--pretty` for formatted JSON or `--text` for readable output. Notable exceptions:

- `run`: program result on stdout, errors on stderr.
- `changes watch`: a stream of JSON lines rather than one final response.
- `--help` / `--version`: ordinary text.
- Usage errors (an unknown option, a missing argument): one JSON line with `error.code: "usage"` on stdout, exit 2. Before 0.11.0 they were text on stderr.

`test run` can return `ok: true` while reporting failed tests: `ok` says that the run took place, and the CLI exits 1. Read `result.outcome` (`passed` or `failed`, as the exit code counts it), then `ran`, `passed`, `failed` and `skipped`.

`eval` returns `ok: true` when the code answers an exception object instead of signalling it, for example from `on: Error do: [ :e | e ]`. Such a result carries `value_is_exception: true` and a `warning`.

There are two kinds of timeout, and they mean different things:

| What you see | What happened | Still running? |
|---|---|---|
| `error.kind: "timeout"` with `error.session`, exit `1` | The image interrupted code that ran longer than `--timeout` and kept it as a debug session. | No (`may_still_run: false`) |
| `error.code: "timeout"` with `client_timeout: true`, exit `5` | The client stopped waiting; the image did not answer. | Possibly (`may_still_run: true`); check with `stlive ping` |

Read errors even if an invocation completed quickly. A Pharo exception usually becomes an inspectable session; an unavailable image, invalid argument or broken connection does not necessarily create one. `eval --no-session` avoids retaining failed exploratory jobs. `--timeout` for live evaluations is in **milliseconds**; `run --timeout` is in **seconds**.

| Exit | Meaning |
|---|---|
| `0` | Command succeeded; still inspect behavioral results and test counts |
| `1` | Operation error, Pharo exception, failing tests or drift |
| `2` | Usage/setup error |
| `3` | Image unavailable or connection failure |
| `4` | Protocol error |
| `5` | Client response timeout |
| `6` | Fresh-test load failed |
| `130` / `143` | Fresh test interrupted by SIGINT / SIGTERM |

`run` has its own contract: `1` for an unhandled expression exception, `124` for timeout, or the application's exit code from `StLiveRun exit:`. See its command help.

`--log FILE` records metadata, duration, output size and a short summary; `--tag NAME` labels related calls. This is not a full command/output transcript.

## Troubleshooting

| Symptom | Next step |
|---|---|
| `stlive` hangs, or fails before doing anything (exit 3 with no JSON) | `stlive ctl status` shows whether the control image runs. Read `~/.stl/control.log`. `stlive ctl stop` stops it; the next command starts a fresh one. Work images are not affected. |
| `not_initialized` | Check both home/state settings, then initialize the intended home. |
| No running image / unreachable | Check `status`, `instances` and the instance log before starting or stopping anything. |
| Compile succeeded, behavior unchanged | Inspect `stale_frames`; resume can still execute old methods. Reproduce again, accounting for earlier mutations. |
| Test is green but saved files fail | Save every affected package, inspect drift and the local source diff, then run fresh tests. |
| Package-cache write error after copying a template | A snapshot may retain an absolute Monticello cache path. Correct `MCCacheRepository cacheDirectory:` in your own template and snapshot it; do not change another project's image or cache. |
| `stale_ref` | Obtain a new object/session reference after the image restart. |
| `unknown_ref` / `unknown_session` | Reference may have been released or evicted; inspect current state. |
| Fresh tests ran nothing useful | Inspect `targets` and `targets_from`. Without targets, fresh mode runs the test packages of the baseline's group `Tests` if they are loaded (add `--group Tests`), else the added packages ending in `-Tests`. |
| `not_running`, but the image is up | The message names the state directory that holds a running instance of that name, and the instances running in the directory that was searched. Fix `STLIVE_DIR` / `--state-dir` or `-i`. |
| `save_conflict` | A method changed in the image and in its file. Nothing was written. Compare both, then `load` (the files win) or `save --force` (the image wins). |
| Background work stopped | Inspect `image info` → `background_errors` and the log. |
| `ui_unavailable` | UI process was busy or modal; resolve it before retrying. |
| Old saved image hangs at startup | Images saved by ≤0.7.x may contain a stale acceptor. Preserve a backup; rebuild that disposable instance from the template and reload saved sources. |

Do not delete the only copy of unsaved work when recovering an image. `start` reports startup log excerpts when the port file does not appear. Orphaned temporary fresh-test instances appear in `instances`; `instances --prune-temporary` removes them.

## Platform support

One binary supports **Pharo 13 and Pharo 14**. `stlive init` installs 14 by default; `stlive init --pharo 13` selects 13, and a second version is installed beside the default one (`~/.stlive/pharo13/`, `config-13.json`). `start --pharo N` and `run --pharo N` pick a version; an instance remembers the version of its image (`"pharo"` in its config, shown by `status`, `image info` and `instances`) and refuses `--pharo` of another one (`pharo_mismatch`). A template made before 0.9 has no version recorded; it is detected from the `PharoNN.x-….sources` file next to its image (or `printVersion`), never assumed. What differs: Pharo before 14 needs `st file --no-quit` to stay alive, Pharo 14 keeps running by default and rejects the flag; stlive picks the right form from the detected version. `start --gtk` (`--worker --headless`) is an unverified opt-in for Spec-Gtk style work; `--vm-arg` passes extra VM options.

| Platform | Status in 0.11.0 | Notes |
|---|---|---|
| macOS | Supported (developed and tested on arm64; the bundled launcher is a universal binary) | Main development platform; headless and Spec2/Morphic GUI workflows |
| Linux | Planned, untested | 0.10.0 recorded headless E2E runs on Linux x86-64; the 0.11.0 installer and launcher have not been tried there |
| Windows | Not supported | 0.10.0 ran core commands on Windows 11; 0.11.0 does not. Use 0.10.0 there |

Work images can be Pharo 13 or 14 on every supported platform; the control image is always Pharo 14. Automatic download depends on an upstream Pharo VM for your OS/architecture.

## Validation and known limitations

The 0.11.0 CLI was checked against the Rust CLI 0.10.0 with 17 differential suites (about 1,950 checks) on Pharo 13 and 14: stdout, stderr, exit codes, `--pretty`, `--text`, `--log` lines and files written agree byte for byte, apart from the differences listed in the [changelog](../CHANGELOG.md). Earlier changelogs record 203 headless E2E checks and 150 server SUnit tests (0.8.0) and 19 GUI checks (0.7.0). These are recorded results, not a promise that every combination is tested on every commit. See [CHANGELOG.md](../CHANGELOG.md) for scope.

- No single-stepping yet; resume, restart, return and rerun are available.
- Direct VM stdout/stderr writes are not captured in live evaluation results; Transcript is captured.
- Removing or renaming a class, moving it to another package and changing a method's protocol are not recorded, so `save` does not write them; change the files yourself and check with `drift`.
- `eval`-compiled source can retain LF line endings; Tonel loads and `method compile` use Pharo's CR convention. Build LF explicitly for protocols that require it.
- Deep stacks are walked up to 100,000 frames; recursion summaries do not necessarily locate the initial call.
- Headless background exceptions are logged and end the failing process. GUI background errors can still open Pharo's debugger.
- Work images have no authentication and no Unix-domain-socket transport. Any local user reaching the loopback port can execute code with the Pharo process's permissions; do not use stlive on a multi-user machine shared with untrusted users. The token in `~/.stl/ctl.json` protects only the control image.
- The control image uses about 240 MB RAM while it runs; `stlive ctl stop` ends it.

The [agent skill](../skill/SKILL.md) provides a working method, not a model capability guarantee. A successful agent run on a small task does not establish broad Smalltalk competence, and an unsuccessful model run alone does not establish a broken CLI.

## Third-party software

ST Live is MIT licensed. Two parts of the control image are ports of Rust crates: the JSON parser (serde_json, MIT) and the unified diff (similar, Apache-2.0); see [THIRD-PARTY-NOTICES](../THIRD-PARTY-NOTICES). `install.sh` downloads Pharo 14 for the control image. Setup fetches, rather than bundles, **Pharo** ([pharo.org](https://pharo.org), MIT) and **NeoJSON** ([svenvc/NeoJSON](https://github.com/svenvc/NeoJSON), MIT). Retain their license notices when distributing an exported image containing them. `init` loads NeoJSON for applications; ST Live's JSON-line protocol itself uses STON.
