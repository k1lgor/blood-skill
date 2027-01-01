# Effects, errors, and services

Snapshot: blood 0.0.30. Authority: `blood guide effects`.

## Signatures

```blood
fn load(path: str) -> Config needs { std.sys.Fs } fails { std.sys.IoError, BadConfig }
```

- Return type first, then `needs`, then `fails`. Optional
  `requires cond` / `ensures { r => cond }` contracts (trap on breach).
- `needs { S }`: services/bundles the body uses. Never a layer, value,
  or function (`effect_kind_mismatch`).
- `fails { E }`: error types (struct/enum, `Discard`). A `fail` the row
  does not name is `unhandled_failure`.
- Tests infer the `fails` row; production code writes it out.
- Ambient capabilities belong in `needs`. If a helper needs the clock,
  filesystem, or network, its signature says so — that is the point.

## Services and provide

```blood
pub fn main() -> u8 needs { std.sys.Stdio } fails { std.sys.IoError } {
    provide { std.sys.Host } {
        run()?
        0
    }
}

test "clock" {
    provide { std.sys.Clock.Fixed } { assert std.sys.Clock.now() == 0 }
}
```

- Roots (`main`, tests) wire `provide { Layer } { .. }`; `main` leaves
  what it provides out of its own `needs`. `provide { std.sys.Host }`
  is roots-only and lazy; `std.os.Libc` is separate and needs FFI.
- One `provide` sorts dependencies and drops stateful layers LIFO.
  Wrapping layers (`layer S.Wrap: S needs { S }`) stack left to right
  above the base regardless of base position.
- A service is an open interface, also for pure code: a library asks
  `needs { S }`, any package can write a `layer`. This replaces
  dependency-injection frameworks and `dyn Trait` objects.
- `service S default L`: the default layer `main` builds must not fail
  or take params. Tests `provide` explicitly.
- Layers take `view`/`move` state (capturing a `mut` borrow is
  `layer_captures_borrow`), may declare `fails`, and register
  `defer`/`errdefer` (one direct call, no nested args).
- Design rule: every external dependency (FS, clock, network, RNG,
  process) enters through `needs`, so tests substitute fakes:
  `std.sys.MemFs`, `Clock.Fixed`/`Clock.Test`, `Env.Test`,
  `Stdio.Capture`, `Random.Fixed`, `Fs.Empty`.

## Failures: `?`, `??`, try/catch

```blood
@derive(Copy, Show) struct TooBig { n: u64 }

fn checked(n: u64) -> u64 fails { TooBig } {
    if n > 100 { fail TooBig { n } } else { n }
}

fn use(x: u64) -> u64 {
    let a = try { checked(x)? } catch { TooBig { .. } => 100 }
    a + (checked(x) ?? 100)
}
```

- `fail .NotFound`, `fail .Bad { code: 42 }`, `fail .Bad(42)` infer the
  type from the unique `fails` variant.
- `?` propagates failures; on `Option` it returns `.None` only in a
  function returning `Option`; on `Result` it returns `.Err`.
- `??` defaults a failure or `.None` (right-associative):
  `read_text(p) ?? ""`, `env_var ?? config_value ?? "default"`.
  Beware: `?? ""` also hides real errors — use it where absence and
  failure genuinely mean the same thing, and say so in a comment.
- `try { .. } catch { .. }`: name enum variants, join with `|`, pass
  others on with `_ => ?`. Catch-all swallowing (`_ => ()`, `_ => ""`)
  triggers `SilentCatch`/`EmptyCatchSwallow` warnings — handle or
  propagate, do not mute.
- `try f()` without `catch` turns one error type into `Result<T, E>`.
- Catch guards are pure read-only: no assignment, mutation, move,
  `defer`, `fail`, or `needs` calls.
- Uncaught failures print `blood failure:` and exit 1; traps exit 101
  in built programs. `main` returns `()` or a `u8` exit status.

## Choosing the failure channel

| Situation | Channel |
|---|---|
| Absence is normal (lookup miss, optional config) | `Option<T>`, `get_view`/`opt_*` |
| Recoverable, caller must decide (IO, parse, validation) | `fails { E }` typed errors |
| Programmer error (bounds, overflow, broken contract) | trap — fix the code |
| Agent/tool/user boundary needing a readable message | catch, return `"error: ..."` string |
| Cleanup that must run on every path | `defer` / `errdefer` |

Error types: bare per-package names (`sql.Error`), shared-field errors
as `kind: Error.Kind`. Give errors fields a caller can act on
(path, offset, code), not just a message string.

## defer and errdefer

```blood
fn write_line(path: str, line: str) -> () needs { std.sys.Fs } fails { std.sys.IoError } {
    let fd: std.os.Fd = std.sys.Fs.open(path, std.sys.OpenHow.Truncate)?
    defer std.sys.Fs.close_quiet(move fd)
    std.sys.Fs.write_all(fd, line)?
}
```

- `defer` runs in reverse order on fallthrough, `return`, `?`, `fail`,
  `break`, `continue`. Traps skip defers.
- `errdefer` runs only on failure and cannot fail.
- `defer close(move fd)?` propagates on normal exit; an existing
  failure wins during unwinding.
- Jumping out of a defer action is `jump_out_of_defer`.
- Keep C-held buffers alive to block end with `defer keep(v)` where
  `priv fn keep<T>(_v: T) {}` — last-use freeing otherwise ends the
  buffer's life before C is done with the pointer.

## Diagnostic codes in this area

| Code | Meaning / fix |
|---|---|
| `unhandled_failure` | `try`/fn misses a failure: catch it or add to `fails` |
| `unreachable_catch_arm` | arm cannot match: delete or fix the type |
| `service_wiring` | `provide` where the fn cannot hold it, or no provider: add `needs` or provide at root |
| `missing_provider` | layer needs an unprovided service: add to same `provide` or `needs` one level up |
| `effect_kind_mismatch` | `needs` named a layer/value/fn instead of a service/bundle |
| `invalid_error_type` | `fails` named a non-error type (e.g. `str`) |

## Service defaults and logging

Service operations can declare default argument values. Inspect the
service declaration before omitting arguments. For logging, helpers
that emit events need `std.Log`. Helpers that inspect captured events
need `std.sim.Log`. The `std.Log.Sim` layer supplies both.
