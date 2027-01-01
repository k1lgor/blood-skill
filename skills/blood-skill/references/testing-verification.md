# Testing and verification

Snapshot: blood 0.0.30. Authority: `blood guide testing`.

## The gates

```sh
blood test        # inner loop: selected tests + what they reach
blood check       # whole-package type/ownership/effects check
blood lint        # agent-oriented lints (unwired_export, lexicon, ...)
blood build       # binaries: check passing does not prove build passes
./the_binary      # one real run of the artifact
```

- `blood test` may skip untested `main()`; build+run covers it.
- No matching test exits 2 — a typo'd `-k` filter is not a pass.
- Cached results print `cached=N`; a fully cached run is not evidence.
- Non-test file targets run sibling `*_tests.blood` + 1-hop callers;
  `--all-reaching` widens. Bare names picking >500 tests need
  `--all-reaching` or `BLOOD_TEST_ALL_REACHING=1`.

## Writing tests

```blood
test "greets" { assert greet("blood") == "hello, blood" }

test "round trip" {
    provide { std.sys.MemFs } {
        std.sys.write_text("a.txt", "hi")?
        assert std.sys.Fs.read_text("a.txt")? == "hi"
    }
}
```

- Inline `test`, sibling `foo_tests.blood` (`*_spec.blood`,
  `tests.blood` also work). Tests allow `provide` and `?`, and infer
  the `fails` row.
- Attributes: `@tag("slow")`, `@skip("why")`, `@timeout(ms: 500)`,
  `@target(os: "macos"|"linux"|"windows"|"wasm")`.
- `assert` shows both sides of `==`. Helpers:
  `std.test.assert_eq(label, got, want)`, `fail_msg(label)`.
- `dbg(expr)` prints to stderr and returns the value (not in
  `--release`/Wasm; banned in external deps — use `std.Log` there).

## Fake layers, not mocks

Effects make substitution structural. Fresh state per `provide`:

| Real | Test layer |
|---|---|
| `std.sys.Fs` | `std.sys.MemFs`, `Fs.Empty`, `TempDir` |
| `std.sys.Clock` | `Clock.Fixed`, `Clock.Test` + `Clock.TestControl` |
| `std.sys.Env` | `Env.Test` + `Env.TestControl` |
| `std.sys.Stdio` | `Stdio.Capture`, `Stdio.Null`, `Stdio.BrokenPipe` |
| Random | `Random.Fixed` |
| Tasks | `std.tasks.Tasks.Deterministic` (VM engine) |

`std.r#test.TempDir` is linear: `with_prefix(p)`, `t.path()`,
`t.join(rel)`, `close(move t)`, `keep(move t) -> str`.
If code is hard to test, its `needs` row is wrong — fix the signature,
do not reach for globals.

## Property tests

```blood
test "all rows fit on the pages" (seed: u64, mut random: std.Tape) {
    let rows = random.pick(1000)
    assert page_count(rows) * 25 >= rows
}
```

- `(seed: u64)` runs seeds 0–7. With `mut t: std.Tape` it runs on the
  VM, draws input from the tape (`t.pick(n)`, `t.draw<T>()`), shrinks
  failures, and prints a `--replay bt1_...` token. Keep the token in
  the bug report; replay it after the fix.
- Sweep: `--seeds START:COUNT`, `--seed S`, `--fuzz N|Ns`.
- `pkg/verify` goes further: `verify.property`, `verify.compare`
  (differential), and model checking (`Model<S,A>`, `explore`,
  `liveness`, `conform`, `linearizable`) with `Proof` verdicts
  (`.Proved`, `.Bounded`, `.Sampled`, `.Violated`, `.Unknown`).
  Assert the verdict; `try_*` variants assert nothing by themselves.

## Deterministic concurrency

- `blood test --engine vm` runs `Tasks.Deterministic` on fibers:
  `sleep` is virtual time, `SimClock` moves with it. Native runs forks
  inline, so race outcomes differ — a native pass does not prove the
  deterministic schedule, and vice versa.
- Real services / `PoolTasks` forks can force native execution;
  `--engine vm` refuses them. Know which engine your test ran on.
- Sanitizers: `--release` with `--asan`/`--tsan`/`--ubsan`
  (`--ubsan` covers C/ObjC; Blood checks its own arithmetic/bounds).

## Verification habits for agents

1. Probe before you build: 10-line program, `blood check`, iterate on
   diagnostics. Cheaper than debugging 500 lines of guessed API.
2. Test at the boundary you ship: fake provider/server for network
   code, real MCP server for MCP clients, permission-denial path for
   permission systems, empty/missing/corrupt inputs for parsers.
3. Negative tests matter: denied paths, `.env` access, path escape,
   doom loops, timeouts, nonzero exits.
4. Report counts and commands, not adjectives: "11/11 tests,
   check+lint clean, build OK, mock + fake-provider + real-server e2e".
5. State what was not verified: platform, real API key, GUI, load.

## Isolated verification

Run check, test, and build in the intended package. Their store heads
are package-specific. A successful check in a sibling package does
not prepare this one for read-only access.

Inside `provide { std.Log.Sim }`, use `std.sim.Log.events()` to inspect
events or `std.sim.Log.drain()` to consume buffered records. See the
[executable tests](../examples/features.blood). VM-only runs skip or
refuse host effects such as the MemFs test. Run native tests before
reporting a complete pass.
