# Stdlib cookbook

Snapshot: blood 0.0.30. Exact signatures: `blood guide std`,
`blood map --sig 'std.*'`, `blood show --docs SYM`. Params borrow
unless `mut`/`move`. Recipes below are field-verified patterns.

## CLI skeleton

```blood
namespace app

pub fn main() -> u8 fails { std.sys.IoError, std.Malformed } {
    provide { std.sys.Host } {
    let args = std.os.args()          // args[0] is the FIRST argument
    if args.len() == 0 {
        std.sys.Stdio.eprintln("usage: app FILE")
        return 2
    }
    let text = std.sys.Fs.read_text(args[0])?
    std.sys.Stdio.write_out(text)?
    0
    }
}
```

- `std.os.args()` needs `std.sys.Env` (inside `Host`).
- Exit status is `main`'s `u8` return; uncaught failure exits 1,
  trap exits 101.
- Flag parsing: hand-roll a `loop (i: u64 = 0)` with `continue(i + 2)`
  for value flags; unknown `--flag` should exit 2 with usage.

## Text

```blood
s.len()  s.is_empty()  s.starts_with(p)  s.ends_with(p)  s.contains(p)
s.find(p)            // fails NotFound; find_from(p, at)
s.trim()             // owned copy
s.split("/")         // Vec<str>; count occurrences: s.split(x).len() - 1
s.lines()            // Vec<str>
s.replace(old, new)  // all occurrences; check count first for edit-one
std.text.join(parts, ", ")
s.push(t)            // append; no + on str
```

- Slicing `s[a..b]` views and traps off UTF-8 boundaries. For
  truncation: `let cut = s.floor_char_boundary(max)`, then `s[0..cut]`.
- `s.byte(i)` in a hot loop rechecks storage; take `let b: [u8] = s`
  once. `s.chars()` iterates `u32` codepoints.
- Numbers: `std.num.parse_u64(s) ?? 0`, `parse_i64`, `parse_f64`;
  conversions `x.to_u64()` wrap silently — clamp first
  (`std.num.clamp(n, 0, 255).to_u8()`).

## Collections

```blood
let xs: Vec<str> = []
xs.push(item.clone())              // push stores by move
let first = xs.get_view(0)         // Option<view str>, no clone
let owned = xs.get_cloned(0)       // Option<str>
xs.sort()                          // in place; xs.clone().sort() to keep
let m = Map.new<str, u64>()
m.insert(move key, 1)
let v = m.get_view(key)            // Option<view V>; m.get(key) fails+clones
let n = m.get_cloned(key) ?? 0     // ?? needs owned: get_view ?? 0 mismatches
```

- `Map` keeps insertion order until `.remove`; `shift_remove` keeps
  order. `OrderedMap` always keeps order. `Set`: `insert -> bool`.
- Untrusted keys: `std.SecureMap` (plain `Map`/`Set` are unseeded).
- Avoid `Vec.remove(0)` in loops (shifts); use `std.VecDeque`,
  a cursor index, or `for x in move v`.
- Byte keys: `Map<Vec<u8>, V>` + `m.index_of_slice(data[a..b])?`.

## Bytes and binary formats

Rule: take `[u8]`, build in `std.bytes.Bytes`, return `Vec<u8>`.

```blood
let out = std.bytes.Bytes.with_capacity(1024)
out.push_str("header\n")
out.push_u32_be(payload.len().to_u32())   // framing: patch later with put_u32_be
out.push_bytes(payload)
let vec = out.into_vec()                  // zero copy
let text = vec.to_str()?                  // validates UTF-8, owned
```

- `Bytes.new()`, `zeroed(n)`, `resize(n, fill)`, `clear()` keeps
  capacity, `consume(n)` drops a prefix.
- `std.bytes.Reader` (zero-alloc cursor): `u8()`, `u32_le()`/`_be()`,
  `take(n) -> Option<[u8]>`, `pos()`, `remaining()`.
- `bind.Pack`: canonical varints + ZigZag; `@derive(bind.Pack)` for
  struct packing. LEB128 lives in `pkg/binfmt`.
- `validate_utf8(d)` no-alloc check; `from_utf8_lossy` for display;
  `Fs.read_text` fails `Malformed` on non-UTF-8 — read bytes instead
  when the file might not be text.

## JSON

Typed (preferred when the shape is known):

```blood
@derive(std.Json, Eq, Show)
pub struct Msg { role: str, content: str }

let wire = std.json.encode(Msg { role: "user", content: "hi" })
let back = std.json.decode<Msg>(wire)?        // fails std.json.Bad
```

Dynamic (provider APIs, config, tool arguments):

```blood
let cur = std.json.Cursor.new(std.bytes.of_str(body))
let message = cur.field("choices")?.index(0)?.field("message")?
let content = message.str_or("content", "")?
let calls = message.get_field("tool_calls")?   // Option<Cursor>
if calls is .Some(found) {
    let arr = found                            // explicit local copy
    loop (i: u64 = 0) {
        let elem = arr.next_elem()?
        if elem is .None { break }
        if elem is .Some(call) {
            let name = call.field("function")?.str_or("name", "")?
        }
        continue(i + 1)
    }
}
let raw = std.text.from_utf8_slice(message.raw()?)?   // preserve verbatim
```

- `opt_str`/`opt_u64`/`opt_bool` need annotated bindings:
  `let v: Option<str> = cur.opt_str(k) ?? Option.None`, then `v ?? ""`.
- `next_field()` iterates objects: `f.key_raw` is `[u8]`,
  `f.value` a `Cursor`. `raw()` returns the exact source slice —
  use it to forward assistant/tool messages byte-for-byte.
- Building JSON by hand: quote strings with `std.json.encode(s)`,
  never interpolate raw user text into JSON.

## Filesystem

```blood
let text = std.sys.Fs.read_text(path) ?? ""        // needs Fs
std.sys.write_text(path, content) ?? ()
let exists = std.sys.Fs.exists(path) ?? false
std.sys.Fs.make_dir_all(parent) ?? ()
let entries = std.sys.Fs.list(dir) ?? []           // DirEntry { name, kind, hidden }
for e in entries {
    if e.kind == .File { }                          // FileKind enum, not "file"
}
let parent = std.path.parent(path) ?? ""
```

- `read_text` fails `IoError` + `Malformed`; `read` returns bytes.
- `Fs.read_into(path, mut bytes)` appends; `clear()` first to replace.
- Path safety for agent/tool code: reject absolute paths, `..`
  components, `.env*`, and your own state dir before touching disk.
- `pkg/walk` walks trees respecting `.gitignore`; `pkg/watch` watches.

## Environment, stdio, line input

```blood
let home = std.sys.Env.var("HOME") ?? ""
std.sys.Stdio.write_out("prompt> ")?
let buf = std.bytes.Bytes.new()
let n = std.sys.Stdio.read_in(mut buf)?   // 0 = EOF; chunk, not a line
```

- `read_in` returns chunks. A REPL needs a line reader that buffers
  `pending` text and queues complete lines (piped input arrives in
  one chunk with many lines). See bloodcode-lite's `LineReader`.
- `Stdio.eprintln(s)` never fails; `write_out`/`write_err_bytes` fail
  `IoError`. `Stdio.read_all_bytes(cap)` caps input, probing one byte
  over. `is_tty(fd)` distinguishes terminal from pipe.

## Processes

```blood
// argv-safe, captures stdout+stderr, nonzero is data not failure:
let cmd = std.sys.command("curl")
std.sys.arg(mut cmd, "-sS")
std.sys.arg(mut cmd, url)
cmd.timeout_ns = 30000000000
let out = std.sys.Process.run_status(cmd) ??
    std.sys.Output { status: .Unknown, stdout: "", stderr: "spawn failed" }
// out.status: std.sys.Exit = .Code { code } | .Signal { number } | .Unknown
```

- `Process.run` fails `Nonzero` on nonzero exit — wrong for shells,
  compilers, and tools whose failure output you need. `run_status`
  only fails `IoError`.
- `argv_command(argv)` **drops stdout** (compiler/linker shape).
  Use `command` + `arg` when you need output.
- Shell: `command("sh")` + `"-c"` + script. Never build shell strings
  from untrusted input when argv form exists.
- `cmd.env = .Some(pairs)` replaces the whole environment — merge
  with `std.sys.Env.vars_bytes()` first if the child needs `PATH`.
- Interactive/piped children: `std.sys.spawn_io(cmd,
  SpawnOptions.piped())` returns a **linear** `IoChild`:
  `write_all`, `read_stdout_within(mut buf, ns)`, `close_stdin`,
  `try_wait`, `close()`/`abort()`. No `?` while it is alive.
  Protocol handshakes must be phased: send `initialize`, wait for the
  response, then send the request — pipelining + closing stdin makes
  real MCP SDK servers exit before answering.
- Batch/parallel: `run_batch`, `run_argvs`, `run_capture_batch`.

## HTTP and APIs (the TLS rule)

Inspect HTTP signatures for `tls.Tls` and choose an explicit backend
as described in [security](security-and-production.md). Blood's `pkg/http` exists, but `pkg/http/tls` / `pkg/tls` are
**unaudited — not for production**. For real HTTPS APIs, shell out to
system `curl` until upstream changes that:

```blood
// key in a header file (wiped after), never in argv (visible in ps)
std.sys.write_text(".state/headers.txt",
    "Content-Type: application/json\nAuthorization: Bearer $key\n") ?? ()
let cmd = std.sys.command("curl")
std.sys.arg(mut cmd, "-sS")
std.sys.arg(mut cmd, "--max-time"); std.sys.arg(mut cmd, "120")
std.sys.arg(mut cmd, "-X");         std.sys.arg(mut cmd, "POST")
std.sys.arg(mut cmd, url)
std.sys.arg(mut cmd, "-H");         std.sys.arg(mut cmd, "@.state/headers.txt")
std.sys.arg(mut cmd, "--data-binary"); std.sys.arg(mut cmd, "@.state/request.json")
let out = std.sys.Process.run_status(cmd) ?? fallback
std.sys.write_text(".state/headers.txt", "") ?? ()   // wipe
```

Plain HTTP (localhost, tests) can use `pkg/http` directly. Check
`blood guide packages` and the locked `pkg/http` README for its API;
do not guess it from memory.

## Time, random, misc

- Clock is a service: `std.sys.Clock` with `Fixed`/`Test` layers for
  deterministic tests; `std.perf.now_ns()` for timing (no `.Clock`
  capability needed).
- Random likewise: service + `Random.Fixed` in tests; property tests
  draw from `std.Tape` instead.
- `std.path`: `join`, `parent`, `normalize`, `relative`.
- `std.compress`: gzip/deflate/zstd in std; brotli/lz4/xz/zip/tar in
  `pkg/*`.
