# Concurrency, UI, FFI, performance

Snapshot: blood 0.0.30. Authority: `blood guide concurrency|ui|ffi|perf`.
These are the areas where guessing APIs hurts most — read the guide and
the locked package README before writing code.

## Structured concurrency

Task code declares `needs { std.tasks.Tasks }`; roots provide
`std.tasks.PoolTasks` (OS threads; inline on wasm32). `main` omits
`Tasks` from its own `needs`.

- `scope { ... }` joins on exit; `scope(max_concurrency = N)` bounds
  it (literal N; runtime limit via `std.tasks.for_n_bounded`).
- `fork { expr }` → linear `Task<T,E>`; `Task.join(move t)`,
  `join_ok`, `cancel` (scope still joins).
- `all { a(), b() }`: failure cancels+joins siblings, then propagates.
  `race`: first result wins, siblings cancelled+joined. `race_ok`:
  first success, else first error.
- `with_timeout(d) { ... }` fails `std.tasks.Timeout`; blocked work
  needs concurrent `Tasks`.
- Cancellation: `scope_token()`, `CancelSource`; wakes `sleep`,
  channel send/recv, wait flags, most socket waits (which then fail
  `IoError` `.Other { code: ECANCELED }` outside defers). It does not
  wake `Semaphore.acquire`/`Latch.wait` — use their `_timeout` forms.
- Deterministic tests: VM engine + `Tasks.Deterministic` + virtual
  time. Native forks run inline; schedules differ. See testing ref.

## Parallel CPU work

- `std.tasks.Tasks.width()` = pool parallelism (`BLOOD_THREADS` caps).
- `par_map` preserves order; `par_for` visits all even if cancelled;
  `par_map_dynamic` work-steals; `par_for_chunks_mut` hands disjoint
  `mut` slices (chunk_len 0 traps).
- Workers reach only `shareable` services/state (`Mutex`, `Atomic`,
  `Shared`). Most `std.sys` I/O lends the slot; most `std.os`/C calls
  do not. Pad contended atomics (`@align(128)`, `CachePadded<T>`).

## Atomics, Mutex, Shared, channels

- `std.sync.Atomic<T>`: `new`, `load`/`store` with
  `std.sync.Ordering.{Relaxed,Acquire,Release,AcqRel,SeqCst}`,
  `fetch_add`, `compare_exchange -> (T, bool)`.
- `std.sync.Mutex<T>`: linear, zero-heap; `m.with { mut v => ... }`;
  re-entry/poison trap; failure unlocks.
- `std.sync.Shared<T>`: linear atomic-RC; `share()` inside `fork`,
  `with`/`with_mutex` (forwards `fails`), explicit `release*`.
- `std.sync.Channel<T>`: linear MPMC FIFO, `Channel.new(cap)`
  (0 = unbounded). `try_send`/`try_recv` return tagged results;
  `send`/`recv` block (`recv` fails `ChannelClosed`). Close inputs
  before joining; bound outputs before joining blocked senders.
  Sinks (`ch.sink()`, `Sink.share`) for multi-producer.
- `WaitFlag`: fd-less signaling, `notify_all`, `wait_timeout`.

## UI and TUI

- `pkg/ui`: native windows (macOS/Linux/Windows, iOS/Android/web).
  Desktop entry `ui.app.run(title, w, h, state, draw, on) -> u8`;
  `draw: (S, mut ui.View<Msg>)`, `on: (mut S, move Msg, mut ui.Cmds<Msg>)`.
  Use an inline closure for `on` when calling `needs` functions —
  callback types cannot write `needs`.
- Layout groups are `defer`-scoped blocks (`v.col/row/stack/scroll`);
  leaves `v.text/button/label/toggle/field/editor/canvas`.
  `ui.Box` is layout-only (`w` defaults `.Fill`, `h` `.Hug`);
  `ui.Style` owns padding/colors/font/radius; derive with `with_*`,
  never cache a `StyleId` across frames.
- `ui.Color` is linear RGBA: blend with `over_srgb`/`mix_srgb`, not
  raw channel interpolation.
- Manifest: `ui` needs `allow_ffi: true` + the relayout callback;
  `ui.app` needs `allow_ffi: true`.
- Tests: `ui.FakeShell`, `ui.Window.headless(.Dark)`, `OutlineText`;
  warm twice + `invalidate()` before allocation assertions.
- `pkg/tui`: retained-frame terminal UI, zero C. Stateful leaves need
  `key: str`; external strings go through `v.text_untrusted`;
  `tui.Box` defaults differ from `ui.Box` (Hug/Hug/Stretch).
  `pkg/terminal` is the cell/input layer under it;
  `terminal.sanitize(s)` for untrusted output.

## FFI, C ABI, WebAssembly

- FFI is capability-gated: manifest `ffi: Ffi { symbols: [...] }`
  (exact or trailing `*`; `"@indirect"` never matches `*`), deps need
  `allow_ffi`/`allow_callbacks` grants. Justify every FFI surface.
- Imports: `extern service Name { fn op(p: T) -> R = "c_symbol"; }`.
  `[T]`/`mut [T]` pass `(ptr, size_t)`; `@ptr` passes flat pointers
  (`Option<[T]>` = nullable). `@repr(C)` structs/enums are ABI shapes;
  `s: S` is `const S*`, `mut s: S` is `S*`, `move s: S` by value.
- Buffers free after last use even if C holds the address:
  `defer keep(v)` with `priv fn keep<T>(_v: T) {}`.
- `std.ffi.CStr`: `c"..."` static; `from_str` needs `std.mem.Arena`,
  fails `Malformed` on NUL. Raw pointers need `std.Unsafe`.
- Exports: `@export("f") pub fn f(...) -> i32` — non-generic, no
  `fails`, restricted `needs`. NULL traps on entry; use
  `Option<Ptr<T>>` when C may pass NULL. Native lib entries return
  zero on trap; check `blood_last_trap_code()` on the same thread.
- `abi.C` derives C11 declarations/headers; `bind.Pack` derives
  varint packing.
- Builds: `--emit cdylib|staticlib|dylib|ir`, `--emit-header`,
  `--target` (Apple slices, Linux glibc/musl, wasm32-wasip1,
  wasm32-unknown-unknown). Wasm: 1 thread, WASI stdio only,
  SIMD128 on, JS `u64` is `BigInt`, refresh views on `memory.grow`.

## Performance

Measure first: same machine, one change, old/new interleaved.

| Question | Tool |
|---|---|
| Which compiler stage is slow? | `--self-profile[-json\|-trace]` |
| Where does my program spend time? | `blood profile ENTRY --lines` |
| What does it compile to? | `blood profile ENTRY --fn SUB --asm` |
| Allocations / live heap? | `--alloc`, `--heap-live` |
| Traps/spills left? | `--static`, `--prove` |
| Regression? | `--save TAG` then `--compare TAG` (exit 2 on rise) |
| A vs B? | `--against CMD` paired runs |

- `blood bench` runs public `bench_*` fns (`mut b: std.perf.Bencher`
  → `u64`, no `needs`/`fails`/generics).
- Release builds keep overflow checks; compare against rivals that do
  too. `@overflow(wrap)` is per-function, wrapping math only.
- `@budget(max_heap_allocs: 0, ...)` traps on the allocation that
  breaks it; put budgets on private test wrappers, not hot leaves.
- `@inline` hints, `@cold` slow paths, SIMD via `std.simd.*`
  (prefer two `u8x32` over `u8x64` on x86-64-v3; avoid `pdep`/`pext`
  without measuring — slow on AMD Zen 1/2).
- Hidden clones: `get` clones, `get_view` borrows; reuse buffers with
  `clear()`; build output in `Bytes`; sort once; move, don't clone.
- `BLOOD_CPU=native|generic|<clang name>`; default x86-64-v3 (AVX2)
  / apple-m1. State CPU assumptions in every benchmark report.

## Native link migration

Use `Ffi.links` for target-specific native linking. Preview
`blood rewrite --pass ffi-links` on POSIX to migrate legacy OS keys.
Review the selected targets and libraries before applying. Check
`allow_ffi` on parents forwarding FFI outside the granted `via` chain.
