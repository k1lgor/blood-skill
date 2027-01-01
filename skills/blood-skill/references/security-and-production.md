# Security and production posture

Snapshot: blood 0.0.30. Blood is early pre-alpha. This reference is the
gate that keeps experiments from quietly becoming production systems.

## The hard lines

- **No backward compatibility before 1.0.** Pin `toolchain: "X.Y.Z"`,
  expect breaking changes, budget upgrade work per release.
- **Crypto and TLS are unaudited — not for production.**
  `std.crypto`, BLAKE3 in `std.hash`, `pkg/bls`, `pkg/jwt`, `pkg/kzg`,
  `pkg/merkle`, `pkg/secp256k1`, `pkg/tls`, `pkg/tls/io`,
  `pkg/http/tls`, and anything built on them.
  For real HTTPS/secrets: system `curl`, platform keychains, audited
  libraries via FFI with justification — or do not ship it.
- **Ownership checker has known gaps.** Memory safety is a strong
  default, not a proof. Fuzz parsers (`blood test --fuzz`), run
  sanitizers (`--release --asan/--tsan`), and treat
  `use_after_free`/`double_free` traps as upstream bugs to report
  with a minimal repro and pinned version.
- Production use needs explicit human approval recorded in the task,
  a pinned toolchain, a rollback plan, and an upgrade cadence.

## Capability discipline

- `needs { .. }` rows are the audit surface: a function that can touch
  the network/filesystem/process says so in its signature. Review
  signature diffs like permission diffs.
- Manifest `caps` bound what packages may provide/grant; set them in
  every workspace package (omitted = all). Downloaded packages are
  checked; transitive access needs explicit `Grant`s.
- `caps` does **not** limit caller-passed authority. A `caps: []`
  package whose function takes `needs { std.sys.Env }` still reads
  the environment when you provide it. Audit both layers.
- FFI is opt-in per package (`ffi`, `allow_ffi`, `allow_callbacks`).
  Keep FFI in small local packages, justify each symbol, keep buffers
  alive while C holds pointers (`defer keep(v)`), treat NULL as
  `Option<Ptr<T>>`, and never let C write into borrowed views.
- `std.Unsafe` only where declared and reviewed; grep for it in CI.

## Untrusted input

- Keys: `std.SecureMap` for attacker-controlled map keys; plain
  `Map`/`Set`/`OrderedMap` are unseeded and HashDoS-able.
- Text: collect bytes, `validate_utf8`/`to_str()?`; never slice at
  attacker offsets without `floor_char_boundary`. Terminal output:
  `terminal.sanitize`, `v.text_untrusted` in TUI.
- Sizes: cap reads (`Stdio.read_all_bytes(cap)`, HTTP body limits,
  `Bytes.with_capacity` sanity), cap recursion/loop state, set
  process timeouts (`cmd.timeout_ns`), bound concurrency
  (`scope(max_concurrency = N)`, bounded channels).
- Paths: reject absolute paths, `..` components, `.env*`, credential
  files, and your own state directory before any agent/tool file
  access. Resolve and prefix-check against the workspace root.
- Secrets: never in argv (visible in `ps`), never in logs/errors,
  header files wiped after use, auth files mode 0600, keys prompted
  with echo disabled. `pkg/config` keeps secrets out of errors.
- Shell: argv form (`command` + `arg`) over `sh -c` string building.
  If a shell is required, quote every interpolated value or pass data
  via files/environment.

## Supply chain

- No central registry: Git tags/SHAs and Blood's own release-tagged
  packages. `package.lock` pins contents; review lockfile diffs.
- Locked package docs live in `.blood/pkgs/*/README.md`; `dev`-branch
  docs describe unreleased APIs. Delete untrusted `.blood/` caches.
- Installer: download, inspect, SHA-256 verify, then run. Same for
  manual archives (`SHA256SUMS.txt` before extraction).
- Treat every dependency as code with the caps you granted it —
  because it is.

## Shipping checklist

- [ ] Human approval for production scope recorded
- [ ] Toolchain pinned; `blood --version` in release notes
- [ ] No unaudited crypto/TLS in the trust path
- [ ] `caps`/`Grant`s minimal; `needs` rows reviewed
- [ ] `blood test` (incl. negative/denial cases), `check`, `lint`,
      `build`, real run of the artifact on the target platform
- [ ] Fuzz/property coverage for parsers and protocol code
- [ ] Timeouts, size caps, bounded concurrency on external input
- [ ] Secrets handling reviewed (argv, logs, file modes, wiping)
- [ ] Upgrade plan: who bumps the pin, how rewrites are reviewed

## Choosing providers for experiments

There is no default crypto or TLS backend. Check signatures for
`crypto.Crypto` and `tls.Tls`, including downstream stream operations.
Use `tls.Disabled` when TLS is deliberately unavailable. Keep pure
Blood `*.Unaudited` implementations confined to tests.

The old OpenSSL packages were replaced by `crypto.awslc` and
`tls.awslc`. Review native downloads, grant `allow_ffi: true` only
where required, and supply the relevant providers at the boundary.
For both, the upstream provider list is
`provide { crypto.awslc.Sys, crypto.awslc.Live, tls.awslc.Sys, tls.awslc.Live }`.
An audit of AWS-LC does not cover Blood's bindings.
