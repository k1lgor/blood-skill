# Packages, CLI, and upgrading

Snapshot: blood 0.0.30. Authority: `blood guide packages`,
`blood guide upgrading`, `blood --help-all`, `blood VERB -h`.

## Manifest (`package.blood`)

```blood
Package {
    name: "app"
    version: "0.1.0"
    entry: "app.main"
    toolchain: "0.0.30"
    deps: [
        Dep { name: "regex", source: .Blood }
        Dep { name: "http", source: .Blood, caps: [.Clock, .Fs, .Net, .Process, .Random, .Scheduler] }
    ]
    test_deps: [Dep { name: "verify", source: .Blood }]
    grants: [
        Grant { via: ["http", "schedule"], source: .Blood, caps: [.Clock] }
        Grant { via: ["http", "tls"], source: .Blood, caps: [.Fs] }
        Grant { via: ["http", "tls.io"], source: .Blood, caps: [.Fs, .Net] }
    ]
}
```

- Only `name` is required (≤128 chars, ASCII letters/digits/`_-.`,
  each dot-part starts with a letter or `_`).
- Every public `fn main()` is a program; `entry` is the default.
  `blood run app.tools.main` runs a named one.
- Sources: `.Blood` (fetches at your compiler's `vX.Y.Z` tag),
  `.Path { path: "../shared" }`, `.Git { url, tag|branch|rev, path? }`.
  `package.lock` pins contents. No central registry: publish by
  tagging a Git repo; others `blood pkg add github:owner/repo@v1.0.0`.
- A name cannot be in both `deps` and `test_deps`.

## Capabilities (`caps` / `Grant`)

- `caps` limits host access: `.Fs .Net .Process .Env .Stdio .Tty
  .Clock .Random .Db .Scheduler`, or `[]` for none; omitted = all.
  Tests also get `test_caps`.
- Set `caps` in **every** workspace package you want limited — one
  without it may use everything even if your caps are `[]`.
- `caps` bounds what a package may `provide` and grant onward. It does
  **not** limit caller-passed authority: a function with
  `needs { std.sys.Env }` reads the environment even under `caps: []`.
  Review signatures, not just manifests.
- Downloaded packages are checked too. A direct dep gets at most its
  `Dep.caps`; transitive access needs a `Grant` whose `via` starts at
  your direct dep and whose `source` matches the fetched target.
  Merge permissions into one grant per target. `blood pkg add http` prints the needed lines;
  then `blood pkg lock`.
- C code needs `ffi` / `allow_ffi` / `allow_callbacks` (see FFI ref).

## Workspaces

```blood
Workspace { members: ["app", "pkg/*"], toolchain: "0.0.30" }
```

`pkg/*` is one level, `pkg/**` all. Commands cover every member unless
named. Tests live in `*_tests.blood`; without `batches` they get their
own batch that builds skip.

## `blood pkg`

```sh
blood pkg add csv                       # Blood's own package
blood pkg add github:owner/repo@v1.0.0  # Git tag or 40-hex SHA
blood pkg add ../local-lib              # workspace member
blood pkg remove NAME [--test] [--dry-run]
blood pkg update [NAME] [--dry-run] [--offline]
blood pkg lock [--offline]              # after add / toolchain change
blood pkg fetch [--offline]
blood pkg why NAME
blood pkg info NAME
```

`.Blood` deps lock to the compiler release tag — `@ref`/`--tag`/
`--branch`/`--rev` are refused for them. After changing the toolchain
pin, run `blood pkg update` so packages re-lock to the new tag.

## First-party packages (check before building your own)

- **Data:** bsqlite, sql, pg, redis, kv, parquet, arrow, gguf, git
- **Formats:** csv, toml, yaml, xml, md, pdf, svg, proto, config,
  cbor, msgpack, semver, html, mermaid
- **Archives:** brotli, lz4, xz, zip, tar, snappy (gzip/zstd in std)
- **Net:** http, grpc, quic, jsonrpc, mcp, ratelimit (+ tls/jwt —
  unaudited, see security reference)
- **Text:** regex, diff, fuzzy, syntax, grammar, tree_sitter, ansi
- **UI/media:** ui, tui, terminal, vt, pty, image, audio, gpu, shader
- **Math/time:** math, blas, uint, decimal, rational, time, schedule
- **Systems:** abi, binfmt, log, pool, walk, watch, verify, metrics,
  otel, lua, jni, objc

`early` packages have the least testing — expect bugs and churn.
Read the locked README (`.blood/pkgs/*/README.md`) and
`blood map --sig 'csv.*' --docs` after adding. Never guess a package
API from its name.

## CLI verbs

| Question | Command |
|---|---|
| Start / learn | `blood new [PATH] [--lib\|--workspace]`, `blood guide [topic\|list]` |
| Bind checkout | `blood load DIR` (plain load checks the whole checkout) |
| Check / lint | `blood check [PATH\|SYM...]`, `blood lint [--fix [--dry-run]]` |
| Signatures | `blood map [PATH\|GLOB] [--sig] [--docs] [--deps]`, `blood show [--sig\|--docs\|--callers\|--expanded] SYM...` |
| Test | `blood test [TARGET] [-k TEXT] [--seeds A:B] [--fuzz N] [--replay TOKEN] [--engine vm\|native] [--release]` |
| Build / run | `blood build [ENTRY] [-o OUT] [--emit exe\|dylib\|cdylib\|staticlib\|ir] [--target TRIPLE]`, `blood run [ENTRY] [-- ARGS...]` |
| Measure | `blood bench [-k SUB]`, `blood profile ENTRY [--alloc] [--lines] [--compare TAG]` |
| Packages | `blood pkg add\|remove\|update\|lock\|fetch\|why\|info` |
| Toolchains | `blood toolchain install\|list\|default\|use X.Y.Z`, `blood update [--check]` |
| Other | `blood daemon`, `blood lsp`, `blood rewrite`, `blood cache prune` |

Global flags: `--db`, `--store-branch`, `--json`, `--color/--no-color`,
`--format=tty|compact|json`, `--frozen`, `--read-only-store`,
`--self-profile`, `--all-errors`. Piped output is compact.
`check`/`test`/`build` preserve files byte-for-byte (except
`test --update` and `lint --fix`).

The store: verdicts auto-sync disk edits on the default branch unless
`--read-only-store` (which needs an accepted head: run `blood check`
for the same package first). Store lives in the user cache; `--db DIR` / `$BLOOD_DB` moves it.

## Install

- macOS 15+ arm64 / Linux x86-64-v3 (glibc 2.27+) / Linux arm64:
  download, **inspect**, then run the official installer
  (`https://raw.githubusercontent.com/anomalyco/blood/HEAD/tools/install/install.sh`).
  It SHA-256-verifies and installs to `~/.blood`; add
  `~/.blood/bin` to `PATH`. Use Clang 16+ on x86-64.
  Non-Windows ARM64 needs Clang 18+ or Apple Clang 17+ (`$BLOOD_CC`).
- Windows 10/11 x86-64 (experimental): Clang 16+, `lld-link`, MSVC C++
  Build Tools, Windows SDK; `install.ps1` from the same repo path.
  Toolchain auto-download/`default` do not work on Windows yet.
- Manual archive install: keep `blood` and its `std-store` together;
  verify against `SHA256SUMS.txt` before extracting.

## Upgrading (pre-alpha: expect breakage)

Order: compiler → notes → lockfile → rewrites → checks.

```sh
blood update --check        # 0 current, 1 available, 2 error
blood update                # POSIX: installs + sets default
# read share/migrations/UPGRADE.md and api-diff.txt FIRST
blood pkg update && blood pkg lock
# Review and commit lockfile changes before --apply.
blood rewrite --to X.Y.Z [--from A.B.C]          # preview
blood rewrite --to X.Y.Z [--from A.B.C] --apply  # needs clean Git tree
blood lint --fix --dry-run && blood lint --fix
blood test && blood check && blood lint && blood build
```

- Blood 0.0.30 rejects checkout pins below 0.0.30. For a trusted project
  with an older pin, install the target compiler first. In a subshell,
  run `export BLOOD_TOOLCHAIN=local` and confirm `blood --version`
  before updating dependencies or previewing migrations. For example,
  `blood rewrite --to 0.0.30 --from 0.0.25`. Review the preview before
  repeating with `--apply`. Exit the subshell and verify the resulting
  pin with the normal launcher. Deferred rewrites can leave it unchanged.
- Pin with `toolchain: "X.Y.Z"` (no `v`) or `blood toolchain use`.
  `BLOOD_TOOLCHAIN=X.Y.Z` overrides, `=local` ignores the pin.
- Refresh any copied skill/docs from the new toolchain's
  `share/skill/` — including this skill's snapshot stamp.
- `blood rewrite --pass NAME` passes are idempotent syntax migrations
  (`namespace-semicolon`, `explicit-visibility`, `leading-dot`, …);
  preview by default, `--apply` writes. Windows: rewrite exits 2.
- Never upgrade mid-task without telling the user; version changes
  confound timing, behavior, and bug attribution.
