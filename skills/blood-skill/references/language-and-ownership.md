# Blood language and ownership reference

Snapshot: blood 0.0.30. Authority: `blood guide language`,
`blood guide ownership`, installed toolchain skill. Re-verify on upgrade.

## Files and namespaces

- One `package.blood` per package; `workspace.blood` groups members.
- `namespace a.b` runs to the next `namespace` or end of file. No imports:
  write full paths (`std.sys.Fs.read_text`) or bare `@prelude` names
  (`Vec`, `Option`, `Result`, `Map`, `Set`, `Ordering`, `NotFound`).
- Dot paths only, never `::`. `//` and `///` comments only. No trailing
  `;`, one statement per line, empty block is `{}`.
- Package name matches folder/namespace: `Package { name: "ui.desktop" }`
  in `pkg/ui/desktop`, `namespace ui.desktop`. Internal subfolders keep
  the parent namespace; a child `package.blood` marks capability/FFI/
  optional-dependency boundaries. Fold 3+ `x_*` files into `x/`.

## Definitions and visibility

```blood
namespace shop.cart
@derive(Copy)
pub struct Line { sku: str, qty: u64 = 1 }
@derive(Copy, Eq, Show)
pub enum Status { Open, Paid { at: u64 } }
pub fn Line.total(l: Line) -> u64 { l.qty * 3 }
```

- `pub` exports items/fields; `priv` hides them. Bare items are public
  today — always mark new items explicitly.
- A `priv` free function is callable by short name from sibling files in
  the same package+namespace; a `priv` method stays in its file.
- `priv` fields: readable in-package; writable/constructible only in the
  defining namespace.
- A `T.f` taking `T` first is a method. Constructors: `T.new`,
  `T.from_*`, `T.open`.
- Struct defaults, update syntax `Row { n: 6, ..old }`, shorthand
  `Row { next, n: 0 }`. Recursive types via `Vec`/`Box`; enums recurse.
- Call labels fill one struct parameter: `list("ab", offset: 5)`.
  A label never names a parameter.

## Types

- `u8..u64`, `i8..i64`, `f32`, `f64`, `bool`, `str`, `[T]`, `[T; N]`,
  `Vec<T>`, `Option<T>`, `Box<T>`, tuples `(A, B)` (`.0`/`.1`),
  `view T`, `Shared<T>`, `Channel<T>`.
- No `dyn`, no associated types, no generic trait methods, no `String`,
  no `as` casts, no operator overloading beyond `Eq`/`Ord`.
  Alternatives: enums for closed sets, `<T: Trait>` generics, a
  `service` with a layer per case.
- Refinement types: `type Percent = u64 where self <= 100` traps on
  violation; `Percent.check(n) -> Option<Percent>` validates.
- `@derive(...)` writes impls: `Copy`, `Eq`, `Ord`, `Show`, `Hash`,
  `std.Json`, `abi.C`, `bind.Pack`, `std.SoA`, … Never derive `Clone`
  (built in) and never hand-impl structural traits
  (`std.Clone`, `std.Copy`, `Discard`).
- Make illegal states unrepresentable: an enum `Door { Open, Closed,
  Locked }` beats `open: bool, locked: bool`.

## Strings and interpolation

- `"$name"` for a bare local, `"${expr}"` for anything longer.
  `"$u.name"` interpolates `u` then literal `.name` — a classic bug.
- Interpolated values need `Show`; derived `Show` prints `Status.Open`.
- `$$` is a literal dollar. Raw strings `r#"..."#`, byte strings
  `b"..."`, C strings `c"..."`.
- No `+` on `str`: `s.push(t)`, interpolation, or `std.bytes.Bytes`.
- `s[a..b]` is a view and traps if it cuts a UTF-8 character;
  `floor_char_boundary` first for untrusted offsets.

## Enums and pattern matching

- Constructors: `Shape.Pt(3, 4)`, `.Pt(3, 4)`, multi-field
  `.Note { tag: "ok" }`, units `.None`. No bare `Some(x)`.
- `if x is .Some(v)`, `k is .A | .B`,
  `let .Some(v) = x else { return }`, exhaustive `match` with guards
  `x if cond => ...`. No range/slice patterns. `is` binds tighter
  than `??`. Tuple match: `match (a, b) { (.Some(x), .Some(y)) => ... }`.
- `match` copies enum payloads; `match move x` hands owned values on.
  For secrets needing zeroing, use flat non-`Copy` structs /
  `std.crypto.Secret` (and see the crypto gate).

## Loops and iteration

```blood
for i in 0..n { }
for x in xs { }        // borrow
for x in mut xs { }    // edit in place, no aliasing xs
for x in move xs { }   // consume/drain FIFO
loop (i: u64 = 0, acc: u64 = 0) {
    if i > n { break acc }
    continue(i + 1, acc + i)
}
```

- Stateful `loop` ends every path in `continue(..)`/`break`;
  `continue` passes **all** state variables.
- `for` walks ranges, arrays, slices, `Vec`, `std.Iter`; use
  `text.chars()`, `map.keys_view()`, `set.items_view()`,
  `bytes.view_of()` for the rest. `for` may take `else`.
- No guaranteed tail calls: use `loop` + `continue`.
- Comprehensions: `[entry.name.clone() for entry in entries if entry.ok]`.

## Generics, traits, closures

- `fn twice<T>(x: T, f: T -> T from { f }) -> T`. Type args infer;
  write `<T>` explicitly only when unconstrained.
- Plain `<T>` requires `Discard`; `<T: ?Discard>` accepts linear values.
- Closures are second-class: capturing closures go straight into calls
  (`xs.filter { x => x.ok }`, zero-arg `retry() { ... }`). A stored
  closure type `fn(T) -> R` cannot capture. Closure types: `A -> B`,
  `() -> R`, `(mut T) -> R`, clauses `from { .. }` then `fails E`.
- Parenthesize `{ .. }` values and closures in `if`/`while`/`for`/
  `match` headers.

## Ownership model

One writer or many readers, no lifetime syntax: a *place* is a local or
a path into one; the checker tracks each view's *origins*.

| Param | Meaning | Call site |
|---|---|---|
| `x: T` | read borrow | `f(x)` |
| `mut x: T` | exclusive borrow, may write | `f(mut x)` |
| `move x: T` | takes ownership | `f(move x)` |

Dot-receiver `mut` is automatic (`v.push(x)`); free functions need the
explicit `mut`/`move` at the call site. Sinks (`Vec.push`,
`Map.insert`) store by `move`.

Rules that produce diagnostics:

1. Direct arg-0 `mut` evaluates first; other args reserve
   (`call_aliases`, `aliased_call_arguments`).
2. `move s` is gone until reassigned (`use_after_move`). A field can
   move out alone; refill before using the whole struct.
3. A loan ends at the holder's last use — not at block end.
4. A live view blocks writes/moves of its place (`live_view`);
   sibling fields stay writable.
5. `rows[i].n = ..` writes in place; `let r = rows[i]` views.
6. A `mut` place is empty between statements, full at exit
   (`mut_place_empty`).
7. Copy out of an element, never move (`move_from_index`); use
   `Vec.replace`/`Vec.take` to extract owned elements.
8. Returned views carry sources' origins (`from { a, b }` sets the
   ceiling); locals cannot escape (`view_escapes`).
9. Arena slices are confined to their `provide { std.mem.Arena }`
   block (`region_escape_return`).
10. `Vec<view str>` is fine; `Vec<str>` never holds views — clone.

## Buffers and copies

- 64-bit `buf<T>`/`Vec`/`str` are 24B `{ptr,len,cap}`; `str` ≤23B is
  inline; `Box<T>` is 8B. No hidden refcounts, no copy-on-write.
  Recursive enum cells are uniquely owned, deep-copied on `.clone()`.
- `v[i]`, `for x in v`, `Map.get_view` borrow; `Vec.get`/`Map.get`
  clone on a hit. Prefer `get_view`/`get_cloned` (`Option` results).
- Clone ladder: borrow → `move` → `.to_owned()`/`.to_vec()` →
  `.clone()`. Naming mirrors it: `as_*` borrows, `to_*` copies,
  `into_*` consumes, `from_*` constructs/validates.
- Reuse buffers with `.clear()` (keeps capacity); reserve with
  `Vec.with_capacity<T>(n)` / `Bytes.with_capacity(n)`.

## Linear types

`linear` values must be consumed exactly once on every exit path
(`linear_not_consumed`): `std.os.Fd`, `Task<T,E>`, `Shared<T>`,
`Channel<T>`, `IoChild`, `TempDir`, `kv.KvDb`, …

- No `?` early-return while a linear value is alive. Handle failures
  with `??`/`try-catch` inside the scope, or `defer`/`errdefer`
  cleanup. Cleanup errors must be handled before returning a linear
  value, or the transfer is cancelled.
- `Option<linear T>`: `if x is .Some(v)` borrows unless `move x`;
  fresh values destructure with `let .Some(v) = x else { return }`.
- Linear collections: `Vec.new_linear<T>()`, `push_linear`,
  `pop_linear`, `Vec.drain_with(move v) { move x => ... }`.
- Swap without clones: `std.mem.take(mut x)`,
  `std.mem.replace(mut x, move v)`, `Vec.take`, `Vec.replace`.
- `Shared<T>` is linear atomic-RC: `new`/`share()` (inside `fork`)/
  `release`, mutex and atomic variants. Sharing is always explicit.

## Naming (the lexicon)

- No stutter: `csv.parse_row`, not `parse_csv_row`. No `_exn`/`io_`/
  `_async` suffixes — `fails`/`needs` already say it.
- `snake_case` files/functions/fields, `UpperCamel` types/variants,
  kebab-case app folders/packages, `*_tests.blood` tests.
- `remove` keeps order, `swap_remove` does not; `get` fails+clones,
  `get_view`/`get_cloned` return `Option`; `try_*` only for immediate
  non-blocking calls; predicates `is_*`/`has_*`/`contains`.
- `Error` (bare, per package), `Options` (per-call), `Config`
  (long-lived), `Context` (request-scoped, not hidden services).
  Spell them out; no `Opts`/`Cfg`/`Ctx`.
- `Owner.Companion` for helpers (`Record.Kind`, `Client.Request`);
  layers named after service + behavior (`std.sys.Net.Live`,
  `std.sys.Clock.Fixed`).
- Enable `{"lexicon": true}` in `blood-lint.json` to enforce outside
  `std/`/`pkg/`.

## Visibility and linear boxes

Bare `@sealed` limits who can implement a trait, supply a layer for an
ordinary service, or construct, update with `..`, or destructure a struct.
Outside its defining scope, use the public API. Write plain `impl`.
Blood rejects `pub impl`, `priv impl` with an all-public head, and
visibility modifiers on individual `impl` or `layer` operations.

`Box.new` accepts linear values. Borrow with `view` or consume the box
with `Box.into_inner(move boxed)` and discharge the inner value's
obligation. See the Shared handle test in [features](../examples/features.blood).
