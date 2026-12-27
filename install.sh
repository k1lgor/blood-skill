#!/bin/sh
# Install the blood skill for coding agents: Claude Code, Codex CLI, OpenCode,
# Gemini CLI, Pi, and agy. Installs as 'blood-skill' so it does not shadow the
# 'blood' binary in skill listings.
# Usage: install.sh [--global] [--project [DIR]] [--both] [--agent NAME[,...]]
#   --global           user scope (home skill directories)
#   --project [DIR]    project scope (DIR defaults to the current directory)
#   --both             global + project in one run
#   --agent/-a NAMES   install only for the named agents (comma-separated or
#                      repeated); default: all agents. With no scope flag,
#                      --global is the default.
# Agents: claude, codex, opencode, gemini, pi, agy
set -eu

here="$(cd "$(dirname "$0")" && pwd)"
skill_src="$here/skills/blood-skill"
name="blood-skill"

all_agents="claude codex opencode gemini pi agy"
global=0
project=""
dir=""
agents=""

usage() { sed -n '2,12p' "$0"; }

merge_agents() {
    for one in $(echo "$1" | tr ',' ' '); do
        case "$all_agents" in
            *"$one"*) ;;
            *) echo "unknown agent: $one (valid: $(echo $all_agents | tr ' ' ', '))" >&2; exit 2 ;;
        esac
        case " $agents " in *" $one "*) ;; *) agents="$agents $one" ;; esac
    done
}

while [ $# -gt 0 ]; do
    case "$1" in
        --global) global=1; shift ;;
        --both) global=1; project="1"; shift ;;
        --project) project="1"; shift; if [ $# -gt 0 ]; then dir="$1"; shift; fi ;;
        --project=*) project="1"; dir="${1#--project=}"; shift ;;
        -a|--agent) shift; if [ $# -eq 0 ]; then echo "--agent needs a value" >&2; exit 2; fi; merge_agents "$1"; shift ;;
        --agent=*) merge_agents "${1#--agent=}"; shift ;;
        -h|--help) usage; exit 0 ;;
        *) echo "unknown option: $1 (see --help)" >&2; exit 2 ;;
    esac
done
if [ -n "$project" ] && [ -z "$dir" ]; then dir="$(pwd)"; fi
if [ "$global" -eq 0 ] && [ -z "$project" ]; then global=1; fi
[ -z "$agents" ] && agents="$all_agents"

# Skill directories per agent, from each harness's current discovery rules.
# claude: ~/.claude/skills | .claude/skills
# codex:  ~/.claude/skills + ~/.agents/skills | .agents/skills (repo root or parent)
# opencode: $XDG_CONFIG_HOME/opencode/skills | .opencode/skills (compat also reads ~/.claude, ~/.agents)
# gemini: ~/.gemini/skills | .gemini/skills
# pi:     ~/.agents/skills | .agents/skills
# agy:    reads .claude/skills, .agents/skills, .gemini/skills (workspace + home)
agent_global_dirs() {
    case "$1" in
        claude)   echo "$home/.claude/skills" ;;
        codex)    echo "$home/.claude/skills $home/.agents/skills" ;;
        opencode) echo "$config_home/opencode/skills" ;;
        gemini)   echo "$home/.gemini/skills" ;;
        pi)       echo "$home/.agents/skills" ;;
        agy)      echo "$home/.claude/skills $home/.agents/skills $home/.gemini/skills" ;;
    esac
}
agent_project_dirs() {
    case "$1" in
        claude)   echo ".claude/skills" ;;
        codex)    echo ".agents/skills" ;;
        opencode) echo ".opencode/skills" ;;
        gemini)   echo ".gemini/skills" ;;
        pi)       echo ".agents/skills" ;;
        agy)      echo ".claude/skills .agents/skills .gemini/skills" ;;
    esac
}

installed_list=""
install_to() {
    dest="$1"
    case " $installed_list " in *" $dest "*) return 0 ;; esac
    installed_list="$installed_list $dest"
    target="$dest/$name"
    mkdir -p "$dest"
    rm -rf "$target"
    cp -R "$skill_src" "$target"
    if [ ! -f "$target/SKILL.md" ]; then
        echo "error: $target/SKILL.md missing after copy" >&2
        exit 1
    fi
    echo "installed: $target"
}

home="${HOME:-$(cd ~ && pwd)}"
config_home="${XDG_CONFIG_HOME:-$home/.config}"

if [ "$global" -eq 1 ]; then
    echo "== global (user scope) =="
    for agent in $agents; do
        for dest in $(agent_global_dirs "$agent"); do install_to "$dest"; done
    done
fi

if [ -n "$project" ]; then
    if [ ! -d "$dir" ]; then
        echo "error: project directory not found: $dir" >&2
        exit 1
    fi
    echo "== project: $dir =="
    for agent in $agents; do
        for dest in $(agent_project_dirs "$agent"); do install_to "$dir/$dest"; done
    done
fi

echo "done ($agents). restart your agent to pick up the '$name' skill."
