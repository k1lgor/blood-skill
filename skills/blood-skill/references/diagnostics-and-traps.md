# Diagnostics and traps

Snapshot: blood 0.0.30. Authority: `blood guide traps`, installed
skill `references/{errors,traps}.md`. Blood diagnostics name the code,
both locations, and usually the exact fix. Fix the **first** fault;
cascades (especially `callee_facts`) usually clear with it.

## Refusals (compile time)

| Code | Fix |
|---|---|
| `untyped_literal` | Annotate or suffix: `let x: u64 = 5`, `5u64`. Annotate one side only. |
| `unbound_name`, `dot_call` | Check spelling; values are `.Some(x)`/`.None`, paths use dots not `::`. |
| `syntax_error` | No `/* */`; `region`/`recur` are keywords (`r#region`); parenthesize `{ .. }`/closures in headers. |
| `loop_arity_mismatch` | `continue(..)` passes **all** loop state variables. |
| `infinite_loop_without_type` | `loop` needs `break`/`return`, or use `while true { .. }`. |
| `cannot_mutate_immutable_borrow` | Param needs `mut`, and call site `f(mut x)`. |
| `moved_read_param` | Read params cannot move out: `move` param, clone, or `to_owned()`. |
| `use_after_move` | Reassign before reuse, or borrow/clone instead of moving. |
| `live_view` | A view of the place is still used later. End the view's use, clone it, or write via index (`rows[i].n = ..`). |
| `view_escapes` | View of a local cannot return/store. Clone, `to_owned()`, or return a view of a parameter. |
| `region_escape_return` | Arena slice confined to its `provide { std.mem.Arena }` block. |
| `move_from_index` | Copy out of elements; extract owned via `Vec.take`/`Vec.replace`. |
| `mut_place_empty` | A `mut` place must be full at every exit; refill before return/`?`. |
| `call_aliases`, `aliased_call_arguments` | Split the call: bind the view/length to a local first. |
| `linear_not_consumed` | Consume on every path; no `?` while alive — `??`/`try-catch`/`defer` inside the scope. |
| `unhandled_failure` | Catch it or add the type to `fails`. |
| `unreachable_catch_arm` | Delete the arm or fix the error type. |
| `service_wiring` | Add `needs { S }`, or `provide` at the root only. |
| `missing_provider` | Add the layer to the same `provide`, or `needs` one level up. |
| `effect_kind_mismatch` | `needs` takes services/bundles, not layers/values/functions. |
| `invalid_error_type` | `fails` takes error structs/enums, not `str`. |
| `layer_captures_borrow` | Layers capture `view`/`move` state, never `mut` borrows. |
| `unsupported:closure`, `second_class_closure` | Capturing closures go straight into calls; stored closures are `fn(T) -> R` and cannot capture. |
| `totality_violation` | `requires` on trait methods is proved at concrete call sites in build/run/test. |
| `unwired_export` (lint) | Public fn only tests reach: wire it into the program or make it `priv`. |
| `callee_facts` | Cascade from an earlier fault. Fix the first diagnostic, re-check. |

CLI refusals: outside a `package.blood`/`workspace.blood` tree,
`check`/`test`/`build` exit 2 (`no_project` in JSON).
`--read-only-store needs an accepted head`: run `blood check` first.
`blood --json check` prints `{ ok, diagnostics }` for tooling.

## Runtime traps

Native `blood test` prints `blood trap: <code>` and exits 1. Built
programs exit **101** on traps, **1** on uncaught failures.

- `integer_overflow`: checked `+ - *`, unary `-`. `@overflow(wrap)`
  wraps per function; `/ 0` and `MIN / -1` still trap.
- `shift_out_of_bounds`, `division_by_zero`.
- Conversions never trap: `(-4).to_u64()` wraps to a huge value.
  Clamp first: `std.num.max(n, 0).to_u64()`,
  `std.num.clamp(n, 0, 255).to_u8()`. Float→int saturates; NaN → 0.
- `utf8_boundary`: `s[a..b]` cut a character. `floor_char_boundary`
  before slicing; collect external text as bytes, `to_str()?` after.
- `bounds_check`: `[i]` traps; `get_view(i)`/`get(i)?` do not.
- `requires_violation` / `ensures_violation`: contract breach.
- `assertion_failed`: native test prints `blood failure: assert failed`.
- `empty_read`, `use_after_free`, `double_free`, `change_under_view`:
  ownership checker gaps or FFI misuse — reproduce minimally, check
  version, report upstream with the pinned version.
- `step_budget_exceeded` / `heap_budget_exceeded` /
  `buffer_copy_budget_exceeded`: `@budget` on a test wrapper, not a
  hot leaf.

## Clone traps (silent copies)

| Clones | Prefer |
|---|---|
| `Vec.append_cloned(mut v, more)` | `append_move` / `append_copy` |
| `Vec.slice(v, a, b)` | `v.view_of()[a..b]`, `v.slice_mut(a, b)` |
| `v.get(i)`, `find(p)`, `filter(k)` | `v.get_view(i)` / `v[i]`, `find_index(p)`, `retain(k)` |
| `Map.get`, `lookup*`, `OrderedMap.get` | `get_view(k)`, `get_view_str(key)`, `value_view_at(i)` |
| `Map.keys/values/entries` | `keys_view()`, `for_each`, `into_entries()` |
| `s[a..b].clone()` into a local | `let tail: view str = s[a..b]` |
| `bytes.to_str()?.clone()` | `to_str()` already owns; drop the clone |

`std.buf.get` borrows and traps; `Vec.get` and `std.json.Value.get`
clone on a hit. Know which `get` you are calling.

## Not here yet (design around, do not fake)

- No imports: `@prelude` bare names + full paths only.
- No `dyn`, associated types, generic trait methods. Use enums,
  `<T: Trait>`, or a `service` with a layer per case.
- No implicit sharing, arithmetic overloads, or `as` casts.
- No `Map.iter()`/`Vec.iter()`: `for_each`, `map`/`filter`/`fold`,
  `keys_view`, comprehensions.
- Second-class closures cannot name failures; pass literals directly.
- No `String`/`Substring`: `str`, views, `std.bytes.Bytes`.
- No guaranteed tail calls: `loop` + `continue(..)`.

## Debugging method

1. Read the first diagnostic fully — code, both spans, suggested fix.
2. Shrink to a probe program; `blood check` it in isolation.
3. `blood show --expanded SYM` for derive surprises;
   `blood show --callers SYM` for wiring questions.
4. `dbg(expr)` in tests; `blood test --trace TEST` for VM verdicts,
   frames, and the last 256 events; `--show-output` for prints.
5. Version-check every claim: `blood --version`, and whether the docs
   you read match that release (not `dev`).

## Silent constant binding

Since 0.0.26, `Sample { EXPECTED }` in a pattern binds a local even
when a constant or unit variant has that name. To compare against a
constant, write `Sample { EXPECTED: EXPECTED }` in a match arm. Test a
nonmatching input too. See [features](../examples/features.blood).
