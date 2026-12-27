# blood-skill — teach your AI agent Blood

[![skills](https://skills.sh/badge.svg)](https://skills.sh) ·
[npx skills add k1lgor/blood-skill](#install)

**Stop your coding agent from hallucinating Blood.**

Blood is a new systems programming language (ownership, linear types,
views, effect tracking, first-class failures) — and agents that
"know" it from memory invent plausible non-Blood. blood-skill is a
curated skill package that makes Claude Code, Codex, OpenCode,
Gemini CLI, and 70+ other agents actually write, build, test, and
ship real Blood code.

- **1 router, 8 deep references, ~1,450 lines** of distilled
  documentation — not a stub, a full field manual.
- **Never-code-from-memory rule** baked in: the skill steers the agent
  to the installed toolchain's signatures (`blood map --sig`,
  `blood show --docs`, `blood guide`) instead of stale prose.
- **A runnable, verified examples package** inside the skill, so the
  agent can pattern-match real, passing code.
- **Version-pinned** against blood 0.0.25, with an upgrade path
  (`references/packages-cli-upgrading.md`) for when the toolchain
  moves.
- **Installs as `blood-skill`** — never shadows the `blood` compiler
  binary in skill listings.

Written against **blood 0.0.25** (2026-12-27), distilling the upstream
toolchain skill + `blood guide` topics (Anomaly, MIT) and field
lessons from real Blood programs. Blood is pre-alpha and moves fast:
the installed toolchain's own `share/skill/` and `blood guide` always
win over this snapshot.

## Install

One line, no clone — the agent-skills CLI handles the rest:

```sh
npx skills add k1lgor/blood-skill
```

Prefer explicit flags? Project scope by default; `-g` for user
(global) scope; `-a <agent>` picks specific agents; `--skill
blood-skill` skips the prompt:

```sh
npx skills add k1lgor/blood-skill --skill blood-skill -a claude-code -a codex -y
npx skills add k1lgor/blood-skill -g                     # user-wide
npx skills add ./blood-skill                             # local checkout
```

On Windows pass `--copy` (default symlink mode needs privileges).
The CLI writes a `skills-lock.json` in the consuming project;
`npx skills update` / `remove` / `check` track the skill from it.
Supported agents include Claude Code, Codex CLI, OpenCode, Gemini
CLI, Pi, agy, GitHub Copilot, Cursor, and 70+ more via the skills.sh
agent table.

<details open>
<summary><b>Alternative methods</b></summary>

**Bundled installers** (no Node.js required), from a checkout — all
agents at once, or a subset via `--agent` / `-a`:

```sh
sh blood-skill/install.sh                                  # global, all agents
sh blood-skill/install.sh --project                        # current project, all agents
sh blood-skill/install.sh --project /path/to/repo --agent pi,agy
sh blood-skill/install.sh --both -a gemini                 # global + project, Gemini only
powershell -ExecutionPolicy Bypass -File blood-skill\install.ps1                  # global, all
powershell -ExecutionPolicy Bypass -File blood-skill\install.ps1 -Project .       # project, all
powershell -ExecutionPolicy Bypass -File blood-skill\install.ps1 -Both -Agent claude,opencode
```

Agents supported: `claude`, `codex`, `opencode`, `gemini`, `pi`, `agy`.

**Manual copy** — copy `skills/blood-skill/` to any of these:

| Harness | User scope | Project scope |
|---|---|---|
| Claude Code | `~/.claude/skills/blood-skill/` | `.claude/skills/blood-skill/` |
| Codex CLI | `~/.claude/skills/blood-skill/` and `~/.agents/skills/blood-skill/` | `.agents/skills/blood-skill/` (repo root or any parent) |
| OpenCode | `$XDG_CONFIG_HOME/opencode/skills/blood-skill/` (default `~/.config/opencode/skills/blood-skill/`); also reads `~/.claude/skills` and `~/.agents/skills` via its compatibility plugin | `.opencode/skills/blood-skill/` |
| Gemini CLI | `~/.gemini/skills/blood-skill/` | `.gemini/skills/blood-skill/` |
| Pi | `~/.agents/skills/blood-skill/` | `.agents/skills/blood-skill/` |
| agy | reads `~/.claude/skills/`, `~/.agents/skills/`, `~/.gemini/skills/` | reads `.claude/skills/`, `.agents/skills/`, `.gemini/skills/` |
| Muse | `~/workspace/custom-skills/blood-skill/` | — |

Notes (verified against each harness's current sources/docs):

- The bundled installers deduplicate directories: selecting `claude` +
  `codex` + `pi` writes `~/.claude/skills` once and `~/.agents/skills`
  once, since several harnesses share the `.agents` layout.
- Codex scans `.agents/skills` from CWD up to the repo root, plus
  `~/.agents/skills` (USER) and `~/.claude/skills`; since 0.176.0 the
  initial skill list omits descriptions — invoke explicitly with
  `$blood-skill` if it does not auto-trigger, or set
  `omit_skill_descriptions = false` under `[features]` in
  `~/.codex/config.toml`.
- OpenCode (v2) scans `<config-dir>/skill(s)/` subdirectories and
  `.md` files in each config directory (project `.opencode/`,
  `~/.config/opencode/`, `.claude/`, `.agents/`), max depth 6.
- Harness conventions change; re-verify discovery paths on upgrade.

</details>

## Layout

The repo root holds only repo files (README, installers, license);
the skill payload — exactly what agents receive — lives in
`skills/blood-skill/`:

- `SKILL.md` — triggers, the never-code-from-memory rule, the
  experimental gate, workflow, five core laws, write-this table,
  field lessons.
- `references/` — language/ownership, effects/errors/services, stdlib
  cookbook, testing/verification, packages/CLI/upgrading,
  concurrency/UI/FFI/perf, diagnostics/traps, security/production.
- `examples/` — a Blood package exercising types, views, failures,
  collections, JSON, MemFs effects, and a property test.
  `cd examples && blood test && blood check && blood lint && blood build`
- `scripts/verify.sh` — checks the toolchain and runs the full gate
  on the examples.
- `NOTICE.md` — attribution.

Because `skills/` contains only skill files, every install method
delivers the same minimal payload — no README, no installers, no
repo scaffolding in your agent's skill directory.

## Verify

```sh
cd skills/blood-skill && scripts/verify.sh
```

Requires `blood` on `PATH` (see SKILL.md install notes). Expected:
version printed, 7/7 example tests pass, check ok, 0 lint findings,
example binary builds and runs.

## License

MIT. Blood is a project of Anomaly (github.com/anomalyco/blood), MIT
licensed; this skill distills and extends its upstream toolchain
skill and `blood guide` topics, and adds original field lessons,
decision guides, and examples. See `skills/blood-skill/NOTICE.md`.
