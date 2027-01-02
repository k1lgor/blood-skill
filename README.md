![blood-skill — a crimson drop enclosing code brackets](assets/blood-skill.webp)

# blood-skill — teach your AI agent Blood

**Stop your coding agent from hallucinating Blood.** One line installs
the skill into Claude Code, Codex, OpenCode, and 70+ other agents:

```sh
npx skills add k1lgor/blood-skill
```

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
- **Version-pinned** against blood 0.0.30, with an upgrade path
  (`references/packages-cli-upgrading.md`) for when the toolchain
  moves.
- **Installs as `blood-skill`** — never shadows the `blood` compiler
  binary in skill listings.

Written against **blood 0.0.30** (2027-01-01), distilling the upstream
toolchain skill + `blood guide` topics (Anomaly, MIT) and field
lessons from real Blood programs. Blood is pre-alpha and moves fast:
the installed toolchain's own `share/skill/` and `blood guide` always
win over this snapshot.

## Install

One line, no clone (shown above). Useful variants — project scope by
default; `-g` for user (global) scope; `-a <agent>` picks specific
agents; `--skill blood-skill` skips the prompt:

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

**Bundled installers** support 21 agents without Node.js. Run from
the repository root with `agents.csv` alongside the scripts. With no
arguments they install globally for every listed agent. Start with a
preview to see the destinations.

```sh
sh install.sh --list-agents
sh install.sh --detect --dry-run
sh install.sh --detect
sh install.sh --project -a cursor,github-copilot
sh install.sh --both --project "/path/to/my repo" --agent claude -a codex
sh install.sh --agent universal
sh install.sh --agent universal --uninstall --dry-run
```

```powershell
.\install.ps1 -ListAgents
.\install.ps1 -Detect -DryRun
.\install.ps1 -Detect
.\install.ps1 -Project . -Agent cursor,github-copilot
.\install.ps1 -Both -Project "C:\my repo" -Agent claude,codex
.\install.ps1 -Agent universal
.\install.ps1 -Agent universal -Uninstall -DryRun
```

- Scope defaults to `--global` / `-Global`. Use `--project [DIR]` or
  `-Project DIR` for one existing project. `--both` / `-Both` includes
  the current project unless you supply a project directory.
- `--detect` / `-Detect` selects agents by commands on PATH or existing
  user configuration directories in [agents.csv](agents.csv). It can
  miss GUI-only installs or match old settings. It stops on zero matches.
  Use explicit names instead of combining detection with agent flags.
- `--dry-run` / `-DryRun` previews changes. Identical copies are skipped.
  Inspect and back up differing files before using `--force` / `-Force`
  to replace the entire copy. Each new copy is verified before swapping.
  An error can leave earlier destinations updated. Manage symlinked
  installs through their original installer.
- `--uninstall` / `-Uninstall` removes the selected copies. With no
  selectors it targets every global destination. Removing a shared copy
  affects **all agents** using it. Modified copies require force and
  must still identify themselves as `blood-skill` in `SKILL.md`.
- Restart your agent to pick up changes.

**Agent names and manual installation**

Each directory below contains one `blood-skill/` folder. For a manual
install, copy `skills/blood-skill/` into the appropriate directory.

| Installer names | User directory | Project directory |
|---|---|---|
| `universal`, `codex`, `pi`, `cursor`, `copilot`, `windsurf`, `cline`, `kilo`, `amp`, `zed`, `kiro`, `droid`, `goose`, `roo`, `grok`, `muse` | `~/.agents/skills` | `.agents/skills` |
| `claude` | `~/.claude/skills` | `.claude/skills` |
| `opencode` | `$XDG_CONFIG_HOME/opencode/skills` (defaults to `~/.config/opencode/skills`) | `.opencode/skills` |
| `gemini` | `~/.gemini/skills` | `.gemini/skills` |
| `agy` (Antigravity) | `~/.gemini/config/skills` | `.agents/skills` |
| `continue` | `~/.continue/skills` | `.continue/skills` |
| `trae` | `~/.trae/skills` | `.trae/skills` |

**Meta Muse Code**

Choose one installation method. With the native Muse Code CLI, run
these commands from this checkout for a user-wide install.

```sh
muse skills validate ./skills/blood-skill
muse skills install ./skills/blood-skill --scope user
muse skills inspect blood-skill
```

With the bundled installers, install for your account with `sh install.sh -a muse`
or `.\install.ps1 -Agent muse`. The alias `muse-code` works too.
For a single repository, use `sh install.sh --project /path/to/repo -a muse`
or `.\install.ps1 -Project C:\repo -Agent muse`. Run `muse skills list`
in the target repository and look for `blood-skill`.

[Muse Code](https://dev.meta.ai/docs/muse-code/extending) reads the
shared directories above and also supports `$XDG_CONFIG_HOME/muse/skills`
for personal skills. If you already installed with `universal`, the shared
copy is enough. The separate [Muse VM setup](https://github.com/vercel-labs/skills/issues/2693)
reports `~/workspace/custom-skills/blood-skill/` for manual copies.

The installers write each shared destination once. Existing copies in
older discovery paths are left alone. Check the [Skills registry](https://github.com/vercel-labs/skills/blob/main/src/agents/definitions.ts)
and [Antigravity docs](https://antigravity.google/docs/skills/) if a
harness changes its discovery rules.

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
  collections, JSON, MemFs, simulated logs, constant patterns,
  linear boxes, and a property test.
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

Requires `blood` on `PATH` (plus Clang for native tests). Expected:
version printed, 10/10 example tests pass, check ok, 0 lint findings,
example binary builds and runs.

## License

MIT. Blood is a project of Anomaly (github.com/anomalyco/blood), MIT
licensed; this skill distills and extends its upstream toolchain
skill and `blood guide` topics, and adds original field lessons,
decision guides, and examples. See `skills/blood-skill/NOTICE.md`.
