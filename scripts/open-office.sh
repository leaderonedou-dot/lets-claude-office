#!/usr/bin/env bash
# Let's Claude Office — install the page next to roster.js and open it in the default browser.
set -u
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DIR="${LETS_OFFICE_DIR:-$HOME/.claude/lets-office}"
mkdir -p "$DIR"
cp -f "$ROOT/office/index.html" "$DIR/index.html"
[ -f "$DIR/roster.js" ] || printf 'window.LETS_OFFICE_ROSTER={"version":1,"updated":%s,"sessions":[]};\n' "$(date +%s)" > "$DIR/roster.js"
PAGE="$DIR/index.html"
if command -v open >/dev/null 2>&1 && [ "$(uname)" = "Darwin" ]; then open "$PAGE"
elif command -v xdg-open >/dev/null 2>&1; then xdg-open "$PAGE" >/dev/null 2>&1 &
elif command -v wslview >/dev/null 2>&1; then wslview "$PAGE"
elif command -v cmd.exe >/dev/null 2>&1; then cmd.exe /c start "" "$(wslpath -w "$PAGE" 2>/dev/null || echo "$PAGE")"
else echo "無法自動開啟瀏覽器，請手動打開：$PAGE"; exit 0; fi
echo "已開啟 Let's Claude Office：$PAGE"
