#!/usr/bin/env bash
# shellcheck disable=SC2034  # P, out and friends are read inside the ok() checks, which eval their condition
# ccp tests: a stub `claude` stands in for Claude Code, HOME is a temp folder. Run: bash tests/test.sh
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
T="$(cd "$(mktemp -d "${TMPDIR:-/tmp}/ccp-test.XXXXXX")" && pwd -P)"   # real path: macOS /var is a link
trap 'rm -rf "$T"' EXIT
export HOME="$T/home"; mkdir -p "$HOME/.claude/agents" "$T/bin"
unset CCP_PROFILE CLAUDE_CONFIG_DIR CCP_HOME CCP_BASE CLAUDECODE CCP_RUN CCP_ACTIVE NO_COLOR CLAUDE_JOB_DIR
export CCP_NO_KEYCHAIN=1   # sign-ins in files, never the real keychain: ccp use swaps them
export CCP_LANG=en
echo '{"model":"x"}' > "$HOME/.claude/settings.json"
echo '# mine' > "$HOME/.claude/CLAUDE.md"
echo '{"mcpServers":{"docs":{"command":"docs-mcp"}},"oauthAccount":{"emailAddress":"me@x.com"}}' > "$HOME/.claude.json"
cat > "$T/bin/claude" <<'EOF'
#!/bin/bash
cfg="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
[ "${1:-}" = active ] && { echo "ACTIVE=${CCP_ACTIVE:-}"; exit 0; }
case "${1:-}" in   # background sessions: stop, --bg --resume, agents
  stop) echo "stop $2 CONFIG=${CLAUDE_CONFIG_DIR:-unset}" >> "$HOME/stub.log"; kill "$(cat "$cfg/stub-bg.pid" 2>/dev/null)" 2>/dev/null; exit 0 ;;
  rm) echo "rm $2 CONFIG=${CLAUDE_CONFIG_DIR:-unset}" >> "$HOME/stub.log"; exit 0 ;;
  --bg) case "${CLAUDE_CONFIG_DIR:-}" in *acct-5) echo "Workspace not trusted"; exit 1 ;; esac
        echo "bg-resume $3 CONFIG=${CLAUDE_CONFIG_DIR:-unset} FLAGS=${*:4}" >> "$HOME/stub.log"; echo "${3%%-*}" >> "$cfg/stub-agents"
        echo "backgrounded · ${3%%-*}"; exit 0 ;;
  respawn) echo "respawn $2 CONFIG=${CLAUDE_CONFIG_DIR:-unset}" >> "$HOME/stub.log"
           [ -f "$cfg/respawn-untrusted" ] && { echo "Workspace not trusted. The home directory is trusted one session at a time" >&2; exit 1; }
           [ -f "$cfg/respawn-$2.sh" ] && /bin/bash "$cfg/respawn-$2.sh"; exit 0 ;;   # a test's own: the same session, a new process
  daemon) echo "daemon ${*:2} CONFIG=${CLAUDE_CONFIG_DIR:-unset}" >> "$HOME/stub.log"
          dp="$(cat "$HOME/daemon-pid" 2>/dev/null || echo 4242)"
          [ "${2:-}" = stop ] && [ ! -f "$HOME/daemon-stuck" ] && echo $((dp + 1)) > "$HOME/daemon-pid"   # it comes back as a new process
          [ "${2:-}" = status ] && [ -f "$HOME/daemon-up" ] && echo "pid:     $dp"; exit 0 ;;
  agents) echo "agents CONFIG=${CLAUDE_CONFIG_DIR:-unset}" >> "$HOME/stub.log"
          [ -f "$cfg/stub-agents.json" ] && { cat "$cfg/stub-agents.json"; exit 0; }   # a test's own list (pid, cwd, kind)
          st='"status": "idle"'; case "${CLAUDE_CONFIG_DIR:-}" in *acct-6) st='"state": "failed"' ;; esac   # acct-6: comes up, then fails
          printf '['; sep=""; [ -f "$cfg/stub-agents" ] && while read -r a; do printf '%s{"id": "%s", %s}' "$sep" "$a" "$st"; sep=","; done < "$cfg/stub-agents"; echo ']'; exit 0 ;;
esac
if [ "${1:-}" = --stay ]; then   # a session that stays open, with the record Claude Code keeps for it, until it is ended
  mkdir -p "$cfg/sessions"
  sock=""; if [ -n "${STUB_SOCK:-}" ]; then sock=", \"messagingSocketPath\": \"$STUB_SOCK\""; echo '{"peerToken": "tok-peer"}' > "$cfg/sessions/$$.k.key"; fi
  printf '{"pid": %s, "sessionId": "%s", "status": "%s", "kind": "%s", "cwd": "%s"%s}\n' "$$" "${STUB_SID:-sid-1}" "${STUB_STATUS:-idle}" "${STUB_KIND:-interactive}" "$PWD" "$sock" > "$cfg/sessions/$$.json"
  echo "$$" > "$cfg/stub-bg.pid"
  trap 'echo "TERM CONFIG=${CLAUDE_CONFIG_DIR:-unset}"; rm -f "$cfg/sessions/$$.json"; exit 143' TERM
  [ -n "${STUB_RUN:-}" ] && ( sleep 0.3; export CLAUDECODE=1; eval "$STUB_RUN" > "$HOME/stub-run.out" 2>&1 ) &   # a command run inside it
  i=0; while [ "$i" -lt "${STUB_TICKS:-100}" ]; do sleep 0.1; i=$((i + 1)); done
  rm -f "$cfg/sessions/$$.json"; echo "ENDED CONFIG=${CLAUDE_CONFIG_DIR:-unset}"; exit 0
fi
case "$1 ${2:-}" in
  "auth status")
    if [ -f "$cfg/.stub-login" ]; then printf '{"loggedIn": true, "email": "%s", "subscriptionType": "max", "authMethod": "claude.ai"}\n' "${STUB_EMAIL:-$(basename "${CLAUDE_CONFIG_DIR:-default}")@x.com}"
    else echo '{"loggedIn": false}'; exit 1; fi ;;
  "auth login") shift 2; echo "$*" > "$cfg/.stub-login" ;;
  "auth logout") rm -f "$cfg/.stub-login"; echo "logout ${CLAUDE_CONFIG_DIR:-default}" >> "$HOME/stub.log" ;;
  "plugin list") cat "$HOME/plugins.txt" 2>/dev/null ;;
  "plugin install") echo "$3" >> "$HOME/plugins.txt" ;;
  "plugin marketplace") if [ "$3" = list ]; then cat "$HOME/markets.txt" 2>/dev/null; else echo "claude-profiles $4" >> "$HOME/markets.txt"; fi ;;
  *) echo "CONFIG=${CLAUDE_CONFIG_DIR:-unset} ARGS=$*" ;;
esac
EOF
chmod +x "$T/bin/claude"
export CCP_CLAUDE="$T/bin/claude"
ccp() { /bin/bash "$ROOT/ccp" "$@"; }
P="$HOME/.claude-profiles"
cfg_of() { ccp run -p "$1" -- x | sed 's/^CONFIG=//; s/ ARGS=x$//'; }   # config folder a profile runs with
order() { tr '\n' ' ' < "$P/order"; }

pass=0; fail=0
ok() { if eval "$2"; then pass=$((pass + 1)); else fail=$((fail + 1)); echo "FAIL: $1"; echo "      $2"; fi; }
has() { case "$1" in *"$2"*) return 0 ;; esac; echo "      got: $1" >&2; return 1; }

cd "$HOME" || exit 1
out="$(ccp ls)"
ok "ls: only #1, the default profile, at first" 'has "$out" "* 1   -" && has "$out" "not logged in" && has "$out" "default (~/.claude)"'

out="$(ccp add --email w@x.com)"
ok "add: no name needed, goes to the end as #2" 'has "$out" "#2 → $P/acct-2" && [ -f "$P/acct-2/.ccp" ]'
ok "add: shares settings, CLAUDE.md, agents" '[ "$(readlink "$P/acct-2/settings.json")" = "$HOME/.claude/settings.json" ] && [ -L "$P/acct-2/CLAUDE.md" ] && [ -L "$P/acct-2/agents" ]'
ok "add: shares project history (made if missing)" '[ -d "$HOME/.claude/projects" ] && [ "$(readlink "$P/acct-2/projects")" = "$HOME/.claude/projects" ]'
ok "add: no link for what ~/.claude does not have" '[ ! -e "$P/acct-2/skills" ] && [ ! -L "$P/acct-2/skills" ]'
ok "add: copies user MCP servers, not the account" 'grep -q docs-mcp "$P/acct-2/.claude.json" && ! grep -q oauthAccount "$P/acct-2/.claude.json"'
ok "add: signs in with that profile's folder and options" '[ "$(cat "$P/acct-2/.stub-login")" = "--email w@x.com" ]'
ok "add: private folders" '[ "$(ls -ld "$P/acct-2" | cut -c1-10)" = drwx------ ] && [ "$(ls -ld "$P" | cut -c1-10)" = drwx------ ]'

ccp add work --no-login >/dev/null
ccp add --isolated --no-login >/dev/null
ok "add: a name is optional; numbers follow the order" '[ "$(order)" = "default acct-2 work acct-3 " ]'
ok "add --isolated: nothing shared" '[ ! -e "$P/acct-3/settings.json" ] && [ ! -e "$P/acct-3/.claude.json" ]'

out="$(ccp add -2 --no-login)"
ok "add -2: goes in at #2 and the rest move down" 'has "$out" "#2 → $P/acct-4" && [ "$(order)" = "default acct-4 acct-2 work acct-3 " ]'
ok "numbers pick profiles in the new order" '[ "$(cfg_of 2)" = "$P/acct-4" ] && [ "$(cfg_of 3)" = "$P/acct-2" ] && [ "$(cfg_of 5)" = "$P/acct-3" ] && [ "$(cfg_of 1)" = unset ]'
ok "names still work" '[ "$(cfg_of work)" = "$P/work" ]'
ok "folders keep their first name (a login is tied to the path)" '[ -f "$P/acct-2/.stub-login" ]'
ok "add: refuses default, bad names, number-only names, duplicates, position 0" '! ccp add default 2>/dev/null && ! ccp add "a b" 2>/dev/null && ! ccp add ../x 2>/dev/null && ! ccp add 123 --no-login 2>/dev/null && ! ccp add work --no-login 2>/dev/null && ! ccp add -0 --no-login 2>/dev/null'
ok "add: a position past the end means last" 'ccp add -99 --no-login >/dev/null && [ "$(order)" = "default acct-4 acct-2 work acct-3 acct-5 " ]'

ok "run: #1 leaves CLAUDE_CONFIG_DIR unset" '[ "$(ccp run -- hi there)" = "CONFIG=unset ARGS=hi there" ]'
ok "run: an inherited CLAUDE_CONFIG_DIR does not leak into #1" '[ "$(CLAUDE_CONFIG_DIR=/elsewhere ccp run -- x)" = "CONFIG=unset ARGS=x" ]'
ok "run: unknown profile fails and runs nothing" '! ccp run -p 42 -- x 2>/dev/null && ! ccp run -p nope -- x 2>/dev/null && [ -z "$(ccp run -p 42 -- x 2>/dev/null)" ]'

echo work > "$P/default"   # what `ccp use` of an older ccp left: that folder for everything
ok "an older ccp's use: that folder for everything" '[ "$(ccp run -- x)" = "CONFIG=$P/work ARGS=x" ]'

mkdir -p "$HOME/w/a/b" "$HOME/w/x" "$HOME/w2"
ccp here 3 "$HOME/w" >/dev/null          # #3 is acct-2
ccp here 1 "$HOME/w/a" >/dev/null
ok "here: rule covers the folders in it" '[ "$(cd "$HOME/w/x" && ccp run -- x)" = "CONFIG=$P/acct-2 ARGS=x" ]'
ok "here: the longest rule wins" '[ "$(cd "$HOME/w/a/b" && ccp run -- x)" = "CONFIG=unset ARGS=x" ]'
ok "here: /w does not cover /w2" '[ "$(cd "$HOME/w2" && ccp run -- x)" = "CONFIG=$P/work ARGS=x" ]'
ok "CCP_PROFILE beats rules, by number too" '[ "$(cd "$HOME/w/a/b" && CCP_PROFILE=2 ccp run -- x)" = "CONFIG=$P/acct-4 ARGS=x" ]'
ln -s "$HOME/w" "$HOME/wlink"
ok "here: a symlinked path finds the real folder's rule" '[ "$(cd "$HOME/wlink/x" && ccp run -- x)" = "CONFIG=$P/acct-2 ARGS=x" ]'
ccp here acct-2 "$HOME/w" >/dev/null
ok "here: setting a rule again replaces it" '[ "$(grep -c "^$HOME/w	" "$P/rules")" = 1 ]'

ccp add -1 --no-login >/dev/null         # acct-6 becomes #1; everyone else moves down
ok "rules and the default follow the account, not the number" '[ "$(cd "$HOME/w/x" && ccp run -- x)" = "CONFIG=$P/acct-2 ARGS=x" ] && [ "$(cd "$HOME/w2" && ccp run -- x)" = "CONFIG=$P/work ARGS=x" ]'
ccp mv acct-6 99 >/dev/null
ok "mv: moves a profile to a number" '[ "$(order)" = "default acct-4 acct-2 work acct-3 acct-5 acct-6 " ]'
ccp mv 5 2 >/dev/null
ok "mv: by number" '[ "$(order)" = "default acct-3 acct-4 acct-2 work acct-5 acct-6 " ]'

out="$(cd "$HOME/w/x" && ccp which)"
ok "which: names the number and the rule" 'has "$out" "#4  (folder rule $HOME/w)" && has "$out" "config: $P/acct-2"'
out="$(ccp ls)"
ok "ls: numbered, with account and plan" 'has "$out" "  4   acct-2@x.com" && has "$out" "max" && has "$out" "acct-3 (isolated)"'
ok "ls: marks the profile used here" 'has "$out" "* 5   -"'
ok "ls: rules show the number" 'has "$out" "$HOME/w → #4"'

eval "$(ccp env 3)"
ok "env: pins the shell (by number)" '[ "$CLAUDE_CONFIG_DIR" = "$P/acct-4" ] && [ "$CCP_PROFILE" = acct-4 ]'
unset CLAUDE_CONFIG_DIR CCP_PROFILE
ok "sw: an account with no sign-in to lend is refused, nothing changes" '! ccp sw 3 2>"$T/err" >/dev/null && has "$(cat "$T/err")" "#3 has no sign-in to lend" && [ "$(cat "$P/default")" = work ] && [ ! -e "$P/slot" ]'
ok "run: tells Claude Code which account it runs on" '[ "$(ccp run -p 3 -- active)" = "ACTIVE=acct-4" ] && [ "$(ccp run -p 1 -- active)" = "ACTIVE=default" ]'
ok "prompt: inside Claude Code, the running account (even #1)" '[ "$(CCP_ACTIVE=acct-4 ccp prompt)" = "#3" ] && [ "$(CCP_ACTIVE=default ccp prompt)" = "#1 default" ] && [ "$(CCP_ACTIVE=work ccp prompt)" = "#5 work" ]'
ok "init: defines claude() over ccp run" 'has "$(ccp init zsh)" "claude() { command ccp run -- \"\$@\"; }"'
ok "prompt: empty for #1, the number (and name) otherwise" '[ "$(cd "$HOME/w/a" && ccp prompt)" = "" ] && [ "$(cd "$HOME/w/x" && ccp prompt)" = "#4" ] && [ "$(cd "$HOME/w2" && ccp prompt)" = "#5 work" ]'

ok "rm: needs --yes without a terminal" '! ccp rm 4 </dev/null 2>/dev/null && [ -d "$P/acct-2" ]'
out="$(ccp rm 4 --yes)"
ok "rm: by number; signs out and deletes" 'has "$out" "removed #4" && [ ! -e "$P/acct-2" ] && grep -q "logout $P/acct-2" "$HOME/stub.log"'
ok "rm: the rest move up" '[ "$(order)" = "default acct-3 acct-4 work acct-5 acct-6 " ]'
ok "rm: shared files stay in ~/.claude" '[ -f "$HOME/.claude/settings.json" ] && [ -f "$HOME/.claude/CLAUDE.md" ] && [ -d "$HOME/.claude/agents" ]'
ok "rm: its rules go" '! grep -q "	acct-2$" "$P/rules"'
ccp rm work --yes >/dev/null
ok "rm: the default goes back to #1" '[ ! -e "$P/default" ] && [ "$(cd "$HOME/w2" && ccp run -- x)" = "CONFIG=unset ARGS=x" ]'
ok "rm: never #1" '! ccp rm 1 --yes 2>/dev/null && ! ccp rm default --yes 2>/dev/null'
ccp add --no-login >/dev/null
ok "a removed folder name is never reused" '[ -f "$P/acct-7/.ccp" ] && [ ! -e "$P/acct-2" ]'

# usage: a fake usage endpoint and sign-ins in the files Claude Code uses on Linux (keychain skipped)
PORT_FILE="$T/port"
cat > "$T/srv.py" <<'EOF'
import http.server, json, os, socketserver, sys
FULL = {"five_hour": {"utilization": 100.0, "resets_at": "2099-01-01T00:00:00Z"}, "seven_day": {"utilization": 30.0, "resets_at": "2099-01-01T00:00:00Z"}}
class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        open(sys.argv[1] + (".phits" if self.path.endswith("/profile") else ".hits"), "a").write("hit\n")   # every request, for the status line test
        tok = self.headers.get("Authorization", "")
        if self.path.endswith("/profile"):   # whose login a token is: ccp asks once for #1's address
            body = {"Bearer tok-1": {"account": {"email": "me@x.com"}}, "Bearer tok-four": {"account": {"email": "four@x.com"}}}.get(tok)
            if body is None or self.headers.get("anthropic-beta") != "oauth-2025-04-20":
                self.send_response(401); self.end_headers(); return
            self.send_response(200); self.end_headers(); self.wfile.write(json.dumps(body).encode()); return
        body = {"Bearer tok-1": {"limits": [{"kind": "weekly_all", "percent": 48, "resets_at": "2099-01-01T00:00:00+00:00"},
                                            {"kind": "weekly_scoped", "percent": 0, "resets_at": "2099-01-01T00:00:00+00:00", "scope": {"model": {"display_name": "Fable"}}}],
                                 "five_hour": {"utilization": 91.0, "resets_at": "2099-01-01T00:00:00Z"}},
                "Bearer tok-four": {"seven_day": {"utilization": 93.0, "resets_at": "2099-01-01T00:00:00Z"}},
                "Bearer tok-3": {"seven_day": {"utilization": 12.0, "resets_at": "2099-01-01T00:00:00Z"}},
                "Bearer tok-low": {"seven_day": {"utilization": 12.0, "resets_at": "2099-01-01T00:00:00Z"}},
                "Bearer tok-full": FULL, "Bearer tok-full2": FULL}.get(tok)
        if tok == "Bearer tok-flaky":   # asked too often the first time only, then the 5-hour limit is full
            first = not os.path.exists(sys.argv[1] + ".flaky")
            open(sys.argv[1] + ".flaky", "a").write("x")
            if first:
                self.send_response(429); self.end_headers(); return
            body = FULL
        if tok == "Bearer tok-wait":   # says how long to wait
            self.send_response(429); self.send_header("Retry-After", "1412"); self.end_headers(); return
        if tok == "Bearer tok-busy":
            self.send_response(429); self.end_headers(); return
        if self.headers.get("anthropic-beta") != "oauth-2025-04-20" or body is None:
            self.send_response(401); self.end_headers(); return
        self.send_response(200); self.end_headers(); self.wfile.write(json.dumps(body).encode())
    def log_message(self, *a): pass
class S(http.server.HTTPServer):
    def server_bind(self):   # skip HTTPServer's getfqdn(): reverse DNS can hang for long on CI Macs
        socketserver.TCPServer.server_bind(self)
        self.server_name, self.server_port = self.server_address[:2]
s = S(("127.0.0.1", 0), H)
open(sys.argv[1], "w").write(str(s.server_port))
s.serve_forever()
EOF
python3 "$T/srv.py" "$PORT_FILE" >"$T/srv.log" 2>&1 &   # a file, not a heredoc on a background job (bash 3.2)
SRV=$!
i=0; while [ ! -s "$PORT_FILE" ] && [ "$i" -lt 100 ]; do sleep 0.2; i=$((i + 1)); done   # a cold python3 can take seconds
[ -s "$PORT_FILE" ] || { echo "fake usage endpoint did not start:"; cat "$T/srv.log"; }
CCP_USAGE_URL="http://127.0.0.1:$(cat "$PORT_FILE")/usage"
CCP_PROFILE_URL="http://127.0.0.1:$(cat "$PORT_FILE")/profile"   # never Anthropic's own
export CCP_NO_KEYCHAIN=1 CCP_USAGE_URL CCP_PROFILE_URL
export no_proxy=127.0.0.1,localhost NO_PROXY=127.0.0.1,localhost   # macOS runners: urllib would follow the system proxy
export CCP_IDLE_EVERY=0   # every round asks every account, as the older tests expect; the tests of the pauses set their own
future=$(( ($(date +%s) + 86400) * 1000 ))
echo "{\"claudeAiOauth\":{\"accessToken\":\"tok-1\",\"refreshToken\":\"rt-1\",\"expiresAt\":$future,\"subscriptionType\":\"max\",\"rateLimitTier\":\"default_claude_max_20x\"},\"mcpOAuth\":{\"docs\":\"m-1\"}}" > "$HOME/.claude/.credentials.json"
echo '{"oauthAccount":{"emailAddress":"me@x.com"}}' > "$HOME/.claude.json.usage"; cp "$HOME/.claude.json.usage" "$HOME/.claude.json"
echo "{\"claudeAiOauth\":{\"accessToken\":\"tok-3\",\"refreshToken\":\"rt-3\",\"expiresAt\":$future,\"subscriptionType\":\"pro\"}}" > "$P/acct-4/.credentials.json"
echo '{"oauthAccount":{"emailAddress":"four@x.com"}}' > "$P/acct-4/.claude.json"
echo '{"claudeAiOauth":{"accessToken":"tok-old","refreshToken":"rt-5","expiresAt":1000,"subscriptionType":"pro"}}' > "$P/acct-5/.credentials.json"
echo "{\"claudeAiOauth\":{\"accessToken\":\"tok-bad\",\"expiresAt\":$future}}" > "$P/acct-6/.credentials.json"
out="$(ccp usage)"
ok "usage: limits per account, used and left, 5-hour first" 'has "$out" "me@x.com" && has "$out" "max 20x" && has "$out" "5-hour" && has "$out" " 91%     9%" && has "$out" "week           " && has "$out" " 48%    52%" && has "$out" "week · Fable"'
ok "usage: the older response shape works too" 'has "$out" "four@x.com" && has "$out" " 12%    88%"'
ok "usage: expired and rejected sign-ins say what to do" 'has "$out" "needs renewal: open #4 once" && has "$out" "needs renewal: open #5 once"'
ok "usage: accounts without a sign-in" 'has "$out" "not logged in"'
ok "usage: never shows a token" '! has "$out" "tok-" 2>/dev/null'
ok "usage: marks the account used here" 'has "$out" "* 1 "'
js="$(ccp usage --json)"
ok "usage --json: for scripts, still no token" 'has "$js" "\"used\": 48.0" && ! has "$js" "tok-" 2>/dev/null'
ok "top: without a terminal prints once" 'has "$(ccp top </dev/null)" "me@x.com"'

export CCP_NO_NOTIFY=1
out="$(ccp watch --once --at 90)"
ok "watch: a full account hands over to the next one with room, nothing moves" 'has "$out" "#1 me@x.com is at 91% of its 5-hour limit" && has "$out" "Claude Code now uses #3 four@x.com" && has "$out" "sessions stay where they are" && [ "$(cat "$P/slot")" = acct-4 ] && [ "$(cut -f1 "$P/moved")" = default ]'
cred() { python3 -c 'import json, sys; d = json.load(open(sys.argv[1])); print(d.get("claudeAiOauth", {}).get(sys.argv[2], "-"))' "$1" "$2"; }
ok "watch: ~/.claude now holds #3's login, its MCP sign-ins stay" '[ "$(cred "$HOME/.claude/.credentials.json" accessToken)" = tok-3 ] && grep -q "m-1" "$HOME/.claude/.credentials.json"'
ok "watch: #1's own login is kept aside, #3 keeps no copy that renews" '[ "$(cred "$P/stash-default.json" accessToken)" = tok-1 ] && [ "$(cred "$P/acct-4/.credentials.json" refreshToken)" = "" ] && [ "$(ls -l "$P/stash-default.json" | cut -c1-10)" = -rw------- ]'
out="$(ccp usage)"
ok "usage: with #3's login in ~/.claude each account still shows its own numbers, #3 used here" 'has "$out" " 91%     9%" && has "$out" " 12%    88%" && has "$out" "* 3 "'
ok "run: the folder stays ~/.claude, whichever login it holds" '[ "$(ccp run -- x)" = "CONFIG=unset ARGS=x" ] && [ "$(ccp run -p 3 -- x)" = "CONFIG=unset ARGS=x" ]'
ok "watch: lists full accounts for running sessions" 'grep -q "^default	5-hour	91	" "$P/full"'
ok "watch: keeps what it saw for ccp service status" 'grep -q "^default	5-hour 91%, week 48%	5h:91:[0-9]* wk:48:[0-9]* m.Fable:0:[0-9]*	[0-9]*$" "$P/seen" && grep -q "^acct-3	not logged in	$" "$P/seen" && has "$(ccp service status)" "  #1 default: 5-hour 91%, week 48%"'
cp "$P/stash-default.json" "$T/stash1"
python3 - "$P/stash-default.json" <<'EOF'   # #1's own token runs out while it waits aside
import json, sys; d = json.load(open(sys.argv[1])); d["claudeAiOauth"]["expiresAt"] = 1000; json.dump(d, open(sys.argv[1], "w"))
EOF
ccp watch --once --at 95 >/dev/null
ok "watch: #1's last numbers stay while its own login waits aside, and say so" 'grep -q "^default	5-hour 91%, week 48%	5h:91:[0-9]* wk:48:[0-9]* m.Fable:0:[0-9]*	[0-9]*	aside$" "$P/seen" && has "$(ccp service status)" "#1 default: 5-hour 91%, week 48% (kept aside)" && [ "$(cat "$P/slot")" = acct-4 ]'
ok "status line: #1 kept aside shows its last numbers and says so" 'has "$(NO_COLOR=1 CCP_ACTIVE=default ccp prompt --usage)" "#1 · kept aside" && has "$(NO_COLOR=1 CCP_ACTIVE=default ccp prompt --usage)" " 91%"'
cp "$T/stash1" "$P/stash-default.json"
python3 - "$HOME/.claude/.credentials.json" <<'EOF'   # Claude Code renews #3's login while it is in ~/.claude
import json, sys; d = json.load(open(sys.argv[1])); d["claudeAiOauth"]["refreshToken"] = "rt-3b"; json.dump(d, open(sys.argv[1], "w"))
EOF
out="$(ccp watch --once --at 95)"
ok "watch: goes back once the first account has room" 'has "$out" "#1 me@x.com has room again" && [ ! -e "$P/slot" ] && [ ! -e "$P/moved" ] && [ ! -s "$P/full" ]'
ok "watch: #1's own login comes back, #3 gets its freshest copy" '[ "$(cred "$HOME/.claude/.credentials.json" accessToken)" = tok-1 ] && [ "$(cred "$P/acct-4/.credentials.json" refreshToken)" = rt-3b ] && [ ! -e "$P/stash-default.json" ] && grep -q "m-1" "$HOME/.claude/.credentials.json"'
ok "watch: quiet when nothing changes" '[ -z "$(ccp watch --once --at 95)" ]'
cp "$P/acct-4/.credentials.json" "$T/cred4"
echo "{\"claudeAiOauth\":{\"accessToken\":\"tok-busy\",\"expiresAt\":$future}}" > "$P/acct-4/.credentials.json"
out="$(ccp watch --once --at 95)"
ok "watch: 'asked too often' keeps the last numbers and puts that account on a pause of its own" 'grep -q "^acct-4	week 12%	wk:12:" "$P/seen" && grep -q "^acct-4	[0-9]*	120$" "$P/asked"'
ok "watch: the log says which account the usage endpoint made ask less often" 'has "$out" "four@x.com: the usage endpoint says asked too often; asking about it again in 120s"'
cp "$T/cred4" "$P/acct-4/.credentials.json"; ccp watch --once --at 95 >/dev/null
ok "watch: the pause ends once it answers" 'grep -q "^acct-4	[0-9]*	0$" "$P/asked"'
ccp watch --once --at 10 >/dev/null
ok "watch: an expired sign-in still has room (Claude Code renews it on start)" '[ "$(cat "$P/slot")" = acct-5 ] && [ "$(cut -f1 "$P/moved")" = default ]'
ccp use 1 >/dev/null
ok "use: your choice clears what watch switched" '[ ! -e "$P/slot" ] && [ ! -e "$P/moved" ] && [ "$(cred "$HOME/.claude/.credentials.json" accessToken)" = tok-1 ] && [ "$(cred "$P/acct-5/.credentials.json" refreshToken)" = rt-5 ]'
ok "use: an account with no sign-in to lend is refused, nothing changes" '! ccp use 2 2>"$T/err" >/dev/null && has "$(cat "$T/err")" "#2 has no sign-in to lend" && [ ! -e "$P/slot" ] && [ "$(cred "$HOME/.claude/.credentials.json" accessToken)" = tok-1 ]'
cp "$HOME/.claude/.credentials.json" "$P/stash-default.json"; cp "$P/acct-4/.credentials.json" "$HOME/.claude/.credentials.json"   # a swap by hand
ok "use: finds a swap made by hand instead of keeping the lent login aside as #1's" 'has "$(ccp use 3)" "already on #3" && [ "$(cat "$P/slot")" = acct-4 ] && [ "$(cred "$P/acct-4/.credentials.json" refreshToken)" = "" ] && [ "$(cred "$P/stash-default.json" accessToken)" = tok-1 ]'
ccp use 1 >/dev/null
ok "use 1: and puts it all back" '[ ! -e "$P/slot" ] && [ "$(cred "$HOME/.claude/.credentials.json" accessToken)" = tok-1 ] && [ "$(cred "$P/acct-4/.credentials.json" refreshToken)" = rt-3b ]'
ok "watch: refuses odd numbers" '! ccp watch --once --at 0 2>/dev/null && ! ccp watch --once --at 101 2>/dev/null && ! ccp watch --once --every 5 2>/dev/null'
hits="$(wc -l < "$PORT_FILE.hits")"; line="$(NO_COLOR=1 CCP_ACTIVE=default ccp prompt --usage)"
ok "status line: only reads what ccp watch saw, never asks the usage endpoint (fine on a timer in every session)" '[ "$(wc -l < "$PORT_FILE.hits")" = "$hits" ] && [ "$hits" -gt 0 ] && has "$line" "#1"'

# a full limit must hand over even while the usage endpoint says "asked too often" (a shared account is asked by many computers)
setcred() { echo "{\"claudeAiOauth\":{\"accessToken\":\"$1\",\"refreshToken\":\"rt-1\",\"expiresAt\":$future,\"subscriptionType\":\"max\"},\"mcpOAuth\":{\"docs\":\"m-1\"}}" > "$HOME/.claude/.credentials.json"; }
export CCP_RETRY_WAIT=0
rm -f "$P/seen" "$P/asked" "$PORT_FILE.flaky"
setcred tok-flaky
out="$(ccp watch --once --at 99)"
ok "watch: the account in use is asked again after 'asked too often', so a full one still hands over" 'has "$out" "#1 me@x.com is at 100% of its 5-hour limit" && has "$out" "Claude Code now uses #3 four@x.com" && [ "$(cat "$P/slot")" = acct-4 ]'
ccp use 1 >/dev/null; setcred tok-1
ccp watch --once --at 99 >/dev/null   # a good round: the last numbers of every account are kept
cp "$P/acct-4/.credentials.json" "$T/cred4b"
echo "{\"claudeAiOauth\":{\"accessToken\":\"tok-busy\",\"refreshToken\":\"rt-3b\",\"expiresAt\":$future}}" > "$P/acct-4/.credentials.json"
setcred tok-full
out="$(ccp watch --once --at 99)"
ok "watch: a next account that cannot be asked now has room by its last numbers, not 'every account is full'" 'has "$out" "Claude Code now uses #3 four@x.com" && ! has "$out" "Every account is full" 2>/dev/null && [ "$(cat "$P/slot")" = acct-4 ]'
ccp use 1 >/dev/null; setcred tok-1; cp "$T/cred4b" "$P/acct-4/.credentials.json"
rm -f "$P/asked" "$P/hit"
setcred tok-busy
out="$(ccp watch --once --at 99)"
ok "watch: an account that cannot be asked is not taken for full while nothing is known" '[ ! -e "$P/slot" ] && ! has "$out" "Claude Code now uses" 2>/dev/null'
out="$(CCP_LIMIT_HIT=1 ccp watch --once --at 99)"
ok "watch: a session that hit a limit makes the account in use full when it cannot be asked" 'has "$out" "#1 me@x.com is at 100% of its 5-hour limit" && [ "$(cat "$P/slot")" = acct-4 ]'
ccp use 1 >/dev/null; setcred tok-low   # a login of its own: one that shares a token with another account reads as a swap by hand
out="$(CCP_LIMIT_HIT=1 ccp watch --once --at 99)"
ok "watch: a limit error while the numbers are low was a burst, nothing moves" '[ ! -e "$P/slot" ] && ! has "$out" "Claude Code now uses" 2>/dev/null'
setcred tok-busy
out="$(CCP_LIMIT_HIT=1 ccp watch --once --at 99)"
ok "watch: a limit error while it cannot be asked and its last numbers were low (a session still on the token ccp just left) moves nothing" '[ ! -e "$P/slot" ] && ! has "$out" "Claude Code now uses" 2>/dev/null'
setcred tok-full; rm -f "$P/asked"
: > "$P/full"; rm -f "$P/hit" "$P/slot"
CCP_ACTIVE=acct-4 ccp limit-hit
ok "limit-hit: a session on a folder rule's account is left alone" '[ ! -e "$P/hit" ] && [ ! -e "$P/slot" ]'
CLAUDE_CONFIG_DIR="$P/acct-4" ccp limit-hit
ok "limit-hit: a session started without ccp on another config folder is left alone" '[ ! -e "$P/hit" ] && [ ! -e "$P/slot" ]'
rm -f "$P/full"
CCP_ACTIVE=default ccp limit-hit
ok "limit-hit: without ccp watch running nothing starts" '[ ! -e "$P/hit" ]'
: > "$P/full"; : > "$P/watch.log"
CCP_ACTIVE=default ccp limit-hit
i=0; while ! grep -q "every session stays where it is" "$P/watch.log" 2>/dev/null && [ "$i" -lt 100 ]; do sleep 0.1; i=$((i + 1)); done; sleep 0.5   # until the check is done
ok "limit-hit: starts a check in the background, and the full account hands over at once" '[ -e "$P/hit" ] && [ "$(cat "$P/slot")" = acct-4 ]'
ccp use 1 >/dev/null; setcred tok-full
CCP_ACTIVE=default ccp limit-hit; sleep 1
ok "limit-hit: the other sessions that hit it in the same minute wait for that check" '[ ! -e "$P/slot" ]'
rm -f "$P/hit" "$P/full" "$P/seen" "$P/asked"; setcred tok-1

# a session's limit error while the account in use can be read: the numbers win (the session may hold an older token,
# from the account ccp left or from when Claude Code's daemon started)
rm -f "$P/benched"
out="$(CCP_LIMIT_HIT=1 ccp watch --once --at 99)"
ok "watch: a limit error while the numbers say there is room (91% of 99) moves nothing" '[ ! -e "$P/slot" ] && ! has "$out" "Claude Code now uses" 2>/dev/null'
setcred tok-full
out="$(ccp watch --once --at 99)"
ok "watch: the full account it moves off is benched until that limit resets" 'has "$out" "Claude Code now uses #3 four@x.com" && grep -q "^default	[0-9]*$" "$P/benched"'
ccp use 1 >/dev/null; setcred tok-1; rm -f "$P/benched" "$P/asked"
ccp watch --once --at 99 >/dev/null   # a good round: the last numbers of every account
cp "$P/acct-4/.credentials.json" "$T/cred4c"; cp "$P/acct-5/.credentials.json" "$T/cred5"
echo "{\"claudeAiOauth\":{\"accessToken\":\"tok-busy\",\"refreshToken\":\"rt-3b\",\"expiresAt\":$future}}" > "$P/acct-4/.credentials.json"
printf 'acct-4\t%s\n' "$(( $(date +%s) + 3600 ))" > "$P/benched"
setcred tok-full
out="$(ccp watch --once --at 99)"
ok "watch: an account it moved off because it was full is not lent again while it cannot be asked (no flip-flop)" '! has "$out" "now uses #3" 2>/dev/null && has "$out" "Claude Code now uses #4"'
ccp use 1 >/dev/null; rm -f "$P/benched" "$P/asked" "$P/stuck"; cp "$T/cred4c" "$P/acct-4/.credentials.json"
echo "{\"claudeAiOauth\":{\"accessToken\":\"tok-full2\",\"refreshToken\":\"rt-5\",\"expiresAt\":$future}}" > "$P/acct-5/.credentials.json"
setcred tok-1; ccp watch --once --at 99 >/dev/null   # #4 read full
echo '{"claudeAiOauth":{"accessToken":"tok-old","refreshToken":"rt-5","expiresAt":1000}}' > "$P/acct-5/.credentials.json"   # then its token runs out
echo "{\"claudeAiOauth\":{\"accessToken\":\"tok-busy\",\"refreshToken\":\"rt-3b\",\"expiresAt\":$future}}" > "$P/acct-4/.credentials.json"
printf 'acct-4\t%s\n' "$(( $(date +%s) + 3600 ))" > "$P/benched"
setcred tok-full
out="$(ccp watch --once --at 99)"
ok "watch: an expired sign-in whose last numbers were full is not lent (Claude Code would renew it into the same limit)" '! has "$out" "now uses #4" 2>/dev/null && has "$out" "Every account is full"'
ccp use 1 >/dev/null; cp "$T/cred4c" "$P/acct-4/.credentials.json"; cp "$T/cred5" "$P/acct-5/.credentials.json"
rm -f "$P/benched" "$P/asked" "$P/stuck" "$P/slot" "$P/moved"; setcred tok-1

# the login in use is gone (signed out, or it reached its time limit and Claude Code could not renew it): nothing answers
# there, so a signed-in account takes over, and going back by hand to sign in again is left alone for a while
ccp watch --once --at 99 >/dev/null
echo '{"claudeAiOauth":{"refreshToken":"","expiresAt":0}}' > "$HOME/.claude/.credentials.json"
out="$(ccp watch --once --at 99)"
ok "watch: when the login in use is gone, a signed-in account takes over and it says how to sign in again" 'has "$out" "#1 me@x.com'"'"'s login is gone (sign in again: ccp use 1, then claude auth login)" && has "$out" "Claude Code now uses #" && grep -q "^acct-" "$P/slot"'
ccp use 1 >/dev/null
out="$(ccp watch --once --at 99)"
ok "watch: going back by hand to the account whose login is gone is left alone (time to sign in again)" '! grep -q "^acct-" "$P/slot" 2>/dev/null && ! has "$out" "now uses" 2>/dev/null'
out="$(CCP_GONE_WAIT=-1 ccp watch --once --at 99)"
ok "watch: left on the account whose login is gone for too long, a signed-in account takes over again" 'has "$out" "login is gone" && grep -q "^acct-" "$P/slot"'
ccp use 1 >/dev/null; setcred tok-1
ccp watch --once --at 99 >/dev/null
ok "watch: once it is signed in again the note that its login was gone is dropped" '[ ! -e "$P/gone" ] && ! grep -q "^acct-" "$P/slot" 2>/dev/null'
for a in 2 3 4 5; do [ ! -d "$P/acct-$a" ] || cp "$P/acct-$a/.credentials.json" "$T/keep-$a" 2>/dev/null || :; done
for a in 2 3 4; do [ ! -e "$T/keep-$a" ] || echo "{\"claudeAiOauth\":{\"accessToken\":\"tok-full2\",\"refreshToken\":\"rt-$a\",\"expiresAt\":$future}}" > "$P/acct-$a/.credentials.json"; done
printf 'acct-5\t5-hour 2%%, week 40%%\t5h:2:4070908800 wk:40:4070908800\t%s\texpired\n' "$(date +%s)" > "$P/seen"   # its token ran out, its last numbers had room
rm -f "$P/asked" "$P/gone" "$P/benched"; echo '{"claudeAiOauth":{"refreshToken":"","expiresAt":0}}' > "$HOME/.claude/.credentials.json"
out="$(ccp watch --once --at 99)"
ok "watch: when the login in use is gone, an account with room comes before a full one that is higher in the list" 'has "$out" "login is gone" && has "$out" "Claude Code now uses #4" && grep -q "^acct-5" "$P/slot"'
ccp use 1 >/dev/null
for a in 2 3 4 5; do [ ! -e "$T/keep-$a" ] || cp "$T/keep-$a" "$P/acct-$a/.credentials.json"; done
rm -f "$P/benched" "$P/asked" "$P/stuck" "$P/slot" "$P/moved" "$P/gone"; setcred tok-1

# #1's own address while its login is kept aside: Claude Code soon names the lent account in ~/.claude.json
rm -f "$P/stash-email"; cp "$HOME/.claude.json.usage" "$HOME/.claude.json"
ccp use 3 >/dev/null
ok "use: #1's address is written down while its login is kept aside" '[ "$(cat "$P/stash-email")" = me@x.com ]'
echo '{"oauthAccount":{"emailAddress":"four@x.com"}}' > "$HOME/.claude.json"
ok "ls: the kept-aside row shows #1's own address, not the lent account's" 'ccp ls | grep -q "^  1 *me@x.com *kept aside"'
rm -f "$P/stash-email"
ok "usage: kept aside by an older ccp without its address: asked once, then written down" 'has "$(ccp usage)" "me@x.com" && [ "$(cat "$P/stash-email")" = me@x.com ]'
ccp use 1 >/dev/null
ok "use 1: the kept-aside address goes with the login it named" '[ ! -e "$P/stash-email" ]'
ok "use 1: #1's address stays written down while ~/.claude.json still names the lent account" '[ "$(sed -n 1p "$P/back-email")" = me@x.com ] && [ "$(sed -n 2p "$P/back-email")" = four@x.com ]'
had_login=0; [ -f "$HOME/.claude/.stub-login" ] && had_login=1; touch "$HOME/.claude/.stub-login"
ok "ls after use 1: #1's row shows its own address, not the lent one ~/.claude.json still names" 'STUB_EMAIL=four@x.com ccp ls | grep -q "^. 1 *me@x.com "'
ok "usage after use 1: #1's row shows its own address too" 'out="$(ccp usage)"; has "$out" "me@x.com" && [ -e "$P/back-email" ]'
rm -f "$HOME/.claude/.stub-login"; ccp ls >/dev/null; touch "$HOME/.claude/.stub-login"
ok "ls: a sign-in it cannot read does not drop what it wrote down" '[ -e "$P/back-email" ]'
ok "ls: once Claude Code names #1 itself, the note is dropped" 'STUB_EMAIL=me@x.com ccp ls | grep -q "^. 1 *me@x.com " && [ ! -e "$P/back-email" ]'
cp "$HOME/.claude.json.usage" "$HOME/.claude.json"; ccp use 3 >/dev/null
echo '{"oauthAccount":{"emailAddress":"four@x.com"}}' > "$HOME/.claude.json"; ccp use 1 >/dev/null
ok "use 1: the note is written again after the next lending" '[ -e "$P/back-email" ]'
cp "$HOME/.claude.json.usage" "$HOME/.claude.json"
ok "usage: once ~/.claude.json names #1 again, the note is dropped" 'has "$(ccp usage)" "me@x.com" && [ ! -e "$P/back-email" ]'
[ "$had_login" = 1 ] || rm -f "$HOME/.claude/.stub-login"

# the account Claude Code shows is a day-long cache in ~/.claude.json: a swap drops its date, nothing else
echo '{"keep":1,"oauthAccount":{"emailAddress":"me@x.com","profileFetchedAt":123}}' > "$HOME/.claude.json"
ccp use 3 >/dev/null
ok "use: Claude Code reads its account again at its next start" '! grep -q profileFetchedAt "$HOME/.claude.json" && grep -q "\"keep\": 1" "$HOME/.claude.json" && grep -q me@x.com "$HOME/.claude.json" && [ ! -e "$HOME/.claude.json.lock" ]'
ccp use 1 >/dev/null; cp "$HOME/.claude.json.usage" "$HOME/.claude.json"

# a session still on #3 renewed its login into ~/.claude while that is #1's again: #3's numbers never show as #1's
rm -f "$P/seen" "$P/asked" "$P/full" "$P/who" "$PORT_FILE.phits"
setcred tok-1; ccp watch --once --at 99 >/dev/null
ok "watch: #1's own login gives #1's numbers" 'grep -q "^default	.*wk:48:" "$P/seen"'
setcred tok-four; out="$(ccp watch --once --at 99)"; out="$out$(ccp usage)"
ok "watch: another account's login in #1's place: its numbers are not #1's, and it says so" 'grep -q "^default	holds #3.s login (four@x.com)" "$P/seen" && ! grep -q "^default.*wk:" "$P/seen" && has "$out" "holds #3"'
ok "status line: it says another account's login" 'has "$(NO_COLOR=1 LC_ALL=en_US.UTF-8 LANG=en_US.UTF-8 CCP_ACTIVE=default ccp prompt --usage)" "another account"'
ccp watch --once --at 99 >/dev/null
ok "watch: whose a login is, is asked once per token" '[ "$(wc -l < "$PORT_FILE.phits" | tr -d " ")" = 2 ]'
setcred tok-1
rm -f "$P/full" "$P/seen" "$P/asked"
unset CCP_RETRY_WAIT

# an account not in use is asked every 5 minutes, not every minute; 'asked too often' puts only that account on a pause
export CCP_IDLE_EVERY=300
setcred tok-1; rm -f "$P/seen" "$P/asked" "$P/hit" "$P/full"
hits() { wc -l < "$PORT_FILE.hits" | tr -d " "; }
h0="$(hits)"; ccp watch --once --at 99 >/dev/null; h1="$(hits)"
ccp watch --once --at 99 >/dev/null; h2="$(hits)"
ok "watch: a round asks every account that can be asked, the next one only the account in use" '[ $((h1 - h0)) = 3 ] && [ $((h2 - h1)) = 1 ]'
cp "$P/acct-4/.credentials.json" "$T/cred4c"
echo "{\"claudeAiOauth\":{\"accessToken\":\"tok-busy\",\"refreshToken\":\"rt-3b\",\"expiresAt\":$future}}" > "$P/acct-4/.credentials.json"
printf 'acct-4\t0\t0\n' > "$P/asked"   # due
out="$(ccp watch --once --at 99)"
ok "watch: 'asked too often' puts that account on a pause of its own, its last numbers stay" 'has "$out" "asking about it again in 120s" && grep -q "^acct-4	[0-9]*	120$" "$P/asked" && grep -q "^acct-4	week 12%	wk:12:" "$P/seen"'
h3="$(hits)"; ccp watch --once --at 99 >/dev/null; h4="$(hits)"
ok "watch: while it waits only the account in use is asked, so a pause elsewhere never slows the switching" '[ $((h4 - h3)) = 1 ]'
printf 'acct-4\t0\t120\n' > "$P/asked"
out="$(ccp watch --once --at 99)"
ok "watch: each 'asked too often' doubles that account's pause" 'has "$out" "again in 240s" && grep -q "^acct-4	[0-9]*	240$" "$P/asked"'
cp "$T/cred4c" "$P/acct-4/.credentials.json"; printf 'acct-4\t0\t240\n' > "$P/asked"
ccp watch --once --at 99 >/dev/null
ok "watch: an answer ends the pause" 'grep -q "^acct-4	[0-9]*	0$" "$P/asked"'
printf 'acct-4\t%s\t0\n' "$(( $(date +%s) + 3000 ))" > "$P/asked"   # not due for 50 minutes
setcred tok-full
h5="$(hits)"; out="$(ccp watch --once --at 99)"; h6="$(hits)"
ok "watch: about to hand over, the next account is asked ahead of its schedule" 'has "$out" "Claude Code now uses #3 four@x.com" && [ $((h6 - h5)) -ge 2 ]'
ccp use 1 >/dev/null; setcred tok-1; rm -f "$P/asked" "$P/moved" "$P/stuck"

# the account in use waits after 'asked too often' too (asking every round kept it blocked); a limit a session hit asks at once
ccp watch --once --at 99 >/dev/null; setcred tok-busy
out="$(ccp watch --once --at 99)"; h7="$(hits)"
ok "watch: 'asked too often' puts the account in use on a pause, its numbers stay" 'has "$out" "asking about it again in 120s" && grep -q "^default	[0-9]*	120$" "$P/asked" && grep -q "^default	.*wk:48:" "$P/seen"'
ccp watch --once --at 99 >/dev/null; h8="$(hits)"
ok "watch: while it waits it is not asked" '[ "$h8" = "$h7" ] && grep -q "^default	[0-9]*	120$" "$P/asked"'
CCP_LIMIT_HIT=1 ccp watch --once --at 99 >/dev/null; h9="$(hits)"
ok "watch: a limit a session hit asks at once" '[ "$h9" -gt "$h8" ]'
setcred tok-1; printf 'default\t0\t120\n' > "$P/asked"; ccp watch --once --at 99 >/dev/null
ok "watch: an answer ends that pause too" 'grep -q "^default	[0-9]*	0$" "$P/asked"'
rm -f "$P/asked" "$P/moved" "$P/stuck" "$P/hit" "$P/full"

# the endpoint says how long to wait (Retry-After): it is not asked again before that
rm -f "$P/seen"; setcred tok-wait; h10="$(hits)"
out="$(ccp watch --once --at 99)"
ok "watch: the wait the endpoint asks for is kept" 'has "$out" "asking about it again in 1412s" && grep -q "^default	[0-9]*	1412$" "$P/asked"'
ok "watch: it is not asked a second time at once" '[ "$(grep -c . "$PORT_FILE.hits")" -ge "$h10" ] && grep -q "^default	asked too often; again in 23m	$" "$P/seen"'
h11="$(hits)"; ccp watch --once --at 99 >/dev/null
ok "watch: until then it is not asked" '[ "$(hits)" = "$h11" ]'
ok "status line: asked too often says when it is asked again" 'has "$(NO_COLOR=1 LC_ALL=en_US.UTF-8 LANG=en_US.UTF-8 CCP_ACTIVE=default ccp prompt --usage </dev/null)" "rate limited · 23m"'

# Claude Code gives its status line this session's own limits: shown, and known to ccp watch, while the endpoint does not answer
now="$(date +%s)"; w1=$((now + 500000)); w4=4070908800   # #3's week is the one the server says (2099)
given() { printf '{"session_id":"s","transcript_path":"%s","rate_limits":{"five_hour":{"used_percentage":%s,"resets_at":%s},"seven_day":{"used_percentage":%s,"resets_at":%s}}}' "$T/tr.jsonl" "$1" "$2" "$3" "$4"; }
line() { given "$@" | NO_COLOR=1 LC_ALL=en_US.UTF-8 LANG=en_US.UTF-8 CCP_ACTIVE=default ccp prompt --usage; }
others() {   # every account but #1 and #3: their weeks are known, or not
  local i k=0
  while IFS= read -r i; do
    case "$i" in default|acct-4) continue ;; esac
    k=$((k + 1))
    if [ "$1" = known ]; then printf '%s\tweek 1%%\twk:1:%s\t%s\n' "$i" "$((now + 100000 + k * 10000))" "$((now - 300))"; else printf '%s\tasked too often; next refresh\t\n' "$i"; fi
  done < "$P/order"
}
keepseen() { { printf 'default\tasked too often; again in 23m\t\nacct-4\tweek 12%%\twk:12:%s\t%s\n' "$w4" "$((now - 300))"; others "$1"; } > "$P/seen"; }
rm -f "$P/live"; : > "$T/tr.jsonl"
keepseen unknown; out="$(line 34 $((now + 9000)) 41 "$w1")"
ok "status line: with an account whose week is not known, numbers of an unknown week are nobody's" '! grep -q "^default	" "$P/live" 2>/dev/null'
keepseen known; out="$(line 34 $((now + 9000)) 41 "$w1")"
ok "status line: Claude Code's own numbers show while the endpoint does not answer" 'has "$out" " 41%" && has "$out" " 34%" && grep -q "^default	5h:34:[0-9]* wk:41:$w1	[0-9]*$" "$P/live" && ! has "$out" "rate limited" 2>/dev/null'
out="$(line 90 $((now + 9000)) 88 "$w4")"
ok "status line: a session still on another account's login: its numbers go to that account, never to this one" 'grep -q "^acct-4	.*wk:88:$w4" "$P/live" && grep -q "^default	5h:34:[0-9]* wk:41:$w1" "$P/live"'
python3 -c 'import os,sys; os.utime(sys.argv[1], (int(sys.argv[2]),) * 2)' "$T/tr.jsonl" "$((now - 4000))"
out="$(line 50 $((now + 9000)) 60 "$w1")"
ok "status line: a session idle since before the last numbers says nothing new" 'grep -q "^default	5h:34:[0-9]* wk:41:$w1" "$P/live"'
python3 -c 'import os,sys; os.utime(sys.argv[1], (int(sys.argv[2]),) * 2)' "$T/tr.jsonl" "$((now + 20))"
out="$(line 35 $((now + 9000)) 40 "$w1")"
ok "status line: in one window the numbers only grow" 'grep -q "^default	5h:35:[0-9]* wk:41:$w1" "$P/live"'
ok "status line: input that is not Claude Code's changes nothing" '[ -n "$(echo hello | NO_COLOR=1 CCP_ACTIVE=default ccp prompt --usage)" ] && grep -q "^default	5h:35:" "$P/live"'
ccp watch --once --at 99 >/dev/null
ok "watch: it keeps them as the last numbers of an account it cannot ask" 'grep -q "^default	5-hour 35%, week 41%	5h:35:[0-9]* wk:41:$w1	[0-9]*$" "$P/seen" && [ ! -e "$P/slot" ]'
python3 -c 'import os,sys; os.utime(sys.argv[1], (int(sys.argv[2]),) * 2)' "$T/tr.jsonl" "$((now + 40))"
line 100 $((now + 9000)) 41 "$w1" >/dev/null
out="$(ccp watch --once --at 99)"
ok "watch: full by Claude Code's own numbers is full, though the endpoint does not answer" 'has "$out" "#1 me@x.com is at 100% of its 5-hour limit"'
ccp use 1 >/dev/null; setcred tok-1
printf 'default\t0\t0\n' > "$P/asked"; sed -i.bak 's/	[0-9]*$/	1000/' "$P/live"; rm -f "$P/live.bak" "$P/benched"
ccp watch --once --at 99 >/dev/null
ok "watch: numbers it reads later win over older ones of the status line" 'grep -q "^default	.*wk:48:" "$P/seen"'
rm -f "$P/asked" "$P/moved" "$P/stuck" "$P/hit" "$P/full" "$P/live" "$P/seen" "$P/benched" "$P/slot"

# a sign-in that expired keeps its last numbers, with the reason; the status line says how old they are and how to renew
ccp watch --once --at 99 >/dev/null
echo "{\"claudeAiOauth\":{\"accessToken\":\"tok-3\",\"refreshToken\":\"rt-3b\",\"expiresAt\":1000}}" > "$P/acct-4/.credentials.json"
ccp watch --once --at 99 >/dev/null
ok "watch: an expired sign-in keeps its last numbers and says it expired" 'grep -q "^acct-4	week 12%	wk:12:[0-9]*	[0-9]*	expired$" "$P/seen"'
out="$(NO_COLOR=1 CCP_ACTIVE=default ccp prompt --usage)"
ok "status line: an expired sign-in shows its last numbers, says it expired and how to renew" 'has "$out" "#3 · needs renewal" && has "$out" " 12%" && has "$out" "ccp run -p 3"'
ok "service status: the last numbers of an expired sign-in say so" 'has "$(ccp service status)" "week 12% (needs renewal)"'
cp "$T/cred4c" "$P/acct-4/.credentials.json"
now=$(date +%s)
printf 'default\t5-hour 40%%\t5h:40:%s\t%s\nacct-4\t5-hour 3%%\t5h:3:%s\t%s\n' $((now + 3600)) $((now - 30)) $((now + 3600)) $((now - 600)) > "$P/seen"; : > "$P/full"
out="$(NO_COLOR=1 CCP_ACTIVE=default ccp prompt --usage)"
ok "status line: numbers older than two minutes say how old, fresh ones say nothing" 'has "$(printf "%s\n" "$out" | sed -n 1p)" "#3 · 10m ago" && ! has "$(printf "%s\n" "$out" | sed -n 1p)" "#1 · " 2>/dev/null'
printf 'default\t5-hour 40%%\t5h:40:%s\t%s\nacct-4\tasked too often; next refresh\t\n' $((now + 3600)) $((now - 30)) > "$P/seen"
ok "status line: asked too often with nothing read yet says rate limited" 'has "$(NO_COLOR=1 CCP_ACTIVE=default ccp prompt --usage)" "rate limited"'
rm -f "$P/seen" "$P/full" "$P/asked"; unset CCP_IDLE_EVERY
{ kill "$SRV"; wait "$SRV"; } 2>/dev/null

# a terminal session that ccp run started reopens in place when another account's login is put in ~/.claude
: > "$P/full"   # a watcher is running, nothing is full yet
started() { i=0; while ! ls "$1"/*.json >/dev/null 2>&1 && [ "$i" -lt 50 ]; do sleep 0.1; i=$((i + 1)); done; }
CCP_TEST_TTY=1 CCP_POLL=0.2 ccp run -- --stay --model m "first prompt" > "$T/sup.out" 2>&1 &
SUP=$!; started "$HOME/.claude/sessions"
ccp use 3 >/dev/null
wait "$SUP"; out="$(cat "$T/sup.out")"
ok "login change: ends the idle terminal session" 'has "$out" "TERM CONFIG=unset"'
ok "login change: reopens the same conversation in place, keeps options, not the prompt" 'has "$out" "ccp: now on #3" && has "$out" "CONFIG=unset ARGS=--model m --resume sid-1"'
mkdir -p "$HOME/.claude/projects/-home"
{ echo '{"type":"user","permissionMode":"default","message":{"role":"user","content":"hi"}}'
  echo '{"type":"assistant","message":{"role":"assistant","model":"claude-a","content":[]}}'
  echo '{"type":"user","permissionMode":"bypassPermissions","message":{"role":"user","content":"go"}}'
  echo '{"type":"assistant","message":{"role":"assistant","model":"claude-b","content":[]}}'; } > "$HOME/.claude/projects/-home/sid-7.jsonl"
STUB_SID=sid-7 CCP_TEST_TTY=1 CCP_POLL=0.2 ccp run -- --stay --model m --permission-mode default --verbose > "$T/sup.out" 2>&1 &
SUP=$!; started "$HOME/.claude/sessions"
ccp use 1 >/dev/null; wait "$SUP"; out="$(cat "$T/sup.out")"
ok "login change: reopens with the mode and model it was last in (Shift+Tab, /model), not the ones it started with" 'has "$out" "CONFIG=unset ARGS=--verbose --permission-mode bypassPermissions --model claude-b --resume sid-7"'
ccp use 3 >/dev/null
STUB_STATUS=busy STUB_TICKS=20 CCP_TEST_TTY=1 CCP_POLL=0.2 ccp run -- --stay > "$T/sup.out" 2>&1 &
SUP=$!; started "$HOME/.claude/sessions"
ccp use 1 >/dev/null
wait "$SUP"; out="$(cat "$T/sup.out")"
ok "login change: never cuts a busy session short" 'has "$out" "ENDED CONFIG=unset" && ! has "$out" "goes on" 2>/dev/null'
ok "login change: -p and print mode are left alone" '[ "$(CCP_TEST_TTY=1 ccp run -p 1 -- x)" = "CONFIG=unset ARGS=x" ] && [ "$(CCP_TEST_TTY=1 ccp run -- -p hi)" = "CONFIG=unset ARGS=-p hi" ]'
ok "login change: off without a terminal" '[ "$(ccp run -- x)" = "CONFIG=unset ARGS=x" ]'

# switching from inside a session (a skill or /ccp:switch runs ccp sw there): the login changes, no session moves
: > "$P/full"
STUB_RUN='/bin/bash "$CCP_SRC" sw 3' CCP_SRC="$ROOT/ccp" CCP_TEST_TTY=1 CCP_POLL=0.2 ccp run -- --stay --model m > "$T/sup.out" 2>&1
out="$(cat "$T/sup.out")"
ok "sw inside: puts #3's login in ~/.claude and says the conversation goes on here" 'has "$(cat "$HOME/stub-run.out")" "Claude Code uses #3" && has "$(cat "$HOME/stub-run.out")" "goes on in this terminal" && [ "$(cat "$P/slot")" = acct-4 ]'
ok "sw inside: the same terminal reopens the conversation in place" 'has "$out" "TERM CONFIG=unset" && has "$out" "CONFIG=unset ARGS=--model m --resume sid-1"'
ok "sw inside: a session started without ccp is told when it takes the login" 'CLAUDECODE=1 ccp sw 1 > "$T/o" && has "$(cat "$T/o")" "keeps the token it holds until it runs out" && [ ! -e "$P/slot" ]'
ok "sw inside: a session on a profile folder of its own keeps that account" 'has "$(CLAUDECODE=1 CLAUDE_CONFIG_DIR="$P/acct-5" ccp sw 3)" "keeps that account" && ccp use 1 >/dev/null'

# background sessions are never stopped or moved: the daemon restarts, leaves them running and hands them the new login
rm -f "$HOME/stub.log" "$HOME/stub-run.out"; touch "$HOME/daemon-up"
STUB_KIND=bg STUB_SID=abcd1234-0000 STUB_TICKS=20 STUB_RUN='export CLAUDE_JOB_DIR=/x/jobs/abcd1234; /bin/bash "$CCP_SRC" sw 3' CCP_SRC="$ROOT/ccp" \
  "$CCP_CLAUDE" --stay > "$T/bg.out" 2>&1
ok "sw inside a background session: the login changes, the session runs on where it is" 'has "$(cat "$HOME/stub-run.out")" "Claude Code uses #3" && has "$(cat "$T/bg.out")" "ENDED" && ! grep -q "^stop \|^bg-resume\|^rm " "$HOME/stub.log"'
ok "readopt: the daemon restarts with its sessions left running, and adopts them again" 'grep -q "^daemon stop --any --keep-workers CONFIG=unset$" "$HOME/stub.log" && grep -q "^agents CONFIG=unset$" "$HOME/stub.log" && has "$(cat "$HOME/stub-run.out")" "new background sessions start with it" && has "$(cat "$HOME/stub-run.out")" "restarts in place once this turn ends"'
rm -f "$HOME/daemon-up" "$HOME/stub.log"; ccp use 1 >/dev/null
ok "readopt: no daemon running, nothing to restart" '! grep -q "daemon stop" "$HOME/stub.log" 2>/dev/null'
touch "$HOME/daemon-up" "$HOME/daemon-stuck"; rm -f "$HOME/stub.log"
out="$(CCP_DAEMON_WAIT=1 CCP_NO_RESPAWN=1 ccp use 3 2>&1)"
ok "readopt: a daemon that does not restart is named, with what to run" 'has "$out" "did not restart" && has "$out" "claude daemon stop --any --keep-workers" && [ "$(grep -c "^daemon stop" "$HOME/stub.log")" = 2 ]'
rm -f "$HOME/daemon-up" "$HOME/daemon-stuck" "$HOME/stub.log"; ccp use 1 >/dev/null
# running background sessions restart in place once idle, so they take the new login now
rm -f "$HOME/stub.log"; rm -rf "$P/respawning"
STUB_KIND=bg STUB_SID=cccc0000-4444 STUB_TICKS=60 "$CCP_CLAUDE" --stay > "$T/bg.out" 2>&1 &
IDLE=$!
STUB_KIND=bg STUB_SID=dddd0000-5555 STUB_STATUS=busy STUB_TICKS=25 "$CCP_CLAUDE" --stay > "$T/bg2.out" 2>&1 &
BUSY=$!; sleep 0.3
mkdir -p "$HOME/.claude/jobs/cccc0000"; echo '{"name": "my job", "nameSource": "user", "respawnFlags": ["--model", "m"]}' > "$HOME/.claude/jobs/cccc0000/state.json"
printf '[{"pid": %s, "id": "cccc0000", "kind": "background", "status": "idle"}, {"pid": %s, "id": "dddd0000", "kind": "background", "status": "busy"}, {"pid": 999999, "id": "eeee0000", "kind": "background"}]\n' "$IDLE" "$BUSY" > "$HOME/.claude/stub-agents.json"
out="$(ccp use 3)"
i=0; while ! grep -q "^respawn cccc0000" "$HOME/stub.log" 2>/dev/null && [ "$i" -lt 50 ]; do sleep 0.1; i=$((i + 1)); done
ok "use: running background sessions restart in place once idle (claude respawn keeps id and conversation)" 'has "$out" "2 running background session(s) restart in place once idle" && grep -q "^respawn cccc0000 CONFIG=unset$" "$HOME/stub.log"'
ok "use: its name goes in its launch options first, so the restart keeps it" 'grep -q "\"--name\"" "$HOME/.claude/jobs/cccc0000/state.json" && grep -q "my job" "$HOME/.claude/jobs/cccc0000/state.json" && grep -q "\"--model\"" "$HOME/.claude/jobs/cccc0000/state.json"'
ok "use: a busy one is never cut short, a closed one is left alone" '! grep -q "dddd0000\|eeee0000" "$HOME/stub.log"'
ok "use: asked again, a session still waiting gets no second waiter" 'has "$(ccp use 3)" "1 running background session(s)"'
wait "$BUSY" 2>/dev/null; i=0; while [ -d "$P/respawning/dddd0000" ] && [ "$i" -lt 50 ]; do sleep 0.1; i=$((i + 1)); done
ok "use: a session that ends while it waits is not started again, and its waiter lets go" '! grep -q "dddd0000" "$HOME/stub.log" && [ ! -d "$P/respawning/dddd0000" ]'
kill "$IDLE" 2>/dev/null; wait "$IDLE" 2>/dev/null; rm -f "$HOME/.claude/stub-agents.json"; ccp use 1 >/dev/null
ok "use: a restart that the limit did not cut off sends nothing" '! grep -q "asked it to go on" "$P/respawn.log" 2>/dev/null'

# continue: a session the usage limit cut off goes on by itself after its restart, through its inbox socket
cat > "$T/uds.py" <<'EOF'
import os, socket, sys
path, out = sys.argv[1:]
s = socket.socket(socket.AF_UNIX); s.bind(path); s.listen(1); s.settimeout(40)
c, _ = s.accept(); c.settimeout(5); data = b""
while True:
    b = c.recv(4096)
    if not b:
        break
    data += b
open(out, "wb").write(data)
EOF
rm -rf "$P/respawning"; rm -f "$HOME/stub.log" "$T/peer.out"; SOCK="$T/p.sock"
python3 "$T/uds.py" "$SOCK" "$T/peer.out" & UDS=$!
mkdir -p "$HOME/.claude/projects/-home"
{ echo '{"type":"user","message":{"role":"user","content":"build it"}}'
  echo '{"type":"assistant","isApiErrorMessage":true,"error":"rate_limit","message":{"role":"assistant","content":[{"type":"text","text":"You have hit your limit"}]}}'; } > "$HOME/.claude/projects/-home/ffff1111-0000.jsonl"
STUB_KIND=bg STUB_SID=ffff1111-0000 STUB_TICKS=150 "$CCP_CLAUDE" --stay > "$T/c1.out" 2>&1 &
OLD=$!; sleep 0.3
printf '[{"pid": %s, "id": "ffff1111", "kind": "background", "status": "idle"}]\n' "$OLD" > "$HOME/.claude/stub-agents.json"
cat > "$HOME/.claude/respawn-ffff1111.sh" <<EOF
kill $OLD
STUB_KIND=bg STUB_SID=ffff1111-0000 STUB_SOCK="$SOCK" STUB_TICKS=150 "$CCP_CLAUDE" --stay > "$T/c2.out" 2>&1 &
sleep 0.3; printf '[{"pid": %s, "id": "ffff1111", "kind": "background", "status": "idle"}]\n' \$! > "$HOME/.claude/stub-agents.json"
EOF
ccp use 3 >/dev/null
i=0; while [ ! -s "$T/peer.out" ] && [ "$i" -lt 300 ]; do sleep 0.1; i=$((i + 1)); done
ok "continue: after the restart it asks the cut-off session to go on, signed in to its inbox" 'grep -q "\"type\": \"auth\", \"token\": \"tok-peer\"" "$T/peer.out" && grep -q "continue where you left off" "$T/peer.out"'
i=0; while ! grep -q "asked it to go on" "$P/respawn.log" 2>/dev/null && [ "$i" -lt 50 ]; do sleep 0.1; i=$((i + 1)); done
ok "continue: and says so in the log" 'grep -q "ffff1111: the limit had cut it off; asked it to go on" "$P/respawn.log"'
pkill -f "STUB_SID=ffff1111" 2>/dev/null; kill "$UDS" 2>/dev/null; wait "$UDS" 2>/dev/null
for p in $(cat "$HOME/.claude/stub-agents.json" | python3 -c 'import json,sys;[print(x["pid"]) for x in json.load(sys.stdin)]'); do kill "$p" 2>/dev/null; done
rm -f "$HOME/.claude/stub-agents.json" "$HOME/.claude/respawn-ffff1111.sh"; ccp use 1 >/dev/null

# a session in the home folder: claude respawn refuses it ("Workspace not trusted"), so ccp says why; one the limit cut off is stopped
echo '{"type":"assistant","message":{"role":"assistant","content":[{"type":"text","text":"done"}]}}' > "$HOME/.claude/projects/-home/ffff2222-0000.jsonl"
cp "$HOME/.claude/projects/-home/ffff1111-0000.jsonl" "$HOME/.claude/projects/-home/ffff3333-0000.jsonl"
STUB_KIND=bg STUB_SID=ffff2222-0000 STUB_TICKS=150 "$CCP_CLAUDE" --stay > /dev/null 2>&1 & H2=$!
STUB_KIND=bg STUB_SID=ffff3333-0000 STUB_TICKS=150 "$CCP_CLAUDE" --stay > /dev/null 2>&1 & H3=$!
sleep 0.3; touch "$HOME/.claude/respawn-untrusted"; rm -rf "$P/respawning"; rm -f "$HOME/stub.log" "$P/respawn.log"
printf '[{"pid": %s, "id": "ffff2222", "kind": "background", "status": "idle"}, {"pid": %s, "id": "ffff3333", "kind": "background", "status": "idle"}]\n' "$H2" "$H3" > "$HOME/.claude/stub-agents.json"
ccp use 3 >/dev/null
i=0; while [ "$(grep -c . "$P/respawn.log" 2>/dev/null || true)" != 2 ] && [ "$i" -lt 100 ]; do sleep 0.1; i=$((i + 1)); done
ok "respawn refused: the log says why, and a session that still works is left alone" 'grep -q "ffff2222: claude respawn failed (Workspace not trusted" "$P/respawn.log" && ! grep -q "^stop ffff2222" "$HOME/stub.log"'
ok "respawn refused: one the limit cut off is stopped, to go on when it is opened" 'grep -q "^stop ffff3333 CONFIG=unset" "$HOME/stub.log" && grep -q "ffff3333: .*open it from the list to go on with #3" "$P/respawn.log"'
kill "$H2" "$H3" 2>/dev/null; rm -f "$HOME/.claude/stub-agents.json" "$HOME/.claude/respawn-untrusted"; ccp use 1 >/dev/null

# commands still running in the background: a session the limit cut off gives them a while, one that still works gives them their time
STUB_KIND=bg STUB_SID=ffff2222-0000 STUB_TICKS=150 "$CCP_CLAUDE" --stay > /dev/null 2>&1 & H2=$!
STUB_KIND=bg STUB_SID=ffff3333-0000 STUB_TICKS=150 "$CCP_CLAUDE" --stay > /dev/null 2>&1 & H3=$!
sleep 0.3; rm -rf "$P/respawning"; rm -f "$HOME/stub.log" "$P/respawn.log"
for j in ffff2222 ffff3333; do mkdir -p "$HOME/.claude/jobs/$j"; echo '{"inFlight": {"tasks": 2, "queued": 0}}' > "$HOME/.claude/jobs/$j/state.json"; done
printf '[{"pid": %s, "id": "ffff2222", "kind": "background", "status": "idle"}, {"pid": %s, "id": "ffff3333", "kind": "background", "status": "idle"}]\n' "$H2" "$H3" > "$HOME/.claude/stub-agents.json"
CCP_BUSY_WAIT=2 ccp use 3 >/dev/null
i=0; while ! grep -q "ffff3333: restarted" "$P/respawn.log" 2>/dev/null && [ "$i" -lt 100 ]; do sleep 0.1; i=$((i + 1)); done
sleep 2
ok "busy: a session the limit cut off restarts after a while, though its background commands still run" 'grep -q "ffff3333: restarted in place on #3.*were stopped" "$P/respawn.log"'
ok "busy: one that still works is left to finish them" '! grep -q "ffff2222" "$P/respawn.log" && ! grep -q "^respawn ffff2222" "$HOME/stub.log"'
kill "$H2" "$H3" 2>/dev/null; rm -rf "$HOME/.claude/stub-agents.json" "$HOME/.claude/jobs/ffff2222" "$HOME/.claude/jobs/ffff3333"; ccp use 1 >/dev/null

# ccp config: when to switch, whether sessions restart, whether a cut-off one goes on, the status line; all on by default
out="$(ccp config)"
ok "config: every setting on by default, switching at 99%" 'has "$out" "at         99%" && has "$out" "respawn    on" && has "$out" "continue   on" && has "$out" "statusline on"'
ccp config at 95 >/dev/null; ccp config continue off >/dev/null
ok "config: set one by one, read back" '[ "$(ccp config at)" = 95 ] && [ "$(ccp config continue)" = off ] && [ "$(ccp config respawn)" = on ]'
ok "config: refuses odd values" '! ccp config at 0 2>/dev/null && ! ccp config at 101 2>/dev/null && ! ccp config respawn maybe 2>/dev/null && ! ccp config nope 1 2>/dev/null'
ccp config respawn off >/dev/null
STUB_KIND=bg STUB_SID=cccc0000-4444 STUB_TICKS=30 "$CCP_CLAUDE" --stay > "$T/bg.out" 2>&1 &
IDLE=$!; sleep 0.3; rm -f "$HOME/stub.log"
printf '[{"pid": %s, "id": "cccc0000", "kind": "background", "status": "idle"}]\n' "$IDLE" > "$HOME/.claude/stub-agents.json"
out="$(ccp use 3)"; sleep 1
ok "config respawn off: running sessions keep their token, none restarts" 'has "$out" "keep the token they hold until it runs out" && ! grep -q "^respawn" "$HOME/stub.log" 2>/dev/null'
kill "$IDLE" 2>/dev/null; wait "$IDLE" 2>/dev/null; rm -f "$HOME/.claude/stub-agents.json"
ccp config respawn on >/dev/null; ccp config continue on >/dev/null; ccp config at 99 >/dev/null; ccp use 1 >/dev/null
rm -f "$P/full"

# the status line: a column per account, a row per limit (a bar in eighths, the percent, time left), as ccp watch saw them
now=$(date +%s)
printf 'default\tweek 98%%\twk:98:%s m.Fable:0:%s\nacct-3\tnot logged in\t\nacct-4\t5-hour 3%%, week 17%%\t5h:3:%s wk:17:%s\nacct-5\tsign-in expired: open #4 once\t\n' \
  $((now + 4 * 86400 + 15 * 3600 + 90)) $((now + 4 * 86400 + 15 * 3600 + 90)) $((now + 4 * 3600 + 49 * 60 + 20)) $((now + 5 * 86400 + 21 * 3600 + 90)) > "$P/seen"
out="$(NO_COLOR=1 CCP_ACTIVE=default ccp prompt --usage)"
row() { printf '%s\n' "$out" | sed -n "$1p"; }
ok "status line: a header row, this session's account stands out" 'has "$(row 1)" "▶ #1 this session " && has "$(row 1)" "#3" && ! has "$out" "▶ #3" 2>/dev/null'
ok "status line: the same limit on the same row in every column, with time left" 'has "$(row 2)" "5h    ··········    -" && has "$(row 2)" "5h    ▎░░░░░░░░░   3%  4h49m" && has "$(row 3)" "week  █████████▊  98%  4d15h" && has "$(row 3)" "week  █▊░░░░░░░░  17%  5d21h" && has "$(row 4)" "Fable ░░░░░░░░░░   0%  4d15h"'
ok "status line: an account without numbers says why, and how to get them (an older ccp wrote sign-in expired: still known)" 'has "$(row 2)" "signed out" && has "$(row 2)" "needs renewal" && has "$(row 3)" "ccp run -p 4"'
ok "status line: in Korean" 'has "$(NO_COLOR=1 CCP_LANG=ko CCP_ACTIVE=acct-4 ccp prompt --usage)" "▶ #3 이 세션" && has "$(NO_COLOR=1 CCP_LANG=ko CCP_ACTIVE=acct-4 ccp prompt --usage)" "로그인 필요"'
cp "$P/seen" "$T/seen.keep"
printf 'default\tkept aside; numbers when it is back in use\t\nacct-4\tweek 46%%\twk:46:%s m.Fable:26:%s\t%s\n' $((now + 6 * 86400)) $((now + 6 * 86400)) "$now" > "$P/seen"
out="$(NO_COLOR=1 CCP_LANG=ko CCP_ACTIVE=acct-4 ccp prompt --usage)"
ok "status line: #1 kept aside with nothing read says so, never a check that does not end" 'has "$(row 2 | sed "s/│.*//")" "보관 중" && ! has "$(row 2 | sed "s/│.*//")" "확인 중" 2>/dev/null'
ok "status line: a row whose first column is empty keeps its columns (Claude Code drops leading spaces)" 'case "$(row 3)" in "⠀ "*"│  Fable"*) true ;; *) false ;; esac && [ "$(printf "%s" "$(row 3)" | sed "s/│.*//" | wc -m)" = "$(printf "%s" "$(row 1)" | sed "s/│.*//" | wc -m)" ]'
cp "$T/seen.keep" "$P/seen"; out="$(NO_COLOR=1 CCP_ACTIVE=default ccp prompt --usage)"
mkdir -p "$T/two/acct-2" && echo isolated=0 > "$T/two/acct-2/.ccp" && printf 'default\nacct-2\n' > "$T/two/order"
sed -n "1p;3p" "$P/seen" | sed "s/^acct-4/acct-2/" > "$T/two/seen"
out="$(NO_COLOR=1 CCP_HOME="$T/two" CCP_ACTIVE=default ccp prompt --usage)"
ok "status line: two accounts, four rows" '[ "$(printf "%s\n" "$out" | wc -l | tr -d " ")" = 4 ] && has "$(row 1)" "│   #2" 2>/dev/null || has "$(row 1)" "#2"'
ok "status line: a Claude Code started without ccp finds its account by its folder" 'has "$(NO_COLOR=1 CLAUDECODE=1 CLAUDE_CONFIG_DIR="$P/acct-4" ccp prompt --usage)" "▶ #3 this session"'
echo acct-4 > "$P/slot"
ok "status line: a session on ~/.claude is on the account whose login ~/.claude holds" 'has "$(NO_COLOR=1 CCP_ACTIVE=default ccp prompt --usage)" "▶ #3 this session" && [ "$(CCP_ACTIVE=default ccp prompt)" = "#3" ]'
rm -f "$P/slot"
out="$(CCP_ACTIVE=default ccp prompt --usage)"
ok "status line: soft colors by how full, on a grey track" 'has "$out" "$(printf "\033[38;5;167m 98%%")" && has "$out" "$(printf "\033[38;5;108m 17%%")" && has "$out" "48;5;237m"'
rm -f "$P/full" "$P/seen"
ok "status line: without ccp service, just the accounts" '[ "$(NO_COLOR=1 CCP_ACTIVE=acct-4 ccp prompt --usage | wc -l | tr -d " ")" = 0 ] && has "$(NO_COLOR=1 CCP_ACTIVE=acct-4 ccp prompt --usage)" "#1" && has "$(NO_COLOR=1 CCP_ACTIVE=acct-4 ccp prompt --usage)" "▶ #3 this session"'

# ccp service: a launchd job (launchctl stubbed)
printf '%s\n' '#!/bin/bash' 'echo "$*" >> "$HOME/launchctl.log"' \
  'if [ "$1" = print ]; then [ -f "$HOME/Library/LaunchAgents/ai.yunastudio.ccp.plist" ] && printf "\tpid = 4242\n"; fi' 'exit 0' > "$T/bin/launchctl"
chmod +x "$T/bin/launchctl"
export CCP_LAUNCHCTL="$T/bin/launchctl"
PL="$HOME/Library/LaunchAgents/ai.yunastudio.ccp.plist"
out="$(ccp service start --at 95 --every 120)"
ok "service start: a launchd job that keeps ccp watch running" 'grep -q "<string>watch</string>" "$PL" && grep -q "<string>$ROOT/ccp</string>" "$PL" && grep -q "bootstrap gui/" "$HOME/launchctl.log" && has "$out" "reaches 95%"'
ok "service start: keeps its settings for ccp watch" '[ "$(tr "\n" " " < "$P/auto")" = "at=95 every=120 " ]'
if command -v plutil >/dev/null 2>&1; then ok "service start: a valid plist" 'plutil -lint "$PL" >/dev/null'; fi
ok "service status: running, with its settings" 'has "$(ccp service status)" "running (pid 4242), at 95% · every 120s · respawn on · continue on" && [ "$(ccp config at)" = 95 ]'
ccp service stop >/dev/null
ok "service stop: unloads it and turns the switching off" '[ ! -e "$PL" ] && [ ! -e "$P/auto" ] && grep -q "bootout gui/" "$HOME/launchctl.log" && has "$(ccp service status)" "service: off"'
ok "service: refuses odd numbers" '! ccp service start --at 0 2>/dev/null && ! ccp service start --every 5 2>/dev/null'

# ccp setup: everything once per computer, nothing by hand
out="$(SHELL=/bin/zsh CCP_PLUGIN_SOURCE=/src/claude-profiles ccp setup)"
ok "setup: the shell runs ccp init" 'grep -q "^eval \"\$($ROOT/ccp init zsh)\"$" "$HOME/.zshrc" && has "$out" "✓ shell"'
ok "setup: the status line shows every account, redrawn as often as the service checks, other settings stay" 'grep -q "\"command\": \"$ROOT/ccp prompt --usage\"" "$HOME/.claude/settings.json" && grep -q "\"refreshInterval\": 60" "$HOME/.claude/settings.json" && grep -q "\"model\": \"x\"" "$HOME/.claude/settings.json"'
ok "setup: installs the Claude Code plugin" 'grep -q "^ccp@claude-profiles$" "$HOME/plugins.txt" && grep -q "/src/claude-profiles" "$HOME/markets.txt"'
ok "setup: starts the service" '[ -f "$PL" ] && has "$out" "✓ service"'
out="$(SHELL=/bin/zsh ccp setup)"
ok "setup: twice changes nothing" '[ "$(grep -c "ccp init" "$HOME/.zshrc")" = 1 ] && [ "$(grep -c ccp@claude-profiles "$HOME/plugins.txt")" = 1 ] && has "$out" "already"'
ccp setup --undo >/dev/null
ok "setup --undo: takes out the shell lines, the status line and the service" '! grep -q ccp "$HOME/.zshrc" && ! grep -q statusLine "$HOME/.claude/settings.json" && [ ! -e "$PL" ]'
echo '{"statusLine": {"type": "command", "command": "my-line"}}' > "$HOME/.claude/settings.json"
ok "setup: a status line of yours stays" 'has "$(SHELL=/bin/zsh ccp setup --no-service)" "yours stays" && grep -q my-line "$HOME/.claude/settings.json"'
echo '{"model":"x"}' > "$HOME/.claude/settings.json"; ccp setup --undo >/dev/null

# ccp statusline: the status line on or off by itself; off is remembered, so ccp setup leaves it out
ok "statusline: off when nothing put it in" 'has "$(ccp statusline)" "status line: off"'
out="$(ccp statusline on)"
ok "statusline on: every account's limits under the prompt, other settings stay" 'grep -q "\"command\": \"$ROOT/ccp prompt --usage\"" "$HOME/.claude/settings.json" && grep -q "\"model\": \"x\"" "$HOME/.claude/settings.json" && has "$out" "✓ status line" && has "$out" "reads settings.json again"'
ok "statusline on: redrawn every 60 s without ccp service, so an idle session shows new numbers" 'grep -q "\"refreshInterval\": 60" "$HOME/.claude/settings.json" && has "$out" "redrawn every 60s"'
ok "statusline: says it is on, and how often it is redrawn" 'has "$(ccp statusline status)" "status line: on" && has "$(ccp statusline status)" "redrawn every 60s" && [ "$(ccp config statusline)" = on ]'
cp "$HOME/.claude/settings.json" "$T/settings.before"
out="$(ccp statusline on)"
ok "statusline on: already on, changes nothing" 'has "$out" "already shows" && ! has "$out" "reads settings.json again" 2>/dev/null && cmp -s "$T/settings.before" "$HOME/.claude/settings.json"'
out="$(ccp statusline off)"
ok "statusline off: takes out ccp's, other settings stay, and remembers it" '! grep -q statusLine "$HOME/.claude/settings.json" && grep -q "\"model\": \"x\"" "$HOME/.claude/settings.json" && has "$out" "✓ status line: removed" && has "$out" "reads settings.json again" && [ "$(ccp config statusline)" = off ] && has "$(ccp config)" "statusline off"'
ok "statusline off: already off, says so" 'has "$(ccp statusline off)" "already off" && ! grep -q statusLine "$HOME/.claude/settings.json"'
ok "statusline: says it is off and that setup leaves it out" 'has "$(ccp statusline)" "status line: off" && has "$(ccp statusline)" "setup leaves it out"'
out="$(SHELL=/bin/zsh ccp setup --no-service)"
ok "setup after statusline off: stays off" '! grep -q statusLine "$HOME/.claude/settings.json" && has "$out" "status line: off, as you set it" && [ "$(ccp config statusline)" = off ]'
printf '{"model": "x", "statusLine": {"type": "command", "command": "%s prompt --usage", "padding": 1}}\n' "$ROOT/ccp" > "$HOME/.claude/settings.json"
ok "statusline: an older ccp line without a timer says so" 'has "$(ccp statusline)" "only when the conversation changes"'
out="$(ccp config statusline on)"
ok "statusline on: an older ccp line gets its timer, the rest of it stays" 'grep -q "\"refreshInterval\": 60" "$HOME/.claude/settings.json" && grep -q "\"padding\": 1" "$HOME/.claude/settings.json" && has "$out" "✓ status line"'
printf 'at=99\nevery=120\n' > "$P/auto"
out="$(ccp statusline on)"
ok "statusline on: redrawn as often as ccp service checks (--every)" 'grep -q "\"refreshInterval\": 120" "$HOME/.claude/settings.json" && has "$out" "redrawn every 120s"'
rm -f "$P/auto"; ccp statusline on >/dev/null
ok "config statusline on: remembered" '[ "$(ccp config statusline)" = on ] && grep -q "\"refreshInterval\": 60" "$HOME/.claude/settings.json"'
ok "setup after statusline on: keeps it" 'has "$(SHELL=/bin/zsh ccp setup --no-service)" "already shows every account" && grep -q "ccp prompt --usage" "$HOME/.claude/settings.json"'
ccp service start --every 90 >/dev/null
ok "service start --every: ccp's status line is redrawn as often" 'grep -q "\"refreshInterval\": 90" "$HOME/.claude/settings.json"'
ccp service stop >/dev/null
echo '{"model":"x"}' > "$HOME/.claude/settings.json"; ccp service start --every 90 >/dev/null
ok "service start: puts in no status line of its own accord" '! grep -q statusLine "$HOME/.claude/settings.json"'
ccp service stop >/dev/null
echo '{"statusLine": {"type": "command", "command": "my-line"}}' > "$HOME/.claude/settings.json"; cp "$HOME/.claude/settings.json" "$T/settings.before"
ok "statusline: a status line of yours is never changed, on or off" 'has "$(ccp statusline)" "yours (my-line)" && has "$(ccp statusline off)" "yours stays" && has "$(ccp statusline on)" "yours stays" && cmp -s "$T/settings.before" "$HOME/.claude/settings.json"'
ok "statusline: refuses odd values" '! ccp statusline maybe 2>/dev/null && ! ccp config statusline maybe 2>/dev/null'

# the limit hook: Claude Code's StopFailure (rate_limit) makes ccp check at once; ccp's own entry only, yours stay
S="$HOME/.claude/settings.json"
echo '{"model":"x","hooks":{"StopFailure":[{"matcher":"billing_error","hooks":[{"type":"command","command":"mine.sh"}]}],"Stop":[{"hooks":[{"type":"command","command":"stop.sh"}]}]}}' > "$S"
out="$(ccp config hook on)"
ok "config hook on: a rate_limit StopFailure runs ccp limit-hit; your hooks and settings stay" 'grep -q "\"matcher\": \"rate_limit\"" "$S" && grep -q "$ROOT/ccp limit-hit" "$S" && grep -q mine.sh "$S" && grep -q stop.sh "$S" && grep -q "\"model\": \"x\"" "$S" && has "$out" "✓ limit hook"'
cp "$S" "$T/settings.before"
out="$(ccp config hook on)"
ok "config hook on: already in, changes nothing" 'has "$out" "already in" && cmp -s "$T/settings.before" "$S"'
out="$(ccp config hook off)"
ok "config hook off: takes out ccp's, yours stay, and remembers it" '! grep -q "ccp limit-hit" "$S" && grep -q mine.sh "$S" && grep -q stop.sh "$S" && [ "$(ccp config hook)" = off ] && has "$out" "removed" && has "$(ccp config)" "hook       off"'
ok "config hook off: already off, says so" 'has "$(ccp config hook off)" "already off"'
ccp service start --every 90 >/dev/null
ok "service start: with the hook off by choice, leaves it out" '! grep -q "ccp limit-hit" "$S"'
ccp service stop >/dev/null
ccp config hook on >/dev/null; ccp service stop >/dev/null
ok "service stop: takes ccp's hook out, yours stay" '! grep -q "ccp limit-hit" "$S" && grep -q mine.sh "$S" && [ "$(ccp config hook)" = on ]'
ccp service start --every 90 >/dev/null
ok "service start: puts the hook in, so a limit error starts a check at once" 'grep -q "\"matcher\": \"rate_limit\"" "$S" && grep -q "$ROOT/ccp limit-hit" "$S" && grep -q mine.sh "$S"'
out="$(ccp setup --undo)"
ok "setup --undo: takes the hook out too, yours stay" '! grep -q "ccp limit-hit" "$S" && grep -q mine.sh "$S" && has "$out" "limit hook: removed"'
echo 'not json' > "$S"
ok "config hook on: settings.json that is not JSON is left alone" 'has "$(ccp config hook on)" "not valid JSON" && [ "$(cat "$S")" = "not json" ]'
ok "config hook: refuses odd values" '! ccp config hook maybe 2>/dev/null'
echo '{"model":"x"}' > "$S"; ccp setup --undo >/dev/null

V="$(sed -n 's/^VERSION="\(.*\)"/\1/p' "$ROOT/ccp")"
ok "plugin ships the same ccp, one version everywhere" 'cmp -s "$ROOT/ccp" "$ROOT/plugin/bin/ccp" && grep -q "\"version\": \"$V\"" "$ROOT/plugin/.claude-plugin/plugin.json"'

ok "help and version" 'has "$(ccp help)" "ccp add" && has "$(ccp help)" "ccp statusline" && has "$(ccp --version)" "ccp $V"'

echo "$pass passed, $fail failed"
[ "$fail" = 0 ]
