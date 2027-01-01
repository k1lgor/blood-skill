#!/bin/sh
set -efu
root=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
src=$root/skills/blood-skill
config=${XDG_CONFIG_HOME:-$HOME/.config}
global=false project=false detect=false dry=false force=false remove=false
dir=. names= seen=

fail() { printf '%s\n' "$*" >&2; exit 2; }
usage() {
    echo 'install.sh [--global] [--project [DIR]] [--both] [--detect | -a NAME,...]
           [--dry-run] [--uninstall] [--force] [--list-agents]
Default: all agents, global scope. -a/--agent can be repeated.'
}
select_agents() {
    case "$1" in ''|,*|*,|*,,*) fail 'empty agent name' ;; esac
    names="$names${names:+,}$1"
}

while [ "$#" -gt 0 ]; do
    case "$1" in
        --global) global=true ;;
        --both) global=true project=true ;;
        --project) project=true
            case "${2-}" in ''|-*) ;; *) dir=$2; shift ;; esac ;;
        --project=*) project=true dir=${1#*=} ;;
        -a|--agent) shift; select_agents "${1-}" ;;
        --agent=*) select_agents "${1#*=}" ;;
        --detect) detect=true ;;
        --dry-run) dry=true ;;
        --uninstall) remove=true ;;
        --force) force=true ;;
        --list-agents) cut -d, -f1,2 "$root/agents.csv"; exit ;;
        -h|--help) usage; exit ;;
        *) fail "unknown option: $1" ;;
    esac
    shift
done
if $project; then
    [ -d "$dir" ] || fail "invalid project: $dir"
    dir=$(CDPATH= cd -- "$dir" && pwd)
else
    global=true
fi
if $detect && [ -n "$names" ]; then fail 'choose --detect or --agent'; fi
[ -f "$src/SKILL.md" ] || fail "missing source: $src"

# Validate every selector before touching the filesystem.
selected=$(awk -F, -v names="$names" '
    NR > 1 {
        alias[$1]=$1
        n=split($2,a,"[|]")
        for (i=1;i<=n;i++) alias[a[i]]=$1
    }
    END {
        n=split(names,a,",")
        for (i=1;i<=n;i++) {
            if (!(a[i] in alias)) exit 2
            print alias[a[i]]
        }
    }' "$root/agents.csv") || fail "invalid agent list: $names (see --list-agents)"

home_path() {
    case "$1" in
        xdg/*) printf '%s/%s' "$config" "${1#xdg/}" ;;
        *) printf '%s/%s' "$HOME" "$1" ;;
    esac
}

apply_skill() {
    parent=$1/skills
    target=$parent/blood-skill
    case "$seen" in *"
$target
"*) return ;; esac
    seen="$seen
$target
"
    for path in "$1" "$parent" "$target"; do
        [ ! -L "$path" ] || fail "refusing symlink: $path"
    done
    if [ -e "$target" ]; then
        [ -d "$target" ] || fail "expected directory: $target"
        [ ! "$src" -ef "$target" ] || fail 'destination is the source'
        if [ -n "$(find "$target" -type l -print)" ]; then fail "links in $target"; fi
        if diff -qr "$src" "$target" >/dev/null; then
            if ! $remove; then echo "unchanged: $target"; return; fi
        elif ! $force; then
            fail "different contents: $target (inspect before --force)"
        fi
    elif $remove; then
        echo "absent: $target"
        return
    fi
    if $remove; then
        grep -qx 'name: blood-skill' "$target/SKILL.md" || fail "unrecognized skill: $target"
        echo "uninstall: $target"
        if ! $dry; then rm -rf "$target"; fi
        return
    fi
    echo "install: $target"
    if $dry; then return; fi
    mkdir -p "$parent"
    # Stage on the destination filesystem. Preserve the backup if rollback fails.
    (
        tmp=$(mktemp -d "$parent/.blood-skill.XXXXXXXX")
        trap 'if [ ! -d "$tmp/old" ]; then rm -rf "$tmp"; fi' EXIT
        cp -R "$src" "$tmp/new"
        diff -qr "$src" "$tmp/new"
        if [ -d "$target" ]; then mv "$target" "$tmp/old"; fi
        if ! mv "$tmp/new" "$target"; then
            if [ -d "$tmp/old" ]; then mv "$tmp/old" "$target"; fi
            exit 1
        fi
        rm -rf "$tmp/old"
    )
}

matched=false
while IFS=, read -r name aliases user repo cli marker; do
    [ "$name" != name ] || continue
    if $detect; then
        [ -n "$cli" ] || continue
        command -v "$cli" >/dev/null 2>&1 || [ -d "$(home_path "$marker")" ] || continue
        echo "detected: $name"
    elif [ -n "$selected" ]; then
        printf '%s\n' "$selected" | grep -qx "$name" || continue
    fi
    matched=true
    if $global; then
        if [ "$user" = .gemini/config ] && [ -L "$HOME/.gemini" ]; then
            fail "refusing symlink: $HOME/.gemini"
        fi
        apply_skill "$(home_path "$user")"
    fi
    if $project; then apply_skill "$dir/$repo"; fi
done < "$root/agents.csv"
$matched || fail 'no agents detected'
