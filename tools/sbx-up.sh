#!/bin/bash
# 全 SBX 共通の起動・作成・確認ラッパー。
# 共通レイヤー（sbxenv.yaml + sbxenv.mac.yaml + sbxenv.<agent>.yaml）を常に重ね、
# プロジェクト固有の sbxenv.<name>.local.yaml が存在するときだけ自動で末尾に追加する。
#
# 使い方:
#   tools/sbx-up.sh <plan|create|run|rm> <name> [workspace] [--agent claude|codex|opencode] [-- <extra sbx args...>]
#
#   tools/sbx-up.sh plan demo "$HOME/projects/demo"
set -euo pipefail

usage() {
  cat >&2 <<'EOF'
usage: tools/sbx-up.sh <plan|create|run|rm> <name> [workspace] [--agent claude|codex|opencode] [-- <extra sbx args...>]
EOF
  exit 2
}

[[ $# -ge 2 ]] || usage
action="$1"; shift
case "$action" in
  plan|create|run|rm) ;;
  *) usage ;;
esac

name="$1"; shift
[[ "$name" =~ ^[a-zA-Z0-9][a-zA-Z0-9_-]*$ ]] || usage
workspace=""
agent="claude"
extra=()

if [[ $# -gt 0 && "$1" != --* ]]; then
  workspace="$1"; shift
fi

while [[ $# -gt 0 ]]; do
  case "$1" in
    --agent)
      [[ $# -ge 2 ]] || usage
      agent="$2"; shift 2
      ;;
    --)
      shift
      extra=("$@")
      break
      ;;
    *)
      extra+=("$1"); shift
      ;;
  esac
done

case "$agent" in
  claude|codex|opencode) ;;
  *) echo "error: unsupported agent: $agent (expected claude|codex|opencode)" >&2; exit 2 ;;
esac

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# sbx env が `command: npx` の実体パスを解決する際、mise shim (symlink -> bin/mise) を掴むと
# argv[0]=mise で起動されて失敗するため、mise 管理下の実体 node/bin を PATH の先頭に置く。
if command -v mise >/dev/null 2>&1; then
  real_npx="$(mise which npx 2>/dev/null || true)"
  if [[ -n "$real_npx" && -x "$real_npx" ]]; then
    PATH="$(dirname "$real_npx"):$PATH"
    export PATH
  fi
fi

files=("$repo_root/sbxenv.yaml")

if [[ "$(uname -s)" == "Darwin" ]]; then
  files+=("$repo_root/sbxenv.mac.yaml")
fi

if [[ "$agent" != "opencode" ]]; then
  files+=("$repo_root/sbxenv.${agent}.yaml")
fi

personal_overlay="$repo_root/sbxenv.personal.local.yaml"
if [[ -f "$personal_overlay" ]]; then
  files+=("$personal_overlay")
fi

local_overlay="$repo_root/sbxenv.${name}.local.yaml"
if [[ -f "$local_overlay" ]]; then
  files+=("$local_overlay")
fi

if [[ "$action" == "create" || "$action" == "run" ]]; then
  mkdir -p "$HOME/.local/state/sbx/$name/t3" "$HOME/.local/state/sbx/$name/codex-sessions"
fi

# AnyProjects uses a v3 source kit. Build inside sbx on Macs without Docker Desktop.
if [[ -f "$HOME/.local/state/sbx/$name/t3/anyprojects/app/server/cli.js" && "$(uname -s)" == Darwin ]]; then
  files+=("$repo_root/sbxenv.anyprojects.yaml")
  export SBX_KIT_BUILDER="${SBX_KIT_BUILDER:-sandbox}"
fi

cmd=(sbx env "$action" "${files[@]}" --name "$name")
if [[ "$action" != "rm" ]]; then
  if [[ "$(uname -s)" == Darwin ]]; then
    cmd+=(--env-arg "stateName=$name")
  fi
  if [[ -n "$workspace" ]]; then
    cmd+=(--env-arg "workspace=$workspace")
  fi
fi
if [[ ${#extra[@]} -gt 0 ]]; then
  cmd+=("${extra[@]}")
fi

if [[ "$action" == "create" && "$(uname -s)" == "Darwin" ]]; then
  "${cmd[@]}"
  # 作成直後は承認タイミング等で repo-knowledge の組み込みがスキップされることがあるため冪等にロードする。
  sbx mcp load repo-knowledge --sandbox "$name" >/dev/null 2>&1 || true
  sbx mcp load chrome-devtools --sandbox "$name"
else
  exec "${cmd[@]}"
fi
