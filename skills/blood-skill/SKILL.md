---
name: blood-skill
description: Write, review, debug, test, build, and ship Blood code, or work on the Blood compiler and packages. Use whenever a task touches `.blood` files, `package.blood` or `workspace.blood`, the Blood store, `@derive`, `needs`/`fails`/`provide`, ownership/views/linear types, Blood diagnostics, Blood packages (`pkg/*`), or installing/upgrading the Blood toolchain. Also use when evaluating Blood for a project or porting code to or from Blood.
---

# Blood

Blood is Anomaly's agent-first, pre-alpha systems language: native and
WebAssembly output, compile-time ownership with no garbage collector and
no lifetime annotations, typed effects (`needs`/`fails`/`provide`),
linear types, refinement types, built-in property tests and model
checking, structured concurrency, and a batteries-included package set.

**Snapshot:** written against **blood 0.0.30** (checked 2027-01-01),
merging the upstream toolchain skill, `blood guide` topics, and field
lessons from real programs (a 1,679-line coding-agent port). Blood moves
fast — several releases in its first week — so treat every versioned
claim here as perishable and re-verify against the installed toolchain.

## The one rule above all others

**Never write Blood from model memory.** Blood is too new and changes too
fast; your training data is wrong about it. Before coding, in this order:

1. `blood --version` — record it. Everything below is version-relative.
2. Read the **installed toolchain's** skill, which is version-matched:
   `~/.blood/toolchains/v<X.Y.Z>/share/skill/SKILL.md`
   (Windows: `%LOCALAPPDATA%\Programs\Blood\share\blood\skill\`).
   Do **not** read the repo's `dev` branch docs/skill for a released
   compiler — `dev` is usually ahead and describes APIs your compiler
   does not have. Release-tag docs (`github.com/anomalyco/blood/tree/vX.Y.Z`)
   or the locked package cache (`.blood/pkgs/*/README.md`) are safe.
3. `blood guide <topic>` for the area you are touching
   (`language ownership effects bytes packages concurrency testing ui
   perf ffi style naming traps upgrading std`).
4. Exact signatures from the compiler, not from prose:
   `blood map --sig 'std.text.*'`, `blood show --docs std.sys.Fs.read_text`,
   `blood show SYM` for fields/variants, `--expanded` for `@derive` output.
5. If a signature or idiom is still unclear, write a 10-line probe
   program and run `blood check`/`blood run` on it. Probing is cheap;
   guessing is how agents produce plausible non-Blood.

## Experimental gate (hard)

Blood is **early pre-alpha, no backward compatibility before 1.0**, the
ownership checker has known gaps, and **crypto/TLS are unaudited**
(`std.crypto`, BLAKE3 in `std.hash`, `pkg/bls`, `pkg/jwt`, `pkg/kzg`,
`pkg/merkle`, `pkg/secp256k1`, `pkg/tls`, `pkg/http/tls`).

- TLS and crypto have no default backend. Check `tls.Tls` and
  `crypto.Crypto` requirements before choosing providers. See the
  [security reference](references/security-and-production.md).
- Default scope: greenfield tools, experiments, prototypes, learning.
- Production use, and any use of Blood crypto/TLS/auth for real secrets,
  needs explicit human approval recorded in the task. Prefer system
  tools for TLS (e.g. `curl`) until upstream says otherwise.
- Pin the toolchain (`toolchain: "X.Y.Z"` in the manifest) and record
  `blood --version` in every report, benchmark, and bug claim.
- State the target platform. Supported: macOS 15+ arm64, Linux x86-64-v3
  (glibc 2.27+, Clang 16+), Linux arm64. Non-Windows arm64
  requires upstream Clang 18+ or Apple Clang 17+. Windows 10/11 x86-64 is
  experimental in 0.x. Intel macOS is cross-compile only.
- Performance claims need local measurement on the pinned version.
  Vendor numbers and other people's benchmarks do not transfer.

## Workflow

```sh
blood --version                 # pin/record first
blood new app && cd app         # or inspect package.blood / workspace.blood
blood guide <topic>             # the area you are about to touch
blood map --sig 'std.*'         # exact signatures before writing calls
# inner loop: edit, then
blood test                      # selected tests + what they reach
# finish gate, once at the end:
blood check && blood lint && blood build   # build only for binaries
```

- Inner loop is `blood test` only. It may skip untested `main()`, so a
  green test run does not prove the program builds or runs.
- `blood check` passing does not prove `blood build` passes. Run both.
- `blood test` with no matching test exits 2. Cached results are marked
  `cached=`; a fully cached run proves nothing new.
- Lint is agent-oriented and strict: e.g. `unwired_export` flags public
  functions only tests reach. Fix by wiring in or making them `priv`;
  do not silence lint to ship.
- Report evidence: version, commands run, test counts, binary size,
  and what was **not** verified (platform, real provider, GUI, etc.).

## The five core laws

1. **Ownership:** params borrow read-only; `mut x: T` is an exclusive
   borrow, `move x: T` takes ownership — repeated at call sites as
   `f(mut x)` / `f(move x)` (dot-receiver `mut` is automatic). Returned
   borrows are `view T`; the checker infers origins, there are no
   lifetime annotations. `let` is mutable by default; there is no
   `let mut`.
2. **Length is a call:** `s.len()`, `v.len()`, `m.len()` — never `.len`.
3. **Failures are typed:** `fn f() -> T needs { S } fails { E }`;
   `?` propagates, `??` supplies a fallback, `try { f()? } catch { E { .. } => v }`
   handles. Tests may omit the `fails` row.
4. **Effects are provided at roots:** `provide { std.sys.Host } { .. }`
   in `main`/tests wires real services; tests swap in fakes
   (`std.sys.MemFs`, fixed clock, capture stdio). Helpers declare
   `needs { .. }`, they never construct host access themselves.
5. **Syntax:** `@derive(Copy)`, `continue(..)` in stateful `loop`,
   `pub`/`priv`, dot paths never `::`, `if x is .Some(v)`,
   `"$name"` / `"${expr}"` interpolation, tail-expression returns,
   no trailing `;`, `//` comments only.

## Write this, not that

| Write | Not |
|---|---|
| `pub` exported, `priv` hidden items/fields | bare new items |
| `@derive(Copy)` / `linear struct` | `copy struct`, deriving `Clone` |
| `let i: u64 = 0`; `i += 1` | `let mut` |
| `loop (i: u64 = 0) { ... continue(i + 1) }` | `recur(..)`, recursion for iteration |
| `provide { std.mem.Arena } { .. }` | `region { .. }` |
| `get_view` / `get_cloned` (`get` fails + clones, `[i]` traps) | `v.get(i)?` expecting `Option` |
| `dbg(expr)` in tests/dev | ad-hoc prints, `dbg` in shipped deps |
| `std.sys.Stdio.write_out(s)?` under `Host` | `std.os.print` (needs FFI) |
| `pub fn main() -> u8` for exit status | `std.os.exit(1)` |
| `std.os.args()[0]` is the first argument | `args()[1]` (no program name) |
| `.Some(x)`, `.None`, `.Ok(x)`, `.Err(e)` | bare `Some(x)`, `Option.Some { value: x }` |
| `f() ?? v`, `try { f()? } catch { E { .. } => v }` | `catch { _ => () }` swallowing |
| `fn f(x: T) -> U needs { S } fails { E }` | `needs`/`fails` before `-> U` |
| `if x is .Some(v)`, `let .Some(v) = x else { return }` | 2-arm `match` producing `bool` |
| `std.u64.MAX`, `fail .BadInput` | `u64::MAX`, `fail MyError.BadInput` |
| `x.to_u64()`, `s.push(t)`, `"hi ${u.name}"` | `as`, `+` on `str`, `"$u.name"` |
| `for i in 0..n`, `1..=n`, match guards `x if ...` | range patterns, typed binders |
| `xs.filter { x => x.ok }`, closure type `A -> B` | `\|x\|`, `\|A\| -> B` |
| `r#"raw"#`, `b"bytes"`, `c"cstr"` | escaped soup |
| `std.SecureMap` for untrusted keys | `Map`/`Set` (unseeded, HashDoS-able) |

## A minimal program

```blood
namespace hello

pub fn greet() -> str {
    "hello from hello\n"
}

pub fn main() needs { std.sys.Stdio } fails { std.sys.IoError } {
    std.sys.Stdio.write_out(greet())?
}

test "greets" {
    assert greet() == "hello from hello\n"
}
```

With `Package { name: "hello", version: "0.1.0", entry: "hello.main" }`
in `package.blood`. `blood new hello` scaffolds exactly this shape plus
an `AGENTS.md` pointing at `blood guide`.

## Ownership in one screen

- Borrow by default. Clone only when a value must outlive its lender or
  be stored: clone ladder is borrow (`view`, `get_view`, `view_of`) →
  `move` into a sink → `.to_owned()`/`.to_vec()` → `.clone()`.
- `let w = v[0]` is a view; a live view blocks writes/moves of its place
  (`live_view`). Finish using the view, clone it, or restructure.
- Returned views carry their sources' origins; a view of a local cannot
  escape (`view_escapes`) — clone it or return an owned value.
- Linear values (`std.os.Fd`, `Task`, `Shared`, `IoChild`, channels)
  must be consumed exactly once on **every** path. A `?` early-return
  while a linear value is alive is rejected (`linear_not_consumed`):
  handle errors with `??`/`try-catch` inside the linear scope, or
  `defer`/`errdefer` the cleanup.
- Buffers are zero-RC 24-byte `{ptr,len,cap}`; `str` is 24B with ≤23B
  inline. No hidden refcounts or copy-on-write. `Shared<T>`/channels
  are the explicit atomic-RC escape hatch.
- Details: [references/language-and-ownership.md](references/language-and-ownership.md)

## Effects, errors, services in one screen

- `needs { S }` = capability required; `fails { E }` = typed failure.
  Both are part of the signature and checked. Ambient authority belongs
  in `needs`, never in a `Context` bag or a global.
- Choose the failure channel deliberately: `Option` for absence,
  `fails { E }` for recoverable errors callers must handle, traps only
  for programmer errors (bounds, overflow, broken contracts).
- Tool/agent boundaries often want error **strings** instead of
  propagation, so a model or user can recover: catch at the boundary
  and return `"error: ..."`; keep typed failures inside.
- Services are open interfaces with layers: production layer at the
  root, fake layer in tests (`MemFs`, `Clock.Fixed`, `Stdio.Capture`).
  Design for substitution from the first signature.
- Details: [references/effects-errors-services.md](references/effects-errors-services.md)

## Everyday stdlib (exact signatures: `blood guide std`)

- Text: `str` methods (`len()`, `contains`, `split`, `lines`, `trim`
  returns owned, `replace`, `find` fails `NotFound`), `std.text.join`,
  interpolation, `s[a..b]` is a view and traps off UTF-8 boundaries —
  use `floor_char_boundary` before slicing untrusted text.
- Collections: `Vec<T>` (`push`, `get_view`, `get_cloned`, `sort`),
  `Map`/`Set`/`OrderedMap`/`SecureMap`, comprehensions
  `[x.clone() for x in xs if x.ok]`.
- Bytes: build in `std.bytes.Bytes`, take `[u8]`, return `Vec<u8>`;
  `to_str()` validates and owns, `into_str()` transfers storage.
- JSON: `@derive(std.Json)` for typed encode/decode;
  `std.json.Cursor` for dynamic documents (`field`, `index`,
  `opt_str`, `get_field`, `next_elem`, `next_field`, `raw`).
  Annotate `Option` results: `let v: Option<str> = cur.opt_str(k) ?? Option.None`.
- Host I/O under `std.sys.Host`: `Fs` (read_text/write_text/list/exists),
  `Stdio` (write_out/read_in/eprintln), `Env.var`, `Process`.
  `Process.run` fails on nonzero exit; `Process.run_status` returns the
  `Output { status, stdout, stderr }` — use it for shells and tools.
  `std.sys.command(prog)` + `std.sys.arg(mut cmd, a)` builds argv
  safely; `argv_command` **drops stdout by design**.
- Details and recipes: [references/stdlib-cookbook.md](references/stdlib-cookbook.md)

## Packages: check before you build

Blood ships a large first-party package set. Before writing a parser,
client, or codec, run `blood guide packages` and check for an existing
`pkg/*` (csv, toml, yaml, http, sqlite/bsqlite, pg, redis, regex, diff,
zip, tar, ui, tui, verify, mcp, git, …). Add with `blood pkg add csv`;
Blood's own packages lock to your compiler's release tag. Read the
locked package README (`.blood/pkgs/*/README.md`), not `dev` docs.
Capability grants (`caps`, `Grant`) bound what dependencies may access —
set them deliberately, especially `Net`, `Fs`, `Process`, FFI.
Details: [references/packages-cli-upgrading.md](references/packages-cli-upgrading.md)

## Testing and verification

- Inline `test "name" { ... }`, sibling `*_tests.blood`, property tests
  with `(seed: u64, mut t: std.Tape)`, shrinking + `--replay` tokens,
  `pkg/verify` for model checking, deterministic concurrency on the VM
  engine, fake service layers instead of mocks-by-hand.
- Test the seams effects give you: same code, `MemFs` in tests,
  real `Fs` in `main`. If a function is hard to test, its `needs` row
  is probably wrong.
- Finish gate: `blood test`, `blood check`, `blood lint`,
  `blood build` for binaries, plus one real run of the artifact.
- Details: [references/testing-verification.md](references/testing-verification.md)

## Diagnostics: read them, they name the fix

Blood diagnostics carry a code, both locations, and usually the exact
repair (`live_view`, `view_escapes`, `linear_not_consumed`,
`unhandled_failure`, `service_wiring`, `unwired_export`, …). Fix the
first fault; cascades (`callee_facts`) usually clear. Never silence a
diagnostic by weakening types (`clone` everything, catch-all `?? ""`)
without understanding which invariant it protects.
Playbook: [references/diagnostics-and-traps.md](references/diagnostics-and-traps.md)

## Field lessons (things that actually bit)

- `let mut` is removed syntax; locals are mutable until borrowed.
- String interpolation of a field needs braces: `"${call.name}"`,
  not `"$call.name"` (that interpolates `call`).
- `Option.None` often needs an annotated binding to infer its type.
- Enum-typed fields compare against variants: `e.kind == .File`,
  not `== "file"` (`std.sys.DirEntry.kind` is `FileKind`).
- A pattern binding from `is .Some(arr)` is a copy; bind
  `let arr = found` before mutating methods like `next_elem()`.
- `shell_command(...) ?? fallback` can fail type-checking; build
  `command("sh")` + args explicitly when you need a fallback.
- Linear child processes: no `?` while alive; phased protocol
  handshakes matter — pipelining an MCP `initialize` + request and
  closing stdin makes real SDK servers exit before answering.
- First `blood test`/`run` on a cold store is slow (seconds); warm
  `check` can be ~0.1s. Timing on shared VMs is jumpy — report ranges.
- `blood run -- args` passes args; `std.os.args()[0]` is arg one.

## Security and production posture

- Unaudited crypto/TLS: not for production, full stop. Use system
  `curl`/libraries for HTTPS and secrets until upstream changes this.
- `Map`/`Set` are not HashDoS-safe; `std.SecureMap` for untrusted keys.
- Capability grants are a real boundary for dependencies; `caps` does
  not limit caller-passed `needs` authority — review signatures too.
- FFI/`unsafe` only in declared local packages with justification;
  keep buffers alive while C holds pointers (`defer keep(v)`).
- Delete untrusted `.blood/` caches; treat downloaded packages as code.
- Details: [references/security-and-production.md](references/security-and-production.md)

## References in this skill

| Need | Read |
|---|---|
| Syntax, types, ownership, linear, closures | [references/language-and-ownership.md](references/language-and-ownership.md) |
| needs/fails/provide, errors, defer | [references/effects-errors-services.md](references/effects-errors-services.md) |
| stdlib recipes: text, JSON, FS, process, HTTP-via-curl | [references/stdlib-cookbook.md](references/stdlib-cookbook.md) |
| Tests, property, verify, deterministic concurrency | [references/testing-verification.md](references/testing-verification.md) |
| Manifest, caps, pkg, CLI verbs, upgrading | [references/packages-cli-upgrading.md](references/packages-cli-upgrading.md) |
| Concurrency, UI/TUI, FFI/Wasm, performance | [references/concurrency-ui-ffi-perf.md](references/concurrency-ui-ffi-perf.md) |
| Diagnostic codes and traps | [references/diagnostics-and-traps.md](references/diagnostics-and-traps.md) |
| Crypto/TLS, caps, FFI, production gate | [references/security-and-production.md](references/security-and-production.md) |
| Runnable, verified code | [examples/](examples/) (`blood test` inside) |

Upstream sources (MIT, Anomaly): the installed toolchain skill and
`blood guide` topics are the authority; this skill distills and extends
them. When this file and the installed toolchain disagree, the
toolchain wins — then update this skill.
