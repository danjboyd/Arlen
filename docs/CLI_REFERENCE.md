# CLI Reference

This document describes currently implemented command-line interfaces.

Windows `boomhauer --watch` contains app and build-error children in native
kill-on-close jobs. Terminating the watch process tree also releases the
server's port; direct CLANG64 `bin/boomhauer` invocations use the same cleanup.
Header-only changes to the native watch helper invalidate packaged prebuilt tools.
Watch scans retain size and sub-second modification/change-time checks while
avoiding redundant metadata reads on large Windows checkouts.

On Windows, the CLI's application build path sets `_FILE_OFFSET_BITS=64`,
matching the framework and test build. Keep this flag in custom CLANG64 builds
and rebuild after upgrading; file-response size and Range metadata must remain
64-bit. Unicode file paths are handled through native wide-character APIs.

On Windows, `propane` production startup exits with status 2 and directs you to
`boomhauer` for development. `propane --help` remains available. Windows
multiworker hosting and rolling reloads are unsupported.

The `queue-jobs` plugin preset stores its file queue at
`<app-root>/var/jobs/state.plist` unless `ARLEN_JOB_STORAGE_PATH` overrides it.
Storage initialization failure aborts registration. Independent workers
coordinate through a sibling `.lock` file; crashed leases still require the
PostgreSQL adapter for recovery.

The default diagnostic mail adapter retains the last 100 deliveries. The default
process-local cache holds at most 1024 entries with LRU eviction and sweeps
expired keys on writes. Configure durable mail delivery and a shared cache for
production apps that need those guarantees.

Apps run by `arlen boomhauer` or `arlen propane` decode query and form values
with the same strict UTF-8 percent-decoder on Apple and GNUstep. `+` stays
literal in a URL query and means a space only in a URL-encoded form body.
Malformed escapes, invalid UTF-8, and decoded NUL in a request target or
URL-encoded form body receive HTTP `400`. Module adoption is tracked separately.

## Installer (`tools/install.sh`)

Linux automatic setup verifies the GNUstep bootstrap executable against a
pinned SHA256 before execution. A checksum downloaded alongside substituted
content cannot authorize that content.

```bash
bash -o pipefail -c 'curl -fsSL https://github.com/danjboyd/Arlen/releases/latest/download/install.sh | bash -s -- --yes' && export PATH="$HOME/.local/bin:$PATH"
```

The installer downloads a release archive, checks it against the release's
`SHA256SUMS`, and unpacks it to `<prefix>/<version>`. It then points
`<prefix>/current` at that version and writes an `arlen` launcher to the bin
dir.

How it gets the framework tools depends on the platform:

- Apple Silicon: uses the prebuilt `arlen-X.Y.Z-macos-arm64.tar.gz`.
- Linux: builds `arlen-X.Y.Z.tar.gz` with `make all`, against the
  GNUstep that `tools/source_gnustep_env.sh` resolves.
- Intel Macs: not supported. The installer exits with an error because the
  Apple build targets arm64 only.

The first Linux app command may rebuild framework artifacts after installation
moves them from staging to their final path.

The launcher exports `ARLEN_FRAMEWORK_ROOT` (unless already set) so apps
outside the install find the framework. On Linux it also sources
`tools/source_gnustep_env.sh` before running `bin/arlen`. Set `ARLEN_HOME` to run a different installed version.

Options:

- `--version X.Y.Z`: release to install (default: latest)
- `--prefix DIR`: install root (default `~/.local/share/arlen`)
- `--bin-dir DIR`: launcher directory (default `~/.local/bin`)
- `--archive FILE`: install a local release archive instead of downloading
- `--no-build`: unpack only; skip prerequisites and framework build
- `--no-setup`: never install prerequisites; use an existing toolchain (also for offline use)
- `--no-modify-path`: do not edit shell startup files
- `--yes`: consent to prerequisite installation without an interactive prompt

On Debian 13 (amd64/arm64), Ubuntu 24.04 (amd64/arm64, aarch64), and
Ubuntu 26.04 (amd64), setup installs native
build prerequisites with apt (sudo may prompt), then builds Arlen's locked,
patched normal GNUstep runtime using the checksum-pinned custom builder.
Each target has a lock under `tools/runtime/`, sharing the same component
pins, compiler flags and three race-patch digests. Ubuntu 26.04 adds one pinned
clang 21 epoll-mask compatibility patch. Ubuntu 24.04 adds a scoped
`gnustep-config` compatibility patch for GNU Make 4.3; global make flags and
explicit client compiler flags are preserved. Builds use the host's ICU and
clang and at most four jobs. Existing matching runtimes are verified and reused. The normal
locks set `CFLAGS=-O2` and empty `OBJCFLAGS` for tools-make and Base, supplying
normal C/ObjC optimization through GNUstep's `OPTFLAG` while preserving debug
filtering. Prefix includes remain in `CPPFLAGS`. Older include-only prefixes
fail the new configure-input provenance check and are preserved; setup builds
a new versioned prefix. No installed `config.make`, global `MAKEFLAGS`, or
Arlen app compiler policy is rewritten.
The runtime lives at its final immutable `<prefix>/runtimes/<target>-<lock-id>`;
`ARLEN_RUNTIME_ROOT` overrides its parent directory. Paths must have no
whitespace. GNUstep embeds the prefix, so moving it requires a new build.

`--no-setup` never fetches or builds prerequisites or a runtime. Supply a
matching `ARLEN_RUNTIME_PREFIX` (or `GNUSTEP_SH` pointing into one) and existing
build dependencies. `--no-build` only extracts and leaves native tools
unconfigured until runtime setup/selection. Downloading an Arlen release
still requires network unless `--archive` is supplied. Failed runtime builds
retain diagnostic logs and never replace the previous release or runtime.
An incomplete existing runtime prefix is preserved and rejected; inspect it
before explicitly removing the failed prefix and retrying.

For source checkout setup, `python3 tools/setup_runtime.py build` downloads the
pinned builder and component sources, builds in a final Arlen-owned prefix,
and saves `.arlen-runtime`. `--runtime-root DIR`, `--jobs N` and
`--select-for FRAMEWORK` control those locations. `select --prefix PREFIX`
verifies an existing prefix and saves selection without fetching or building;
`check --full --prefix PREFIX` verifies pins, patches and ELF hashes.
`selected` only prints configuration. apt dependencies are listed in
[Toolchain Matrix](TOOLCHAIN_MATRIX.md).

`ARLEN_RUNTIME_PREFIX` overrides `.arlen-runtime`; selected runtime headers,
`gnustep-config` and loader directories are used by `arlen`, generated app
builds, `boomhauer`, `propane`, and `jobs-worker`. Runtime libraries precede ambient loader
paths. Services call the same helper and need access to that final prefix.
For another deployment host, provision its own matching runtime and set
`ARLEN_RUNTIME_PREFIX` in `/etc/arlen/<site>.env`; deployment archives carry no
runtime ELF payload. For an explicit private GNUstep configuration, set
`ARLEN_GNUSTEP_CONFIG_FILE` to its absolute path and retain the selected
prefix's domain paths. Foundation defaults isolation requires that config's
absolute defaults/user-config settings; setting `HOME` alone is insufficient.

The installer adds its bin directory idempotently to bash's `.bashrc` and
active login profile, or zsh's `.zprofile` and `.zshrc` (respecting `ZDOTDIR`).
Other shells receive a `.profile` entry; configure non-POSIX shells manually.
A child installer cannot modify the current shell: run its printed PATH export
or open a new terminal before using bare `arlen`. Custom `--bin-dir` paths need
the matching export.

Framework downloads and builds complete in a staging directory before replacing an
existing release. Failed downloads, checksums, prerequisite setup, and builds
preserve the working release and launcher. Archive kind and required executable
files are checked before activation; handled termination signals during
replacement restore the previous release. Rerun the same command after fixing
the cause. A failed build log is retained at `<prefix>/last-build-failure.log`.
Concurrent installs into one prefix are refused. After forcibly terminating an
installer, remove `<prefix>/.install-lock` only after confirming it has stopped.
Local `--archive` inputs verify a sibling `SHA256SUMS` when present. Without
that file they are explicitly treated as trusted local inputs; use only
archives you built or independently verified.
The `latest` URL selects the published release, which may precede an unreleased
candidate being tested.

Release archives are produced by `tools/release/package_framework.sh` (see
`docs/RELEASE_PROCESS.md`).

`arlen doctor` probes do not write compiler dependency files into the current
directory, so toolchain checks also work outside a writable app checkout.

## Windows installer (`tools/install.ps1`)

```powershell
irm https://github.com/danjboyd/Arlen/releases/latest/download/install.ps1 | iex
```

The Windows counterpart of `install.sh`, for Windows PowerShell 5.1. It
downloads the prebuilt `arlen-X.Y.Z-windows-x64.zip` and checks it against the
release's `SHA256SUMS`. It unpacks the zip to `<Prefix>\<version>`, points the
`<Prefix>\current` junction at it, and writes an `arlen.cmd` launcher to the
bin dir. Nothing in the framework is compiled at install time.

After checking and unpacking the release archive, the installer validates the
gnustep-cli managed MSYS2 `CLANG64` toolchain against the archive's exact version
and artifact digest. An explicit `-MsysRoot` is authoritative; otherwise it
searches `ARLEN_MSYS_ROOT`, the root containing `GNUSTEP_MAKEFILES`,
`%LOCALAPPDATA%\gnustep-cli`, then `%ProgramFiles%\gnustep-cli`.

Missing, incomplete or mismatched prerequisites trigger automatic per-user
setup using the pinned upstream gnustep-cli release manifest and a SHA256-pinned
PowerShell bootstrap (0.1.1 for Arlen 0.3.0; about 1.1 GB). Unknown toolchain
pins fail with manual setup guidance. `-NoSetup` requires an already matching
toolchain; combined with `-Archive`, it supports offline installation. A local
archive is trusted; verify its checksum yourself before using `-Archive`.

It prepends the launcher directory to current-process and persistent user PATH
without duplicates. `irm | iex` or `& .\install.ps1` enables bare `arlen`
immediately. A child `powershell -File` cannot update the parent's PATH; open
a new terminal afterwards. `-NoPathUpdate` suppresses only persistent changes.

Failed downloads, checksum checks and prerequisite setup preserve the active
Arlen install. Same-version retries use a new `-install-` directory and retain
the old tree. Only a junction may occupy `<Prefix>\current`.
Activation stages both launcher files and the junction, then renames them with
rollback backups. Activation errors restore the previous launcher content and
junction; an incomplete rollback reports the retained backups. Exclusive
filesystem locks reject concurrent installs sharing a prefix or launcher
directory. Empty `.install.lock` files are retained; locks release on exit.

`arlen.cmd` works from cmd.exe and PowerShell under any execution policy. It
runs `bin\arlen-clang64.ps1`, which enters `CLANG64` the same way
`scripts\run_clang64.ps1` does, exports `ARLEN_FRAMEWORK_ROOT` (unless already
set), passes the toolchain root it chose on as `ARLEN_MSYS_ROOT`, and passes
the arguments to `bin/arlen`. Ctrl-C or closing the window stops the command
and everything it started. Set `ARLEN_HOME` to run a
different installed version, and `ARLEN_MSYS_ROOT` to use a different
toolchain root.

Options:

- `-Version X.Y.Z`: release to install (default: latest)
- `-Prefix DIR`: install root (default `%LOCALAPPDATA%\Arlen`)
- `-BinDir DIR`: launcher directory (default `<Prefix>\bin`)
- `-Archive FILE`: install a local `arlen-X.Y.Z-windows-x64.zip` instead of downloading
- `-MsysRoot DIR`: toolchain root, overriding the search
- `-NoSetup`: require matching prerequisites without downloading or running setup
- `-NoPathUpdate`: skip persistent user PATH registration

Under `irm | iex` the installer takes no options. To pass them, use
`& ([scriptblock]::Create((irm <url>))) -Version 0.3.0`, or download the script
and run `powershell -ExecutionPolicy Bypass -File install.ps1 ...`.

## `arlen`

Usage:

```text
arlen <command> [options]
```

Commands:

### `arlen new <AppName> [--full|--lite] [--force] [--json]`

Create a new app scaffold.

- `--full`: full app scaffold (default)
- `--lite`: single-file lite scaffold
- `--force`: overwrite existing files where allowed
- `--json`: emit machine-readable scaffold payload (`phase7g-agent-dx-contracts-v1`)
- `--help` / `-h`: show command usage
- scaffold defaults:
 - `config/deploy.plist.example` with a commented deploy target sample
- full-mode scaffold defaults:
 - `templates/layouts/main.html.eoc`
 - `templates/index.html.eoc` with `<%@ layout "layouts/main" %>`
 - `templates/partials/_nav.html.eoc`
 - `templates/partials/_feature.html.eoc`

### `arlen doctor [--env <name>] [--json]`

Run bootstrap environment diagnostics without requiring a framework build.

On Windows, `ARLEN_FRAMEWORK_ROOT` accepts native drive-letter and UNC paths
as well as MSYS paths; bootstrap doctor normalizes them before validation.

- delegated by `bin/arlen` directly to `bin/arlen-doctor` before any `make arlen`
- intended for first-run toolchain validation (GNUstep/tooling presence)
- verifies a selected Linux runtime (pins, patches and ELF hashes); a missing
  patched runtime fails installed-release checks and warns in an unconfigured
  contributor checkout
- selects `ARLEN_RUNTIME_PREFIX`, then the local `.arlen-runtime` prefix; with
  neither configured, resolves GNUstep shell init in this order: `GNUSTEP_SH`, `GNUSTEP_MAKEFILES`,
 `gnustep-config --variable=GNUSTEP_MAKEFILES`, `/usr/GNUstep`, then a
 gnustep-cli managed toolchain (`~/.local/share/gnustep-cli`, `/opt/gnustep-cli`)
- reports the vendored `tools-xctest` runner as the test runner when
 `vendor/tools-xctest` is present; otherwise it looks for `xctest` on `PATH`
- verifies `dispatch/dispatch.h` is available to `clang` after GNUstep init so
 managed toolchains without libdispatch headers fail early
- with `--env production`, warns (`operability_endpoints`) when neither
 `observability.operabilityToken` / `ARLEN_OPERABILITY_TOKEN` nor
 `observability.operabilityLoopbackOnly` / `ARLEN_OPERABILITY_LOOPBACK_ONLY` is
 set: `/metrics` and `/clusterz` then answer `404`, or answer anonymous
 requests when `observability.operabilityAnonymous` /
 `ARLEN_OPERABILITY_ANONYMOUS` is set
- with `--env production` or another production-like environment such as
 `staging`, reports `multi_worker_state`: warns when more than one propane worker
 is configured without `state.durable = YES`; a database URL or deploy database
 contract alone does not clear this warning
- in an app root, warns (`module_outdated`) for each vendored
 `modules/<id>` whose `version` is lower than the framework checkout's
 `modules/<id>`, with the fix: `arlen module upgrade <id>`, then
 `arlen module migrate`, then rebuild (a numeric `MAJOR.MINOR[.PATCH]`
 comparison only; a copy whose version has a suffix such as `-rc1`, which
 module manifests don't allow, is skipped; `arlen module doctor` also compares
 file contents)
- `--env <name>`: include the target environment name in output (default `development`)
- `--json`: emit structured JSON diagnostics

### `arlen generate <controller|endpoint|model|migration|test|plugin|frontend|search> <Name> [options] [--json]`

Generate app artifacts.

Common generator options (`controller` and `endpoint`):

- `--route <path>`: wire route into `src/main.m` or `app_lite.m`
- `--method <HTTP>`: route method override (default `GET`)
- `--action <name>`: generated action method name (default `index`)
- `--template [<logical_template>]`: create template + render stub
- `--api`: generate JSON-oriented endpoint action

Plugin generator options:

- `--preset <generic|redis-cache|queue-jobs|smtp-mail>`: choose service-oriented plugin scaffold (default `generic`)

Frontend generator options:

- `--preset <vanilla-spa|progressive-mpa>`: choose frontend starter scaffold (default `vanilla-spa`)
- `--json`: emit machine-readable scaffold/fix-it payload (`phase7g-agent-dx-contracts-v1`)

Search generator behavior:

- requires vendored `jobs` and `search` modules
- writes `src/Search/<Name>SearchProvider.{h,m}`
- appends the provider to `config/app.plist` under `searchModule.providers.classes`
- writes engine swap and migration notes under `docs/search/<name_slug>_search.md`

The generated provider can define promotions. Search query routes apply explicit
`filter.<field>` and per-resource filters to `promotedResults` as well as
ordinary `results`; see [Search Module](SEARCH_MODULE.md).

Generator behavior:

- `controller`: `src/Controllers/<Name>Controller.{h,m}`
- `endpoint`: same controller output with endpoint-oriented defaults (`--route` required)
- `model`: `src/Models/<Name>Repository.{h,m}`
- `migration`: `db/migrations/<timestamp>_<name>.sql`
- `test`: `tests/<Name>Tests.m`; a placeholder XCTest, or with `--request` an
  `ALNTestClient` request test that GETs `--route` (default `/`) and expects `200`
- `plugin`: `src/Plugins/<Name>Plugin.{h,m}` and class auto-registration in `config/app.plist` (`plugins.classes`), with optional `--preset` service templates
 - `redis-cache` preset uses `ALNRedisCacheAdapter` when `ARLEN_REDIS_URL` is configured
   - Redis URLs containing a literal NUL or `%00` are rejected before URL parsing; correct the configured URL instead of relying on a truncated hostname or database path.
- `frontend`: deterministic starter assets under `public/frontend/<name_slug>/` with `index.html`, `app.js`, `styles.css`, `starter_manifest.json`, and `README.md`
- `search`: app-owned searchable resource/provider scaffold plus `config/app.plist` registration and engine migration notes

Notes:

- placeholder routes are supported (for example `/user/admin/:id`)
- endpoint generator can create route + action + optional template in one command
- when `templates/layouts/main.html.eoc` exists, generated HTML templates opt into it automatically unless the target logical path is under `layouts/` or `partials/`
- `generate search` is the fastest way to stand up a search resource without reverse-engineering the `search` module internals
- upgrade vendored `search` modules to 1.2.2 when PostgreSQL full-text search uses tenant, soft-delete, archived, or app-defined resource visibility filters
- upgrade vendored `search` modules to 1.2.3 for bounded per-query fuzzy token
  scoring in the default in-memory engine; result ranking and query limits stay
  the same

### `arlen deploy <list|dryrun|init|push|releases|release|status|rollback|doctor|logs|target sample> [target] [options]`

First-class release orchestration over the existing `tools/deploy/*` scripts.

Named targets:

- when `[target]` is supplied, Arlen resolves defaults from `config/deploy.plist`
- explicit CLI flags still win over target defaults
- current target schema is OpenStep/XML plist-backed and uses:

```plist
{
  deployment = {
    schema = "phase32-deploy-targets-v1";
    targets = {
      production = {
        host = "myapp.example.com";
        releasePath = "/srv/arlen/myapp";
        profile = "linux-x86_64-gnustep-clang";
        runtimeStrategy = "system";
        runtimeAction = "restart";
        runtimeRestartCommand = "sudo -n /bin/systemctl restart arlen@myapp.service";
        runtimeReloadCommand = "sudo -n /bin/systemctl reload arlen@myapp.service";
        healthStartupTimeoutSeconds = 30;
        healthStartupIntervalSeconds = 1;
        environment = "production";
        service = "arlen@myapp";
        baseURL = "http://127.0.0.1:3000";
        database = { mode = "host_local"; adapter = "postgresql"; target = "default"; };
        configuration = {
          envFile = "/etc/arlen/myapp.env";
          requiredEnvironmentKeys = ("ARLEN_DATABASE_URL", "ARLEN_SESSION_SECRET");
        };
        init = { runtimeUser = "arlen"; runtimeGroup = "arlen"; };
        sharedPaths = ("storage/media");
        prePackageCommands = ("npm --prefix frontend ci", "npm --prefix frontend run build");
        transport = {
          sshHost = "deploy@myapp.example.com";
          sshCommand = "ssh";
          sshOptions = ("-oBatchMode=yes");
        };
      };
    };
  };
}
```

`arlen deploy`

- with no subcommand, exits `0` and prints deploy command help plus target
 discovery next steps
- with `--json`, emits `workflow = deploy.help`
- missing `config/deploy.plist` is treated as onboarding state, not an error

`arlen deploy list`

- lists named deploy targets from `config/deploy.plist`
- exits `0` with an empty target list when no deploy config exists yet
- emits `workflow = deploy.list` in `--json` mode
- sorts target names deterministically

`arlen deploy init`

`arlen deploy init` writes generated secret environment examples through the
private atomic writer. The containing directory is restricted before payload
creation; permission failures stop generation instead of leaving a secret file.

- requires a named target from `config/deploy.plist`
- creates deterministic Linux/Debian-style host scaffolding for that target
- by default runs against the local filesystem; it does not SSH to
 `transport.sshHost`
- `--remote` (SSH targets only): creates the release/shared/log/tmp layout on
 the target host over SSH with `mkdir -p`, and writes the generated artifacts
 locally. Alternatively, run `arlen deploy init <target>` on the host itself.
- also creates `shared/<path>` for each `sharedPaths` entry; activation links
 them into every release (see [Deployment](DEPLOYMENT.md#43-project-deployment-configuration))
- creates:
 - release/shared/log/tmp directories under the target release root
 - generated systemd unit under `build/deploy/targets/<target>/systemd/`
 - generated env example under `build/deploy/targets/<target>/env/`, mode
 `0600`, with a freshly generated 64-hex `ARLEN_SESSION_SECRET` (and a
 commented `ARLEN_STORAGE_SIGNING_SECRET`); required `*_SECRET` keys get their
 own random value and other required keys get `CHANGE_ME`. Each run generates
 new values.
 - generated GNUstep runtime wrappers under `build/deploy/targets/<target>/bin/`
 - generated README with operator follow-up steps
- honors target runtime metadata:
 - `runtime.gnustepScript`
 - `runtime.requiresEnvWrapper`
 - for SSH targets, remote `release`/`status`/`doctor`/`logs`/`rollback` also
 source `runtime.gnustepScript` before running the packaged `arlen` when
 `runtime.requiresEnvWrapper` is on
- does not install secrets on the host or provision PostgreSQL, reverse
 proxies, TLS, or DNS

`arlen deploy target sample`

- prints the canonical commented `config/deploy.plist.example` content to stdout
- `--write` writes `config/deploy.plist.example` by default
- `--output <path>` chooses a different output path
- `--force` is required to overwrite an existing file
- `--target <name>` customizes the sample target name
- `--ssh-host <host>` fills the sample SSH host
- emits `workflow = deploy.target.sample` in `--json` mode

`arlen deploy dryrun`

- validates release packaging inputs using `tools/deploy/build_release.sh --dry-run`
- emits a normalized machine payload with:
 - `workflow = deploy.dryrun`
 - `manifest_version = phase32-deploy-manifest-v1`
 - `warnings`, including `multi_worker_state` when production multi-worker
 config has no durable state signal
 - nested `build_release` payload from the packaging script
- `arlen deploy plan` remains a deprecated compatibility alias; JSON output
 records `deprecated_alias = plan`

`arlen deploy push`

- builds a local immutable release under `releases/<release-id>/`
- when `[target]` has SSH transport metadata, checks the release layout on the
 host over SSH and fails before build/upload with
 `deploy_target_not_initialized` (naming the missing host paths) until it
 exists (`arlen deploy init <target> --remote`). Missing local generated
 artifacts are regenerated automatically. If SSH is unreachable it fails with
 `deploy_target_transport_failed`.
- when `[target]` has SSH transport metadata, stages the local release under
 `build/deploy/targets/<target>/local-releases/` and uploads it to the remote
 target release path over SSH/tar streaming
- preserves `transport.sshOptions` in manifest order so positional SSH option
 pairs such as `("-F", "/dev/null")` remain adjacent (`ARLEN-BUG-025`)
- SSH transport uses argv-level local process execution and sends the remote
 shell as one `bash -lc '<script>'` command string so SSH remote-command
 reparsing cannot split the script into `bash -lc` positional arguments
 (`ARLEN-BUG-021`)
- if SSH exits before upload completes, terminates the local tar producer and
 emits `deploy_target_transport_failed` in `--json` mode with captured
 transport output (`ARLEN-BUG-026`)
- local release build capture uses file-backed stdout/stderr capture, so noisy
 compiler output cannot fill an `NSPipe` and hang before JSON error emission
 (`ARLEN-BUG-027`)
- in `--json` mode, deploy parses the packaging command's stdout separately;
 compiler warnings on stderr do not turn a successful build into
 `deploy_push_failed`
- writes `metadata/manifest.json` with release/runtime/health contract metadata
- writes manifest paths release-relative so the packaged release stays valid
 after ship/move (`ARLEN-BUG-017`)
- writes `deployment` and `propane_handoff` metadata into the packaged manifest
- writes explicit `database` and `configuration` contracts into the packaged
 manifest when `--database-mode`, `--database-adapter`, `--database-target`,
 and `--require-env-key` are supplied
- ships the packaged deploy helper set under `framework/tools/deploy/`,
 including activate/rollback/env-materialization helpers (`ARLEN-BUG-016`)
- copies packaged runtime binaries as real files inside the release instead of
 preserving build-host symlinks (`ARLEN-BUG-018`)
- emits the manifest content in `--json` mode
- emits warning data without changing a successful exit code when production
 multi-worker state has no durable signal

`arlen deploy releases`

- lists release artifacts available to activate
- local mode lists directories under `--releases-dir`
- named local targets list the target release directory
- named remote targets list remote release directories over SSH without
 requiring an active `releases/current` symlink
- excludes the `current` symlink and labels release state as `active`,
 `previous`, or `available` when that state is known
- emits `workflow = deploy.releases` in `--json` mode and includes manifest
 metadata when `metadata/manifest.json` is present

`arlen deploy release`

- reuses an existing release artifact for the selected `--release-id`, or builds it first if missing
- when `[target]` has SSH transport metadata, runs the same host layout check
 as `deploy push` before build/upload or activation
- when `[target]` has SSH transport metadata:
 - builds or reuses the local staged release
 - uploads it to the remote target
 - invokes the packaged remote `arlen deploy release` inside that uploaded release
- runs `migrate --env <name>` only when packaged SQL migrations exist, unless `--skip-migrate` is passed
- activates `releases/current` via `tools/deploy/activate_release.sh`; the new
 link is created under a temporary name and renamed over `current`, so
 `releases/current` never goes missing during the switch
- can reload or restart a systemd unit through `--service <unit>` and
 `--runtime-action <reload|restart|none>` after activation
- rewrites `metadata/release.env` against the activated release root so
 packaged `propane` handoff metadata is target-absolute after ship/move while
 preserving the database contract fields
- optionally probes `<base-url>/healthz` when `--base-url` is supplied
- fails closed when the packaged manifest records an unsupported target profile
- requires `--remote-build-check-command` to succeed when the packaged manifest records an experimental remote rebuild target
- resolves the packaged `arlen` binary from manifest-backed paths, including
 `.exe` siblings on Windows preview builds
- relies on the reserved operability contract, so app routes cannot shadow `/healthz`
- emits warning data without changing a successful exit code when production
 multi-worker state has no durable signal

`arlen deploy status`

- reports the active release id, previous release id, manifest path, migration inventory, and health contract from `releases/current`
- when `[target]` has SSH transport metadata, delegates to the active packaged
 release on the remote host
- reports deployment metadata for the active release and rollback candidate
- reports packaged `propane_handoff` metadata for the active release and rollback candidate
- resolves manifest-backed runtime/helper paths relative to the active release,
 so relocated packaged releases still report usable metadata (`ARLEN-BUG-017`)
- reports service state when `--service <unit>` is supplied
- can run a live operability probe when `--base-url <url>` is supplied

`arlen deploy rollback`

- selects the most recent non-active release by default, or uses `--release-id <id>`
- switches `releases/current` via `tools/deploy/rollback_release.sh` (atomic rename; see `deploy release`)
- can reload or restart a systemd unit through `--service <unit>` and `--runtime-action <reload|restart|none>`
- can verify operability after rollback with `--base-url <url>`
- surfaces an explicit warning that packaged migrations do not imply reversibility
- when `[target]` has SSH transport metadata, delegates the rollback to the
 active packaged release on the remote host

`arlen deploy doctor`

When a host-local PostgreSQL DSN is configured, `arlen deploy doctor` probes it
in process through libpq, keeping credentials out of shell and `pg_isready`
arguments. libpq must be available; an unavailable library or non-ready server
fails the check. Readiness retains a three-second connection timeout per host.

- validates release layout, manifest presence, packaged binaries, config loading, and database URL completeness
- validates explicit database deployment contracts from the packaged manifest
 (`external`, `host_local`, `embedded`)
- includes a `multi_worker_state` check; production-like apps with
 `propaneAccessories.workerCount > 1` warn unless `state.durable = YES`
 is explicitly declared, even when a database URL or deploy database contract
 is present
- when run against a local named target without an active release, validates
 target-host readiness instead of failing immediately:
 - release/shared/log/tmp layout
 - generated host artifacts
 - GNUstep script presence
 - `gnustep-config` after sourcing GNUstep
 - wrapper generation/readiness for GNUstep targets
- validates required environment keys without printing their values
- validates deployment compatibility metadata and requires a remote build-check command when the active release targets an experimental remote rebuild path
- reports packaged `propane_handoff` metadata in JSON mode
- reports service state when `--service <unit>` is supplied
- flags effective runtime-root conflicts when a live service is using
 `ARLEN_APP_ROOT` / `ARLEN_FRAMEWORK_ROOT` values that disagree with the
 activated release
- runs full `tools/deploy/validate_operability.sh` when `--base-url <url>` is supplied
- packaged releases include that helper under `framework/tools/deploy/`, so `deploy doctor --base-url` works against activated release payloads
- resolves manifest-backed helper/runtime paths from the active release root
 instead of trusting source-host absolute paths (`ARLEN-BUG-017`)
- packaged binary checks resolve `.exe` siblings when the manifest records
 Windows-style compiled output base names
- `tools/deploy/smoke_release.sh` also resolves the packaged operability helper
 against the selected release root instead of the caller's cwd (`ARLEN-BUG-019`)
- when `[target]` has SSH transport metadata, delegates doctor to the active
 packaged release on the remote host

`arlen deploy logs`

- streams `journalctl -u <unit>` when `--service <unit>` is supplied; on macOS it tails the launchd job's log, `<releasePath>/logs/<label>.log`
- can tail an explicit file with `--file <path>`
- otherwise reports active release metadata pointers (`manifest.json`, `README.txt`, `release.env`, optional lifecycle log path)
- when `[target]` has SSH transport metadata, delegates logs to the remote host

Common options:

- `[target]`: named deploy target from `config/deploy.plist`
- `--app-root <path>`: app root to package/activate (default: cwd)
- `--framework-root <path>`: Arlen checkout root (default: resolved from env/current tree)
- `--releases-dir <path>`: release output root (default: `<app-root>/releases`)
- `--release-id <id>`: explicit release identifier (default: UTC timestamp)
- `--target-profile <profile>`: deployment target profile (`linux-x86_64-gnustep-clang`, `windows-x86_64-gnustep-clang64`, `macos-arm64-apple-foundation`, etc.)
- `--runtime-strategy <system|managed|bundled>`: target runtime fulfillment contract (default `system`)
- `--database-mode <external|host_local|embedded>`: declared database dependency contract for this target
- `--database-adapter <name>`: declared database adapter contract for this target
- `--database-target <name>`: declared database target name (default `default`)
- `--require-env-key <NAME>`: record a required environment key without storing its value in the release
- `--allow-remote-rebuild`: allow the best-effort GNUstep cross-profile rebuild path
- `--require-clean`: refuse to build when the app is not a git checkout or has
  uncommitted changes in packaged paths (see [Deployment](DEPLOYMENT.md), release
  metadata)
- `--remote-build-check-command <shell>`: shell command used to validate the target build chain for experimental remote rebuild targets
- `--certification-manifest <path>`: override certification manifest path
- `--json-performance-manifest <path>`: override JSON performance manifest path
- `--skip-release-certification`: waive certification/performance manifest enforcement for explicit non-RC app iteration
- `--dev`: alias for `--skip-release-certification`
- `--allow-missing-certification`: compatibility spelling for the same non-RC waiver
- `--json`: emit normalized machine-readable output

Release-only options:

- `--env <name>`: migration environment (default: `production`)
- `--base-url <url>`: verify `GET /healthz` after activation
- `--skip-migrate`: skip the migration step during activation
- `--service <name>`: systemd unit for status/rollback/log operations; on macOS the launchd job label (`system/<label>`, or the domain in `ARLEN_LAUNCHD_DOMAIN`), restarted with `launchctl kickstart -k` and reloaded with `launchctl kill HUP`. See DEPLOYMENT.md, "macOS launchd Runbook".
- `--runtime-action <reload|restart|none>`: runtime action used by `deploy release` and `deploy rollback` when `--service` is set
- `--runtime-restart-command <shell>`: non-interactive restart command override, for example `sudo -n systemctl restart arlen@myapp`
- `--runtime-reload-command <shell>`: non-interactive reload command override
- `--health-startup-timeout <seconds>`: bounded post-runtime health wait for `deploy release` (default `30`)
- `--health-startup-interval <seconds>`: post-runtime health polling interval for `deploy release` (default `1`)
- `--lines <count>`: number of log lines to show for `deploy logs` (default `200`)
- `--follow`: follow `deploy logs` output
- `--file <path>`: tail an explicit log file instead of journald

### `arlen completion <bash|powershell>`

Generate shell completion scripts for the Arlen CLI.

- `arlen completion bash` prints a bash completer that registers `arlen` with
 `complete -F _arlen_complete arlen`
- `arlen completion powershell` prints a PowerShell completer that registers
 `arlen` with `Register-ArgumentCompleter`
- generated scripts call `arlen completion candidates ...` for dynamic local
 candidates such as deploy subcommands, deploy target names, release IDs, and
 command options
- candidate generation is read-only and local-only; it does not perform SSH,
 build releases, or write files

### `arlen migrate [--env <name>] [--database <target>] [--dsn <connection_string>] [--dry-run]`

Apply SQL migrations from `db/migrations` using the configured adapter for the
selected database target.

- `--env <name>`: select runtime environment (default: `development`)
- `--database <target>`: select migration target (default: `default`)
- `--dsn <connection_string>`: override config DSN
- `--dry-run`: list pending migrations without applying
- supported adapters:
 - `postgresql` (default)
 - `gdl2` (fallback compatibility wrapper over PostgreSQL)
 - `mssql` / `sqlserver` (optional SQL Server path via ODBC connection string)
- per-target migration directory: `db/migrations/<target>` (for non-default targets)
- per-target migration state table: `arlen_schema_migrations__<target>`
- target-specific env override: `ARLEN_DATABASE_URL_<TARGET>`
- migration files are executed as raw SQL inside one transaction per file
- normal multi-statement `.sql` migration files are supported
- for MSSQL migrations, standalone `GO` batch separator lines are normalized as
 file-local statement boundaries before execution
- empty/comment-only migration files are rejected
- top-level transaction control statements such as `BEGIN`, `COMMIT`, `ROLLBACK`, `SAVEPOINT`, and `SAVE TRANSACTION` are rejected
- PostgreSQL-specific commands that are disallowed inside transaction blocks still fail under `arlen migrate`
- MSSQL requires an installed ODBC manager/runtime client plus a SQL Server
 driver; core Arlen does not link to Microsoft's driver

### `arlen module <add|remove|list|doctor|migrate|assets|upgrade|eject> [options]`

Manage first-class vendored modules installed in `config/modules.plist` and `modules/<id>/`.

`arlen module add <name> [--source <path>] [--force] [--json]`

- installs a local vendored module into `modules/<identifier>`
- updates `config/modules.plist` deterministically
- `--source <path>` points at a module directory containing `module.plist`
- records the installed tree's SHA-256 `contentDigest` alongside `version` in
  the lock entry
- re-running `add` for an installed module is a `noop` only when the vendored
  files match the source; otherwise it fails with `module_already_installed`
- `--force` replaces an existing install in place
- `--json` emits machine-readable workflow output
- first-party modules currently available in-tree:
 - `auth`
 - `admin-ui`
 - `jobs`
 - `notifications`
 - `storage`
 - `ops`
 - `search`

`arlen module remove <name> [--keep-files] [--json]`

- removes the module lock entry
- deletes vendored files unless `--keep-files` is passed

`arlen module list [--json]`

- lists installed module identifiers, versions, principal classes, and install paths

`arlen module doctor [--env <name>] [--json]`

- validates manifests, dependency ordering, compatibility, required config keys, and app-vs-module public mount precedence
- reports `module_csrf_disabled` (an error; a warning with
  `authModule.allowWithoutCSRF = YES`) when a module that expects CSRF, such as
  `auth`, is installed while `session.enabled = YES` and `csrf.enabled = NO`
- warns (without failing) about vendored module content:
 - `module_outdated`: the framework checkout's copy of the module has a newer
   `version` than the app's vendored copy; the hint is
   `arlen module upgrade <id>`, then `arlen module migrate`, then rebuild.
   `arlen doctor` runs the same version check, and apps log it at startup
   (outside `test`) when `ARLEN_FRAMEWORK_ROOT` is set, as `boomhauer`,
   `propane` and `jobs-worker` do for the app process
 - `module_locally_modified`: files differ from the recorded `contentDigest`
 - `module_content_untracked`: the lock entry predates `contentDigest`
 - `module_framework_copy_differs`: the vendored copy differs from
   `modules/<id>` in the framework checkout (`ARLEN_FRAMEWORK_ROOT`, a parent
   framework checkout, or the running `arlen` binary's checkout) at the same or
   an older framework version, typically
   after moving the framework pin without re-running `module upgrade`
 - `module_sessions_disabled`: an installed module's defaults enable sessions,
   but `config/app.plist` sets `session.enabled = NO` (the `arlen new`
   app.plist does), so the module's sessions never turn on
- does not run module code: a module that fails to configure when the app
  starts stops startup outside `development` and `test` (see
  [Modules](MODULES.md#3-list-and-validate))

`arlen module migrate [--env <name>] [--database <target>] [--dsn <connection_string>] [--dry-run] [--json]`

- applies vendored module migrations in dependency order
- records namespaced migration versions (`<module>::<migration>`) in the normal Arlen migrations table for the selected target
- respects `migrations.databaseTarget` in each module manifest
- uses the configured adapter for the selected target (`postgresql`, `gdl2`, or
 optional `mssql`)

`arlen module assets [--output-dir <path>] [--json]`

- stages module public assets into a deterministic output directory (default `build/module_assets`)
- app overrides under `public/modules/<id>/...` win over module defaults

`arlen module upgrade <name> --source <path> [--force] [--json]`

- compares file contents, not just `version`, and updates the lock entry's
  `version` and `contentDigest`
- `status: "noop"`: the vendored files already match `--source`
- `status: "updated"` with `reason`:
 - `version_changed`: the source declares a different version
 - `content_changed`: same version, different sources, and the vendored copy
   is unedited since install (it still matches the recorded `contentDigest`)
 - `forced`: `--force` was passed
- exits 1 with error code `content_differs` when the vendored copy was edited
  locally (`locally_modified: true`), or when the files differ at the same
  version and the lock has no `contentDigest` (`locally_modified: false`); the
  JSON payload lists `differing_files`, and nothing is changed
- `--force` replaces the vendored copy regardless
- keeps the app's settings in the lock entry, including `enabled = 0` for a
  module the app loads itself; only `identifier`, `path`, `version` and
  `contentDigest` change
- stamps the copied files with the install time, so an incremental
  `boomhauer` build recompiles them even when the source checkout is older than
  the app's existing objects

`arlen module eject auth-ui [--force] [--json]`

- scaffolds app-owned auth pages under `templates/auth/...`
- scaffolds app-owned auth fragments under `templates/auth/fragments/...`
- scaffolds auth partials under `templates/auth/partials/...`
- scaffolds factor-management pages such as `templates/auth/mfa/manage.html.eoc`
 and `templates/auth/mfa/sms.html.eoc`
- scaffolds `templates/layouts/auth_generated.html.eoc`, `public/auth/auth.css`,
 and `public/auth/auth_totp_qr.js`
- updates `config/app.plist` to use:
 - `authModule.ui.mode = "generated-app-ui"`
 - `authModule.ui.layout = "layouts/auth_generated"`
 - `authModule.ui.generatedPagePrefix = "auth"`
- `--force` overwrites existing generated auth UI files
- `--json` emits machine-readable workflow output with `created_files`, `updated_files`, and `next_steps`

Example first-party bootstrap:

```bash
./build/arlen module add auth
./build/arlen module add admin-ui
./build/arlen module add jobs
./build/arlen module add notifications
./build/arlen module add storage
./build/arlen module add ops
./build/arlen module add search
./build/arlen module migrate --env development
```

Run `arlen module migrate --env <env>` before the first local `auth`
registration or login attempt. If the auth module tables are missing, Arlen
surfaces that setup guidance directly instead of a generic database error.
Run it again after `arlen module upgrade auth` (recommended): signed-in
requests read the user's current roles from `auth_users` either way, and the
newer `002_auth_session_stamp.sql` migration enables ending a user's sessions
by stamp, and `003_auth_revoked_sessions.sql` lets signing out refuse other
copies of the session cookie. Until each is applied, the module logs one
warning naming it (see [Auth Module](AUTH_MODULE.md#sessions-and-roles)).

Upgrade vendored `auth` to 1.7.6 and restart the app to apply the concurrent
password-reset/schema-cache correction. This fix requires no new migration or
configuration; missing-schema and failed probes remain retryable.

First-party module surfaces after install:

- `auth`: stable JSON under `/auth/api/...`; HTML ownership under `/auth/...` is controlled by `authModule.ui.mode` (`module-ui`, `headless`, or `generated-app-ui`). The module also adds embeddable server-rendered MFA fragments, `/auth/api/mfa` factor discovery, and optional disabled-by-default SMS/Twilio Verify MFA support. SMS send and verification limits use PostgreSQL account counters; locked requests return 429 with `Retry-After`, and unavailable attempt-limit storage returns 503. A nonempty `authModule.mfa.sms.testVerificationCode` is accepted only in development and test; other environments reject it at startup. Queued auth-mail jobs use the configured `authModule.publicBaseURL` for links, ignoring a different payload origin. Auth session refresh runs before `security.routePolicies` evaluates `requireAuth`. A verified SMS factor requires recent AAL2 before new TOTP provisioning or verification; discovery omits the secret until step-up. Password inputs keep leading and trailing spaces across registration, sign-in, change, and reset. TOTP/SMS step-up retains the validated session generation and fails if concurrent revocation changes it.
- `admin-ui`: HTML under `/admin/...`, JSON under `/admin/api/...`; built-in users list `q` and `roles` filters match literal text, including `%` and `_`. CSV exports prefix formula-like header labels and values with an apostrophe for spreadsheet safety; JSON exports retain original values.
  Resource link fields use only relative, HTTP(S), and mailto targets in HTML
  (`admin-ui` 1.1.3); unsafe targets become `#`.
- Generated OpenAPI routes, including `/openapi.json`, are closed in production unless `openapi.publicInProduction = YES` is set explicitly.
- Ops dashboard history uses a cross-process lock and atomic state replacement when `opsModule.persistence.path` is configured.
- `POST /auth/api/register` returns a generic accepted response with no authenticated session for new and existing addresses. `authModule.registration.autoLogin = YES` restores the old sign-in flow only in `development` and `test`; other environments reject it at startup.
- Production auth mail uses the PostgreSQL jobs adapter and jobs worker. Install the jobs schema, configure `authModule.publicBaseURL`, and register the jobs module before auth. `authModule.mailDispatch.mode = "synchronous"` is available only in `development` and `test` when local passwords and mail are enabled; see [Auth Module](AUTH_MODULE.md).
- `jobs`: protected HTML under `/jobs/...`, JSON under `/jobs/api/...`
  Shared operator-state reads refresh and changes transact across processes; this is separate
  from the job adapter's pending and leased records.
- `notifications`: authenticated inbox/preferences plus admin preview/outbox/test-send under `/notifications/...` and `/notifications/api/...`
  Persisted notification writes coordinate across processes sharing one state path;
  inbox, outbox, and preference reads refresh from the shared state file.
  Self-queued email replaces the recipient and drops address-bearing definition
  headers, including `Reply-To` and `Resent-*`; see [Notifications Module](NOTIFICATIONS_MODULE.md#queueing-over-http).
- `storage`: protected HTML under `/storage/...`, JSON/OpenAPI under `/storage/api/...`, and signed download fetches under `/storage/api/download/:token`. Outside `development`/`test` it requires `ARLEN_STORAGE_SIGNING_SECRET` or `storageModule.signingSecret` (32+ characters); see [Storage Module](STORAGE_MODULE.md#signing-secret).
- `ops`: protected HTML under `/ops/...`, JSON/OpenAPI under `/ops/api/...`
  Operator views omit individual jobs, notification outbox/fanout, and storage records;
  admins retain the full dashboard and drilldowns (`ops` 1.1.1).
  Notifications 1.3.2 keeps webhook URLs and headers out of persisted outbox
  records and scrubs existing catalog rows at startup.
- `search`: public query HTML/JSON under `/search/...` plus protected reindex routes under `/search/api/...`
  Shared reads refresh and state changes transact across processes. Concurrent
  stale results return `state_conflict`; retry against fresh state. External
  engines still need one reindex worker per resource unless they fence publication.
  See [Search Module](SEARCH_MODULE.md) for replay claims and backend limits.

### `arlen schema-codegen [--env <name>] [--database <target>] [--dsn <connection_string>] [--output-dir <path>] [--manifest <path>] [--prefix <ClassPrefix>] [--typed-contracts] [--force]`

Introspect PostgreSQL schema metadata and generate typed table/column helper APIs.

- current backend scope: PostgreSQL only (`ALNPg`)
- reflection path now goes through `ALNDatabaseInspector` / `ALNPostgresInspector`
- generated manifests now include:
 - `reflection_contract_version`
 - `relation_kind`
 - `read_only`
 - `supports_write_contracts`
 - per-table `column_metadata`
- reflected views retain read-side typed contracts but do not get default write
 builders/contracts
- The current data-layer pass still does not add MSSQL schema introspection/codegen
- `ALNDatabaseInspector inspectSchemaMetadataForAdapter:` remains PostgreSQL-only
 and now emits additive `schemas`, `check_constraints`, `view_definitions`,
 `relation_comments`, and `column_comments` metadata for audit/reporting tools

- `--env <name>`: select runtime environment (default: `development`)
- `--database <target>`: select codegen target (default: `default`)
- `--dsn <connection_string>`: override config DSN
- `--output-dir <path>`: destination directory for generated Objective-C files (default: `src/Generated`)
- `--manifest <path>`: destination JSON manifest path (default: `db/schema/arlen_schema.json`)
- `--prefix <ClassPrefix>`: class prefix for generated APIs (default: `ALNDB`)
- `--typed-contracts`: include typed row/insert/update contracts and decode helpers in generated artifacts
- `--force`: overwrite existing generated files

For non-default targets when path/prefix options are omitted:

- output dir default: `src/Generated/<target>`
- manifest default: `db/schema/arlen_schema_<target>.json`
- class prefix default: `ALNDB<PascalTarget>`
- manifest includes `"database_target": "<target>"`

Generated artifacts:

- `<output-dir>/<prefix>Schema.h`
- `<output-dir>/<prefix>Schema.m`
- `<manifest>`

SQL ORM model generation through `ALNORMCodegen` has a separate
[property naming contract](ARLEN_ORM.md#sql-property-names): reserved properties
are aliased, and API callers can pass `property_names` descriptor overrides.
Quoted physical SQL names are preserved by ORM codegen and persistence. Use
`field_names` to resolve logical-name normalization collisions and
`property_names` for accessor aliases; see
[quoted identifiers](ARLEN_ORM.md#quoted-sql-identifiers).
These are library options, not additional `schema-codegen` CLI flags. The
separate typed-schema generator retains its existing identifier restrictions.

### `arlen dataverse-codegen [--input <metadata.json>] [--env <name>] [--target <name>] [--service-root <url>] [--tenant-id <id>] [--client-id <id>] [--client-secret <secret>] [--entity <logical_name>] [--output-dir <path>] [--manifest <path>] [--prefix <ClassPrefix>] [--force]`

Fetch Dataverse metadata or normalize a saved metadata fixture and generate typed Dataverse helper APIs.

- runtime-inactive by default; Dataverse is compiled in but unused unless the command or app explicitly configures it
- `--input <metadata.json>`: normalize a saved/raw metadata payload instead of making live Dataverse requests
- live mode loads app config for `--env <name>` (default: `development`)
- config lookup order for live mode:
 - `config.dataverse`
 - `config.dataverseTargets.<target>`
 - `config.dataverse.targets.<target>`
- environment overrides for live mode:
 - `ARLEN_DATAVERSE_URL`
 - `ARLEN_DATAVERSE_SERVICE_ROOT`
 - `ARLEN_DATAVERSE_TENANT_ID`
 - `ARLEN_DATAVERSE_CLIENT_ID`
 - `ARLEN_DATAVERSE_CLIENT_SECRET`
 - `ARLEN_DATAVERSE_PAGE_SIZE`
 - `ARLEN_DATAVERSE_MAX_RETRIES`
 - `ARLEN_DATAVERSE_TIMEOUT`
- target-specific environment overrides append `_<TARGET>` (for example `ARLEN_DATAVERSE_URL_SALES`)
- `ARLEN_DATAVERSE_URL` may be the bare Dataverse environment URL or the full
 Web API service root; Arlen normalizes a bare environment URL to
 `/api/data/v9.2`
- `--target <name>`: select a named Dataverse target (default: `default`)
- `--service-root`, `--tenant-id`, `--client-id`, `--client-secret`: explicit live credential overrides
- `--entity <logical_name>`: repeat to limit live metadata fetch/codegen to specific logical table names
- `--output-dir <path>`: generated Objective-C output directory (default: `src/Generated`)
- `--manifest <path>`: normalized metadata manifest output (default: `db/schema/dataverse.json`)
- `--prefix <ClassPrefix>`: generated class prefix (default: `ALNDV`)
- non-default target defaults when those flags are omitted:
 - output dir: `src/Generated/<target>`
 - manifest: `db/schema/dataverse_<target>.json`
 - class prefix: `ALNDV<PascalTarget>`
- `--force`: overwrite existing generated files

Generated artifacts:

- `<output-dir>/<prefix>DataverseSchema.h`
- `<output-dir>/<prefix>DataverseSchema.m`
- `<manifest>`

Notes:

- This is a Dataverse Web API/OData workflow, not Microsoft Graph and not the SQL migration/schema-codegen path.
- Generated helpers expose logical names, entity-set names, alternate keys,
 `field...` helpers only for Web-API-selectable attributes,
 `nonSelectableField...` helpers plus `nonSelectableFields` for logical
 lookup-name-style attributes, singular lookup navigation fields for
 unambiguous attributes, additive `lookupNavigationTargetsMap` entries for
 polymorphic attributes, and choice enums from normalized metadata.

### `arlen typed-sql-codegen [--input-dir <path>] [--output-dir <path>] [--manifest <path>] [--prefix <ClassPrefix>] [--force]`

Compile SQL files with metadata comments into typed parameter/result helpers.

- `--input-dir <path>`: SQL source directory (default: `db/sql/typed`)
- `--output-dir <path>`: generated Objective-C output directory (default: `src/Generated`)
- `--manifest <path>`: typed SQL manifest output (default: `db/schema/arlen_typed_sql.json`)
- `--prefix <ClassPrefix>`: generated class prefix (default: `ALNDB`)
- `--force`: overwrite existing generated files

### `arlen typescript-codegen [--orm-input <path>] [--openapi-input <path>] [--output-dir <path>] [--manifest <path>] [--prefix <ClassPrefix>] [--database <target>] [--package-name <name>] [--target <models|validators|query|client|react|meta|all>] [--force]`

Generate a descriptor-first TypeScript package from Arlen ORM descriptors plus
route/OpenAPI contracts.

- input modes:
 - checked-in ORM descriptor manifest (`arlen-orm-descriptor-v1`)
 - raw schema metadata JSON
 - raw schema metadata wrapped under `{ "metadata": ... }`
- current contract is additive and consumer-facing:
 - generated TypeScript stays downstream of Arlen descriptors
 - browser-side persistence is out of scope
 - React/TanStack output is optional and layered on top of the plain client
 - top-level OpenAPI `x-arlen` metadata can add resource/module/workspace
 contracts without changing route schemas
- OpenAPI-only mode: without an ORM input, `client` / `react` / `meta`
 render from the OpenAPI document, and `models.ts` holds only the shared
 envelope types
- missing or vague inputs fail closed:
 - `client` / `react` targets require `--openapi-input`
 - `models` / `validators` / `query` / `all` require at least one ORM descriptor
 - OpenAPI operations must carry stable `operationId` values
 - request bodies must expose `application/json` schemas
 - descriptor or operation naming collisions abort generation
 - `x-arlen.resources` and `x-arlen.modules` references must point at known
 ORM entities and known OpenAPI operation IDs
 - resource query metadata cannot expose fields or relations the ORM
 descriptors do not actually define

- `--orm-input <path>`: ORM manifest or schema metadata input (default: `db/schema/arlen_orm_manifest.json`). Only `models`, `validators`, `query` and `all` need ORM descriptors. For `client`, `react` and `meta`, a missing default manifest is skipped and the package is generated from `--openapi-input` alone, so apps that don't use the ORM can generate a client. An explicit `--orm-input` path must exist. `meta` still needs descriptors when `x-arlen.resources` names ORM entities.
- `--openapi-input <path>`: exported OpenAPI JSON input; required for `client` and `react`
- `--output-dir <path>` / `--out-dir <path>`: generated package root (default: `frontend/generated/arlen`)
- `--manifest <path>`: TypeScript manifest output (default: `db/schema/arlen_typescript.json`)
- `--prefix <ClassPrefix>`: descriptor class prefix when `--orm-input` is raw schema metadata (default: `ALNORM`)
- `--database <target>`: database target hint when `--orm-input` is raw schema metadata
- `--package-name <name>`: generated package name (default: `arlen-generated-client`)
- `--target <models|validators|query|client|react|meta|all>`: repeatable or comma-separated; `validators` and `query` imply `models`, `meta` implies `models` plus `query`, `react` implies `client`, and `all` expands to every shipped target
- `--force`: overwrite existing generated files

Generated artifacts:

- `<output-dir>/src/models.ts`
- `<output-dir>/src/validators.ts` when `validators` or `all` is selected
- `<output-dir>/src/query.ts` when `query`, `meta`, or `all` is selected
- `<output-dir>/src/client.ts` when `client` or `react` is selected
- `<output-dir>/src/react.ts` when `react` is selected
- `<output-dir>/src/meta.ts` when `meta` or `all` is selected
- `<output-dir>/src/index.ts`
- `<output-dir>/package.json`
- `<output-dir>/tsconfig.json`
- `<output-dir>/README.md`
- `<manifest>`

Notes:

- `query.ts` and `meta.ts` are driven by additive top-level OpenAPI
 `x-arlen.resources`, `x-arlen.modules`, and `x-arlen.workspace` metadata.
- `query.ts` does not widen typed client request shapes by itself; if a React
 app should pass generated select/include/filter/sort params directly into
 `client.ts`, those params still need to exist in the OpenAPI operation
 schema.
- repo-native verification lanes for this generator live at
 `make phase28-ts-generated`, `make phase28-ts-unit`,
 `make phase28-ts-integration`, `make phase28-react-reference`, and
 `make phase28-confidence`

### `arlen boomhauer [server args...]`

Build and run `boomhauer` for the current app root.

- delegates to framework `bin/boomhauer` with `ARLEN_APP_ROOT` + `ARLEN_FRAMEWORK_ROOT`
- defaults to watch mode (same as direct `bin/boomhauer`)
- app-root non-watch and `--prepare-only` runs reuse `.boomhauer/build/boomhauer-app` when build inputs are unchanged
- app-root non-watch flows emit explicit build phases:
 - `[1/4]` framework tools + libraries
 - `[2/4]` template transpilation
 - `[3/4]` app-object compile/reuse
 - `[4/4]` app-binary link/reuse
- `--prepare-only` prints a prepare-only scope banner and exits after the app is current
- failed app-root `--prepare-only` / `--print-routes` runs preserve the underlying non-zero build status and leave `.boomhauer/last_build_error.{log,meta}` for triage
- `--print-routes` prints a route-inspection scope banner, refreshes artifacts if needed, and then prints resolved routes without entering watch/server mode
- when `ARLEN_FRAMEWORK_ROOT` points at an external checkout whose cached `libArlenFramework.a` still contains ASan/UBSan objects, `boomhauer` rebuilds that framework cleanly before app linking; if sanitizer symbols remain, it fails early with a targeted diagnostic instead of a late raw linker error
- app-root watch mode restarts on config/public changes and rebuilds only when app/framework build inputs change
- vendored module sources under `modules/*/Sources` and module templates under `modules/*/Resources/Templates` are compiled automatically
- app templates under `templates/modules/<id>/...` override vendored module templates with the same logical path
- watch mode builds the fallback dev error server lazily on the first build failure instead of eagerly at startup
- transpile/compile failures in watch mode do not terminate supervisor; diagnostics are served until next successful rebuild
- while the fallback diagnostic server is active, `boomhauer` retries failed builds on a short backoff and the HTML error page advertises that recovery behavior
- server args are passed through (`--watch`, `--no-watch`, `--prepare-only`, `--port`, `--host`, `--env`, `--once`, `--print-routes`)
- on Windows, runs inside the gnustep-cli `CLANG64` environment (the installed `arlen.cmd` and `scripts\run_clang64.ps1` both enter it) and builds `.boomhauer\build\boomhauer-app.exe`; watch mode and the build-error page work as on Linux. Run it from an app root: repository-root `boomhauer` is not supported on Windows yet

### `arlen jobs worker [worker args...]`

Build and run the first-party jobs worker loop for the current app root.

- delegates to framework `bin/jobs-worker` with `ARLEN_APP_ROOT` + `ARLEN_FRAMEWORK_ROOT`
- compiles the app through `bin/boomhauer --no-watch --prepare-only` and then runs `.boomhauer/build/boomhauer-app` in jobs-worker mode
- on macOS a source checkout builds the app with the Apple toolchain and runs `.boomhauer/apple/boomhauer-app`; a packaged release (non-checkout framework root) runs its shipped `.boomhauer/build/boomhauer-app` as on Linux
- when `ARLEN_FRAMEWORK_ROOT` points at a packaged release payload and `app/.boomhauer/build/boomhauer-app` is already present, reuses that packaged binary instead of recompiling from source
- packaged release reuse now wins even when the release app root no longer
 carries source files; `boomhauer` is not required for immutable runtime
 startup (`ARLEN-BUG-018`)
- if that prepare step fails, exits with the same non-zero status and points at `.boomhauer/last_build_error.log`
- worker args are passed through (`--env`, `--once`, `--limit`, `--poll-interval-seconds`, `--run-scheduler`, `--scheduler-interval-seconds`)
- drains temporary autoreleased objects after each scheduler/worker iteration,
  before an idle wait or the next poll; once and error returns also drain
- Windows: not supported for production, including in 0.4.0. The preview lane exercises `jobs-worker --once` from a packaged release, but there is no supervised Windows worker or service deploy yet

For separate web/worker processes, register `ALNPostgresJobAdapter` in the app
before jobs module configuration and apply
`tools/migrations/jobs/001_postgres_jobs.sql`. The worker automatically renews
and fences supported leases. Heartbeat renewal temporaries drain each cycle;
completion/retry waits for in-flight renewal callbacks and final cleanup. Each
PostgreSQL dequeue cleans up at most 100 expired final attempts and skips busy
job/queue rows so unrelated work remains claimable. Use `--run-scheduler` in only one process; other
workers consume the shared queue without it. See [Durable Jobs](DURABLE_JOBS.md)
for the database/dependency contract, transaction API, shared pause/drain, and
persistent result polling. No new worker CLI flags are required.

### `arlen propane [manager args...]`

Run production manager (`propane`) for the current app root.

- manager args are forwarded to `bin/propane`
- app-root launches first run `bin/boomhauer --no-watch --prepare-only`; if that fails, `propane` exits non-zero and points at `.boomhauer/last_build_error.log`
- on macOS, `propane` builds with `bin/build-apple` instead of `make` and runs `.boomhauer/apple/boomhauer-app` from a source checkout (a packaged release runs its shipped `.boomhauer/build/boomhauer-app`); FD-pressure checks use `lsof` instead of `/proc`
- when `ARLEN_FRAMEWORK_ROOT` points at a packaged release payload, `propane` runs directly from that payload and reuses `app/.boomhauer/build/boomhauer-app` without requiring a full Arlen checkout
- when a packaged release app root already carries `.boomhauer/build/boomhauer-app`,
 both `propane` and `jobs-worker` now prefer that shipped binary even if the
 release app root is no longer a mutable source checkout (`ARLEN-BUG-018`)
- all production manager settings are called "propane accessories"
- Windows: not supported for production, including in 0.4.0. `arlen propane` starts from a Windows console, but its worker supervision, reloads and service deploys are not validated there yet

### `arlen routes`

Build app and print resolved routes (`--print-routes`).

Each route line includes the registration source in brackets:

```text
GET /admin [plist] -> AdminController#index (admin.index)
GET /health [code] -> HealthController#show (health.show)
```

`[plist]` means the route came from top-level `routes` configuration.
`[code]` means the route was registered by Objective-C app/module code. Both
forms are inspected from the same effective route table.

On macOS this runs `bin/boomhauer --print-routes`, which builds the app with the
Apple toolchain.

### `arlen test [--unit|--integration|--all]`

Run framework tests.

- default: equivalent to `--all`
- macOS: runs the Apple XCTest bundles through `tools/test_apple_xctest.sh`:
  `--unit` runs `--suite unit`, `--integration` runs `--suite integration`, and
  `--all` and the default run both. Integration tests of GNUstep-only lanes
  (the GNU make build graph, the perf, fault-injection, fuzz and sanitizer
  lanes) report as skipped on macOS.

### `arlen test --app [--only Class[/method]] [--skip Class[/method]] [--app-root <path>]`

Build and run the current app's own XCTest tests (`tests/**/*.m`), in process,
through `tools/run_app_tests.sh`:

- builds the app as `boomhauer` does, then `boomhauer --build-tests` links the
  app's objects and tests into `.boomhauer/build/tests/AppTests.xctest`
- the file defining `main` is recompiled with `main` renamed so the test client
  can capture the app's route registration; app code needs no changes
- runs the framework's vendored `xctest` (built on first use), else `xctest`
  from `PATH`, with an isolated GNUstep defaults home under `.boomhauer/test-home`
- on GNUstep, builds the vendored XCTest library before linking the app test
  bundle and uses its headers and library together; a system XCTest
  installation is unnecessary when the vendored runner is available
- `--only`/`--skip` map to `-only-testing:AppTests/...`/`-skip-testing:AppTests/...`;
  an `--only` that matches no test fails the run (`No tests matched '...'`)
- exit status is the runner's: non-zero when any test fails
- Windows (MSYS2 `CLANG64`): the bundle binary is `AppTests.dll`, compiled and
  linked against the framework's vendored tools-xctest
- macOS: `tools/build_apple_app.sh --build-tests` builds
  `.boomhauer/apple/tests/AppTests.xctest` the same way, and Xcode's
  `xcrun xctest` runs it. `--only` becomes `-XCTest Class[/method]` (several
  are comma-joined). `--skip` exits `2`, because Xcode's `xctest` has no skip
  filter.

See [Testing Workflow](TESTING_WORKFLOW.md#app-request-tests).

### `arlen perf`

Run performance suite and regression gate (`make perf`).

On macOS it runs `tests/performance/run_perf.sh` directly, which builds the
profile servers with the Apple toolchain (`bin/build-apple`, and
`tools/build_apple_xctest.sh --suite integration --tools-only` for the example
servers) and runs them from `build/apple/`. The committed baselines are
recorded on Linux hosts, so on macOS the baseline root defaults to
`build/perf/baselines/macos-<arch>`: the first run records this Mac's baseline
and later runs are gated against it. Set `ARLEN_PERF_BASELINE_ROOT` to use
another root.

Profile selection is environment-driven:

- `ARLEN_PERF_PROFILE=default|middleware_heavy|template_heavy|api_reference|migration_sample`
- `ARLEN_PERF_PROFILE=default|middleware_heavy|template_heavy|api_reference|migration_sample|comparison_http`
- `ARLEN_PERF_CONCURRENCY=<n>` (optional concurrent request fanout per scenario)
- `ARLEN_PERF_BASELINE_ROOT=<path>` (optional per-profile baseline directory root)
- `ARLEN_PERF_POLICY_ROOT=<path>` (optional per-profile policy directory root)

### `arlen check [--dry-run] [--json]`

Run full quality gate (`make check`):

- unit tests
- integration tests
- perf gate
- `--dry-run`: emit planned `make check` workflow without executing it
- `--json`: emit machine-readable workflow payloads/failure diagnostics (`phase7g-agent-dx-contracts-v1`)
- macOS: runs the Apple verification lane, `tools/test_apple.sh` (the Apple
  unit bundle plus an app scaffold, build and request smoke) instead of
  `make check`

### `arlen build [--dry-run] [--json]`

Build framework targets (`make all`).

- `--dry-run`: emit planned `make all` workflow without executing it
- `--json`: emit machine-readable workflow payloads/failure diagnostics (`phase7g-agent-dx-contracts-v1`)
- macOS: runs `bin/build-apple --with-boomhauer` instead of `make all`

`build` and `check` JSON payloads include `toolchain` (`make` or `apple`). With
`apple`, `make_target` is empty, `shell_command` names the Apple script, and a
failure reports error code `build_failed` instead of `make_failed`. The Apple
toolchain is used on macOS whenever the framework root has `bin/build-apple`;
other framework roots keep `make`.

## `build/eocc`

Template transpiler used by `make`/`boomhauer` pipelines.

Usage:

```text
build/eocc --template-root <dir> --output-dir <dir> [--manifest <file>] [--registry-out <file>] [--logical-prefix <prefix>] <template1.html.eoc> [template2 ...]
```

Behavior:

- Runtime `yield` escapes an unfilled `content` context fallback. Content
  captured from a rendered page by `ALNView` remains raw HTML in the filled slot.
- `--template-root <dir>`: base tree used to compute deterministic logical template paths
- `--output-dir <dir>`: destination root for generated Objective-C files (`<output-dir>/<logical_path>.m`)
- `--manifest <file>`: enable manifest-backed incremental transpilation
 - records `template_path`, `logical_path`, `output_path`, `template_hash`, metadata, and diagnostics
 - unchanged generated outputs are reused when the manifest and output file still match
  - stale generated outputs are removed when templates move or disappear, but only when their validated logical paths resolve to regular files inside the selected `--output-dir`
  - cached `output_path` values cannot authorize deletion outside that directory; a manifest from another template root is ignored and templates are transpiled again
 - stdout switches to `eocc: transpiled <n> templates (reused <n>, removed <n>)`
- `--registry-out <file>`: emit registry source mapping logical template paths to render symbols
 - if neither `--manifest` nor `--registry-out` is supplied, `eocc` writes `<output-dir>/EOCRegistry.m`
 - if `--manifest` is supplied without `--registry-out`, `eocc` skips registry generation and removes a stale default `EOCRegistry.m` if present
- `--logical-prefix <prefix>`: prepend a deterministic logical-path prefix before output-path generation
 - used by Arlen's module template pipeline so module templates register under `modules/<module_id>/...`

Diagnostics behavior:

- syntax/transpile failures return non-zero and emit deterministic location metadata:
 - `eocc: location path=<path> line=<line> column=<column>`
- static composition validation failures return non-zero before code generation:
 - unknown `layout` / `include` / `render` dependencies
 - static composition cycles across layouts/includes/renders
- lint warnings are emitted during successful transpile:
 - `eocc: warning path=<path> line=<line> column=<column> code=<code> message=<message>`
 - current lint codes:
 - `unguarded_include`
 - `slot_without_layout`
 - `unused_slot_fill`
- lint warnings are non-fatal in this phase slice
- sigil local grammar supports:
 - `$identifier`
 - `$identifier(.identifier)*` (dotted keypaths)
- composition directives support:
 - `<%@ layout "layouts/application" %>`
 - `<%@ requires title, rows %>`
 - `<%@ yield %>` / `<%@ yield "sidebar" %>`
 - `<%@ slot "sidebar" %>` ... `<%@ endslot %>`
 - `<%@ include "partials/_row" with @{ ... } %>`
 - `<%@ render "partials/_row" collection:$rows as:"row" empty:"partials/_empty" with @{ ... } %>`

### `arlen config [--env <name>] [--json] [--show-secrets]`

Load and print merged runtime config.

- `--env <name>`: select environment overlay
- `--json`: deterministic pretty JSON output (sorted keys when runtime supports `NSJSONWritingSortedKeys`)
- `--show-secrets`: print secret values as loaded instead of redacting them

By default, secret values print as `[redacted]`, in both text and JSON output.
A string value is redacted when its key contains `secret`, `password`, `token`,
`apiKey` or `connectionString` (case-insensitive), for example
`session.secret`, `auth.bearerSecret`, `storageModule.signingSecret` and
`database.connectionString`. Keys that describe a secret rather than hold one
keep their values: names ending in `EnvironmentKey`, `Endpoint`, `URL`, `Path`,
`Seconds`, `TTL`, `Enabled` and similar. Passwords inside other values are
masked too: `postgres://user:pass@host/db` prints as
`postgres://user:[redacted]@host/db`, and `password=...` in a keyword DSN
prints as `password=[redacted]`. Numbers, booleans, empty strings and the JSON
shape are unchanged. `propane` reads the config with `--json --show-secrets`.

### `arlen webpush <generate-keys|public-key> [--json]`

VAPID keys for the notifications module's Web Push channel. No app or build is
required.

- `generate-keys`: create a P-256 key pair and print it as
  `ARLEN_WEBPUSH_VAPID_PUBLIC_KEY=` / `ARLEN_WEBPUSH_VAPID_PRIVATE_KEY=` lines for
  the server environment. `--json` prints `{"privateKey": ..., "publicKey": ...}`.
- `public-key [--stdin]`: print the public key (the browser
  `applicationServerKey`) for `ARLEN_WEBPUSH_VAPID_PRIVATE_KEY`, or for a private
  key piped on stdin with `--stdin`. Private keys are never accepted as
  arguments, which would leave them in shell history and process listings.
  `--json` prints `{"publicKey": ...}`.

Keys are base64url without padding: a 65-byte uncompressed public point and a
32-byte private scalar. Exit status is `0` on success, `1` for an unusable key,
and `2` for usage errors or a missing key. See
[Notifications Module: Web Push](NOTIFICATIONS_MODULE.md#web-push).

## `boomhauer` Script (`bin/boomhauer`)

The HTTP runtime transmits repeated response headers as separate lines, including
multiple cookies on GET and HEAD responses. See [Response Headers](RESPONSE_HEADERS.md)
for the append API, session middleware behavior, and framing restrictions.

Usage:

```text
boomhauer [options]
```

Behavior:

- if run inside app root (`config/app.plist` plus `src/main.m` or `app_lite.m`), compiles and runs that app
- app-root builds are cached at `.boomhauer/build/boomhauer-app` with a persistent fingerprint
- unchanged app-root build inputs skip template transpile/clang on subsequent `--no-watch` / `--prepare-only` launches
- failed app-root `--prepare-only` / `--print-routes` runs preserve the underlying non-zero build status and surface `.boomhauer/last_build_error.log` before exiting
- if an external `ARLEN_FRAMEWORK_ROOT` points at cached ASan/UBSan framework artifacts, `boomhauer` forces a clean framework rebuild before app linking and otherwise emits an explicit compatibility diagnostic
- watch mode restarts on config/public changes without forcing a rebuild when the cached app binary is still current
- watch mode builds the fallback framework error server only when it needs to serve a build-failure page
- current build fingerprint covers app `src/`, `templates/`, `app_lite.m`, framework `src/`, framework `GNUmakefile`, `tools/eocc.m`, and compile toggles `ARLEN_ENABLE_YYJSON` / `ARLEN_ENABLE_LLHTTP`
- compile path enforces `-fobjc-arc` for app/framework/generated Objective-C sources
- repository build pipeline enforces ARC across first-party Objective-C compile paths (GNUmakefile + boomhauer)
- `EXTRA_OBJC_FLAGS` may add flags (for example sanitizers) but may not include `-fno-objc-arc`
- repository build artifacts are invalidated when compile toggles or `EXTRA_OBJC_FLAGS` change so sanitizer-built tools are not reused in normal lanes
- defaults to watch mode
- in app-root watch mode, build failures are captured and rendered as development diagnostics
- fallback build-error responses include last-failure timestamp, recovery hint, no-store cache headers, and browser auto-refresh metadata
- watch mode retries failed builds automatically (`ARLEN_BOOMHAUER_BUILD_ERROR_RETRY_SECONDS`, default `2`) even when no additional watched-file fingerprint change is observed
- concurrent HTTP sessions are bounded by `runtimeLimits.maxConcurrentHTTPSessions` (default `256`)
- websocket session upgrades are bounded by `runtimeLimits.maxConcurrentWebSocketSessions` (default `256`)
- server-sent event streams are bounded by `runtimeLimits.maxConcurrentSSESessions` (default `256`)
- open websocket sessions and event streams run on their own threads and do not hold a request worker
- requests run on `runtimeLimits.maxConcurrentHTTPWorkers` worker threads (default `8`). An idle keep-alive connection releases its worker after `runtimeLimits.keepAliveParkAfterMilliseconds` (default `5`) and is picked up again when its next request arrives (see `docs/CONFIGURATION_REFERENCE.md`)
- request dispatch mode is controlled by `requestDispatchMode` (`concurrent` default)
 - `serialized` mode keeps dispatch execution deterministic while still honoring HTTP keep-alive negotiation
- HTTP session limit violations return deterministic overload diagnostics:
 - status `503 Service Unavailable`
 - header `Retry-After: 1`
 - header `X-Arlen-Backpressure-Reason: http_session_limit`
- HTTP worker queue overflow returns deterministic overload diagnostics:
 - status `503 Service Unavailable`
 - header `Retry-After: 1`
 - header `X-Arlen-Backpressure-Reason: http_worker_queue_full`
- websocket backpressure limit violations return deterministic overload diagnostics:
 - status `503 Service Unavailable`
 - header `Retry-After: 1`
 - header `X-Arlen-Backpressure-Reason: websocket_session_limit`
- server-sent event stream limit violations return deterministic overload diagnostics:
 - status `503 Service Unavailable`
 - header `Retry-After: 1`
 - header `X-Arlen-Backpressure-Reason: sse_session_limit`
- realtime channel subscription cap violations return deterministic overload diagnostics:
 - status `503 Service Unavailable`
 - header `Retry-After: 1`
 - header `X-Arlen-Backpressure-Reason: realtime_channel_subscriber_limit`
- realtime global subscription cap violations return deterministic overload diagnostics:
 - status `503 Service Unavailable`
 - header `Retry-After: 1`
 - header `X-Arlen-Backpressure-Reason: realtime_total_subscriber_limit`
- security misconfiguration now fails startup deterministically:
 - missing `session.secret` when `session.enabled=YES`
 - weak `session.secret` values (minimum 32 characters required when `session.enabled=YES`)
 - weak `auth.bearerSecret` values (minimum 32 characters required when `auth.enabled=YES`)
 - outside `development`/`test`, placeholder or published example values for
 `session.secret` or `auth.bearerSecret` (containing `replace-with`,
 `change-me`, `changeme`, `change_me` or `0123456789ab`, or a secret committed
 in the Arlen repository); generate one with `openssl rand -hex 32`
 - `csrf.enabled=YES` without session middleware
 - the `auth` module with `session.enabled=YES` and `csrf.enabled=NO` (unless `authModule.allowWithoutCSRF=YES`); an unset `csrf.enabled` follows `session.enabled`
 - query-string CSRF fallback is disabled by default; opt in with `ARLEN_CSRF_ALLOW_QUERY_FALLBACK=1`
- when `webSocket.allowedOrigins` is configured, websocket upgrades require a matching `Origin` header or return `403`
- the legacy HTTP parser backend rejects duplicate `Content-Length` headers and all `Transfer-Encoding` requests
- session middleware stores cookies as encrypted and authenticated tokens by default
- session middleware added after app initialization runs before route policy
  middleware; when added before auth module registration, auth session refresh
  uses the decoded cookie before route authorization
- route-level auth assurance can be configured with `configureAuthAssuranceForRouteNamed:minimumAuthAssuranceLevel:maximumAuthenticationAgeSeconds:stepUpPath:error:`
- assurance and authentication-age limits apply to compiled fast routes; path-prefix policies apply to the dispatched route path even when the URL includes a format suffix
- browser requests that fail an auth-assurance requirement return `302` to the configured step-up path with:
 - header `X-Arlen-Step-Up-Required: 1`
 - query params `reason=step_up_required` and `return_to=<original path>`
- JSON/API requests that fail an auth-assurance requirement return structured `403 step_up_required`
- Public helper surface:
 - `ALNAuthSession`
 - `ALNTOTP`
 - `ALNRecoveryCodes`
 - `ALNWebAuthn`
 - `ALNOIDCClient`
 - `ALNAuthProviderPresets`
 - `ALNAuthProviderSessionBridge`
- `make phase12-confidence` runs the auth confidence gate and writes artifacts under `build/release_confidence/phase12`
- forwarded proxy headers are honored only when the peer IP matches `trustedProxyCIDRs`
 - the effective client address (used by the rate limiter) is the right-most `X-Forwarded-For` hop that is not in `trustedProxyCIDRs`; hops to its left are client-supplied and ignored, and an unreadable chain leaves the proxy's own address
 - specifying `trustedProxyCIDRs` alone enables forwarded-header handling
 - `trustedProxy=YES` remains as a compatibility toggle and seeds a loopback CIDR allowlist when no explicit CIDRs are configured
 - `edge` profile defaults `trustedProxyCIDRs` to `127.0.0.1/32`
- text logger output escapes newline/tab/control characters in text mode
- filesystem job/mail/attachment adapters enforce private `0700` directories and `0600` files; filesystem attachment IDs must be framework-generated `att-<32 hex>` values
- route compile validation now fails startup deterministically when enabled (`routing.compileOnStart=YES`):
 - invalid action/guard signatures
 - invalid route schema transformer/type readiness
- request responses emit correlation/trace headers by default:
 - `X-Request-Id`
 - `X-Correlation-Id`
 - disable request/correlation headers with `ARLEN_RESPONSE_IDENTITY_HEADERS_ENABLED=0`
 - `X-Trace-Id` + `traceparent` (when trace propagation is enabled)
- built-in health/readiness probes support JSON signal payloads when requested:
 - `GET /healthz` with `Accept: application/json` (or `?format=json`)
 - `GET /readyz` with `Accept: application/json` (or `?format=json`)
 - reserved operability endpoints (`/healthz`, `/readyz`, `/livez`, `/metrics`, `/clusterz`) are resolved ahead of app routes
 - strict readiness (`503 not_ready` before startup) can be enabled with `ARLEN_READINESS_REQUIRES_STARTUP=1`
 - quorum-gated readiness in cluster mode can be enabled with `ARLEN_READINESS_REQUIRES_CLUSTER_QUORUM=1`
- distributed runtime diagnostics include:
 - `GET /clusterz` quorum and coordination capability-matrix payload
 - response headers `X-Arlen-Cluster-Status`, `X-Arlen-Cluster-Observed-Nodes`, and `X-Arlen-Cluster-Expected-Nodes` (when `cluster.enabled=YES` and `cluster.emitHeaders=YES`)
- built-in observability/API docs endpoints are available when enabled:
 - `/metrics` (anonymous unless `ARLEN_OPERABILITY_TOKEN` or `ARLEN_OPERABILITY_LOOPBACK_ONLY=1` is set)
 - `/clusterz` (same restriction as `/metrics`)
 - `/openapi.json`
 - `/openapi` (interactive explorer by default)
 - `/openapi/viewer` (lightweight fallback viewer)
 - `/openapi/swagger` (self-hosted swagger-style docs UI)
 - `/openapi/assets/*` (CSS/JS for the docs UI pages; same-origin so the default CSP allows them)
 - `/arlen/dev-error.css` (stylesheet for the development exception page)
- built- sample realtime/composition routes:
 - `/ws/echo`
 - `/ws/channel/:channel`
 - `/sse/ticker`
 - mounted app sample at `/embedded/*`
   Parent `security.routePolicies` path prefixes are checked on the original
   `/embedded/*` path before forwarding. A parent `requireAuth` policy uses the
   parent's session, and source IP rules use the original peer.
- built- sample ecosystem-service routes:
 - `/services/cache`
 - `/services/jobs`
 - `/services/i18n`
 - `/services/mail`
 - `/services/attachments`

Options:

- `--watch` (default)
- `--no-watch`
- `--once`
- `--prepare-only`
- `--help` / `-h`

Environment:

- `ARLEN_APP_ROOT`
- `ARLEN_FRAMEWORK_ROOT`
- `ARLEN_SECURITY_PROFILE` (`balanced`, `strict`, or `edge`; legacy `MOJOOBJC_SECURITY_PROFILE` also accepted)
- `ARLEN_TRUSTED_PROXY` (legacy compatibility toggle for forwarded-header handling; when set to `1` with no explicit CIDRs, Arlen falls back to `127.0.0.1/32`; legacy `MOJOOBJC_TRUSTED_PROXY` also accepted)
- `ARLEN_TRUSTED_PROXY_CIDRS` (comma-separated IPv4 or IPv6 CIDR allowlist for trusted reverse proxies; setting this list alone enables forwarded-header handling; legacy `MOJOOBJC_TRUSTED_PROXY_CIDRS` also accepted)
- `ARLEN_MAX_HTTP_SESSIONS` (runtime HTTP session limit; legacy `MOJOOBJC_MAX_HTTP_SESSIONS` also accepted)
- `ARLEN_REQUEST_HEAD_TIMEOUT_SECONDS` (default `15`; total seconds to finish sending a request head, counted from accept for a connection's first request and from the first byte afterwards, else `408`; `0` disables; overrides `requestLimits.requestHeadTimeoutSeconds`)
- `ARLEN_REQUEST_BODY_TIMEOUT_SECONDS` (default `300`; total seconds to send a request body after its head, else `408`; `0` disables; overrides `requestLimits.requestBodyTimeoutSeconds`)
- `ARLEN_REQUEST_BODY_MIN_BYTES_PER_SECOND` (default `1024`; minimum average body rate after the grace period, else `408`; `0` disables; overrides `requestLimits.requestBodyMinBytesPerSecond`)
- `ARLEN_REQUEST_BODY_MIN_RATE_GRACE_SECONDS` (default `10`; seconds before the minimum body rate applies; overrides `requestLimits.requestBodyMinRateGraceSeconds`)
- `ARLEN_MAX_WEBSOCKET_SESSIONS` (runtime websocket session limit; legacy `MOJOOBJC_MAX_WEBSOCKET_SESSIONS` also accepted)
- `ARLEN_MAX_SSE_SESSIONS` (runtime server-sent event stream limit)
- `ARLEN_WEBSOCKET_ALLOWED_ORIGINS` (comma-separated websocket `Origin` allowlist; normalized to scheme/host/port; legacy `MOJOOBJC_WEBSOCKET_ALLOWED_ORIGINS` also accepted)
- `ARLEN_MAX_HTTP_WORKERS` (runtime HTTP worker pool size; legacy `MOJOOBJC_MAX_HTTP_WORKERS` also accepted)
- `ARLEN_WEBSOCKET_PING_INTERVAL_SECONDS` (`runtimeLimits.webSocketPingIntervalSeconds`; idle WebSocket ping interval, `0` disables)
- `ARLEN_MAX_QUEUED_HTTP_CONNECTIONS` (runtime HTTP worker queue depth; legacy `MOJOOBJC_MAX_QUEUED_HTTP_CONNECTIONS` also accepted)
- `ARLEN_MAX_REALTIME_SUBSCRIBERS` (runtime global realtime subscriber cap; legacy `MOJOOBJC_MAX_REALTIME_SUBSCRIBERS` also accepted)
- `ARLEN_MAX_REALTIME_SUBSCRIBERS_PER_CHANNEL` (runtime per-channel realtime subscriber cap; legacy `MOJOOBJC_MAX_REALTIME_SUBSCRIBERS_PER_CHANNEL` also accepted)
- `ARLEN_REQUEST_DISPATCH_MODE` (`concurrent` or `serialized`; defaults to `concurrent`; legacy `MOJOOBJC_REQUEST_DISPATCH_MODE` also accepted)
- `ARLEN_HTTP_PARSER_BACKEND` (`llhttp` default when compiled in; `legacy` fallback/override)
- `ARLEN_ENABLE_YYJSON` (compile-time toggle for app-root builds via `bin/boomhauer`; `1` default, set `0` to compile without yyjson)
- `ARLEN_ENABLE_LLHTTP` (compile-time toggle for app-root builds via `bin/boomhauer`; `1` default, set `0` to compile without llhttp)
- `ARLEN_BOOMHAUER_BUILD_ERROR_RETRY_SECONDS` (watch-mode fallback retry cadence in seconds; default `2`; set `0` to disable automatic retry)
- `ARLEN_BOOMHAUER_BUILD_ERROR_AUTO_REFRESH_SECONDS` (fallback HTML auto-refresh cadence in seconds; default `3`; set `0` to disable automatic refresh)
- `ARLEN_BOOMHAUER_BUILD_ERROR_RECOVERY_HINT` (optional custom recovery text shown on the fallback HTML page and JSON diagnostics; compile failures keep Clang-style color highlighting in the browser page while JSON stays plain-text-safe)
- `ARLEN_TRACE_PROPAGATION_ENABLED` (default `1`; legacy `MOJOOBJC_TRACE_PROPAGATION_ENABLED` also accepted)
- `ARLEN_RESPONSE_IDENTITY_HEADERS_ENABLED` (default `1`; disables `X-Request-Id`/`X-Correlation-Id` emission when set to `0`; legacy `MOJOOBJC_RESPONSE_IDENTITY_HEADERS_ENABLED` also accepted)
- `ARLEN_METRICS_ENABLED` (default `1`; disables hot-path metrics writes when set to `0`; legacy `MOJOOBJC_METRICS_ENABLED` also accepted)
- `ARLEN_HEALTH_DETAILS_ENABLED` (default `1`; legacy `MOJOOBJC_HEALTH_DETAILS_ENABLED` also accepted)
- `ARLEN_OPERABILITY_TOKEN` (unset by default; when set, `/metrics` and `/clusterz` require `Authorization: Bearer <token>`; overrides `observability.operabilityToken`)
- `ARLEN_OPERABILITY_LOOPBACK_ONLY` (default `0`; when `1`, `/metrics` and `/clusterz` answer only direct loopback requests; overrides `observability.operabilityLoopbackOnly`)
- `ARLEN_OPERABILITY_ANONYMOUS` (default `0`; when `1`, production serves `/metrics` and `/clusterz` to anonymous requests instead of `404` while neither of the two settings above is set; overrides `observability.operabilityAnonymous`)
- `ARLEN_READINESS_REQUIRES_STARTUP` (default `0`; legacy `MOJOOBJC_READINESS_REQUIRES_STARTUP` also accepted)
- `ARLEN_READINESS_REQUIRES_CLUSTER_QUORUM` (default `0`; legacy `MOJOOBJC_READINESS_REQUIRES_CLUSTER_QUORUM` also accepted)
- `ARLEN_CLUSTER_OBSERVED_NODES` (defaults to expected nodes; legacy `MOJOOBJC_CLUSTER_OBSERVED_NODES` also accepted)
- `ARLEN_ROUTING_COMPILE_ON_START` (default `1`; legacy `MOJOOBJC_ROUTING_COMPILE_ON_START` also accepted)
- `ARLEN_ROUTING_ROUTE_COMPILE_WARNINGS_AS_ERRORS` (default `0`; legacy `MOJOOBJC_ROUTING_ROUTE_COMPILE_WARNINGS_AS_ERRORS` also accepted)

## `jobs-worker` Script (`bin/jobs-worker`)

Usage:

```text
jobs-worker [options]
```

Behavior:

- compiles the current app root through `bin/boomhauer --no-watch --prepare-only`
- if that prepare step fails, exits with the same non-zero status and points at `.boomhauer/last_build_error.log`
- launches `.boomhauer/build/boomhauer-app` in first-party jobs-worker mode
- compiled app binaries now honor `ARLEN_APP_ROOT`, so `arlen jobs worker`, `bin/jobs-worker`, and `propane` all resolve the correct config/public roots even when invoked from the framework checkout

The generic worker drains a per-job autorelease pool before the next attempt,
including within one `--limit` batch. Completion results, summaries and fatal
errors survive pool drainage. Long handlers still need their own per-page or
per-item pools; see [Job Worker Runtime Contract](ECOSYSTEM_SERVICES.md#12-optional-job-worker-runtime-contract).

Options:

- `--env <name>`
- `--app-root <path>`
- `--framework-root <path>`
- `--once`
- `--limit <n>`
- `--poll-interval-seconds <seconds>`
- `--run-scheduler`
- `--scheduler-interval-seconds <seconds>`
- `--help` / `-h`

Environment:

- `ARLEN_APP_ROOT`
- `ARLEN_FRAMEWORK_ROOT`

## `propane` Script (`bin/propane`)

`propane` passes merged configuration to its Python parser through an inherited
file descriptor, keeping configuration secrets out of the parser process arguments.

Descriptor samples that disappear as workers exit do not terminate the manager;
startup failures still use the configured retry policy and exit status `3`.

Usage:

```text
propane [options] [-- worker-args]
```

Behavior:

- in app-root mode, runs `bin/boomhauer --no-watch --prepare-only` before launching workers
- if that prepare step fails, exits with the same non-zero status and points at `.boomhauer/last_build_error.log`
- worker startup failures (a worker that exits before serving, e.g. a module
  that fails to load) are printed once per distinct error, respawned with
  exponential backoff up to the `respawnBackoffMaxMs` propane accessory, and
  after `startupFailureLimit` consecutive startup failures (propane
  accessory, default `5`) propane exits with status `3`; see
  [Propane](PROPANE.md#propane-accessories)
- on macOS, a worker exiting during an `lsof` FD-pressure sample is reaped
  normally; the failed sample does not end the manager before startup-failure
  backoff and the configured limit are applied

Core options:

- `--workers <n>`
- `--host <addr>`
- `--port <port>`
- `--env <name>`
- `--pid-file <path>`
- `--graceful-shutdown-seconds <n>`
- `--respawn-delay-ms <n>`
- `--reload-overlap-seconds <n>`
- `--listen-backlog <n>`
- `--connection-timeout-seconds <n>`
- `--cluster-enabled`
- `--cluster-name <name>`
- `--cluster-node-id <id>`
- `--cluster-expected-nodes <n>`
- `--job-worker-cmd <command>`
- `--job-worker-count <n>`
- `--job-worker-respawn-delay-ms <n>`
- `--worker-fd-warn-percent <n>`
- `--worker-fd-critical-percent <n>`
- `--worker-fd-retire-percent <n>`
- `--worker-fd-retire-count <n>`
- `--worker-fd-check-seconds <n>`
- `--no-respawn`

Async worker environment fallbacks:

- `ARLEN_PROPANE_JOB_WORKER_COMMAND`
- `ARLEN_PROPANE_JOB_WORKER_COUNT`
- `ARLEN_PROPANE_JOB_WORKER_RESPAWN_DELAY_MS`
- `ARLEN_PROPANE_WORKER_FD_WARN_PERCENT`
- `ARLEN_PROPANE_WORKER_FD_CRITICAL_PERCENT`
- `ARLEN_PROPANE_WORKER_FD_RETIRE_PERCENT`
- `ARLEN_PROPANE_WORKER_FD_RETIRE_COUNT`
- `ARLEN_PROPANE_WORKER_FD_CHECK_SECONDS`
- `ARLEN_PROPANE_LIFECYCLE_LOG` (optional file path for structured lifecycle diagnostics)
- `ARLEN_CLUSTER_ENABLED`
- `ARLEN_CLUSTER_NAME`
- `ARLEN_CLUSTER_NODE_ID`
- `ARLEN_CLUSTER_EXPECTED_NODES`
- `ARLEN_CLUSTER_OBSERVED_NODES`
- `ARLEN_REQUEST_DISPATCH_MODE` (`concurrent` by default in workers)

Signals:

- `TERM` / `INT`: graceful shutdown
- `HUP`: rolling worker reload

Lifecycle diagnostics:

- stdout emits deterministic lines prefixed with `propane:lifecycle`
- line contract: `event=<name> manager_pid=<pid> key=value ...`
- worker churn fields include stable `status`, `exit_reason`, `restart_action`, and `reason`
- Linux worker FD-pressure events include `worker_fd_pressure_warning`,
 `worker_fd_pressure_critical`, and `worker_fd_pressure_retire_requested`
- request FD-delta debugging is available with `ARLEN_FD_DELTA_DEBUG=1` and
 `ARLEN_FD_DELTA_WARN=<n>`; keep it disabled except during diagnostics

## Other Helper Scripts and Build Targets

- `bin/test`: run test suite (`make test`)
- `bin/tech-demo`: run technology demo app
- `bin/dev`: alias for `bin/boomhauer`
- `bin/jobs-worker`: build current app and run the first-party jobs worker loop
- `make build-tests`: build unit + integration bundles through the incremental
 object/archive/template graph without running XCTest
- `make test-unit` / `make test-integration`: run XCTest bundles with repo-local GNUstep defaults home (`.gnustep-home`)
 - default to the vendored runner at `vendor/tools-xctest/obj/xctest` (a
 tagged release of the maintained fork `danjboyd/tools-xctest`); test bundles
 compile and link against the same vendored `libXCTest`
 - honor `ARLEN_USE_VENDORED_XCTEST=0` to fall back to the system `xctest`
 - honor `ARLEN_XCTEST` as the runner override
 - honor `ARLEN_XCTEST_LD_LIBRARY_PATH` when the selected runner needs a non-system `libXCTest`
 - enforce a per-test time limit of `ARLEN_TEST_TIMEOUT` seconds (default `300`, `0` disables; optional `ARLEN_TEST_TIMEOUT_MAX` caps tests that raise their own allowance)
 - write a JUnit report per run to `ARLEN_TEST_RESULTS_DIR` (default `test-results`; `ARLEN_TEST_JUNIT=0` disables), with failing tests' attachments beside it
 - pass these runner options only with the vendored runner, or when `ARLEN_XCTEST_CI_ARGS=1` says the selected runner supports them
- `make test-unit-filter` / `make test-integration-filter`: focused XCTest reruns using `TEST=TestClass[/testMethod]` and optional `SKIP_TEST=TestClass[/testMethod]`
 - flake hunting, with these and every other XCTest target: `ITERATIONS=<n>` runs each selected test n times, and `UNTIL_FAILURE=1` repeats each test until it fails (at most `ITERATIONS`, or 100); both need the vendored runner (or `ARLEN_XCTEST_CI_ARGS=1`), and failing tests are never retried
 - a `TEST` that matches no test fails the run (`No tests matched '...'`) rather than passing with nothing run; a `SKIP_TEST` that matches nothing is ignored
 - Arlen prepends the bundle target name automatically, so you do not include `ArlenUnitTests/` or `ArlenIntegrationTests/` in `TEST`
 - use the vendored runner by default so Apple-style `-only-testing`
 / `-skip-testing` arguments work regardless of the host's packaged `xctest`
 - example: `make test-unit-filter TEST=RuntimeTests/testRenderAndIncludeNormalizeUnsuffixedTemplateReferences`
- `make test-inventory`: list the tests the unit and integration bundles discover (`xctest -list-tests`, without running them) into `test-results/inventory/` and compare them with `tests/fixtures/test_inventory/`; fails when a baseline test is no longer discovered or a discovered test is not in the baseline
 - requires the vendored runner (`ARLEN_USE_VENDORED_XCTEST=1`, the default on Linux)
- `make update-test-inventory`: rewrite `tests/fixtures/test_inventory/` from the current bundles after intended test additions, removals, or renames
- `make ci-durable-jobs`: isolated PostgreSQL/XCTest acceptance for concurrency, leases, crash/outage recovery, transactional enqueue, and durable results
- `make phase20-sql-builder-tests` / `make phase20-schema-tests` / `make phase20-routing-tests`: focused pure-unit lanes that do not depend on `-only-testing`
- `make phase20-postgres-live-tests` / `make phase20-mssql-live-tests`: focused live-backend lanes with explicit DSN/transport requirement logging
- `make phase20-focused`: run the full focused lane set without relying on stock `xctest -only-testing`
- `make phase21-template-tests`: focused template parser/codegen/security/regression bundle
- `make phase26-orm-tests`: full ORM regression bundle
- `make phase26-orm-unit`: SQL ORM runtime lane
 - if `ARLEN_PG_TEST_DSN` is set, this lane also runs the live PostgreSQL
 generated-primary-key hydration regression
- `make phase26-orm-generated`: descriptor/codegen/history lane
- `make phase26-orm-integration`: Dataverse ORM lane
- `make phase26-orm-backend-parity`: backend capability and integration seam lane
- `make phase26-orm-perf`: deterministic ORM perf smoke tool writing `build/release_confidence/phase26/perf/perf_smoke.json`
- `make phase26-orm-live`: optional live Dataverse ORM descriptor smoke lane
- `make phase26-confidence`: run the full ORM confidence pack and regenerate artifacts under `build/release_confidence/phase26`
- `make phase21-protocol-tests`: raw protocol corpus replay across the configured parser backends
- `make phase21-generated-app-tests`: curated generated-app/module/config matrix for first-user flows
- `make phase21-focused`: run the full focused lane set
- `make phase21-confidence`: rerun the focused lanes and regenerate artifacts under `build/release_confidence/phase21`
- `tools/ci/run_phase21_focused.sh`: explicit focused lane runner for template, protocol, and generated-app coverage
- `tools/ci/run_phase21_protocol_corpus.sh`: explicit raw protocol corpus gate entrypoint
 - `ARLEN_PHASE21_PROTOCOL_BACKENDS=llhttp` narrows replay to one parser backend
 - `ARLEN_PHASE21_PROTOCOL_CASES=case_a,case_b` reruns only selected checked-in protocol cases
- `tools/ci/phase21_protocol_replay.py`: replay one checked-in protocol case or one saved raw request
 - example checked-in case: `python3 tools/ci/phase21_protocol_replay.py --case websocket_invalid_key --backends llhttp --output-dir build/release_confidence/phase21/protocol_replay`
 - example saved seed: `python3 tools/ci/phase21_protocol_replay.py --raw-request tests/fixtures/protocol/fuzz_seeds/websocket_invalid_key_seed.http --expected-status 400 --case-id websocket_invalid_key_seed --backends llhttp`
- `tools/ci/run_phase21_generated_app_matrix.sh`: explicit generated-app matrix entrypoint
- `make browser-error-audit`: run the dedicated browser error audit bundle and generate a review gallery at `build/browser-error-audit/index.html`
 - captures representative build/runtime/browser error scenarios into browsable HTML artifacts
 - preserves raw responses plus wrapped review pages so plain-text/JSON browser fallbacks are easy to inspect
- `make ci-perf-smoke`: run the lighter standalone macro perf smoke lane for the checked-in `default` and `template_heavy` profiles and archive artifacts under `build/perf/ci_smoke`
 - intended for local/manual perf triage; `make ci-quality` already covers the broader multi-profile macro perf matrix in CI
- `make ci-quality`: run unit + integration + multi-profile perf quality gate plus runtime concurrency, JSON abstraction/performance gates, and fault-injection checks
- Linux sanitizer gates require clang’s shared sanitizer runtime for both XCTest bundles and child executables; they preserve unrelated caller preloads and verify parent/child ASan and UBSan detection before running suites.
- `make ci-sanitizers`: run the ASan/UBSan sanitizer matrix (unit, runtime probe, backend parity, fault injection, soak, chaos restart, static analysis) and generate artifacts under `build/release_confidence/phase10m/sanitizers`
- `make ci-soak`: run the long-run soak lane with health traffic, validated `fileBodyPath` responses, restart checks, and `/proc` FD target sampling including `/dev/null` drift
- `make ci-fd-regression`: run the opt-in FD regression evidence lane, preserving soak artifacts plus an FD summary under `build/release_confidence/phase38/fd_regression`
- `make ci-chaos-restart`: run the `propane` chaos/restart lane against the tech demo, warming the app build before manager startup with app-root-compatible framework flags and retaining manager stdout/stderr plus lifecycle artifacts under `build/release_confidence/phase10m/chaos_restart`
- `make ci-fault-injection`: run the runtime seam fault-injection matrix and generate artifacts under `build/release_confidence/phase9i`
- `make ci-release-certification`: run enterprise release checklist and generate certification artifacts under `build/release_confidence/phase9j`
- `make ci-json-abstraction`: fail when runtime sources bypass `ALNJSONSerialization`
- `make ci-json-perf`: run JSON backend microbenchmark gate and generate artifacts under `build/release_confidence/phase10e`
- `make ci-dispatch-perf`: run dispatch invocation benchmark gate and generate artifacts under `build/release_confidence/phase10g`
- `make ci-http-parse-perf`: run HTTP parser benchmark gate and generate artifacts under `build/release_confidence/phase10h`
- `make ci-phase11-protocol-adversarial`: run the hostile protocol corpus and generate artifacts under `build/release_confidence/phase11/protocol_adversarial`
- `make ci-phase11-fuzz`: run the deterministic protocol mutation harness and generate artifacts under `build/release_confidence/phase11/protocol_fuzz`
- `make ci-phase11-live-adversarial`: run the mixed hostile HTTP/websocket probe and generate artifacts under `build/release_confidence/phase11/live_adversarial`
- `make ci-phase11-sanitizers`: run the ASan/UBSan hostile-traffic matrix and generate artifacts under `build/release_confidence/phase11/sanitizers`
- `make ci-phase11`: run the full hostile-traffic confidence pack (protocol corpus + fuzz + live probe + sanitizer matrix)
- `make phase5e-confidence`: generate release confidence artifacts in `build/release_confidence/phase5e`
- `make phase14-confidence`: run the module confidence gate and generate artifacts in `build/release_confidence/phase14`
- `make phase15-confidence`: run the auth UI confidence gate and generate artifacts in `build/release_confidence/phase15`
- `make phase16-confidence`: run the module-maturity confidence gate and generate artifacts in `build/release_confidence/phase16`
- `make phase19-confidence`: run the incremental build-graph confidence gate and generate artifacts in `build/release_confidence/phase19`
- `make phase20-confidence`: generate reflection/type-codec/backend-tier confidence artifacts in `build/release_confidence/phase20`
- `tools/ci/run_phase30_confidence.sh`: run the Apple baseline confidence gate and generate artifacts in `build/release_confidence/phase30`
- `tools/ci/run_phase20_focused.sh`: explicit focused lane runner for builder/schema/routing plus PostgreSQL/MSSQL live coverage
- `tools/ci/run_linux_quality_gate.sh`: explicit data-layer CI gate entrypoint
- `tools/ci/run_phase5e_sanitizers.sh`: explicit sanitizer CI gate entrypoint
 - remains the explicit sanitizer blocking lane for ASan/UBSan unit + runtime/data-layer checks plus sanitizer confidence artifact generation under `build/release_confidence/phase9h`
 - set `ARLEN_SANITIZER_INCLUDE_INTEGRATION=1` to include full integration suite (default is `0`)
 - set `ARLEN_SANITIZER_INCLUDE_TSAN=1` to run TSAN experimental lane (non-blocking)
- `tools/ci/run_phase5e_tsan_experimental.sh`: execute TSAN experimental lane directly and retain artifacts in `build/sanitizers/tsan`
- `tools/ci/run_phase9i_fault_injection.sh`: explicit fault-injection gate entrypoint
 - `ARLEN_PHASE9I_SEED` controls replay seed (default `9011`)
 - `ARLEN_PHASE9I_ITERS` controls iterations per mode (default `1`)
 - `ARLEN_PHASE9I_MODES` selects modes (`concurrent,serialized` by default)
 - `ARLEN_PHASE9I_SCENARIOS` selects optional scenario subset (comma-separated)
 - `ARLEN_PHASE9I_OUTPUT_DIR` overrides artifact output directory
- `tools/ci/run_release_certification.sh`: explicit release-certification gate entrypoint
 - `ARLEN_PHASE9J_RELEASE_ID` sets the release-candidate id in generated pack metadata
 - `ARLEN_PHASE9J_OUTPUT_DIR` overrides artifact output directory
 - `ARLEN_PHASE9J_SKIP_GATES=1` skips gate execution and regenerates certification from existing artifacts
 - `ARLEN_PHASE9J_ALLOW_INCOMPLETE=1` emits an incomplete pack without failing the command
 - the default gate starts from `make clean`; unit-test prerequisites include
 `build/arlen` so CLI regressions run against a freshly built tool
- `tools/ci/run_perf_smoke.sh`: explicit macro perf-smoke entrypoint used by `make ci-perf-smoke`
 - kept standalone because the self-hosted quality workflow already runs the fuller macro perf matrix
 - `ARLEN_PERF_SMOKE_PROFILES` selects the checked-in macro perf profiles to gate (default `default,template_heavy`)
 - `ARLEN_PERF_SMOKE_REQUESTS` overrides requests per scenario (default `120`)
 - `ARLEN_PERF_SMOKE_REPEATS` overrides median-aggregation repeats (default `3`)
 - `ARLEN_PERF_SMOKE_OUTPUT_DIR` overrides the artifact output directory
 - `ARLEN_PERF_SMOKE_SKIP_BUILD=1` reuses already-built binaries across profiles
- `tools/ci/run_phase10e_json_performance.sh`: explicit JSON backend performance gate entrypoint
 - `ARLEN_PHASE10E_ITERATIONS` controls benchmark iterations (default `1500`)
 - `ARLEN_PHASE10E_WARMUP` controls warmup iterations (default `200`)
 - `ARLEN_PHASE10E_ROUNDS` controls median-aggregation benchmark rounds (default `3`)
 - `ARLEN_PHASE10E_OUTPUT_DIR` overrides artifact output directory
 - `ARLEN_PHASE10E_FIXTURES_DIR` overrides fixture corpus directory
 - `ARLEN_PHASE10E_THRESHOLDS` overrides threshold policy fixture path
- `tools/ci/run_phase10g_dispatch_performance.sh`: explicit dispatch benchmark gate entrypoint
 - `ARLEN_PHASE10G_ITERATIONS` controls benchmark iterations (default `50000`)
 - `ARLEN_PHASE10G_WARMUP` controls warmup iterations (default `5000`)
 - `ARLEN_PHASE10G_ROUNDS` controls median-aggregation benchmark rounds (default `3`)
 - `ARLEN_PHASE10G_OUTPUT_DIR` overrides artifact output directory
 - `ARLEN_PHASE10G_THRESHOLDS` overrides threshold policy fixture path
- `tools/ci/run_phase10h_http_parse_performance.sh`: explicit HTTP parser benchmark gate entrypoint
 - `ARLEN_PHASE10H_ITERATIONS` controls benchmark iterations (default `1500`)
 - `ARLEN_PHASE10H_WARMUP` controls warmup iterations (default `200`)
 - `ARLEN_PHASE10H_ROUNDS` controls median-aggregation benchmark rounds (default `5`)
 - `ARLEN_PHASE10H_OUTPUT_DIR` overrides artifact output directory
 - `ARLEN_PHASE10H_FIXTURES_DIR` overrides fixture corpus directory
 - `ARLEN_PHASE10H_THRESHOLDS` overrides threshold policy fixture path
- `tools/ci/run_phase11_protocol_adversarial.sh`: explicit hostile protocol corpus gate entrypoint
 - `ARLEN_PHASE11_PROTOCOL_OUTPUT_DIR` overrides artifact output directory
 - `ARLEN_PHASE11_PROTOCOL_BACKENDS` selects parser backends (default `llhttp,legacy`)
- `tools/ci/run_phase11_protocol_fuzz.sh`: explicit deterministic protocol mutation gate entrypoint
 - `ARLEN_PHASE11_FUZZ_OUTPUT_DIR` overrides artifact output directory
 - `ARLEN_PHASE11_FUZZ_BACKENDS` selects parser backends (default `llhttp,legacy`)
- `tools/ci/run_phase11_live_adversarial.sh`: explicit mixed hostile-traffic probe entrypoint
 - `ARLEN_PHASE11_LIVE_OUTPUT_DIR` overrides artifact output directory
 - `ARLEN_PHASE11_LIVE_MODES` selects dispatch modes (default `serialized,concurrent`)
 - `ARLEN_PHASE11_LIVE_ROUNDS` controls probe rounds (default `2`)
- `tools/ci/run_phase11_sanitizer_matrix.sh`: explicit sanitizer hostile-traffic matrix entrypoint
 - `ARLEN_PHASE11_SANITIZER_OUTPUT_DIR` overrides artifact output directory
 - `ARLEN_PHASE11_SANITIZER_LANES` selects sanitizer lanes
 - threshold policy supports global + fixture-size classes:
 - global: `parse_ops_ratio_min`, `parse_p95_ratio_max`, expected-improvement keys
 - small fixture class: `small_request_bytes_max`, `small_parse_ops_ratio_min`, `small_parse_p95_ratio_max`
 - large fixture class: `large_request_bytes_min`, `large_parse_ops_ratio_min`, `large_parse_p95_ratio_max`
- `make test-data-layer`: build and run standalone `ArlenData` example validation
- `make parity-phaseb`: run Arlen-vs-FastAPI Phase B parity gate for frozen benchmark scenarios (creates report at `build/perf/parity_fastapi_latest.json`)
- `make perf-phasec`: run Phase C benchmark protocol (warmup + concurrency ladder) and write `build/perf/phasec/latest_protocol_report.json`
- `make perf-phased`: run Phase D baseline campaign (parity + Arlen/FastAPI matrix) and write `build/perf/phased/latest_campaign_report.json`
- `make deploy-smoke`: validate deployment runbook with automated release smoke
- `tools/deploy/validate_operability.sh`: validate text/JSON health/readiness/metrics operability contracts against a running server
- `make phase29-confidence`: fail-closed deploy confidence lane covering manifest-backed deploy flows plus reserved operability endpoint regression smoke
- `make windows-confidence`: packaged release/deploy parity lane covering `deploy doctor --base-url`, packaged `jobs-worker --once`, and `.exe` helper fallback checks
- `make phase32-confidence`: target-aware deploy lane covering remote rebuild gating, rollback/status deployment metadata, unsupported-target rejection, and the packaged `propane_handoff` contract
- `tools/deploy/build_release.sh --dry-run --json`: emit deploy release planning payload for coding-agent automation
 - enforces certification manifest by default (`build/release_confidence/phase9j/manifest.json`)
 - enforces JSON performance manifest by default (`build/release_confidence/phase10e/manifest.json`)
 - use `--certification-manifest <path>` to override manifest location
 - use `--json-performance-manifest <path>` to override JSON performance manifest location
 - use `--skip-release-certification` or `--dev` only for explicit non-RC app iteration
 - `--allow-missing-certification` remains available as the compatibility spelling
 - if a configured runtime reload/restart fails after activation, Arlen restores `releases/current` to the previous release when possible and reports `deployment_state=activation_failed`; if restoration is not possible, JSON reports `deployment_state=stale_runtime`
 - use `--runtime-restart-command` / `--runtime-reload-command` or target config keys `runtimeRestartCommand` / `runtimeReloadCommand` for non-interactive systemd wrappers such as `sudo -n systemctl restart ...`
 - after a successful runtime action, health validation polls `/healthz` until `--health-startup-timeout` expires; timeout errors report `deployment_state=activated_health_unverified`
 - packages `app/db/migrations` and the prepared app binary at `app/.boomhauer/build/boomhauer-app` so the documented release migrate and `framework/bin/propane` workflows run from the artifact itself
- `arlen generate frontend <Name> --preset <vanilla-spa|progressive-mpa>`: scaffold frontend starter templates with built-in API wiring examples
- `make ci-docs`: run docs quality gate (API docs regen consistency + roadmap summary consistency + newcomer-doc navigation checks + imported comparative benchmark-contract consistency + release-version consistency + no new sleep-based test waits + HTML artifact/link checks)
- `make ci-benchmark-contracts`: validate the imported lightweight comparative benchmark fixtures under `tests/fixtures/benchmarking/`
- `tools/ci/run_docs_quality.sh`: docs-quality CI entrypoint used by `make ci-docs` and workflow gate
- `tools/ci/check_roadmap_consistency.py`: validates that `README.md`, `docs/STATUS.md`, and historical aggregate/index docs stay aligned with the authoritative per-phase roadmap headers
- `tools/ci/check_docs_navigation.py`: validates newcomer-facing docs sections, key links, and required guide files
- `tools/ci/check_benchmark_contracts.py`: validates the imported comparative benchmark manifests/config contract pack and the source-of-truth bridge notes in `docs/COMPARATIVE_BENCHMARKING.md`
- `tools/ci/check_release_version.py`: validates that `ALNModuleSystemFrameworkVersion`, the latest released section of `docs/RELEASE_NOTES.md`, and (with `--tag`) the release tag all name the same version
- `tools/ci/check_test_sleeps.py`: fails on new `usleep`/`sleep`/`sleepForTimeInterval:`/`runUntilDate:` calls in `tests/` that lack a `// sleep-ok: <reason>` comment, against the per-file counts in `tests/fixtures/testing/test_sleep_baseline.json`; `--update-baseline` lowers those counts after sleeps are converted to `tests/shared/ALNTestWait.h` waits
- `make docs-api`: regenerate API reference markdown from `Arlen.h` / `ArlenData.h` / `ArlenORM.h` exports
- `make docs-html`: generate browser-friendly docs under `build/docs`
- `make docs-serve`: serve generated docs locally (default `http://127.0.0.1:4173`, override via `DOCS_PORT`)

## Data-Layer Runtime APIs

`ALNPgConnection`/`ALNPg` now provide builder-driven execution helpers with query diagnostics hooks:

- `executeBuilderQuery:error:`
- `executeBuilderCommand:error:`
- `resetExecutionCaches`

Runtime controls:

- `preparedStatementReusePolicy` (`disabled` | `auto` | `always`)
- `preparedStatementCacheLimit`
- `builderCompilationCacheLimit`
- `queryDiagnosticsListener` (event stages: `compile`, `execute`, `result`, `error`)
- `includeSQLInDiagnosticsEvents` (default off for redaction-safe metadata)
- `ARLEN_PHASE5E_SOAK_ITERS` (optional loop count override for soak tests, default `120`)
- `emitDiagnosticsEventsToStderr`

## Service Durability APIs

Jobs enqueue options:

- `maxAttempts` (existing retry budget control)
- `idempotencyKey` (new keyed dedupe control while job is pending/leased)

Retry wrappers:

- `ALNRetryingMailAdapter`
 - wraps any `id<ALNMailAdapter>`
 - controls: `maxAttempts`, `retryDelaySeconds`
 - deterministic exhaustion error: `ALNServiceErrorDomain` code `4311`
- `ALNRetryingAttachmentAdapter`
 - wraps any `id<ALNAttachmentAdapter>`
 - controls: `maxAttempts`, `retryDelaySeconds`
 - deterministic exhaustion error: `ALNServiceErrorDomain` code `564`

## PostgreSQL Test Gate

DB-backed tests are skipped unless this environment variable is set:

- `ARLEN_PG_TEST_DSN`: PostgreSQL connection string for migration/adapter tests

## Optional MCP module

`arlen module add mcp` vendors the optional MCP module; it remains disabled until
`mcp.enabled = YES` and tool registrations are supplied. There is no automatic
route export or consumer upgrade. From the framework checkout, `make mcp-example`
builds the read-only example and `make mcp-check` runs focused unit and real HTTP
checks. See [MCP Module](MCP_MODULE.md) for runtime configuration and protocol limits.
With MCP 1.0.6, `tools/list` filters by route roles, scopes, assurance,
authentication age, and applicable route policies without running tool handlers.

## OAuth-protected MCP and REST

Use the opt-in OAuth resource server and Entra preset for company API access.
See the [configuration and administrator runbook](OAUTH_RESOURCE_SERVER.md) for a protected
example, client preregistration, public discovery routes, and live acceptance
requirements. `mcp.oauth` requires OAuth bearer credentials without HS256/session
fallback; REST routes and MCP calls reuse Arlen scope, role, and application policies.

For serialized request runtimes, configure `refreshOnRequest: false` and
`preflightOnStart: true`, schedule key maintenance on an application worker, and
wire `isReady` into private readiness. The OAuth runbook documents the tradeoff;
framework tests require no tenant or public deployment.

OAuth metadata requests use certificate-chain and hostname verification with a 256 KiB response
limit, a five-second total deadline per document, and redirect/non-200 rejection.
GNUstep uses a bounded libcurl transport (development headers/library with TLS
and asynchronous DNS required; Debian/Ubuntu: `libcurl4-openssl-dev`). This works
on startup and maintenance threads without pumping application run-loop callbacks.
Apple retains Foundation transport. GNUstep metadata uses libcurl's CA configuration,
not GNUstep TLS user defaults. Use a dedicated maintenance worker. Refresh errors distinguish discovery/JWKS
fetch failures, metadata validation failures, and cooldown. Diagnostics omit
URLs, credentials, response bodies, and custom loader error details.

Multipart uploads use the application `requestLimits` policy. `ARLEN_MAX_BODY_BYTES` sets the total body cap; per-part limits require configuration. See [Multipart Uploads](MULTIPART_UPLOADS.md).

`arlen config` normalizes all documented `requestLimits` values to JSON numbers,
including multipart limits. Bare and quoted decimal plist values are supported.
Invalid limits fail configuration loading with the offending key in the error.

## HTTP and data client contracts

`ALNHTTPClient` supports opt-in incremental response delivery. Its
`idleTimeoutSeconds` and `streamingTimeoutSeconds` settings apply only to
streaming calls; buffered calls retain `timeoutSeconds`. Cancellation, callback
ordering and partial failures are documented in
[Outbound HTTP client](HTTP_CLIENT.md#incremental-response-delivery).

For SSE bodies, `ALNSSEReader` adds bounded incremental framing. Apps must
require their own terminal event; see [Bounded SSE reader](HTTP_CLIENT.md#bounded-sse-reader).

Use `ALNSynchronousHTTPResult` for received HTTP/1.x reason phrases and opt-in
redirect-boundary responses; see [Synchronous HTTP client](HTTP_CLIENT.md).
The existing synchronous helper defaults remain unchanged. The result API uses
libcurl on GNUstep and Apple; Apple custom builds must also link `-lcurl`.

`ALNPg` date parameters preserve microseconds within the documented NSDate range;
use explicit text casts for lossless values outside it. See
[PostgreSQL timestamp precision](ARLEN_DATA.md#postgresql-timestamp-precision).
Dataverse callers can configure retry eligibility and backoff inside the client's
existing bounded loop; see [Custom retry policies](DATAVERSE.md#custom-retry-policies).

## Static asset HTTP behavior

The server automatically emits ETag and Last-Modified for static GET/HEAD,
handles conditional requests with bodyless 304 responses, preserves HEAD
representation length, and streams single byte ranges with 206 responses.
If-None-Match takes precedence over If-Modified-Since. No application middleware
or additional CLI option is needed. See [Static files](STATIC_FILES.md) for
range limits, If-Range rules, validator strength, and regression commands.

## Generated ORM runtime compatibility

SQL models produced by `ALNORMCodegen` use thread-safe, once-only descriptor
initialization. Upgrading the framework binary alone does not update generated
`.m` files: rerun the application's model-generation step and rebuild. There is
no new CLI flag or startup warm-up requirement. See
[ArlenORM migration notes](ARLEN_ORM_MIGRATIONS.md#generated-descriptor-initialization-update).

## Capturing JSON output

For commands such as `arlen module migrate --json`, parse stdout as JSON and
retain stderr separately for diagnostics. PostgreSQL can emit notices on stderr
when an idempotent migration encounters an existing relation. Do not merge
`2>&1` into the JSON input. Check the process exit status before consuming the
payload.

`module add ops` does not require installing jobs, notifications, storage, search,
or auth. `boomhauer --prepare-only` can build these partial installations. Ops
access checks still apply; see [Ops Module](OPS_MODULE.md).

After `module add auth`, configure real OIDC providers and the resolver hook in
`authModule`; provider login needs no separate CLI command. Updating an existing
app requires updating its copied auth module sources/templates. See
[Auth Module](AUTH_MODULE.md#configurable-oidc-login-including-microsoft-entra).

Both `boomhauer` and `propane` use the same concurrent-safe security-header
defaults. No new CLI option or propane accessory is required; see
[Response Headers](RESPONSE_HEADERS.md#concurrent-security-headers).

`boomhauer` and `propane` need no new option or propane accessory for the
libobjc2 first-use lock workaround; see
[Toolchain Matrix](TOOLCHAIN_MATRIX.md#known-libobjc2-defect-instance-synchronized).

### Response transfer limits

`requestLimits.responseSendTimeoutSeconds` (default `300`) bounds the total
header and body send time for a normal HTTP response.
`requestLimits.responseMinBytesPerSecond` (default `1024`) requires that average
send rate after `responseMinRateGraceSeconds` (default `10`). Set a limit to
`0` to disable it. The deadline covers file transfers and their read/write
fallback as well as in-memory bodies. A missed limit closes the connection,
releases the response file, and logs `response send limit exceeded`.

Environment overrides are `ARLEN_RESPONSE_SEND_TIMEOUT_SECONDS`,
`ARLEN_RESPONSE_MIN_BYTES_PER_SECOND`, and
`ARLEN_RESPONSE_MIN_RATE_GRACE_SECONDS`. SSE and WebSocket sessions use their
separate streaming lifecycle and are exempt from these bulk-transfer limits.

The PostgreSQL builder cache retains SQL shapes, keyed by SQL and parameter
count, rather than builder snapshots or bound values. Each call compiles its
current parameters and reuses the matching SQL shape/prepared statement.
Changing only values therefore reports a compile-cache hit without retaining
another request's values. Trusted expressions are checked on each compilation
and still trigger session cleanup on release.

The built-in `rateLimit` budget is **per worker**. With four propane workers,
a client can receive up to four times `rateLimit.requests` in one window by
opening connections across workers. Startup logs `rate limit is per worker`
when rate limiting and multiple workers are configured. Use an ingress rate
limiter for a deployment-wide quota; authentication's account attempt limits
are separate from this request middleware.

For large PostgreSQL SELECT results, use
`-[ALNPg enumerateQuery:parameters:batchSize:usingBlock:error:]`. It holds one
pooled connection and a transaction-local cursor, fetches 1–10,000 rows per
batch, and drains an autorelease pool between batches. Set `*stop = YES` in the
callback for successful early termination. Errors roll back; callback
exceptions clean up and propagate. Callbacks are never replayed. Retaining rows
in your callback increases memory use; `executeQuery:` still buffers its full
result. The cursor API does not change the SQL or limit its server-side cost.

Request metrics batch completed-response counters and timings under one lock
and box their numeric values only when taking a snapshot. The metrics names
and snapshot/Prometheus formats remain compatible. PostgreSQL ORM reads without
raw expressions avoid a session-reset round trip; raw expressions and
transactions retain conservative cleanup.

Filesystem-backed storage downloads stream the verified open file, support HEAD
and byte ranges, and use checksum ETags. Variant source data defaults to a 16 MiB
limit (`storageModule.maxVariantInputBytes`). See [Storage Module](STORAGE_MODULE.md)
for custom-adapter behavior and file immutability requirements.

Storage and notifications persistence now use transactional SQLite catalogs. Linux hosts
need `libsqlite3-0`; macOS and supported Windows use the system SQLite runtime.
CI provisioning validates that runtime. Stop old workers before the one-time
legacy import; see [Storage Module](STORAGE_MODULE.md) and
[Notifications Module](NOTIFICATIONS_MODULE.md#incremental-persistence-and-upgrading)
for migration and backup rules.
Storage 1.4.2 refuses cached object reads and downloads after a catalog reload
fails; repairing the catalog permits a later successful reload. Backend
exceptions release writer locks and force a reload of persisted state. Upgrade
vendored storage modules with `arlen module upgrade`.
Storage 1.4.4 reads legacy nested checksums for streamed downloads without
backfilling imported records; attachment verification still applies. Upgrade the
vendored module to receive this correction; see [Storage Module](STORAGE_MODULE.md).

Normal-response allocation-error fallbacks use the configured response send
budget and close the connection after the fallback 500 response.

`make response-header-perf-bench` builds the optional focused header-construction
benchmark. Run `./build/response-header-perf-bench 20000` (`.exe` on Windows) to
compare middleware and dynamic-header construction; see
[Performance Profiles](internal/PERFORMANCE_PROFILES.md) for methodology.

Auth-only apps can build without the optional jobs module. Durable auth mail
still requires jobs and its durable adapter; see [Auth Module](AUTH_MODULE.md).

## Request limits with multiple workers

The built-in request rate limiter requires one worker. Startup rejects
`rateLimit.enabled = YES` when multiple workers are configured (the propane
default is four). Select `propane --workers 1` or the propane accessory
`workerCount = 1`, or disable the built-in limiter and enforce the budget at
ingress. v0.3.0 only warned about multiplied budgets; startup now fails closed.
See [propane's state contract](PROPANE.md#multi-worker-state-contract).

Template rendering restores thread-local options and composition slots when a
body or layout throws. Exceptions still propagate to the caller; failed renders
do not leave slot content available to later renders on the same worker thread.
Nested rendering preserves the enclosing render state.

Enabled sessions anywhere in a mounted app tree cannot use the same cookie
name with different secrets, including sibling apps or a descendant behind a
session-disabled app. Startup fails with the conflicting mount paths and cookie
name; configure distinct `session.cookieName` values or intentionally share the
same secret. A child write to a shared session cookie wins over a parent legacy
cookie refresh.

ORM transaction exceptions now restore context connection state. Throwing
savepoint blocks roll back their writes before an enclosing transaction can
continue; PostgreSQL and MSSQL connections close if that cleanup fails. See
[Arlen ORM](ARLEN_ORM.md) for the adapter contract.

Live keyed broadcasts require explicit server-selected container and key values.
Publish helpers omit requester-specific metadata and tracing IDs; direct live
responses retain request defaults. See [Live UI](LIVE_UI.md).

PostgreSQL and MSSQL decimal result decoding rejects text longer than 40
characters or containing more than 38 digits with a query error. This also
applies to PostgreSQL numeric arrays. Select wider values as text when exact
arbitrary precision is required; see `docs/GETTING_STARTED_DATA_LAYER.md`.

Synchronous HTTP compatibility helpers reject invalid header names and values
before transport, including CR/LF injection and embedded NUL. They return
`NSURLErrorDomain/NSURLErrorBadURL`; see [HTTP Client](HTTP_CLIENT.md).

Negotiated controller rendering uses only the explicit `jsonObject` for JSON.
When that argument is nil it renders `{}`; template context is never copied to
the JSON response. Successful HTML and JSON representations include
`Vary: Accept` so shared caches distinguish them.

With llhttp enabled, chunked uploads enforce the selected route's decoded body
limit and spool above `spoolThresholdBytes` while receiving. Chunk framing is
processed incrementally within the existing encoded envelope cap. The legacy
backend continues to reject chunked transfer coding. See
[Configuration Reference](CONFIGURATION_REFERENCE.md).

Legacy storage plist catalogs use private temporary creation and atomic replacement
on Windows; the parent directory ACL is unchanged. See
[Storage Module](STORAGE_MODULE.md) for upgrade and filesystem guidance.

Request body deadlines and minimum rates are checked when the final bytes
arrive, including buffered and spooled `Content-Length` bodies on both parsers.
An expired body receives `408`; following pipelined bytes cannot increase its
rate, and the next keep-alive request gets a separate clock.
The documented zero values disable the corresponding body deadline or rate.

Windows uses a bounded graceful close after HTTP parser rejection or session/worker
queue admission rejection to preserve the error response when input is queued. See
[Configuration Reference](CONFIGURATION_REFERENCE.md).

Native runtime qualification also runs the fixed-date contract in
`tests/fixtures/runtime/icu_runtime_contract.m`. It verifies Chicago winter and
summer offsets through `NSTimeZone`, exact POSIX-locale date formatting through
`NSDateFormatter`, and records the actual ICU library/data/timezone versions.
Install `tzdata` for system zoneinfo; each target keeps its distribution's ICU
without an external timezone-data override. Native-control and ICU failure logs
are retained by the installer smoke's artifact cleanup path.

HTTP server shutdown requests from POSIX signals and Windows console controls
use a lock-free atomic stop flag shared with worker threads. Existing signal
registrations and cooperative shutdown behavior remain the same.
