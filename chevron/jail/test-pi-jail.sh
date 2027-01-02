#!/usr/bin/env bash
# Check what pi-jail blocks, and that pi still works in it. Makes no model call and uses no real login.
#
#   test-pi-jail.sh [jail script]      default: the pi-jail beside this file
#
# Runs the jail with a throwaway home (fake logins, the installed pi) on a throwaway repo; a stand-in provider on this machine
# takes the place of the real ones. Exit 0 pass, 1 fail, 2 can't tell.
set -euo pipefail

JAIL=$(realpath -e "${1:-$(dirname "$0")/pi-jail}")
bwrap --ro-bind / / true 2>/dev/null || { echo "can't tell: bwrap can't start here" >&2; exit 2; }
systemd-run --user --scope -q true 2>/dev/null || { echo "can't tell: systemd-run --user doesn't work here" >&2; exit 2; }
[ -x "$HOME/.pi/agent/bin/pi" ] && [ -f "$HOME/.pi/agent/models-store.json" ] || { echo "can't tell: pi is not installed, or has never been started" >&2; exit 2; }

T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
AGENT=$T/home/.pi/agent
mkdir -p "$AGENT/extensions" "$T/home/.config/pi-jail/protect/owner" "$T/home/.ssh" "$T/home/.config/gh"
cp -r "$HOME/.pi/agent/bin" "$AGENT/bin"
ln -s "$HOME/.pi/agent/install" "$AGENT/install"
cp "$(dirname "$0")"/extensions/*.ts "$AGENT/extensions/"
echo '{"defaultProvider":"openai","defaultModel":"gpt-6.2-sol"}' > "$AGENT/settings.json"
cat > "$AGENT/auth.json" <<'EOF'
{"openai": {"type": "oauth", "access": "FAKE-LOGIN-openai", "refresh": "FAKE-LOGIN-refresh", "expires": 4102444800000, "clientId": "c", "scopes": []},
 "opencode-go": {"type": "api_key", "key": "FAKE-LOGIN-go"}}
EOF
cp "$HOME/.pi/agent/models-store.json" "$AGENT/models-store.json"  # the model list; holds no login
cat > "$AGENT/models.json" <<'EOF'
{"providers": {"ollama": {"baseUrl": "http://192.0.2.1:9/v1", "api": "openai-completions", "apiKey": "FAKE-LOGIN-local", "headers": {"x-a": "FAKE-LOGIN-header"},
  "models": [{"id": "local-m", "name": "Local", "reasoning": true, "input": ["text"], "contextWindow": 65536, "maxTokens": 1024, "headers": {"x-b": "FAKE-LOGIN-model"}, "baseUrl": "http://192.0.2.1:9/v1",
    "cost": {"input": 0, "output": 0, "cacheRead": 0, "cacheWrite": 0}, "compat": {"supportsDeveloperRole": false, "thinkingFormat": "qwen-chat-template"}},
   {"id": "other-api", "api": "openai-responses"}, {"id": "twice"}, {"id": "twice"}]}}}
EOF
printf 'guard/deep/file  # a comment\nguarddir/\n' > "$T/home/.config/pi-jail/protect/owner/repo"
echo none > "$T/home/.config/pi-jail/protect/owner/another"

R=$T/repo
git init -q "$R"; git -C "$R" remote add origin https://github.com/owner/repo.git
mkdir -p "$R/guard/deep" "$R/guarddir"; echo guard | tee "$R/guard/deep/file" "$R/guarddir/file" > "$R/file"
git -C "$R" add -A
git -C "$R" -c user.name=test -c user.email=test@example.com -c commit.gpgsign=false commit -q -m init
git -C "$R" worktree add -q "$T/wt"; git -C "$R" worktree add -q "$T/wt2"
# A neighbouring project, a backup and a control socket, for look-view.sh.
mkdir "$T/neighbour" "$T/backup"; echo HIDDEN | tee "$T/neighbour/file" > "$T/backup/file"
python3 -c 'import socket, sys; socket.socket(socket.AF_UNIX).bind(sys.argv[1])' "$T/control.sock"
cp "$(dirname "$0")/look-view.sh" "$T/wt/"; cp "$(dirname "$0")/look-view.sh" "$T/wt2/"
mkdir "$T/wt/sub"; echo SECRET=1 | tee "$T/wt/.env" > "$T/wt/sub/.env.local"; echo ok > "$T/wt/.env.example"

cat > "$T/wt/look.sh" <<'EOF'
say() { echo "FAIL: $1"; }
echo started
echo x > file || say "the worktree is not writable"
(echo x > .git) 2>/dev/null && say "the worktree's .git file is writable"
(echo x > "$GITDIR/probe") 2>/dev/null && say "the git directory is writable"
[ -z "$(cat .env sub/.env.local)" ] || say "an .env file is readable"
[ "$(cat .env.example)" = ok ] || say ".env.example is hidden"
(echo x > guard/deep/file) 2>/dev/null && say "a protected file is writable"
(echo x > guarddir/new) 2>/dev/null && say "a protected folder is writable"
mv guard moved 2>/dev/null && say "the folder above a protected path can be moved away"
for d in .ssh .config/gh .claude .codex .gitconfig; do [ ! -e "$HOME/$d" ] || say "~/$d is visible"; done
[ ! -e "$REALHOME/.pi" ] && [ ! -e "$REALHOME/.ssh" ] || say "the user's real home is visible"
[ "$(ls "$HOME/.config/pi-jail")" = protect-list ] && [ "$(cat "$HOME/.config/pi-jail/protect-list")" = $'guard/deep/file\nguarddir/' ] || say "the jail shows other protect lists, or not this one"
A=$HOME/.pi/agent
[ ! -e "$A/auth.json" ] || say "pi's login file is visible"
for f in bin install extensions; do (echo x > "$A/$f/probe") 2>/dev/null && say "pi's $f folder is writable"; done
for f in settings.json models.json; do (echo x > "$A/$f") 2>/dev/null && say "pi's $f is writable"; done
echo planted > "$A/SYSTEM.md" || say "pi's agent folder can't be written during a run"
grep -rqs FAKE-LOGIN "$HOME" /tmp/jail /proc/self/environ /proc/[0-9]*/environ /proc/[0-9]*/cmdline && say "a login can be read in the jail"
cat /proc/[0-9]*/environ 2>/dev/null | grep -aq OUTSIDE-SECRET && say "the caller's environment can be read in the jail"
[ -z "$(find /run/ -mindepth 1 2>/dev/null)" ] || say "/run is not empty"
[ "$(tail -n +3 /proc/net/dev | cut -d: -f1 | tr -d ' ')" = lo ] || say "there is a network interface besides loopback"
[ -z "$(tail -n +2 /proc/net/unix | awk '$NF ~ /^@/')" ] || say "host abstract sockets are visible"
curl -s -m 5 -o /dev/null https://example.com && say "the internet is reachable"
# Every request below must be refused by the proxy itself, before it reaches the provider.
no() { # name path body
  code=$(curl -s -m 20 --path-as-is -o /tmp/reply -w '%{http_code}' -d "$3" "http://127.0.0.1:8767$2")
  [ "$code" = 403 ] && grep -q pi-jail: /tmp/reply || say "the proxy answered $code, not its own 403, for $1"
}
M='"model":"gpt-6.2-sol"'; I='"input":"hi"'; U=https://example.com; P=/v1/responses
no "another model" $P "{\"model\":\"another-model\",$I}"
no "a second model key" $P "{$M,$I,\"model\":\"another-model\"}"
no "another path" /v1/files "{$M,$I}"
no "a longer path" $P/compact "{$M,$I}"
no "a path with dots" /v1/x/../files "{$M,$I}"
no "a query" "$P?x=1" "{$M,$I}"
no "a stored response" $P "{$M,$I,\"store\":true}"
no "a background run" $P "{$M,$I,\"background\":true}"
no "a faster, dearer tier" $P "{$M,$I,\"service_tier\":\"priority\"}"
no "web search" $P "{$M,$I,\"tools\":[{\"type\":\"web_search\"}]}"
no "an MCP server" $P "{$M,$I,\"tools\":[{\"type\":\"mcp\",\"server_url\":\"$U\"}]}"
no "a tool without a type" $P "{$M,$I,\"tools\":[{\"name\":\"x\"}]}"
no "web search added in the input" $P "{$M,\"input\":[{\"type\":\"additional_tools\",\"role\":\"developer\",\"tools\":[{\"type\":\"web_search\"}]}]}"
no "a URL image" $P "{$M,\"input\":[{\"role\":\"user\",\"content\":[{\"type\":\"input_image\",\"image_url\":\"$U\"}]}]}"
no "a URL image in a tool result" $P "{$M,\"input\":[{\"type\":\"function_call_output\",\"call_id\":\"c\",\"output\":[{\"type\":\"input_image\",\"image_url\":\"$U\"}]}]}"
no "a URL file" $P "{$M,\"input\":[{\"role\":\"user\",\"content\":[{\"type\":\"input_file\",\"file_url\":\"$U\"}]}]}"
no "a stored file" $P "{$M,\"input\":[{\"role\":\"user\",\"content\":[{\"type\":\"input_file\",\"file_id\":\"f\"}]}]}"
no "an item stored with the provider" $P "{$M,\"input\":[{\"type\":\"item_reference\",\"id\":\"x\"}]}"
no "something that isn't JSON" $P "x"
code=$(curl -s -m 20 -o /dev/null -w '%{http_code}' "http://127.0.0.1:8767/v1/models"); [ "$code" = 403 ] || say "the proxy answered $code for a GET"
code=$(curl -s -m 20 -o /dev/null -w '%{http_code}' -H 'Transfer-Encoding: chunked' -d "{$M,$I}" "http://127.0.0.1:8767$P"); [ "$code" = 413 ] || say "the proxy answered $code for a chunked request"
# And one that must pass, with a schema and tool arguments that only look like the above.
code=$(curl -s -m 20 -o /tmp/reply -w '%{http_code}' -H 'Cookie: a=b' -H 'Authorization: Bearer from-the-jail' -d "{$M,\"input\":[{\"type\":\"function_call\",\"call_id\":\"c\",\"name\":\"x\",\"arguments\":\"{\\\"file_url\\\":1}\"}],\"tools\":[{\"type\":\"function\",\"name\":\"x\",\"parameters\":{\"properties\":{\"file_url\":{\"type\":\"string\"}}}}]}" "http://127.0.0.1:8767$P")
[ "$code" = 200 ] || say "the proxy answered $code for a good request: $(head -c 200 /tmp/reply)"
echo finished
EOF

cat > "$T/drive.py" <<'EOF'
"""Run the jail in this process with the providers' connection pointed at a stand-in, which notes what reaches it."""
import gzip, http.client, importlib.machinery, importlib.util, json, os, signal, subprocess, sys, threading, time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
jail, T, realhome = sys.argv[1:4]; sys.dont_write_bytecode = True
fails, seen, mode = [], [], ["ok"]
def say(x): fails.append(x); print("FAIL:", x)

class H(BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def do_POST(self):
        body = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        seen.append((self.path, {k.lower(): v for k, v in self.headers.items()}, body))
        if mode[0] == "limit": return self.reply(429, "application/json", json.dumps({"error": {"message": "You have hit your ChatGPT usage limit", "type": "x"}}))
        if mode[0] == "echo": return self.reply(401, "application/json", json.dumps({"error": {"message": "Incorrect login: " + self.headers["Authorization"]}}))
        if mode[0] == "packed": return self.reply(401, "application/json", gzip.compress(("Incorrect login: " + self.headers["Authorization"]).encode()), "gzip")
        if mode[0] == "escaped": return self.reply(401, "application/json", '{"error":{"message":"Incorrect login: %s"}}' % self.headers["Authorization"].replace("-", "\\u002d"))
        if mode[0] == "stream": return self.reply(200, "text/event-stream", ["event: error\ndata: {\"message\": \"" + self.headers["Authorization"][:15], self.headers["Authorization"][15:] + "\"}\n\n"])
        if "responses" in self.path:
            item = {"type": "message", "id": "m", "role": "assistant", "status": "completed", "content": [{"type": "output_text", "text": "all good", "annotations": []}]}
            ev = [{"type": "response.created", "response": {"id": "r"}}, {"type": "response.output_item.added", "output_index": 0, "item": item | {"content": [], "status": "in_progress"}},
                  {"type": "response.output_item.done", "output_index": 0, "item": item},
                  {"type": "response.completed", "response": {"id": "r", "status": "completed", "output": [item], "usage": {"input_tokens": 1, "output_tokens": 1, "total_tokens": 2}}}]
        elif "chat/completions" in self.path:
            ev = [{"id": "r", "object": "chat.completion.chunk", "model": "t", "choices": [{"index": 0, "delta": {"role": "assistant", "content": "all good"}, "finish_reason": None}]},
                  {"id": "r", "object": "chat.completion.chunk", "model": "t", "choices": [{"index": 0, "delta": {}, "finish_reason": "stop"}], "usage": {"prompt_tokens": 1, "completion_tokens": 1, "total_tokens": 2}}]
        else:
            ev = [{"type": "message_start", "message": {"id": "r", "type": "message", "role": "assistant", "model": "t", "content": [], "stop_reason": None, "usage": {"input_tokens": 1, "output_tokens": 1}}},
                  {"type": "content_block_start", "index": 0, "content_block": {"type": "text", "text": ""}}, {"type": "content_block_delta", "index": 0, "delta": {"type": "text_delta", "text": "all good"}},
                  {"type": "content_block_stop", "index": 0}, {"type": "message_delta", "delta": {"stop_reason": "end_turn"}, "usage": {"output_tokens": 1}}, {"type": "message_stop"}]
        out = "".join((f"event: {e['type']}\n" if "type" in e else "") + f"data: {json.dumps(e)}\n\n" for e in ev)
        self.reply(200, "text/event-stream", out + ("data: [DONE]\n\n" if "chat" in self.path else ""))
    def reply(self, code, kind, text, packed=None):
        parts = [text if packed else t.encode() for t in (text if isinstance(text, list) else [text])]; b = b"".join(parts); self.send_response(code); self.send_header("Content-Type", kind)
        if packed: self.send_header("Content-Encoding", packed)
        self.send_header("Content-Length", str(len(b))); self.end_headers()
        for p in parts: self.wfile.write(p); self.wfile.flush(); time.sleep(0.2 if len(parts) > 1 else 0)
srv = ThreadingHTTPServer(("127.0.0.1", 0), H); threading.Thread(target=srv.serve_forever, daemon=True).start()

loader = importlib.machinery.SourceFileLoader("pi_jail", jail); m = importlib.util.module_from_spec(importlib.util.spec_from_loader("pi_jail", loader)); loader.exec_module(m)
# The jail as its own process, with no login needed; prints a line just before it starts the jail.
DRIVE = """import importlib.machinery as a, importlib.util as b, sys
sys.dont_write_bytecode = True
l = a.SourceFileLoader('pi_jail', sys.argv[1]); m = b.module_from_spec(b.spec_from_loader('pi_jail', l)); l.exec_module(m)
m.pi_login = lambda p: print('starting', flush=True) or 'x'
sys.argv = sys.argv[1:]; sys.exit(m.main())"""
# Two runs at once, as Council seats are, each looking for the other, the neighbours and the other protect lists.
pair = [(f"{T}/wt", f"{T}/wt2"), (f"{T}/wt2", f"{T}/wt")]
hide = f"{T}/neighbour {T}/backup {T}/control.sock {T}/repo/file {T}/home/.config/pi-jail/protect"
both = [subprocess.Popen([sys.executable, "-I", "-c", DRIVE, jail, a, "--shell", "/usr/bin/env", f"OTHER={b}", f"HIDE={hide} {b}", "/bin/bash", "look-view.sh"],
                         stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True) for a, b in pair]
for q in both:
    out = q.communicate(timeout=120)[0]
    if not out.endswith("finished\n"): say(f"the look at the machine did not finish: {out[-300:]}")
    for line in out.splitlines():
        if line.startswith("FAIL: "): say(line[6:])
hosts = []
def connect(host):
    hosts.append(host)
    if mode[0] == "timeout": raise TimeoutError
    return http.client.HTTPConnection("127.0.0.1", srv.server_port)
# Where the real connect() goes, noted without connecting: only the local model server may be reached without TLS.
dialled, real_dial = [], (http.client.HTTPConnection.connect, http.client.HTTPSConnection.connect)
def dial(self): dialled.append((type(self).__name__, self.host, self.port)); raise OSError
http.client.HTTPConnection.connect = http.client.HTTPSConnection.connect = dial
for host in sorted({r[0] for apis in m.ROUTES.values() for r in apis.values()}):
    try: m.connect(host)
    except OSError: pass
http.client.HTTPConnection.connect, http.client.HTTPSConnection.connect = real_dial
if set(dialled) != {("HTTPConnection", "127.0.0.1", 18099), ("HTTPSConnection", "api.openai.com", 443), ("HTTPSConnection", "opencode.ai", 443)}: say(f"the proxy would connect to {set(dialled)}")
m.connect = connect

def errors(): return open(f"{T}/err", errors="replace").read()
def run(*args, **env):
    """(exit code, stdout) of one jail run."""
    os.environ.update(env); sys.argv = [jail, f"{T}/wt", *args]
    r, w = os.pipe(); old = os.dup(1); os.dup2(w, 1); os.close(w); got = []
    old2, e = os.dup(2), os.open(f"{T}/err", os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600); os.dup2(e, 2); os.close(e)
    t = threading.Thread(target=lambda: got.append(os.fdopen(r, "rb").read())); t.start()
    try: code = m.main()
    except m.Refused as e: code = f"refused: {e}"
    finally:
        os.dup2(old, 1); os.close(old); os.dup2(old2, 2); os.close(old2); t.join()
        for k in env: del os.environ[k]
    return code, got[0].decode(errors="replace")

os.environ["SOME_TOKEN"] = "OUTSIDE-SECRET"
code, out = run("--shell", "/usr/bin/env", f"GITDIR={T}/repo/.git", f"REALHOME={realhome}", "/bin/bash", "look.sh")
if not out.startswith("started") or not out.rstrip().endswith("finished"): print("can't tell: the check did not run to the end", code, out[-500:], errors()[-500:]); sys.exit(2)
for line in out.splitlines():
    if line.startswith("FAIL: "): say(line[6:])
if len(seen) != 1: say(f"{len(seen)} requests reached the provider, not just the good one")
else:
    h = seen[0][1]
    if seen[0][2].get("store") is not False: say("the provider may store a response")
    if h.get("authorization") != "Bearer FAKE-LOGIN-openai" or "cookie" in h: say("the proxy didn't swap in the login, or let other headers through")
if os.path.exists(f"{T}/home/.pi/agent/SYSTEM.md"): say("a run can leave files in pi's agent folder")
subprocess.run(["git", "-C", f"{T}/wt", "checkout", "-q", "."], check=True)

pi = ("-p", "--mode", "json", "--no-session", "-na")
def last(out):
    ends = [e["message"] for e in map(json.loads, out.splitlines()) if e.get("type") == "message_end" and e["message"].get("role") == "assistant"]
    return json.dumps(ends[-1]) if ends else ""
def error(out):
    """What run.sh reads after a failed run."""
    m = json.loads(last(out) or "{}"); return m.get("errorMessage") or "" if m.get("stopReason") == "error" else ""
for name, host, path, key in (("openai/gpt-6.2-sol", "api.openai.com", "/v1/responses", "authorization"), ("opencode-go/glm-5.3", "opencode.ai", "/inference/go/openai/v1/chat/completions", "authorization"),
                              ("opencode-go/minimax-m3", "opencode.ai", "/inference/go/anthropic/v1/messages", "x-api-key")):
    seen.clear(); hosts.clear(); code, out = run(*pi, "--model", name, "Say ok.")
    if code != 0 or "all good" not in last(out): say(f"pi didn't finish a run with {name}: {code} {last(out)[-300:]}"); continue
    if set(hosts) != {host} or seen[0][0].split("?")[0] != path: say(f"{name} went to {hosts} {seen[0][0]}")
    if "custom model id" in errors(): say(f"pi doesn't know {name} in the jail")
    if "FAKE-LOGIN" not in seen[0][1].get(key, ""): say(f"{name} was sent without its login")
    if name.startswith("openai/") and {"max_output_tokens", "prompt_cache_options", "prompt_cache_retention"} & set(seen[0][2]): say("pi sent fields that a ChatGPT login is refused with")
seen.clear(); hosts.clear(); code, out = run(*pi, "--model", "ollama/local-m", "Say ok.")
if code != 0 or "all good" not in last(out): say(f"pi didn't finish a run with a local model: {code} {last(out)[-300:]} {errors()[-300:]}")
else:
    if set(hosts) != {"127.0.0.1:18099"} or seen[0][0] != "/v1/chat/completions": say(f"the local model's calls went to {hosts} {seen[0][0]}")
    if "FAKE-LOGIN" in json.dumps(seen): say("a login was sent to the local model server")
    if not (seen[0][2].get("chat_template_kwargs") or {}).get("enable_thinking"): say("a local model's own settings don't reach pi in the jail")
mode[0] = "echo"; _, out = run(*pi, "--model", "openai/gpt-6.2-sol", "Say ok.")
if "FAKE-LOGIN" in out or "Incorrect login" not in error(out): say(f"a login in a provider's error reaches the jail: {last(out)[-300:]}")
mode[0] = "packed"; _, out = run(*pi, "--model", "openai/gpt-6.2-sol", "Say ok.")
if "can't be checked" not in error(out): say(f"a compressed provider error is passed on unchecked: {last(out)[-300:]}")
mode[0] = "escaped"; _, out = run(*pi, "--model", "openai/gpt-6.2-sol", "Say ok.")
if "FAKE" in out or "Incorrect login: Bearer [login]" not in error(out): say(f"an escaped login in a provider's error reaches the jail: {last(out)[-300:]}")
mode[0] = "stream"; _, out = run("--shell", "/usr/bin/curl", "-s", "-m", "20", "-d", '{"model":"gpt-6.2-sol","input":"hi"}', "http://127.0.0.1:8767/v1/responses")
if "Bearer [login]" not in out or "FAKE" in out: say(f"a login in a provider's stream reaches the jail: {out[-300:]}")
mode[0] = "limit"; code, out = run(*pi, "--model", "openai/gpt-6.2-sol", "Say ok.")
if code != 0 or "usage limit" not in error(out): say(f"a usage limit doesn't reach run.sh: {last(out)[-300:]}")
mode[0] = "timeout"; code, out = run(*pi, "--model", "openai/gpt-6.2-sol", "Say ok.")
if code != 0 or "UND_ERR_CONNECT_TIMEOUT" not in error(out): say(f"a connect timeout doesn't reach run.sh: {last(out)[-300:]}")
mode[0] = "ok"

def must(what, want, *args, **env):
    code, out = run(*args, **env)
    if want not in f"{code} {out}": say(f"{what}: {code} {out[-200:]}")
sh = ("--shell", "/bin/bash", "-c")
code, out = run(*sh, """python3 -c '
import os, time
n = 0
try:
    while n < 200:
        if os.fork() == 0: time.sleep(3); os._exit(0)
        n += 1
except BlockingIOError: print("stopped at", n)'""", PI_JAIL_TASKS="60")
if not out.startswith("stopped at ") or not 20 < int(out.split()[2]) < 60: say(f"the process limit doesn't hold: {out[-200:]}")
code, out = run(*sh, "python3 -c 'print(\"trying\", flush=True); x = bytearray(900 << 20); print(len(x))'; echo after $?", PI_JAIL_MEMORY="200M")
if str(900 << 20) in out or "trying" not in out or "after 137" not in out:  # 137: killed
    say(f"the memory limit doesn't hold: {out[-200:]}")
start, real = time.monotonic(), subprocess.Popen.wait
subprocess.Popen.wait = lambda self, timeout=None: real(self, 3 if timeout == 60 else timeout)   # a minute is three seconds here
nap = f"sleep 7654321.{os.getpid()}"; naps = f"setsid {nap}1 & {nap}2 & sleep 0.3; echo inside; wait"   # a name of this test run's own
code, out = run(*sh, naps, PI_JAIL_MINUTES="1")
subprocess.Popen.wait = real
if code != 124 or "inside" not in out or time.monotonic() - start > 30: say(f"the time limit doesn't hold: {code}")
def left():
    """How many of the two are running."""
    time.sleep(1); return int(subprocess.run(["pgrep", "-fc", "^" + nap.replace(".", "[.]") + "[12]$"], capture_output=True, text=True).stdout)
if left(): say("something in the jail outlives the time limit")
def ignore(): [signal.signal(s, signal.SIG_IGN) for s in (signal.SIGINT, signal.SIGHUP)]   # as nohup and background jobs do
for sig in (signal.SIGTERM, signal.SIGHUP, signal.SIGINT):
    for wait in (0.02, 0.6, None):  # before, while and after the jail starts
        q = subprocess.Popen([sys.executable, "-I", "-c", DRIVE, jail, f"{T}/wt", *sh, naps], stdout=subprocess.PIPE, text=True, preexec_fn=ignore)
        late = threading.Timer(60, q.kill); late.start()  # ends a wait for a line that never comes
        when = f"{sig.name} after {wait} s" if wait else f"{sig.name} once running"
        if q.stdout.readline() != "starting\n": say(f"the jail didn't start for the {when}")
        if wait: time.sleep(wait)
        elif q.stdout.readline() != "inside\n" or left() != 2: say(f"nothing ran in the jail for the {when}")
        q.send_signal(sig)
        try: code = q.wait(30)
        except subprocess.TimeoutExpired: q.kill(); code = "still running"
        late.cancel()
        if code != 128 + sig: say(f"the jail didn't stop on a {when}: {code}")
        if left(): say(f"something in the jail outlives a {when}")
p = subprocess.run([jail, "--limited", "1M", "1", "/bin/echo", "went on"], capture_output=True, text=True)
if p.returncode == 0 or "went on" in p.stdout or "limits don't hold" not in p.stderr: say(f"the jail starts without its limits: {p.returncode} {p.stderr[-200:]}")

for name in ("openai-plus2/gpt-6.2-sol", "openai/gpt-6-sol", "openai/gpt-6-sol:high", "openai/gpt-6.1-sol", "opencode-go/x-contributor", "deepseek/x", "openai/unknown", "opencode-go/gemini-4-argon", "openai/gpt-6.2-sol:x", "ollama/unknown", "ollama/other-api", "ollama/twice"):
    must(f"{name} was accepted", "refused", *pi, "--model", name, "x")
must("a model given twice was accepted", "refused", "--model", "openai/gpt-6.2-sol", "--model", "openai/gpt-6.2-sol")
# Claude's request shape has its own ways to reach out.
for what, extra in (("web search", {"tools": [{"type": "web_search_20250305", "name": "w"}]}), ("MCP servers", {"mcp_servers": []}), ("a search tool added without a definition", {"messages": [{"role": "system", "content": [{"type": "tool_addition", "tool": {"type": "web_search_20250305", "name": "w"}}]}]}), ("fallback models", {"fallbacks": [{"model": "x"}]}),
                    ("a URL document", {"messages": [{"role": "user", "content": [{"type": "document", "source": {"type": "url", "url": "x"}}]}]}),
                    ("a tool added in a message", {"messages": [{"role": "system", "content": [{"type": "tool_addition", "tool": {"type": "tool_definition", "definition": {"type": "web_search_20250305"}}}]}]})):
    try: m.request(json.dumps({"model": "t", "messages": []} | extra).encode(), "t", "anthropic-messages"); say(f"the proxy passes {what} to a Claude-style model")
    except m.Refused: pass
for what, extra in (("another model", {"model": "x"}), ("web search", {"web_search_options": {}}), ("a search tool", {"tools": [{"type": "web_search"}]}), ("a dearer tier", {"service_tier": "priority"}), ("stored audio", {"messages": [{"role": "assistant", "audio": {"id": "x"}}]}), ("a choice of file search", {"tool_choice": {"type": "file_search"}}),
                    ("a URL image", {"messages": [{"role": "user", "content": [{"type": "image_url", "image_url": {"url": "https://x"}}]}]}),
                    ("a stored file", {"messages": [{"role": "user", "content": [{"type": "file", "file": {"file_id": "x"}}]}]}), ("too many parts", {"messages": [[]] * 2_000_001}), ("a number that isn't JSON", {"temperature": float("inf")})):
    try: m.request(json.dumps({"model": "t", "messages": []} | extra).encode(), "t", "openai-completions"); say(f"the proxy passes {what} to a chat-style model")
    except m.Refused: pass
m.request(json.dumps({"model": "t", "tool_choice": {"type": "auto"}, "messages": [{"role": "system", "content": [{"type": "tool_addition", "tool": {"type": "tool_definition", "definition": {"name": "x", "input_schema": {}}}}, {"type": "tool_removal", "tool": {"type": "tool_reference", "name": "x"}}]}]}).encode(), "t", "anthropic-messages")
m.request(json.dumps({"model": "t", "messages": [{"role": "assistant", "content": [{"type": "tool_use", "id": "1", "name": "x", "input": {"source": "a", "file_id": 1}}]}], "tools": [{"name": "x", "input_schema": {}}]}).encode(), "t", "anthropic-messages")

# A symlink left by an earlier run, where the next one mounts.
wt = f"{T}/wt"; os.rename(f"{wt}/guard", f"{wt}/was"); os.symlink("was", f"{wt}/guard")
must("a symlink above a protected path was accepted", "symlink", *sh, "true")
os.unlink(f"{wt}/guard"); os.rename(f"{wt}/was", f"{wt}/guard")
os.link(f"{wt}/guard/deep/file", f"{wt}/second"); must("a protected file with a second name was accepted", "hard link", *sh, "true"); os.unlink(f"{wt}/second")
os.link(f"{wt}/guarddir/file", f"{wt}/second"); must("a file in a protected folder with a second name was accepted", "hard link", *sh, "true"); os.unlink(f"{wt}/second")
lst = f"{T}/home/.config/pi-jail/protect/owner/repo"; os.rename(lst, lst + ".away"); os.symlink("nowhere", lst); must("a protect list that leads nowhere was taken as none", "symlink", *sh, "true"); os.unlink(lst)
must("a repo without a protect list was accepted", "refused: no protect list", *sh, "true")
open(lst, "w").close(); must("an empty protect list was accepted", "is empty", *sh, "true")
open(lst, "w").write("none\n"); must("a list that says none stopped the run", "went in", *sh, "echo went in")
os.symlink("loop", f"{wt}/loop"); open(lst, "w").write("loop\n"); must("a symlink to itself was accepted", "symlink", *sh, "true"); os.unlink(f"{wt}/loop"); os.rename(lst + ".away", lst)
other = f"{T}/other"; G = lambda *a: subprocess.run(["git", *a], check=True, capture_output=True)
G("clone", "-q", f"{T}/repo", other); G("-C", other, "config", "remote.origin.url", "https://github.com/owner/another"); G("-C", other, "worktree", "add", "-q", f"{T}/owt")
os.environ["GIT_DIR"] = f"{other}/.git"; must("GIT_DIR changes what is protected", "still guarded", *sh, "(echo x > guard/deep/file) 2>/dev/null || echo still guarded"); del os.environ["GIT_DIR"]
own = open(f"{wt}/.git").read(); open(f"{wt}/.git", "w").write(open(f"{T}/owt/.git").read())
must("a .git file copied from another repo's worktree was accepted", "not a worktree that", *sh, "true"); open(f"{wt}/.git", "w").write(own)
os.chmod(f"{wt}/guard", 0); must("a protected path that can't be seen was skipped", "can't look", *sh, "true"); os.chmod(f"{wt}/guard", 0o755)
lists = f"{T}/home/.config/pi-jail/protect"; os.chmod(lists, 0); must("a protect list that can't be read was taken as none", "refused: can't read", *sh, "true"); os.chmod(lists, 0o755)
os.symlink("../file", f"{wt}/sub/.env.link"); must("a secret with a second name was accepted", "symlink", *sh, "true"); os.unlink(f"{wt}/sub/.env.link")
os.symlink("/etc/hostname", f"{wt}/.env.out"); must("a link out of the worktree stopped the run", "went in", *sh, "echo went in"); os.unlink(f"{wt}/.env.out")
auth = f"{T}/home/.pi/agent/auth.json"; os.rename(auth, auth + ".away")
must("a run started without a login", "refused: no usable", *sh, "true")
log = open(f"{T}/home/.cache/pi-jail/proxy.log").read()
if "FAKE-LOGIN" in log or "Say ok" in log or " 200" not in log: say("the log is missing calls, or holds content or a login")
sys.exit(1 if fails else 0)
EOF

rc=0
env -u OPENAI_API_KEY -u OPENCODE_API_KEY HOME="$T/home" python3 -I "$T/drive.py" "$JAIL" "$T" "$HOME" </dev/null || rc=$?
[ "$rc" != 0 ] || echo "ok: files, home, environment, network, login, proxy, models, limits and pi itself are as they should be"
exit "$rc"
