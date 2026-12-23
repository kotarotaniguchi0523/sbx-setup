#!/bin/bash
# Start the staged server on an existing sandbox without replacing its container.
set -euo pipefail
name=${1:?usage: anyprojects-start.sh SANDBOX}
[[ "$name" =~ ^[a-zA-Z0-9][a-zA-Z0-9_-]*$ ]] || exit 2
root="$(cd "$(dirname "$0")/.." && pwd)"
target="$name.sbx"
remote=(ssh -o BatchMode=yes -o StrictHostKeyChecking=yes "$target")
verify() {
  "${remote[@]}" /usr/local/bin/node - <<'JS'
const fs = require("node:fs");
const path = process.env.HOME + "/.anyprojects/local-ws.token";
const token = fs.readFileSync(path, "utf8").trim();
const ws = new WebSocket("ws://127.0.0.1:43120/ws?localToken=" + encodeURIComponent(token));
const timer = setTimeout(() => process.exit(1), 4000);
ws.onerror = () => process.exit(1);
ws.onopen = () => { clearTimeout(timer); ws.close(); };
JS
}
if ! verify 2>/dev/null; then
  "${remote[@]}" 'test -s ~/.t3/anyprojects/app/server/cli.js && ! pgrep -f "^/usr/local/bin/node /home/agent/.t3/anyprojects/app/server/cli.js " >/dev/null'
  /usr/bin/ruby -ryaml -e 'puts YAML.load_file(ARGV.first).fetch("capabilities").first.fetch("config").fetch("startup").first.fetch("command").last' \
    "$root/kits/anyprojects/anyprojects.yaml" | "${remote[@]}" bash -s
  for _ in {1..20}; do
    if verify 2>/dev/null; then break; fi
    sleep 0.5
  done
  verify
fi
echo "$target: AnyProjects connected"
