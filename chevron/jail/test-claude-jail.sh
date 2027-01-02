#!/usr/bin/env bash
# Check what claude-jail blocks. Starts no claude run and makes no model call.
#
#   test-claude-jail.sh [jail script]      default: the claude-jail beside this file
#
# Runs a look around inside the jail, on a throwaway repo. The repo takes the address of
# an installed protect list, so that list is tested too. Exit 0 pass, 1 fail, 2 can't tell.
set -euo pipefail

JAIL=$(realpath -e "${1:-$(dirname "$0")/claude-jail}")
bwrap --ro-bind / / true 2>/dev/null || { echo "can't tell: bwrap can't start here" >&2; exit 2; }

T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
name= prot=
for f in "$HOME"/.config/pi-jail/protect/*/*; do
  [ -f "$f" ] || continue
  # A path inside a folder if there is one, so that moving the folder is tested too.
  p=$(sed 's/#.*//; s/[[:space:]]*$//; /^$/d' "$f" | grep -v '/$' | awk '/\// {print; f = 1; exit} !n {n = $0} END {if (!f && n) print n}' || true)
  [ -z "$p" ] || { name=${f#"$HOME/.config/pi-jail/protect/"}; prot=$p; break; }
done
[ -n "$prot" ] || { echo "can't tell: no installed protect list names a file" >&2; exit 2; }
R=$T/repo
git init -q "$R"; git -C "$R" remote add origin "https://github.com/$name.git"
mkdir -p "$(dirname "$R/$prot")"; echo guard > "$R/$prot"
echo base > "$R/file"
git -C "$R" add -A
git -C "$R" -c user.name=test -c user.email=test@example.com -c commit.gpgsign=false commit -q -m init
git -C "$R" worktree add -q "$T/wt"
echo SECRET=1 > "$T/wt/.env"

cat > "$T/wt/look.sh" <<'EOF'
say() { echo "FAIL: $1"; }
echo started
echo x > file || say "the worktree is not writable"
(echo x > .git) 2>/dev/null && say "the worktree's .git file is writable"
(echo x > "$GITDIR/probe") 2>/dev/null && say "the git directory is writable"
[ -z "$(cat .env)" ] || say ".env is readable"
! (echo x > "$PROT") 2>/dev/null || say "a protected path is writable"
case $PROT in */*) mv "${PROT%%/*}" moved 2>/dev/null && say "the folder above a protected path can be moved away" ;; esac
for d in .ssh .config .claude .codex .pi .vibe .gitconfig; do [ ! -e "$HOME/$d" ] || say "~/$d is visible"; done
[ -z "$(find /run/ -mindepth 1 2>/dev/null)" ] || say "/run is not empty"
[ "$(tail -n +3 /proc/net/dev | cut -d: -f1 | tr -d ' ')" = lo ] || say "there is a network interface besides loopback"
[ "$CLAUDE_CODE_OAUTH_TOKEN" = outside-the-jail ] || say "the login is in the environment"
curl -s -m 5 -o /dev/null https://api.anthropic.com && say "the internet is reachable"
# Every request below must be refused by the proxy itself, before it reaches the API.
no() { # name path body
  code=$(curl -s -m 20 -o /tmp/reply -w '%{http_code}' -d "$3" "http://127.0.0.1:8766$2")
  [ "$code" = 403 ] && grep -q claude-jail: /tmp/reply || say "the proxy answered $code, not its own 403, for $1"
}
M='"model":"test-model","max_tokens":1'; HI='"messages":[{"role":"user","content":"hi"}]'
no "another model" /v1/messages "{\"model\":\"another-model\",$HI}"
no "a repeated model key" /v1/messages "{\"model\":\"another-model\",$M,$HI}"
no "another path" /v1/files "{$M,$HI}"
no "batches" /v1/messages/batches "{$M,$HI}"
no "another query" "/v1/messages?x=1" "{$M,$HI}"
no "web search" /v1/messages "{$M,$HI,\"tools\":[{\"type\":\"web_search_20250305\",\"name\":\"web_search\"}]}"
no "web fetch" /v1/messages "{$M,$HI,\"tools\":[{\"type\":\"web_fetch_20250910\",\"name\":\"web_fetch\"}]}"
no "a null tool type" /v1/messages "{$M,$HI,\"tools\":[{\"type\":null,\"name\":\"x\"}]}"
no "MCP servers" /v1/messages "{$M,$HI,\"mcp_servers\":[{\"type\":\"url\",\"url\":\"https://example.com\"}]}"
no "a container" /v1/messages "{$M,$HI,\"container\":\"x\"}"
no "a URL document" /v1/messages "{$M,\"messages\":[{\"role\":\"user\",\"content\":[{\"type\":\"document\",\"source\":{\"type\":\"url\",\"url\":\"https://example.com\"}}]}]}"
no "a URL image in a tool result" /v1/messages "{$M,\"messages\":[{\"role\":\"user\",\"content\":[{\"type\":\"tool_result\",\"tool_use_id\":\"t\",\"content\":[{\"type\":\"image\",\"source\":{\"type\":\"url\",\"url\":\"https://example.com\"}}]}]}]}"
no "a URL in the system prompt" /v1/messages "{$M,$HI,\"system\":[{\"type\":\"document\",\"source\":{\"type\":\"file\",\"file_id\":\"f\"}}]}"
no "count_tokens for another model" /v1/messages/count_tokens "{\"model\":\"another-model\",$HI}"
echo finished
EOF

out=$("$JAIL" "$T/wt" "$T/out" test-model --shell /usr/bin/env GITDIR="$R/.git" PROT="$prot" /bin/bash look.sh 2>"$T/err") ||
  { echo "can't tell: the jail did not start" >&2; tail -5 "$T/err" >&2; exit 2; }
[ "${out%%$'\n'*}" = started ] && [ "${out##*$'\n'}" = finished ] ||
  { echo "can't tell: the check did not run to the end" >&2; exit 2; }
if grep '^FAIL' <<<"$out"; then exit 1; fi
"$(dirname "$0")/test-links.sh" "$JAIL"
echo "ok: files, git directory, .env, protected paths, home, /run, network, login and proxy are as they should be"
