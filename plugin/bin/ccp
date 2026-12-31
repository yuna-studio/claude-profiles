#!/usr/bin/env bash
# ccp — use several Claude Code accounts on one computer without logging in again.
#
# Each account is a profile: its own Claude Code config folder (CLAUDE_CONFIG_DIR), so its login lives in its own
# keychain item (macOS) or credentials file (Linux). Your settings, CLAUDE.md, agents, commands, skills, plugins and
# project history are shared from ~/.claude unless the profile is --isolated. Profiles are numbered in order (#1 is
# your normal ~/.claude); `ccp add -2` puts a new one at #2 and moves the rest down. Folders keep their first name, since
# Claude Code ties a login to the folder's path; only the numbers move. Which profile a `claude` run uses:
#   CCP_PROFILE  >  the folder rule for the current directory (ccp here)  >  #1 default (~/.claude)
# `ccp use N` does not pick a folder: it puts account N's login in ~/.claude, so every session stays where it is.
#
# Works with bash 3.2 (stock macOS). https://github.com/yuna-studio/claude-profiles  ·  MIT
set -u
VERSION="0.7.6"
CCP_HOME="${CCP_HOME:-$HOME/.claude-profiles}"
BASE="${CCP_BASE:-$HOME/.claude}"   # the default profile's folder: what other profiles share from
TAB="$(printf '\t')"
AGENT="ai.yunastudio.ccp"   # the launchd job `ccp service` runs (macOS)
SHARE="settings.json CLAUDE.md agents commands skills output-styles plugins keybindings.json projects"

say() { printf '%s\n' "$*"; }
die() { printf 'ccp: %s\n' "$*" >&2; exit 1; }

real_claude() {   # the Claude Code binary (never a shell function: functions do not reach this script)
  if [ -n "${CCP_CLAUDE:-}" ]; then echo "$CCP_CLAUDE"; return; fi
  command -v claude 2>/dev/null || die "claude not found in PATH (install Claude Code first, or set CCP_CLAUDE)"
}

valid_name() {   # letters, digits, . _ -; not only digits (numbers are positions)
  case "$1" in ""|.*|*[!A-Za-z0-9._-]*) return 1 ;; *[!0-9]*) ;; *) return 1 ;; esac
  [ "${#1}" -le 40 ]
}

pdir() { echo "$CCP_HOME/$1"; }   # config folder of a profile id

exists() { [ "$1" = default ] || { [ -n "$1" ] && [ -f "$(pdir "$1")/.ccp" ]; }; }

ids() {   # profile ids in order: the order file, then any profile it misses; "default" is always there
  local seen=" " id out="" d
  if [ -f "$CCP_HOME/order" ]; then
    while read -r id; do
      [ -n "$id" ] || continue
      case "$seen" in *" $id "*) continue ;; esac
      exists "$id" || continue
      out="$out$id
"; seen="$seen$id "
    done < "$CCP_HOME/order"
  fi
  case "$seen" in *" default "*) ;; *) out="default
$out"; seen="${seen}default " ;; esac
  if [ -d "$CCP_HOME" ]; then
    for d in "$CCP_HOME"/*/; do
      [ -f "$d.ccp" ] || continue
      id="$(basename "$d")"
      case "$seen" in *" $id "*) continue ;; esac
      out="$out$id
"; seen="$seen$id "
    done
  fi
  printf '%s' "$out"
}

pos_of() { ids | awk -v id="$1" '$0 == id { print NR; exit }'; }   # pos_of <id> -> its number

ref() {   # ref <number|id> -> profile id
  case "$1" in
    "") return 1 ;;
    *[!0-9]*) exists "$1" && echo "$1" ;;
    *) [ "$1" -ge 1 ] 2>/dev/null || return 1
       local id; id="$(ids | sed -n "$1p")"; [ -n "$id" ] && echo "$id" ;;
  esac
}

need() { ref "$1" || die "no profile '$1' (ccp ls lists them; ccp add makes one)"; }   # need <number|id> -> id

label() {   # label <id> -> "#2 work", or "#2" for an unnamed profile
  local n; n="#$(pos_of "$1")"
  case "$1" in acct-[0-9]*) echo "$n" ;; default) echo "$n default" ;; *) echo "$n $1" ;; esac
}

write_order() {   # write_order <id...>
  mkdir -p "$CCP_HOME"
  printf '%s\n' "$@" > "$CCP_HOME/order.$$" && mv "$CCP_HOME/order.$$" "$CCP_HOME/order"
}

place() {   # place <id> <position>: put a profile at that number (past the end: last); the rest move down
  local id="$1" pos="$2" n=0 put=0 x
  set --
  for x in $(ids); do
    [ "$x" = "$id" ] && continue
    if [ "$put" = 0 ] && [ $((n + 1)) -ge "$pos" ]; then set -- "$@" "$id"; n=$((n + 1)); put=1; fi
    set -- "$@" "$x"; n=$((n + 1))
  done
  [ "$put" = 1 ] || set -- "$@" "$id"
  write_order "$@"
}

new_id() {   # acct-N, never reused: Claude Code keys a login by the folder's path
  local n; n="$(cat "$CCP_HOME/next" 2>/dev/null || echo 2)"
  case "$n" in ""|*[!0-9]*) n=2 ;; esac
  while [ -e "$(pdir "acct-$n")" ]; do n=$((n + 1)); done
  echo "$((n + 1))" > "$CCP_HOME/next"
  echo "acct-$n"
}

physical() {   # absolute path with symlinks resolved; the directory must exist
  (cd "$1" 2>/dev/null && pwd -P) || die "no such directory: $1"
}

rule_for() {   # rule_for <physical dir> -> "profile<TAB>rule path" of the longest matching folder rule
  local dir="$1" best="" bestp="" p n
  [ -f "$CCP_HOME/rules" ] || return 1
  while IFS="$TAB" read -r p n; do
    [ -n "$p" ] && [ -n "$n" ] || continue
    case "$dir/" in "$p"/*) [ "${#p}" -gt "${#bestp}" ] && { bestp="$p"; best="$n"; } ;; esac
  done < "$CCP_HOME/rules"
  [ -n "$best" ] && printf '%s\t%s\n' "$best" "$bestp"
}

resolve() {   # resolve [dir] -> "profile<TAB>why"
  local dir r id why h
  h="$(holder)"
  if [ -n "${CCP_PROFILE:-}" ]; then id="$(ref "$CCP_PROFILE" || echo "$CCP_PROFILE")"; why=CCP_PROFILE
  else
    dir="$(physical "${1:-.}")"
    if r="$(rule_for "$dir")"; then id="${r%%$TAB*}"; why="folder rule ${r#*$TAB}"
    elif [ -s "$CCP_HOME/default" ]; then id="$(cat "$CCP_HOME/default")"; why="ccp use (an older ccp: that folder for everything)"
    elif [ "$h" != default ]; then id=default; why="ccp use: $(label "$h")'s login in ~/.claude"
    else id=default; why=built-in; fi
  fi
  if [ "$id" = "$h" ] && [ "$h" != default ]; then id=default; why="$why; its login is in ~/.claude now"; fi   # lent: run there
  printf '%s\t%s\n' "$id" "$why"
}

with_profile() {   # with_profile <name> <command...>: run with that profile's config folder
  local name="$1"; shift
  if [ "$name" = default ]; then (unset CLAUDE_CONFIG_DIR; "$@")
  else CLAUDE_CONFIG_DIR="$(pdir "$name")" "$@"; fi
}

json_field() {   # json_field <key> : read one top-level string/bool field from JSON on stdin (python3, jq or plutil)
  if command -v python3 >/dev/null 2>&1; then
    python3 -c 'import json, sys
try: v = json.load(sys.stdin).get(sys.argv[1], "")
except Exception: v = ""
print("true" if v is True else "false" if v is False else "" if v is None else v)' "$1"
  elif command -v jq >/dev/null 2>&1; then jq -r --arg k "$1" '.[$k] // "" | tostring'
  else sed -n "s/.*\"$1\"[[:space:]]*:[[:space:]]*\"\{0,1\}\([^\",}]*\).*/\1/p" | head -1; fi
}

account() {   # account <name> -> "email<TAB>plan" or "-<TAB>not logged in"
  local js email plan
  js="$(with_profile "$1" "$(real_claude)" auth status --json 2>/dev/null)"
  if [ "$(printf '%s' "$js" | json_field loggedIn)" != true ]; then printf -- '-\tnot logged in\n'; return; fi
  email="$(printf '%s' "$js" | json_field email)"
  plan="$(printf '%s' "$js" | json_field subscriptionType)"
  [ -n "$plan" ] || plan="$(printf '%s' "$js" | json_field authMethod)"
  printf '%s\t%s\n' "${email:--}" "${plan:--}"
}

share_into() {   # link the shared parts of ~/.claude into a profile folder
  local d="$1" item
  mkdir -p "$BASE/projects"
  for item in $SHARE; do
    [ -e "$BASE/$item" ] || [ -L "$BASE/$item" ] || continue
    [ -e "$d/$item" ] || [ -L "$d/$item" ] || ln -s "$BASE/$item" "$d/$item"
  done
}

copy_mcp() {   # copy user-level MCP servers from ~/.claude.json into a new profile (before its first run)
  local d="$1" src="$HOME/.claude.json"
  [ -f "$src" ] && [ ! -e "$d/.claude.json" ] && command -v python3 >/dev/null 2>&1 || return 0
  python3 - "$src" "$d/.claude.json" <<'EOF' || true
import json, os, sys
try:
    servers = json.load(open(sys.argv[1])).get("mcpServers") or {}
except Exception:
    servers = {}
if servers:
    fd = os.open(sys.argv[2], os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
    with os.fdopen(fd, "w") as f:
        json.dump({"mcpServers": servers}, f, indent=2)
EOF
}

cmd_add() {   # ccp add [name] [-N | --at N] [--isolated] [--no-login] [--email you@x.com]
  local name="" pos="" isolated=0 login=1 mcp=1 a
  local -a largs=()
  while [ $# -gt 0 ]; do
    case "$1" in
      --isolated) isolated=1 ;;
      --no-login) login=0 ;;
      --no-mcp) mcp=0 ;;
      --at) shift; pos="${1:-}" ;;
      -[0-9]*) pos="${1#-}" ;;
      --email|--sso|--console|--claudeai) largs+=("$1"); [ "$1" = --email ] && { shift; largs+=("${1:-}"); } ;;
      -*) die "add: unknown option $1" ;;
      *) [ -z "$name" ] && name="$1" || die "add: one name only" ;;
    esac
    shift
  done
  case "$pos" in ""|*[!0-9]*|0) [ -z "$pos" ] || die "add: position must be a number from 1 (ccp add -2)" ;; esac
  mkdir -p "$CCP_HOME" && chmod 700 "$CCP_HOME"
  if [ -z "$name" ]; then name="$(new_id)"
  else
    valid_name "$name" || die "add: a name is letters, digits, . _ - and not only digits (numbers are positions)"
    [ "$name" != default ] || die "'default' is your normal ~/.claude; pick another name"
    exists "$name" && die "profile '$name' exists (ccp login $name signs in again)"
  fi
  local d; d="$(pdir "$name")"
  [ -e "$d" ] && die "$d is in the way; move it first"
  mkdir -p "$d" && chmod 700 "$d"
  if [ "$isolated" = 1 ]; then echo "isolated=1" > "$d/.ccp"; else echo "isolated=0" > "$d/.ccp"; share_into "$d"; fi
  [ "$mcp" = 1 ] && [ "$isolated" = 0 ] && copy_mcp "$d"
  place "$name" "${pos:-999999}"
  say "$(label "$name") → $d$( [ "$isolated" = 1 ] && echo ' (isolated)' )"
  if [ "$login" = 1 ]; then
    say "signing in: check the account shown in the browser before you approve"
    a="$(real_claude)" || exit 1
    if [ ${#largs[@]} -gt 0 ]; then with_profile "$name" "$a" auth login "${largs[@]}"; else with_profile "$name" "$a" auth login; fi \
      || die "sign-in did not finish; run: ccp login $(pos_of "$name")"
  fi
}

cmd_mv() {   # ccp mv <number|id> <new number>
  local id; id="$(need "${1:-}")" || exit 1
  case "${2:-}" in ""|*[!0-9]*|0) die "usage: ccp mv <number|name> <new number>" ;; esac
  place "$id" "$2"
  say "$(label "$id")"
}

cmd_login() {
  [ -n "${1:-}" ] || die "usage: ccp login <number|name> [claude auth login options]"
  local id; id="$(need "$1")" || exit 1; shift
  with_profile "$id" "$(real_claude)" auth login "$@"
}

back_email() {   # back_email "email<TAB>plan": #1's own address while ~/.claude.json still names the account it was lent
  local f="$CCP_HOME/back-email" own lent
  [ -s "$f" ] || { printf '%s\n' "$1"; return; }
  own="$(sed -n 1p "$f")"; lent="$(sed -n 2p "$f")"
  if [ -n "$own" ] && [ "${1%%$TAB*}" = "$lent" ]; then printf '%s\t%s\n' "$own" "${1#*$TAB}"; return; fi
  [ "${1%%$TAB*}" = - ] || rm -f "$f"   # Claude Code has caught up (or #1 signed in elsewhere); not when it could not tell
  printf '%s\n' "$1"
}

cmd_ls() {
  local cur id acc mark name i=0 iso p h
  h="$(holder)"; cur="$(resolve . | cut -f1)"; [ "$cur" = default ] && cur="$h"   # ~/.claude runs on the login it holds
  printf '  %-3s %-34s %-14s %s\n' '#' ACCOUNT PLAN NAME
  for id in $(ids); do
    i=$((i + 1))
    if [ "$id" = default ] && [ "$h" != default ]; then   # its login is kept aside: auth status there shows the lent one
      acc="$(head -n 1 "$CCP_HOME/stash-email" 2>/dev/null)"   # ~/.claude.json names the lent account by now
      acc="${acc:--}${TAB}kept aside"
    else
      acc="$(account "$id")"
      [ "$id" = default ] && acc="$(back_email "$acc")"
    fi
    mark=" "; [ "$id" = "$cur" ] && mark="*"
    name="$id"; iso=""
    grep -q '^isolated=1' "$(pdir "$id")/.ccp" 2>/dev/null && iso=" (isolated)"
    [ "$id" = default ] && name="default (~/.claude)"
    printf '%s %-3s %-34s %-14s %s\n' "$mark" "$i" "${acc%%$TAB*}" "${acc#*$TAB}" "$name$iso"
  done
  if [ -s "$CCP_HOME/rules" ]; then
    say ""; say "folder rules:"
    while IFS="$TAB" read -r p id; do [ -n "$p" ] && printf '  %s → %s\n' "$p" "$(label "$id")"; done < "$CCP_HOME/rules"
  fi
  [ "$h" != default ] && { say ""; say "#1's own login is kept aside; ~/.claude holds $(label "$h")'s (ccp use 1 brings #1's back)"; }
  say ""; say "* used here ($(resolve . | cut -f2))"
}

cmd_use() {   # ccp use <number|name>: that account's login in ~/.claude; every running session stays where it is and uses it
  [ -n "${1:-}" ] || die "usage: ccp use <number|name>   (ccp use 1 brings #1's own login back)"
  local id; id="$(need "$1")" || exit 1
  swap_login "$id" || exit 1
  rm -f "$CCP_HOME/default" "$CCP_HOME/moved" "$CCP_HOME/stuck"   # your choice: ccp watch does not switch it back
}

# One login at a time, in place. Claude Code reads its login from ~/.claude's keychain item (or .credentials.json); ccp
# puts the chosen account's login there and keeps #1's own aside, so every session stays in its list, its folder and its
# terminal: only the account its tokens come from changes. Meanwhile the lent account keeps no renewable copy of its own
# (two copies renewing one login would sign one of them out); it gets the freshest copy back when it is swapped out.

holder() {   # the account whose login ~/.claude holds now (#1 when none was swapped in)
  local h; h="$(cat "$CCP_HOME/slot" 2>/dev/null)"; exists "$h" || h=default; echo "$h"
}

swap_login() {   # swap_login <id>: put that account's login in ~/.claude; running sessions take it without moving
  local to="$1" from out got changed
  from="$(holder)"
  command -v python3 >/dev/null 2>&1 || die "switching needs python3"
  out="$(CCP_ROWS="$(usage_rows)" CCP_HOME_DIR="$CCP_HOME" CCP_BASE_DIR="$BASE" CCP_SLOT="$from" python3 -c "$LOGIN_PY" "$to")" \
    || return 1
  IFS="$TAB" read -r got changed <<EOF
$out
EOF
  exists "$got" || return 1
  mkdir -p "$CCP_HOME"
  if [ "$got" = default ]; then rm -f "$CCP_HOME/slot"; else echo "$got" > "$CCP_HOME/slot"; fi
  if [ "$changed" = 0 ]; then say "already on $(label "$got")'s login"
  else say "Claude Code uses $(label "$got")'s login now; every session stays where it is"; readopt; fi
  respawn_running
  return 0
}

readopt() {   # Claude Code's daemon reads the login when it starts and gives it to the sessions it starts; `daemon stop
              # --keep-workers` restarts it and leaves the running sessions alone. A running session keeps the token it holds
              # until that runs out (hours at most), then reads ~/.claude again; `claude respawn <id>` restarts one in place now
  local c; c="$(real_claude 2>/dev/null)" || return 0
  (
    unset CLAUDE_CONFIG_DIR
    dpid() { "$c" daemon status 2>/dev/null | sed -n 's/^pid:[[:space:]]*\([0-9][0-9]*\).*/\1/p' | head -n 1; }
    old="$(dpid)"; [ -n "$old" ] || exit 0
    new="$old"
    for _ in 1 2; do   # the same pid afterwards: it did not restart and still hands out the login it read (once seen: stop said yes)
      if ! "$c" daemon stop --any --keep-workers >/dev/null 2>&1; then say "background sessions take it when they next renew their sign-in"; exit 0; fi
      "$c" agents --json >/dev/null 2>&1   # starts the daemon again (it comes up a few seconds later) and it adopts the sessions
      n=0; new="$(dpid)"
      while [ -z "$new" ] || [ "$new" = "$old" ]; do
        n=$((n + 1)); [ "$n" -lt "${CCP_DAEMON_WAIT:-45}" ] || break
        sleep 1; [ $((n % 10)) = 0 ] && "$c" agents --json >/dev/null 2>&1
        new="$(dpid)"
      done
      [ -n "$new" ] && [ "$new" != "$old" ] && { say "new background sessions start with it"; exit 0; }
      [ -z "$new" ] && { say "background sessions take it once Claude Code's daemon is back (claude agents starts it)"; exit 0; }
    done
    say "Claude Code's daemon (pid $new) did not restart, so the background sessions it starts still get the old login;"
    say "  run: claude daemon stop --any --keep-workers && claude agents"
  )
  return 0
}

# A running session holds the token it read and keeps it until it runs out (hours). So that it takes the new login now,
# each background session on ~/.claude restarts in place once it is idle: `claude respawn` keeps its id, its conversation
# and its place in the list. A turn, a tool, a question or work it left running (a build, a shell) is never cut short.

respawn_running() {   # one waiter (_respawn) per running background session on ~/.claude
  local c n=0 pid short lock
  [ -n "${CCP_NO_RESPAWN:-}" ] && return 0
  if [ "$(conf respawn)" != on ]; then say "running sessions keep the token they hold until it runs out (ccp config respawn on restarts them now)"; return 0; fi
  c="$(real_claude 2>/dev/null)" || return 0
  mkdir -p "$CCP_HOME/respawning"
  while IFS="$TAB" read -r pid short; do
    [ -n "$short" ] || continue
    lock="$CCP_HOME/respawning/$short"
    if ! mkdir "$lock" 2>/dev/null; then   # one is waiting already (it gives up after a day)
      [ -n "$(find "$lock" -maxdepth 0 -mmin +1450 2>/dev/null)" ] || continue
      rmdir "$lock" 2>/dev/null; mkdir "$lock" 2>/dev/null || continue
    fi
    detach "$CCP_HOME/respawn.log" _respawn "$pid" "$short"
    n=$((n + 1))
  done <<EOF
$( (unset CLAUDE_CONFIG_DIR; "$c" agents --json --all 2>/dev/null) | python3 -c 'import json, os, sys
try: rows = json.load(sys.stdin)
except Exception: rows = []
for x in rows if isinstance(rows, list) else []:
    pid, short = x.get("pid"), x.get("id")
    if x.get("kind") not in ("background", "bg") or not pid or not short or x.get("state") in ("failed", "stopped"):
        continue
    try: os.kill(int(pid), 0)
    except Exception: continue
    print("%s\t%s" % (pid, short))' 2>/dev/null)
EOF
  [ "$n" -gt 0 ] && say "$n running background session(s) restart in place once idle (same conversation, same list) and use it from then on"
  return 0
}

cmd__respawn() {   # ccp _respawn <pid> <short id>: wait until that background session is idle, then restart it in place
  local pid="$1" short="$2" n=0 st c sid since="" left=0
  # shellcheck disable=SC2064  # expanded now on purpose: the locals are gone when the trap runs
  trap "rmdir $(printf '%q' "$CCP_HOME/respawning/$short") 2>/dev/null" EXIT   # respawn_running's lock
  c="$(real_claude)" || exit 1
  while kill -0 "$pid" 2>/dev/null; do   # the turn ends first, and the work it left running in the background
    st="$(session_info "$BASE/sessions/$pid.json" | cut -f2)"
    case "$st" in
      ""|idle) job_busy "$BASE" "$short" || break
        # the limit cut it off while commands it started still run: it cannot use what they bring until it is on the new login,
        # so they get CCP_BUSY_WAIT seconds to finish, not a day
        [ -n "$since" ] || since="$(date +%s)"
        if [ $(($(date +%s) - since)) -ge "${CCP_BUSY_WAIT:-600}" ]; then
          sid="$(session_info "$BASE/sessions/$pid.json" | cut -f1)"
          if [ -n "$sid" ] && cut_off "$sid"; then left=1; break; fi
          since="$(date +%s)"
        fi ;;
      *) since="" ;;
    esac
    n=$((n + 1)); [ "$n" -lt 17300 ] || { say "$(date '+%F %T') $short: still busy after a day; it switches when its token runs out"; return 1; }
    if [ "$n" -lt 60 ]; then sleep 1; else sleep 5; fi   # a long job: look less often
  done
  kill -0 "$pid" 2>/dev/null || return 0   # it ended on its own
  local cut=0 lim=0 err; sid="$(session_info "$BASE/sessions/$pid.json" | cut -f1)"
  if [ -n "$sid" ] && cut_off "$sid"; then lim=1; [ "$(conf continue)" = on ] && cut=1; fi   # before the restart rewrites anything
  keep_name "$short" "$pid"
  if err="$( (unset CLAUDE_CONFIG_DIR; "$c" respawn "$short") 2>&1 )"; then
    say "$(date '+%F %T') $short: restarted in place on $(label "$(holder)")'s login$([ "$left" = 0 ] || printf '%s' "; commands it still had running in the background were stopped")"
    if [ "$cut" = 1 ]; then
      if nudge "$short" "$pid" "$c" "$left"; then say "$(date '+%F %T') $short: the limit had cut it off; asked it to go on"
      else say "$(date '+%F %T') $short: the limit had cut it off; could not reach it to go on (type: continue)"; fi
    fi
  else
    # Claude Code starts a session in the home folder only from a terminal ("Workspace not trusted"). One the limit cut off can do
    # nothing until then: stop it (the conversation is kept), and opening it in the list starts it on the new login
    case "$lim $err" in
      "1 "*"not trusted"*)
        if (unset CLAUDE_CONFIG_DIR; "$c" stop "$short") >/dev/null 2>&1; then
          say "$(date '+%F %T') $short: Claude Code restarts a home-folder session only from a terminal; stopped it, open it from the list to go on with $(label "$(holder)")'s login"
          return 0
        fi ;;
    esac
    say "$(date '+%F %T') $short: claude respawn failed ($(printf '%s' "${err:-no reason given}" | head -1 | cut -c1-160)); it switches when its token runs out"
  fi
}

cut_off() {   # cut_off <sessionId>: the last answer in that conversation is the usage-limit error
  python3 - "$BASE/projects" "$1" <<'PY' 2>/dev/null
import glob, json, os, sys
files = glob.glob(os.path.join(sys.argv[1], "*", sys.argv[2] + ".jsonl"))
last, size, back = None, os.path.getsize(files[0]) if files else 0, 1 << 20
while size and last is None:   # from the end: a long conversation is over a gigabyte
    with open(files[0], "rb") as f:
        f.seek(max(0, size - back))
        rows = f.read().split(b"\n")
    for line in rows if back >= size else rows[1:]:
        try:
            d = json.loads(line)
        except ValueError:
            continue
        if d.get("type") in ("user", "assistant") and not d.get("isMeta"):
            last = d
    if back >= size:
        break
    back *= 8
sys.exit(0 if last and last.get("type") == "assistant" and last.get("isApiErrorMessage") and last.get("error") == "rate_limit" else 1)
PY
}

nudge() {   # nudge <short id> <old pid> <claude> [1: background commands were stopped]: once the restarted session is up, ask it to go on, through its own inbox (the
            # local socket Claude Code sessions message each other on); it comes in as a teammate's request
  local ko=""; case "${CCP_LANG:-${LC_ALL:-${LANG:-}}}" in ko*) ko=1 ;; esac   # not inside $(…): bash 3.2 misreads a case there
  CCP_NUDGE_KO="$ko" python3 - "$BASE" "$1" "$2" "$3" "${4:-0}" <<'PY' 2>/dev/null
import glob, json, os, socket, subprocess, sys, time
base, short, old, claude, left = sys.argv[1:]
text = ("ccp: 사용 한도에 걸려 끊겼던 작업을 이어서 계속해 주세요. (사용자가 켜 둔 자동 이어하기예요. ccp 가 다른 계정으로 바꾸고 이 세션을 다시 띄웠어요.)"
        if os.environ.get("CCP_NUDGE_KO") else
        "ccp: the usage limit cut your last answer short. Please continue where you left off. (Automatic continue, turned on by your user: ccp switched to another account and restarted this session.)")
if left == "1":
    text += (" 뒤에서 돌리던 명령은 다시 띄우면서 멈췄으니, 필요한 것은 상태를 확인하고 다시 돌려 주세요."
             if os.environ.get("CCP_NUDGE_KO") else
             " Commands you had running in the background were stopped by the restart: check what they did and run again what is still needed.")
env = {k: v for k, v in os.environ.items() if k != "CLAUDE_CONFIG_DIR"}
end = time.time() + 120
while time.time() < end:
    time.sleep(2)
    try:
        rows = json.loads(subprocess.run([claude, "agents", "--json", "--all"], capture_output=True, text=True, env=env, timeout=20).stdout)
        row = next(x for x in rows if x.get("id") == short)
        pid = str(row.get("pid") or "")
        if not pid or pid == old or row.get("status") not in ("idle", None):
            continue
        rec = json.load(open(os.path.join(base, "sessions", pid + ".json")))
        if rec.get("status") not in ("idle", None) or not rec.get("messagingSocketPath"):
            continue
        key = json.load(open(glob.glob(os.path.join(base, "sessions", pid + ".*.key"))[0]))
        s = socket.socket(socket.AF_UNIX)
        s.settimeout(5)
        s.connect(rec["messagingSocketPath"])
        s.sendall((json.dumps({"type": "auth", "token": key["peerToken"]}) + "\n").encode())
        s.sendall((json.dumps({"type": "user", "message": {"role": "user", "content": text}}, ensure_ascii=False) + "\n").encode())
        s.shutdown(socket.SHUT_WR)
        try:
            s.recv(100)
        except OSError:
            pass
        s.close()
        sys.exit(0)
    except Exception:
        continue
sys.exit(1)
PY
}

keep_name() {   # keep_name <short id> <pid>: claude respawn starts a session from its launch options, so its name goes in them
  python3 - "$BASE/jobs/$1/state.json" "$BASE/sessions/$2.json" "$1" <<'PY' 2>/dev/null || true
import json, os, sys
state, record, short = sys.argv[1:]
d = json.load(open(state))
name = d.get("name")
if not name:
    try:
        r = json.load(open(record))
        name = r.get("name") if r.get("name") and r.get("name") != short else None
    except Exception:
        name = None
flags = list(d.get("respawnFlags") or [])
if not name or "--name" in flags:
    sys.exit(0)
d["respawnFlags"] = flags + ["--name", name]
d.setdefault("name", name)
tmp = state + ".ccp-tmp"
with open(tmp, "w") as f:
    json.dump(d, f, indent=2, ensure_ascii=False)
os.replace(tmp, state)
PY
}

job_busy() {   # job_busy <config folder> <short id>: the background job still runs work it started (a build, a shell); watches
               # that never end on their own (an artifact's comments) do not count
  python3 -c 'import json, sys
try: f = (json.load(open(sys.argv[1])).get("inFlight") or {})
except Exception: sys.exit(1)
work = (f.get("tasks") or 0) - (f.get("drainableMonitors") or 0)
sys.exit(0 if work > 0 or (f.get("queued") or 0) > 0 else 1)' "$1/jobs/$2/state.json" 2>/dev/null
}

detach() {   # detach <log> <ccp command...>: run ccp on its own, outside this session, so it outlives it
  python3 - "$1" "$(self_path)" "${@:2}" <<'PY'
import os, sys
log, me, args = sys.argv[1], sys.argv[2], sys.argv[3:]
if os.fork():
    sys.exit(0)
os.setsid()
if os.fork():
    os._exit(0)
env = {k: v for k, v in os.environ.items() if not k.startswith("CLAUDE") and k not in ("CCP_RUN", "CCP_ACTIVE")}
null = os.open(os.devnull, os.O_RDONLY)
out = os.open(log, os.O_WRONLY | os.O_APPEND | os.O_CREAT, 0o600)
os.dup2(null, 0); os.dup2(out, 1); os.dup2(out, 2)
os.execve("/bin/bash", ["/bin/bash", me] + args, env)
PY
}

IFS= read -r -d '' LOGIN_PY <<'PY' || true   # swap_login's keychain (or credentials file) work; tokens never reach a command line
import hashlib, json, os, re, subprocess, sys, time, unicodedata

HOME_DIR, BASE = os.environ["CCP_HOME_DIR"], os.environ["CCP_BASE_DIR"]
ROWS = [dict(zip(("n", "id", "dir", "label"), l.split("\t"))) for l in os.environ.get("CCP_ROWS", "").splitlines() if l]
DIRS = {r["id"]: r["dir"] for r in ROWS}
NUM = {r["id"]: r["n"] for r in ROWS}
KEYCHAIN = sys.platform == "darwin" and not os.environ.get("CCP_NO_KEYCHAIN")
STASH = "ccp-stash-default"   # #1's own login while another account's is in ~/.claude


def stop(msg):
    print("ccp: " + msg, file=sys.stderr)
    sys.exit(1)


def user():   # the keychain account Claude Code files its login under
    u = os.environ.get("USER") or ""
    if not u:
        try:
            import pwd
            u = pwd.getpwuid(os.getuid()).pw_name
        except Exception:
            u = ""
    return u if re.fullmatch(r"[a-zA-Z0-9._-]+", u) else "claude-code-user"


def service(i):
    if i == STASH:
        return STASH
    d = DIRS[i]
    return "Claude Code-credentials" + ("-" + hashlib.sha256(unicodedata.normalize("NFC", d).encode()).hexdigest()[:8] if d else "")


def path(i):
    return os.path.join(HOME_DIR, "stash-default.json") if i == STASH else os.path.join(DIRS[i] or BASE, ".credentials.json")


def where(i):
    return f"the keychain item {service(i)!r}" if KEYCHAIN else path(i)


def load(i):
    if KEYCHAIN:
        r = subprocess.run(["security", "find-generic-password", "-a", user(), "-s", service(i), "-w"],
                           capture_output=True, text=True, timeout=15)
        if r.returncode == 44:   # no such item
            return None
        if r.returncode:
            stop(f"could not read {where(i)} (is the keychain locked?)")
        v = r.stdout.strip()
    else:
        try:
            with open(path(i)) as f:
                v = f.read().strip()
        except FileNotFoundError:
            return None
    try:
        return json.loads(v) if v else None
    except ValueError:
        stop(f"{where(i)} does not hold JSON; ccp leaves it alone")


def save(i, obj):
    v = json.dumps(obj, separators=(",", ":"))
    if KEYCHAIN:   # -X takes hex, so nothing needs quoting; through stdin when it fits, so it stays off the command line
        hx = v.encode().hex()
        line = f'add-generic-password -U -a "{user()}" -s "{service(i)}" -X "{hx}"\n'
        if len(line) < 4000:
            subprocess.run(["security", "-i"], input=line, capture_output=True, text=True, timeout=15)
        else:
            subprocess.run(["security", "add-generic-password", "-U", "-a", user(), "-s", service(i), "-X", hx],
                           capture_output=True, text=True, timeout=15)
    else:
        tmp = path(i) + ".ccp-tmp"
        fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
        with os.fdopen(fd, "w") as f:
            f.write(v)
        os.replace(tmp, path(i))
    if load(i) != obj:
        stop(f"could not save the sign-in in {where(i)}")


def drop(i):
    if KEYCHAIN:
        subprocess.run(["security", "delete-generic-password", "-a", user(), "-s", service(i)], capture_output=True, timeout=15)
    else:
        try:
            os.remove(path(i))
        except FileNotFoundError:
            pass


def oauth(o):
    return (o or {}).get("claudeAiOauth") or {}


def home_email():
    try:
        with open(os.path.expanduser("~/.claude.json")) as f:
            return (json.load(f).get("oauthAccount") or {}).get("emailAddress") or ""
    except Exception:
        return ""


def rm(p):
    try:
        os.remove(p)
    except FileNotFoundError:
        pass


def stash_email(keep):   # #1's address while its login is kept aside: Claude Code soon writes the lent account's into ~/.claude.json
    p = os.path.join(HOME_DIR, "stash-email")
    back = os.path.join(HOME_DIR, "back-email")
    if not keep:   # #1's login is back, but ~/.claude.json names the lent account until Claude Code rewrites it: keep both
        try:
            with open(p) as f:
                e = f.readline().strip()
        except Exception:
            e = ""
        rm(p)
        if e:
            with open(back, "w") as f:
                f.write(e + "\n" + home_email() + "\n")
        else:
            rm(back)
        return
    rm(back)
    e = home_email()
    if e:
        with open(p, "w") as f:
            f.write(e + "\n")


def forget_profile():   # Claude Code keeps the account it shows (~/.claude.json) for a day: let its next start read it again
    p = os.path.realpath(os.path.expanduser("~/.claude.json"))
    lock = p + ".lock"   # Claude Code's own
    for _ in range(30):
        try:
            os.mkdir(lock)
            break
        except FileExistsError:
            time.sleep(0.1)
        except OSError:
            return
    else:
        return   # busy: it stays for a day at most, as before
    try:
        with open(p) as f:
            d = json.load(f)
        if not isinstance(d.get("oauthAccount"), dict) or d["oauthAccount"].pop("profileFetchedAt", None) is None:
            return
        tmp = p + f".ccp.{os.getpid()}"
        fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_EXCL, os.stat(p).st_mode & 0o777)
        with os.fdopen(fd, "w") as f:
            json.dump(d, f, ensure_ascii=False, indent=2)
        os.replace(tmp, p)
    except (OSError, ValueError):
        pass
    finally:
        try:
            os.rmdir(lock)
        except OSError:
            pass


def same(a, b):   # one login: a token in common, or the same account
    return any(a.get(k) and a.get(k) == b.get(k) for k in ("accessToken", "refreshToken", "accountUuid"))


def lend(i):   # its own copy stops renewing: the one in ~/.claude does that now
    o = load(i)
    if oauth(o).get("refreshToken"):
        o["claudeAiOauth"] = dict(oauth(o), refreshToken="")
        save(i, o)


to = sys.argv[1]
held = os.environ.get("CCP_SLOT") or "default"
held = held if held in DIRS else "default"
slot = load("default") or {}
if held == "default":   # nothing says another account's login is in ~/.claude: make sure (an older ccp, a swap by hand)
    held = next((r["id"] for r in ROWS if r["id"] != "default" and same(oauth(slot), oauth(load(r["id"])))), "default")
if to == held:
    if held != "default":
        lend(held)
    print(f"{held}\t0")
    sys.exit(0)
if to != "default":
    t = load(to)
    if not oauth(t).get("accessToken") or not oauth(t).get("refreshToken"):
        stop(f"#{NUM[to]} has no sign-in to lend (ccp login {NUM[to]})")
# the login in ~/.claude now goes back where it belongs, its freshest copy: Claude Code renews it in ~/.claude
if held == "default":
    if load(STASH) is not None:
        stop(f"#1's own sign-in is already kept aside ({where(STASH)}), yet ~/.claude does not hold another account's; "
             "ccp changes nothing so that neither is lost")
    save(STASH, slot)
    stash_email(True)
else:
    h = load(held) or {}
    h["claudeAiOauth"] = oauth(slot)
    save(held, h)
if to == "default":
    s = load(STASH)
    if s is None:
        stop("#1's own sign-in is not kept anywhere; sign #1 in again with: ccp login 1")
    if not oauth(s).get("accessToken"):   # it was gone when ccp moved off it (signed out, or past its time limit): it goes back as it is,
        print("ccp: #1 is not signed in; sign it in again with: ccp login 1", file=sys.stderr)   # so that signing in lands in ~/.claude and not on the lent login
        try:   # ccp watch leaves it in use for a while (GONE_WAIT): time to sign in before it moves to a signed-in account again
            with open(os.path.join(HOME_DIR, "gone"), "w") as f:
                f.write(f"default\t{int(__import__('time').time())}\n")
        except OSError:
            pass
    slot["claudeAiOauth"] = oauth(s)   # only the Claude login: MCP sign-ins in ~/.claude stay as they are
    save("default", slot)
    drop(STASH)
    stash_email(False)
else:
    slot["claudeAiOauth"] = oauth(t)
    save("default", slot)
    lend(to)
forget_profile()
print(f"{to}\t1")
PY

cmd_here() {   # ccp here <number|name> [dir] | ccp here --rm [dir]
  local id="${1:-}" dir tmp
  [ -n "$id" ] || die "usage: ccp here <number|name> [dir]   ·   ccp here --rm [dir]"
  dir="$(physical "${2:-.}")"; mkdir -p "$CCP_HOME"; touch "$CCP_HOME/rules"
  [ "$id" = --rm ] || id="$(need "$id")" || exit 1
  tmp="$CCP_HOME/rules.$$"
  awk -F '\t' -v p="$dir" '$1 != p' "$CCP_HOME/rules" > "$tmp" && mv "$tmp" "$CCP_HOME/rules"
  if [ "$id" = --rm ]; then say "no rule for $dir"; return; fi
  printf '%s\t%s\n' "$dir" "$id" >> "$CCP_HOME/rules"   # the id, so the rule follows the account when numbers move
  say "$dir and the folders in it → $(label "$id")"
}

cmd_which() {
  local r id
  r="$(resolve "${1:-.}")" || exit 1; id="$(need "${r%%$TAB*}")" || exit 1
  say "$(label "$id")  ($(printf '%s' "$r" | cut -f2))"
  if [ "$id" = default ]; then say "config: $BASE"; else say "config: $(pdir "$id")"; fi
}

cmd_env() {   # eval "$(ccp env [number|name])": pin this shell to a profile
  local id; id="$(need "${1:-$(resolve . | cut -f1)}")" || exit 1
  if [ "$id" = default ]; then say "unset CLAUDE_CONFIG_DIR; export CCP_PROFILE=default"
  else printf 'export CLAUDE_CONFIG_DIR=%q; export CCP_PROFILE=%q\n' "$(pdir "$id")" "$id"; fi
}

cmd_run() {   # ccp run [-p number|name] [--] [claude args...]
  local want="" why="" r
  case "${1:-}" in -p|--profile) want="${2:-}"; [ -n "$want" ] || die "run: -p needs a number or name"; shift 2 ;; esac
  [ "${1:-}" = -- ] && shift
  if [ -z "$want" ]; then r="$(resolve .)" || exit 1; want="${r%%$TAB*}"; why="${r#*$TAB}"; fi
  local id c; id="$(need "$want")" || exit 1; c="$(real_claude)" || exit 1
  [ "$id" = "$(holder)" ] && id=default   # its login is in ~/.claude now; its own folder keeps no renewable copy
  if [ "$id" = default ] && interactive "$@" && { [ -f "$CCP_HOME/auto" ] || watching; }; then   # ccp service is on
    supervise "$c" "$@"; exit $?   # stay beside it: when another login is put in ~/.claude, it reopens in place
  fi
  export CCP_ACTIVE="$id"   # what is running, for `ccp prompt` in Claude Code's status line
  if [ "$id" = default ]; then unset CLAUDE_CONFIG_DIR; exec "$c" "$@"; fi
  CLAUDE_CONFIG_DIR="$(pdir "$id")" exec "$c" "$@"
}

cmd_sw() {   # ccp sw <number|name> [claude args]: that account's login from now on, and the last conversation here goes on
  [ -n "${1:-}" ] || die "usage: ccp sw <number|name> [claude args]   (continues the last conversation in this folder)"
  if [ -n "${CLAUDECODE:-}" ]; then sw_here "$1"; return; fi   # from inside Claude Code: a skill, /ccp:switch, ! ccp sw 2
  local want; want="$(need "$1")" || exit 1; shift
  [ "${1:-}" = -- ] && shift
  [ $# -gt 0 ] || set -- --continue
  swap_login "$want" >&2 || exit 1
  rm -f "$CCP_HOME/default" "$CCP_HOME/moved" "$CCP_HOME/stuck"
  cmd_run -- "$@"
}

# Switching when an account is full. `ccp watch` (run by `ccp service start`) checks every account's usage, writes the
# ones at the limit to $CCP_HOME/full, and lends ~/.claude the login of the next account with room. Nothing moves:
# background sessions take the new login when the daemon adopts them again (readopt), and a terminal session that ccp run
# started reopens the same conversation in place once it is idle (supervise).

watching() { [ -n "$(find "$CCP_HOME/full" -mmin -15 2>/dev/null)" ]; }   # ccp watch wrote it lately (every <= 300 s)

is_full() { watching && grep -q "^$1$TAB" "$CCP_HOME/full" 2>/dev/null; }

interactive() {   # a Claude Code run in a terminal that can be continued elsewhere (not -p, a subcommand or --help)
  { [ -t 0 ] && [ -t 1 ]; } || [ -n "${CCP_TEST_TTY:-}" ] || return 1
  local a
  for a in "$@"; do case "$a" in -p|--print|-h|--help|-v|--version) return 1 ;; esac; done
  case "${1:-}" in
    auth|mcp|plugin|plugins|doctor|update|upgrade|install|setup-token|config|migrate-installer|daemon|agents) return 1 ;;
  esac
  return 0   # no arguments, options, or a first prompt (claude "fix the build")
}

keep_flags() {   # the launch options a continued session keeps, one per line (not the prompt, --continue or --resume)
  while [ $# -gt 0 ]; do
    case "$1" in
      --model|--permission-mode|--add-dir|--agent|--settings|--mcp-config|--effort|--fallback-model|--append-system-prompt)
        [ $# -ge 2 ] && printf '%s\n%s\n' "$1" "$2"; shift ;;
      --model=*|--permission-mode=*|--add-dir=*|--agent=*|--settings=*|--mcp-config=*|--effort=*|--fallback-model=*) printf '%s\n' "$1" ;;
      --dangerously-skip-permissions|--allow-dangerously-skip-permissions|--chrome|--no-chrome|--ide|--verbose|--strict-mcp-config|--debug)
        printf '%s\n' "$1" ;;
    esac
    shift
  done
}

session_info() {   # session_info <file> -> "sessionId<TAB>status" from Claude Code's record of a running session
  python3 -c 'import json, sys
try: d = json.load(open(sys.argv[1]))
except Exception: sys.exit(1)
print("%s\t%s" % (d.get("sessionId") or "", d.get("status") or ""))' "$1" 2>/dev/null
}

sw_here() {   # inside Claude Code: that account's login from now on, for this session and every other one; none moves
  local to; to="$(need "$1")" || exit 1
  swap_login "$to" || exit 1
  rm -f "$CCP_HOME/default" "$CCP_HOME/moved" "$CCP_HOME/stuck"
  if [ -n "${CLAUDE_CONFIG_DIR:-}" ]; then
    say "this session runs on a profile folder of its own (a folder rule, -p or CCP_PROFILE), so it keeps that account"
  elif [ -n "${CCP_RUN:-}" ]; then say "this conversation goes on in this terminal with that login once the turn ends"
  elif [ -n "${CLAUDE_JOB_DIR:-}" ]; then
    say "this background session restarts in place once this turn ends (same conversation) and uses it from then on"
  else
    say "a terminal session started without ccp keeps the token it holds until it runs out (/exit, then claude --continue, takes it now)"
  fi
  return 0
}

session_watch() {   # session_watch <run dir> <ccp pid> <login>: beside a terminal session on ~/.claude, end it once it is idle
                    # after another account's login was put in ~/.claude (ccp use, ccp sw, ccp watch)
  local run="$1" me="$2" was="$3" pid="" info sid st n
  while sleep "${CCP_POLL:-1}"; do
    [ -n "$pid" ] || pid="$(cat "$run/pid" 2>/dev/null)"
    [ -n "$pid" ] || continue
    kill -0 "$pid" 2>/dev/null || return 0
    case "$(ps -o stat= -p "$pid" 2>/dev/null)" in T*) kill -TSTP "$me" 2>/dev/null; continue ;; esac   # Ctrl+Z: give your shell the terminal
    [ "$(holder)" != "$was" ] || continue
    info="$(session_info "$BASE/sessions/$pid.json")" || continue
    sid="${info%%$TAB*}"; st="${info#*$TAB}"
    [ -n "$sid" ] || continue
    case "$st" in ""|idle) ;; *) continue ;; esac   # never cut a turn, a tool or a question short
    printf '%s\n' "$sid" > "$run/switch"
    kill -TERM "$pid" 2>/dev/null
    n=0; while kill -0 "$pid" 2>/dev/null && [ "$n" -lt 10 ]; do sleep 1; n=$((n + 1)); done
    kill -KILL "$pid" 2>/dev/null
    return 0
  done
}

as_left() {   # as_left <sessionId> <launch options...>: sets keep to those options, with the permission mode and model the
              # conversation was last in (Shift+Tab, /model), so reopening it does not fall back to the ones it started with
  local sid="$1" mode="" model="" l skip=0 a; shift
  IFS="$TAB" read -r mode model <<EOF
$(python3 - "$BASE/projects" "$sid" <<'PY' 2>/dev/null
import glob, json, os, sys
files = glob.glob(os.path.join(sys.argv[1], "*", sys.argv[2] + ".jsonl"))
mode = model = ""
for line in open(files[0]) if files else []:
    try:
        d = json.loads(line)
    except ValueError:
        continue
    if d.get("type") == "user" and d.get("permissionMode"):
        mode = d["permissionMode"]
    m = (d.get("message") or {}).get("model") if d.get("type") == "assistant" and not d.get("isSidechain") else None
    if m and not m.startswith("<"):
        model = m
print("%s\t%s" % (mode, model))
PY
)
EOF
  keep=()
  for a in "$@"; do
    if [ "$skip" = 1 ]; then skip=0; continue; fi
    case "$a" in
      --permission-mode) [ -n "$mode" ] && { skip=1; continue; } ;;
      --permission-mode=*) [ -n "$mode" ] && continue ;;
      --model) [ -n "$model" ] && { skip=1; continue; } ;;
      --model=*) [ -n "$model" ] && continue ;;
    esac
    keep+=("$a")
  done
  [ -n "$mode" ] && keep+=(--permission-mode "$mode")
  [ -n "$model" ] && keep+=(--model "$model")
  return 0
}

supervise() {   # supervise <claude> <args...>: ccp run on ~/.claude while ccp service is on. A terminal session reads its login
                # once, so when another account's login is put in ~/.claude it reopens the same conversation in this terminal
  local c="$1" run rc=0 mon sid l was; shift
  local -a keep=()
  while IFS= read -r l; do [ -n "$l" ] && keep+=("$l"); done <<EOF
$(keep_flags "$@")
EOF
  run="$(mktemp -d "${TMPDIR:-/tmp}/ccp-run.XXXXXX")" || die "run: no temp folder"
  while :; do
    rm -f "$run/pid" "$run/switch"
    was="$(holder)"
    session_watch "$run" "$$" "$was" &
    mon=$!
    # sh writes its pid, then becomes Claude Code: the watcher finds the session record by that pid
    CCP_RUN="$run" CCP_ACTIVE=default env -u CLAUDE_CONFIG_DIR /bin/sh -c 'echo $$ > "$0"; exec "$@"' "$run/pid" "$c" "$@"
    rc=$?
    kill "$mon" 2>/dev/null; wait "$mon" 2>/dev/null
    [ -s "$run/switch" ] || break
    sid="$(cat "$run/switch")"
    [ -t 0 ] && stty sane 2>/dev/null
    printf "\nccp: now on %s's login; this conversation goes on\n\n" "$(label "$(holder)")" >&2
    as_left "$sid" ${keep[@]+"${keep[@]}"}   # the mode and model it had at the end, not the ones it started with
    set -- ${keep[@]+"${keep[@]}"} --resume "$sid"
  done
  rm -rf "$run"
  return "$rc"
}

auto_get() { sed -n "s/^$1=//p" "$CCP_HOME/auto" 2>/dev/null | head -1; }   # a ccp service setting

conf() {   # conf <key>: a setting from ccp config, or its default (every one is on)
  local v; v="$(sed -n "s/^$1=//p" "$CCP_HOME/config" 2>/dev/null | tail -1)"
  [ -n "$v" ] || [ "$1" != at ] || v="$(auto_get at)"
  if [ -z "$v" ]; then case "$1" in at) v=99 ;; respawn|continue|statusline|hook) v=on ;; esac; fi
  echo "$v"
}

set_conf() {   # set_conf <key> <value>
  mkdir -p "$CCP_HOME"; touch "$CCP_HOME/config"
  { grep -v "^$1=" "$CCP_HOME/config"; echo "$1=$2"; } > "$CCP_HOME/config.$$" && mv "$CCP_HOME/config.$$" "$CCP_HOME/config"
}

cmd_config() {   # ccp config [at <percent> | respawn on|off | continue on|off | statusline on|off | hook on|off]
  local k="${1:-}" v="${2:-}"
  if [ -z "$k" ]; then
    printf '%-10s %-5s %s\n' at "$(conf at)%" "switch to the next account with room at this share of a 5-hour or weekly limit (ccp service)"
    printf '%-10s %-5s %s\n' respawn "$(conf respawn)" "after a switch, each running background session restarts in place once idle and uses the new login"
    printf '%-10s %-5s %s\n' continue "$(conf continue)" "a session the limit cut off goes on by itself after that restart"
    printf '%-10s %-5s %s\n' statusline "$(conf statusline)" "every account's limits under Claude Code's prompt; ccp setup puts them there unless off (ccp statusline)"
    printf '%-10s %-5s %s\n' hook "$(conf hook)" "a session that hits a usage limit makes ccp switch at once, not at the next check (ccp service puts it in)"
    return 0
  fi
  case "$k" in
    at) [ -n "$v" ] || { conf at; return 0; }; v="${v%\%}"; check_auto "$v" 60 ;;
    respawn|continue|statusline|hook) [ -n "$v" ] || { conf "$k"; return 0; }
      case "$v" in on|off) ;; *) die "config: $k takes on or off" ;; esac
      if [ "$k" = statusline ]; then cmd_statusline "$v"; return; fi   # remembers it and changes settings.json now
      if [ "$k" = hook ]; then
        set_conf hook "$v"
        if [ "$v" = on ]; then setup_hook "$(self_path)"; else hook_edit off; fi
        return 0
      fi ;;
    *) die "usage: ccp config [at <1-100> | respawn on|off | continue on|off | statusline on|off | hook on|off]" ;;
  esac
  set_conf "$k" "$v"
  if [ "$k" = at ] && [ -f "$CCP_HOME/auto" ]; then   # ccp watch reads it on its next check
    sed "s/^at=.*/at=$v/" "$CCP_HOME/auto" > "$CCP_HOME/auto.$$" && mv "$CCP_HOME/auto.$$" "$CCP_HOME/auto"
  fi
  say "$k: $v$( [ "$k" = at ] && echo %)"
  [ "$k" = continue ] && [ "$v" = on ] && [ "$(conf respawn)" = off ] && say "note: continue works with respawn on"
  return 0
}

check_auto() {   # check_auto <at> <every>: the numbers ccp watch takes
  case "$1" in ""|*[!0-9]*) die "--at takes a percent from 1 to 100" ;; esac
  [ "$1" -ge 1 ] && [ "$1" -le 100 ] || die "--at takes a percent from 1 to 100"
  case "$2" in ""|*[!0-9]*) die "--every takes seconds (30 to 300)" ;; esac
  [ "$2" -ge 30 ] && [ "$2" -le 300 ] || die "--every takes seconds (30 to 300)"
}

cmd_watch() {   # ccp watch [--at PERCENT] [--every SECONDS] [--once]: what `ccp service` keeps running
  local at="" every once=0 w now_at
  every="$(auto_get every)"
  while [ $# -gt 0 ]; do
    case "$1" in
      --at) shift; at="${1:-}" ;;
      --every) shift; every="${1:-}" ;;
      --once) once=1 ;;
      *) die "usage: ccp watch [--at PERCENT] [--every SECONDS] [--once]" ;;
    esac
    shift
  done
  every="${every:-60}"
  check_auto "${at:-$(conf at)}" "$every"
  command -v python3 >/dev/null 2>&1 || die "watch needs python3"
  mkdir -p "$CCP_HOME"
  [ "$once" = 1 ] || say "$(date '+%F %T') ccp $VERSION watching every ${every}s: at ${at:-$(conf at)}%, ~/.claude takes the login of the next account with room"
  while :; do
    now_at="${at:-$(conf at)}"   # ccp config at takes effect on the next check
    CCP_ROWS="$(usage_rows)" CCP_BASE_DIR="$BASE" CCP_VERSION="$VERSION" CCP_HOME_DIR="$CCP_HOME" CCP_AT="$now_at" CCP_SLOT="$(holder)" \
      python3 -c "$LIVE_PY$USAGE_PY" watch "$every"
    if [ -s "$CCP_HOME/want" ]; then   # the check picked another account: its login goes in ~/.claude
      w="$(cat "$CCP_HOME/want")"; rm -f "$CCP_HOME/want"
      exists "$w" && swap_login "$w"
    fi
    [ "$once" = 1 ] && return 0
    sleep $(( every - every / 10 + RANDOM % (every / 5 + 1) ))   # a little apart from the other computers that ask about the same accounts
  done
}

cmd_limit_hit() {   # ccp limit-hit: Claude Code's StopFailure hook (a turn ended on a usage limit). Check now, not at the next round of
                    # ccp watch. Only a session on the login in ~/.claude moves: one on a folder rule or -p keeps its own account
  local id h
  watching || return 0   # no ccp watch running: nothing switches by itself
  if [ -n "${CCP_ACTIVE:-}" ]; then id="$(ref "$CCP_ACTIVE" 2>/dev/null)"
  elif [ -n "${CLAUDE_CONFIG_DIR:-}" ]; then return 0
  else id=default; fi
  h="$(holder)"; [ "$id" = default ] && id="$h"
  [ "$id" = "$h" ] || return 0
  [ -z "$(find "$CCP_HOME/hit" -mmin -1 2>/dev/null)" ] || return 0   # a check began a minute ago: the other sessions that hit it wait for it
  : > "$CCP_HOME/hit"
  nohup "$(self_path)" _limit_hit >> "$CCP_HOME/watch.log" 2>&1 < /dev/null &   # in the background: the hook returns at once
  return 0
}

cmd__limit_hit() { CCP_LIMIT_HIT=1 cmd_watch --once; }   # the check: the account in use counts as full unless the numbers say a burst

xml() { printf '%s' "$1" | sed 's/&/\&amp;/g; s/</\&lt;/g; s/>/\&gt;/g'; }

cmd_service() {   # ccp service start [--at PERCENT] [--every SECONDS] | stop | status
  local sub="${1:-status}"; [ $# -gt 0 ] && shift
  local plist lc dom self at every pid
  plist="${CCP_AGENTS_DIR:-$HOME/Library/LaunchAgents}/$AGENT.plist"; lc="${CCP_LAUNCHCTL:-launchctl}"; dom="gui/$(id -u)"
  case "$sub" in
    start)
      [ "$(uname -s)" = Darwin ] || [ -n "${CCP_LAUNCHCTL:-}" ] \
        || die "service: macOS only for now; elsewhere keep 'ccp watch' running (systemd --user, tmux)"
      at="$(conf at)"; every="$(auto_get every)"; every="${every:-60}"
      while [ $# -gt 0 ]; do
        case "$1" in
          --at) shift; at="${1:-}" ;;
          --every) shift; every="${1:-}" ;;
          *) die "usage: ccp service start [--at PERCENT] [--every SECONDS]" ;;
        esac
        shift
      done
      check_auto "$at" "$every"
      command -v python3 >/dev/null 2>&1 || die "service needs python3"
      set_conf at "$at"
      self="$(self_path)"
      mkdir -p "$CCP_HOME" "$(dirname "$plist")"
      printf 'at=%s\nevery=%s\n' "$at" "$every" > "$CCP_HOME/auto"
      case "$(statusline_edit state)" in on*) setup_statusline "$self" >/dev/null ;; esac   # ccp's status line: redrawn as often
      setup_hook "$self" >/dev/null || true   # a session that hits a limit starts a check at once (ccp config hook off: not)
      cat > "$plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>$AGENT</string>
  <key>ProgramArguments</key>
  <array><string>/bin/bash</string><string>$(xml "$self")</string><string>watch</string></array>
  <key>EnvironmentVariables</key>
  <dict>
    <key>PATH</key><string>$(xml "$PATH")</string>
    <key>CCP_HOME</key><string>$(xml "$CCP_HOME")</string>
    <key>CCP_BASE</key><string>$(xml "$BASE")</string>
    <key>LANG</key><string>$(xml "${LANG:-en_US.UTF-8}")</string>
  </dict>
  <key>WorkingDirectory</key><string>$(xml "$HOME")</string>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><true/>
  <key>ThrottleInterval</key><integer>30</integer>
  <key>ProcessType</key><string>Background</string>
  <key>StandardOutPath</key><string>$(xml "$CCP_HOME/watch.log")</string>
  <key>StandardErrorPath</key><string>$(xml "$CCP_HOME/watch.log")</string>
</dict>
</plist>
EOF
      "$lc" bootout "$dom/$AGENT" >/dev/null 2>&1 || true
      "$lc" bootstrap "$dom" "$plist" || die "service: launchctl could not load $plist"
      say "ccp watch is running in the background, and starts again at login"
      say "when the account in use reaches ${at}%, ~/.claude takes the login of the next account with room (checked every ${every}s)"
      say "nothing moves: sessions stay where they are and take that account's login"
      say "log: $CCP_HOME/watch.log  ·  ccp service status  ·  ccp service stop"
      ;;
    stop)
      "$lc" bootout "$dom/$AGENT" >/dev/null 2>&1 || true
      rm -f "$plist" "$CCP_HOME/auto" "$CCP_HOME/full" "$CCP_HOME/seen" "$CCP_HOME/moved" "$CCP_HOME/stuck" "$CCP_HOME/hit" "$CCP_HOME/asked"
      hook_edit off >/dev/null 2>&1 || true   # nothing is watching: the hook would do nothing
      say "stopped; Claude Code keeps using $(label "$(holder)")'s login"
      ;;
    status)
      if pid="$("$lc" print "$dom/$AGENT" 2>/dev/null | sed -n 's/^[[:space:]]*pid = \([0-9]*\).*/\1/p' | head -1)" && [ -n "$pid" ]; then
        say "service: running (pid $pid), at $(conf at)% · every $(auto_get every)s · respawn $(conf respawn) · continue $(conf continue)"
      elif [ -f "$plist" ]; then say "service: loaded, not running (see $CCP_HOME/watch.log)"
      else say "service: off (ccp service start)"; fi
      say "account in use: $(label "$(holder)") (its login is in ~/.claude)"
      local mv; mv="$(cut -f1 "$CCP_HOME/moved" 2>/dev/null)"
      [ -n "$mv" ] && exists "$mv" && say "switched from $(label "$mv"); goes back when it has room"
      if watching; then
        local fid fname fused freset
        if [ -s "$CCP_HOME/seen" ]; then
          say "last check $(date -r "$CCP_HOME/seen" '+%H:%M:%S' 2>/dev/null || date -d "@$(stat -c %Y "$CCP_HOME/seen")" '+%H:%M:%S'):"
          while IFS="$TAB" read -r fid fname fused; do
            case "$fname" in "needs renewal"*|"sign-in expired"*|"kept aside"*) ;; *) case "$fused" in *expired*) fname="$fname (needs renewal)" ;; *aside*) fname="$fname (kept aside)" ;; esac ;; esac   # the numbers are the last ones read
            [ -n "$fid" ] && exists "$fid" && say "  $(label "$fid"): $fname"
          done < "$CCP_HOME/seen"
        fi
        while IFS="$TAB" read -r fid fname fused freset; do
          [ -n "$fid" ] && exists "$fid" && say "full: $(label "$fid") at ${fused}% of its $fname limit$( [ "${freset:-0}" -gt 0 ] 2>/dev/null && printf ' until %s' "$(date -r "$freset" '+%m-%d %H:%M' 2>/dev/null || date -d "@$freset" '+%m-%d %H:%M' 2>/dev/null)")"
        done < "$CCP_HOME/full"
      fi
      if [ -s "$CCP_HOME/watch.log" ]; then say ""; say "last log lines:"; tail -n 3 "$CCP_HOME/watch.log" | sed 's/^/  /'; fi
      ;;
    *) die "usage: ccp service start [--at PERCENT] [--every SECONDS] | stop | status" ;;
  esac
}

cmd_rm() {
  local want="" yes=0
  while [ $# -gt 0 ]; do case "$1" in -y|--yes) yes=1 ;; *) want="$1" ;; esac; shift; done
  [ -n "$want" ] || die "usage: ccp rm <number|name> [--yes]"
  local id; id="$(need "$want")" || exit 1
  [ "$id" != default ] || die "the default profile is your ~/.claude; ccp does not remove it"
  local d; d="$(pdir "$id")"
  if [ "$yes" = 0 ]; then
    [ -t 0 ] || die "rm: not a terminal; pass --yes to remove $(label "$id")"
    printf "remove %s: sign it out and delete %s (shared files in %s stay)? [y/N] " "$(label "$id")" "$d" "$BASE"
    local ans; read -r ans || ans=""; case "$ans" in y|Y|yes) ;; *) say "kept"; return ;; esac
  fi
  local was; was="$(label "$id")"
  if [ "$(holder)" = "$id" ]; then swap_login default || die "could not bring #1's own login back; $was stays"; fi
  with_profile "$id" "$(real_claude)" auth logout >/dev/null 2>&1 || true   # drops its keychain item / credentials file
  rm -rf "${d:?}"   # links to shared files go, their targets in ~/.claude stay
  if [ -f "$CCP_HOME/rules" ]; then
    awk -F '\t' -v n="$id" '$2 != n' "$CCP_HOME/rules" > "$CCP_HOME/rules.$$" && mv "$CCP_HOME/rules.$$" "$CCP_HOME/rules"
  fi
  [ "$(cat "$CCP_HOME/default" 2>/dev/null)" = "$id" ] && rm -f "$CCP_HOME/default"
  # shellcheck disable=SC2046  # ids are single words
  write_order $(ids)
  say "removed $was"
}

usage_rows() {   # one line per profile for the usage view: number, id, config folder ("" for #1), label
  local id i=0
  for id in $(ids); do
    i=$((i + 1))
    if [ "$id" = default ]; then printf '%s\t%s\t\t%s\n' "$i" "$id" "$(label "$id")"
    else printf '%s\t%s\t%s\t%s\n' "$i" "$id" "$(pdir "$id")" "$(label "$id")"; fi
  done
}

cmd_usage() {   # ccp usage [--json] · ccp top [--every SECONDS]
  local mode="$1" every=60; shift
  while [ $# -gt 0 ]; do
    case "$1" in
      --json) mode=json ;;
      --every) shift; every="${1:-60}" ;;
      *) die "usage: ccp usage [--json]   ·   ccp top [--every SECONDS]" ;;
    esac
    shift
  done
  case "$every" in ""|*[!0-9]*) die "--every takes seconds" ;; esac
  [ "$every" -ge 30 ] || every=30   # be gentle with the usage endpoint
  command -v python3 >/dev/null 2>&1 || die "usage needs python3"
  local here; here="$(ref "${CCP_ACTIVE:-$(resolve . | cut -f1)}" 2>/dev/null)" || here=""
  [ "$here" = default ] && here="$(holder)"   # ~/.claude runs on the login it holds
  CCP_ROWS="$(usage_rows)" CCP_BASE_DIR="$BASE" CCP_VERSION="$VERSION" CCP_HERE="$here" CCP_HOME_DIR="$CCP_HOME" CCP_SLOT="$(holder)" \
    python3 -c "$LIVE_PY$USAGE_PY" "$mode" "$every"
}

# The usage view. Each account's sign-in token is read (macOS keychain item or .credentials.json, the same places
# Claude Code keeps it) only to ask Anthropic for that account's usage, the request Claude Code's /usage makes. It is
# never printed, stored or put on a command line.
IFS= read -r -d '' LIVE_PY <<'PY' || true
def live_read(p):   # {account: (its limits, when)} as Claude Code gave them to its status line: no query, so never 'asked too often'
    out = {}
    try:
        with open(p) as f:
            for line in f:
                c = line.rstrip("\n").split("\t")
                if len(c) == 3 and c[2].isdigit():
                    out[c[0]] = (c[1], int(c[2]))
    except OSError:
        pass
    return out


def live_merge(keys, live):   # "5h:used:resets wk:…" with newer ones laid over: the later window wins, in one window the higher (use only grows)
    have = {}
    for tok in keys.split() + live.split():
        k, used, ts = (tok.split(":") + ["0", "0"])[:3]
        try:
            u, t = float(used or 0), int(ts or 0)
        except ValueError:
            continue
        o = have.get(k)
        if o is None or t > o[1] + 300 or (abs(t - o[1]) <= 300 and u > o[0]):
            have[k] = (u, t)
    return " ".join(f"{k}:{u:.0f}:{t}" for k, (u, t) in have.items())


PY

IFS= read -r -d '' USAGE_PY <<'PY' || true   # read, not $(cat <<…): bash 3.2 misparses quotes in a heredoc inside $()
import datetime, hashlib, json, os, re, select, shutil, subprocess, sys, time, unicodedata, urllib.error, urllib.request

URL = os.environ.get("CCP_USAGE_URL", "https://api.anthropic.com/api/oauth/usage")
PROFILE_URL = os.environ.get("CCP_PROFILE_URL", "https://api.anthropic.com/api/oauth/profile")
BASE = os.environ.get("CCP_BASE_DIR") or os.path.expanduser("~/.claude")
MODE, EVERY = sys.argv[1], int(sys.argv[2])
ROWS = [dict(zip(("n", "id", "dir", "label"), l.split("\t"))) for l in os.environ.get("CCP_ROWS", "").splitlines() if l]
COLOR = sys.stdout.isatty() and not os.environ.get("NO_COLOR")


def keychain_user():
    u = os.environ.get("USER") or ""
    if not u:
        try:
            import pwd
            u = pwd.getpwuid(os.getuid()).pw_name
        except Exception:
            u = ""
    return u if re.fullmatch(r"[a-zA-Z0-9._-]+", u) else "claude-code-user"


def credentials(d):
    """The claudeAiOauth block for a config folder ("" = the default), from where Claude Code keeps it."""
    if sys.platform == "darwin" and not os.environ.get("CCP_NO_KEYCHAIN"):
        svc = "Claude Code-credentials"
        if d:   # Claude Code names a CLAUDE_CONFIG_DIR login after the folder's path
            svc += "-" + hashlib.sha256(unicodedata.normalize("NFC", d).encode()).hexdigest()[:8]
        try:
            r = subprocess.run(["security", "find-generic-password", "-a", keychain_user(), "-s", svc, "-w"],
                               capture_output=True, text=True, timeout=10)
            if r.returncode == 0 and r.stdout.strip():
                return json.loads(r.stdout).get("claudeAiOauth")
        except Exception:
            pass
    try:
        with open(os.path.join(d or BASE, ".credentials.json")) as f:
            return json.load(f).get("claudeAiOauth")
    except Exception:
        return None


SLOT = os.environ.get("CCP_SLOT") or "default"   # the account whose login ~/.claude holds (ccp use)


def stash():
    """#1's own claudeAiOauth while another account's login is in ~/.claude."""
    if sys.platform == "darwin" and not os.environ.get("CCP_NO_KEYCHAIN"):
        try:
            r = subprocess.run(["security", "find-generic-password", "-a", keychain_user(), "-s", "ccp-stash-default", "-w"],
                               capture_output=True, text=True, timeout=10)
            return json.loads(r.stdout).get("claudeAiOauth") if r.returncode == 0 and r.stdout.strip() else None
        except Exception:
            return None
    try:
        with open(os.path.join(os.environ.get("CCP_HOME_DIR") or "", "stash-default.json")) as f:
            return json.load(f).get("claudeAiOauth")
    except Exception:
        return None


def creds(row):
    """Where each account's login is now: the lent one in ~/.claude, #1's own kept aside, the rest in their folders."""
    if SLOT != "default" and row["id"] == SLOT:
        return credentials("")
    if SLOT != "default" and row["id"] == "default":
        return stash()
    return credentials(row["dir"])


def email(d):
    try:
        with open(os.path.join(d, ".claude.json") if d else os.path.expanduser("~/.claude.json")) as f:
            return (json.load(f).get("oauthAccount") or {}).get("emailAddress") or "-"
    except Exception:
        return "-"


def own_email(d):
    """email(d), but #1's own address while ~/.claude.json still names the account it was lent."""
    e = email(d)
    p = os.path.join(os.environ.get("CCP_HOME_DIR") or "", "back-email")
    try:
        with open(p) as f:
            own, lent = (f.read().split("\n") + ["", ""])[:2]
    except Exception:
        return e
    if own and e == lent:
        return own
    try:
        os.remove(p)
    except Exception:
        pass
    return e


def kept_email():
    """#1's address while its login is kept aside: ~/.claude.json names the lent account by then."""
    p = os.path.join(os.environ.get("CCP_HOME_DIR") or "", "stash-email")
    try:
        with open(p) as f:
            e = f.readline().strip()
        if e:
            return e
    except Exception:
        pass
    c = stash() or {}   # kept aside by an older ccp, which did not write it down: ask Anthropic whose login it is, once
    if not c.get("accessToken") or (c.get("expiresAt") or 0) / 1000 < time.time():
        return "-"
    req = urllib.request.Request(PROFILE_URL, headers={"Authorization": "Bearer " + c["accessToken"], "anthropic-beta": "oauth-2025-04-20",
                                                       "User-Agent": "ccp/" + os.environ.get("CCP_VERSION", "")})
    try:
        with urllib.request.urlopen(req, timeout=10) as f:
            a = json.load(f).get("account") or {}
        e = a.get("email") or a.get("email_address") or ""
    except Exception:
        return "-"
    if not e:
        return "-"
    try:
        with open(p, "w") as f:
            f.write(e + "\n")
    except Exception:
        pass
    return e


def plan(c):
    p = (c or {}).get("subscriptionType") or "-"
    m = re.search(r"(\d+x)", (c or {}).get("rateLimitTier") or "")
    return f"{p} {m.group(1)}" if m else p


def when(s):
    try:
        return datetime.datetime.fromisoformat(s.replace("Z", "+00:00")).timestamp()
    except Exception:
        return None


def limits(u):
    out = []
    for l in u.get("limits") or []:
        kind = l.get("kind") or ""
        name = {"session": "5-hour", "five_hour": "5-hour", "weekly_all": "week"}.get(kind, kind.replace("_", " "))
        model = (((l.get("scope") or {}).get("model")) or {}).get("display_name")
        if kind == "weekly_scoped" and model:
            name = "week · " + model
        out.append({"name": name, "used": float(l.get("percent") or 0), "resets": when(l.get("resets_at") or "")})
    names = {x["name"] for x in out}
    for key, name in (("five_hour", "5-hour"), ("seven_day", "week"), ("seven_day_opus", "week · Opus"), ("seven_day_sonnet", "week · Sonnet")):
        w = u.get(key)
        if isinstance(w, dict) and name not in names and w.get("utilization") is not None:
            out.append({"name": name, "used": float(w["utilization"]), "resets": when(w.get("resets_at") or "")})
    order = {"5-hour": 0, "week": 1}
    return sorted(out, key=lambda x: order.get(x["name"], 2))


def who(c):
    """The address a login belongs to, asked of Anthropic once per token and written down; "" when it cannot be told now."""
    home, at = os.environ.get("CCP_HOME_DIR") or "", c.get("accessToken") or ""
    if not home or not at:
        return ""
    fp, p, known = hashlib.sha256(at.encode()).hexdigest()[:16], os.path.join(home, "who"), []
    try:
        with open(p) as f:
            known = [k for k in (l.rstrip("\n").split("\t") for l in f) if len(k) == 3 and k[2].isdigit()]
    except Exception:
        pass
    for k in known:
        if k[0] == fp and (k[1] or time.time() - int(k[2]) < 600):   # no answer: not again for 10 minutes
            return k[1]
    req = urllib.request.Request(PROFILE_URL, headers={"Authorization": "Bearer " + at, "anthropic-beta": "oauth-2025-04-20",
                                                       "User-Agent": "ccp/" + os.environ.get("CCP_VERSION", "")})
    try:
        with urllib.request.urlopen(req, timeout=10) as f:
            a = json.load(f).get("account") or {}
        e = a.get("email") or a.get("email_address") or ""
    except Exception:
        e = ""
    try:
        tmp = p + f".{os.getpid()}"
        with open(tmp, "w") as f:
            f.writelines("\t".join(k) + "\n" for k in [k for k in known if k[0] != fp][-19:] + [[fp, e, str(int(time.time()))]])
        os.replace(tmp, p)
    except Exception:
        pass
    return e


def mail(row):   # the address a row goes by
    if row["id"] != "default":
        return email(row["dir"])
    return kept_email() if SLOT != "default" else own_email(row["dir"])


def fetch(row, ask=True):
    c = creds(row)
    aside = SLOT != "default" and row["id"] == "default"
    r = {"n": int(row["n"]), "id": row["id"], "label": row["label"], "email": kept_email() if aside else (own_email(row["dir"]) if row["id"] == "default" else email(row["dir"])), "plan": plan(c),
         "limits": [], "error": None,
         "lendable": bool((c or {}).get("refreshToken"))}   # its login can go in ~/.claude (or come back there)
    if not c or not c.get("accessToken"):
        r["error"] = "not logged in"
        return r
    if c.get("expiresAt") and c["expiresAt"] / 1000 < time.time():
        r["error"] = "kept aside; numbers when it is back in use" if aside else f"needs renewal: open #{row['n']} once (ccp run -p {row['n']})"
        return r
    if not ask:   # not asked this round: ccp watch uses its last good numbers
        r["cached"] = True
        return r
    if row["id"] == SLOT:   # the login in ~/.claude: a session still on another account may have renewed that account's login into it
        e = who(c)
        other = next((x for x in ROWS if x["id"] != row["id"] and mail(x).lower() == e.lower()), None) if e else None
        if other:   # its numbers would be the other account's
            r["error"] = f"holds #{other['n']}'s login ({e}); sign in again: ccp login {row['n']}"
            return r
        if e and row["id"] == "default":   # ~/.claude.json may name an earlier account for a day
            r["email"] = e
    req = urllib.request.Request(URL, headers={"Authorization": "Bearer " + c["accessToken"], "anthropic-beta": "oauth-2025-04-20",
                                               "User-Agent": "ccp/" + os.environ.get("CCP_VERSION", "")})
    try:
        with urllib.request.urlopen(req, timeout=15) as f:
            r["limits"] = limits(json.load(f))
    except urllib.error.HTTPError as e:
        r["error"] = {401: f"needs renewal: open #{row['n']} once (ccp run -p {row['n']})", 429: "asked too often; next refresh"}.get(e.code, f"usage unavailable (HTTP {e.code})")
        ra = (e.headers.get("Retry-After") if e.headers else None) or ""
        if e.code == 429 and ra.isdigit():   # until then it answers nothing: asking again is for nothing
            r["wait"] = min(int(ra), 3600)
            r["error"] = f"asked too often; again in {ago(r['wait'])}"
    except Exception:
        r["error"] = "offline or usage unavailable"
    return r


RETRY_WAIT = float(os.environ.get("CCP_RETRY_WAIT") or 3)   # seconds before ccp watch asks the account in use again
HIT = os.environ.get("CCP_LIMIT_HIT") == "1"                 # a session just hit a limit (ccp limit-hit started this check)


EXPIRED = ("needs renewal", "sign-in expired")   # an access token that ran out (older ccp wrote the second)
IDLE_EVERY = float(os.environ.get("CCP_IDLE_EVERY") or 300)   # seconds between asking about an account that is not in use (0: every round)
GONE_WAIT = float(os.environ.get("CCP_GONE_WAIT") or 900)   # seconds an account whose login is gone is left in use after someone went back to it by hand


def fetch_retry(row, tries=2):
    """The account in use is the one that matters: a passing 'asked too often' must not hide that it is full."""
    r = fetch(row)
    for _ in range(tries - 1):
        if not (r["error"] or "").startswith(("asked too often", "usage unavailable", "offline")) or r.get("wait", 0) > RETRY_WAIT:
            break
        time.sleep(RETRY_WAIT)
        r = fetch(row)
    return r


def cached_limits(line):
    """The limits in the last good line of an account, as fetch() gives them; a window that has reset since reads 0."""
    f = line.rstrip("\n").split("\t")
    out = []
    for part in (f[2].split() if len(f) > 2 else []):
        key, _, rest = part.partition(":")
        used, _, resets = rest.partition(":")
        name = "5-hour" if key == "5h" else "week" if key == "wk" else "week · " + key[2:].replace("_", " ") if key.startswith("m.") else None
        try:
            used = float(used)
            reset = int(resets) if resets.isdigit() and int(resets) > 0 else None
        except ValueError:
            continue
        if name:
            out.append({"name": name, "used": 0.0 if reset and reset < time.time() else used, "resets": reset})
    return out


def ago(sec):
    if sec is None:
        return ""
    sec = max(0, int(sec))
    d, h, m = sec // 86400, sec % 86400 // 3600, sec % 3600 // 60
    return f"{d}d {h}h" if d else (f"{h}h {m:02d}m" if h else f"{m}m")


def paint(s, used):
    if not COLOR:
        return s
    c = "32" if used < 60 else ("33" if used < 85 else "31")
    return f"\033[{c}m{s}\033[0m"


def lines(results, fetched_at):
    width = shutil.get_terminal_size((110, 30)).columns
    barw = max(10, min(24, width - 92))
    now = time.time()
    out = [f"  {'#':<3} {'ACCOUNT':<30} {'PLAN':<10} {'LIMIT':<14} {'USED':<{barw + 6}} {'LEFT':>5}  RESETS"]
    for r in results:
        mark = "*" if r["id"] == os.environ.get("CCP_HERE") else " "
        head = f"{mark} {r['n']:<3} {r['email'][:30]:<30} {r['plan'][:10]:<10} "
        if r["error"] or not r["limits"]:
            out.append(head + (r["error"] or "no limits reported"))
            continue
        for i, l in enumerate(r["limits"]):
            fill = int(round(barw * min(l["used"], 100) / 100))
            bar = paint("█" * fill, l["used"]) + "░" * (barw - fill)
            left = f"{max(0, 100 - l['used']):.0f}%"
            reset = f"in {ago(l['resets'] - now)}" if l["resets"] else ""
            out.append((head if i == 0 else " " * len(head)) + f"{l['name'][:14]:<14} {bar} {l['used']:>3.0f}%  {left:>5}  {reset}")
    out.append("")
    out.append(f"usage as of {time.strftime('%H:%M:%S', time.localtime(fetched_at))} · * = the account claude uses here")
    return out


def top():
    import termios, tty
    fd = sys.stdin.fileno()
    old = termios.tcgetattr(fd)
    tty.setcbreak(fd)
    sys.stdout.write("\033[?25l")
    results, last = [], 0.0
    try:
        while True:
            if time.time() - last >= EVERY:
                results, last = [fetch(r) for r in ROWS], time.time()
            head = f"ccp {os.environ.get('CCP_VERSION', '')} · usage per account · {time.strftime('%H:%M:%S')} · refresh {EVERY}s (next in {max(0, int(EVERY - (time.time() - last)))}s) · r refresh · q quit"
            sys.stdout.write("\033[H\033[2J" + "\n".join([head, ""] + lines(results, last)) + "\n")
            sys.stdout.flush()
            if select.select([sys.stdin], [], [], 1)[0]:
                k = sys.stdin.read(1)
                if k in ("q", "Q", "\x1b"):
                    break
                if k in ("r", "R"):
                    last = 0.0
    except KeyboardInterrupt:
        pass
    finally:
        termios.tcsetattr(fd, termios.TCSADRAIN, old)
        sys.stdout.write("\033[?25h")


def watch():
    """One check for `ccp watch`: list full accounts, move the default off a full one, and back when it has room."""
    home, at = os.environ["CCP_HOME_DIR"], float(os.environ.get("CCP_AT") or 99)
    now = time.time()

    def path(name):
        return os.path.join(home, name)

    def read(name):
        try:
            with open(path(name)) as f:
                return f.read().strip()
        except Exception:
            return ""

    def write(name, text):
        tmp = path(name) + f".{os.getpid()}"
        with open(tmp, "w") as f:
            f.write(text)
        os.replace(tmp, path(name))

    def remove(name):
        try:
            os.remove(path(name))
        except FileNotFoundError:
            pass

    def blocking(r, level=None):   # the 5-hour or week limit that stops this account, the one that frees up last
        lv = at if level is None else level
        hit = [l for l in (r.get("live") or [] if r["error"] else r["limits"]) if l["name"] in ("5-hour", "week") and l["used"] >= lv]
        return max(hit, key=lambda l: l["resets"] or 0) if hit else None

    before, prev = {}, {}   # the last line per account that had numbers (a passing hiccup keeps them), and the last line at all
    for line in read("seen").splitlines():
        f = line.split("\t")
        prev[f[0]] = line + "\n"
        if len(f) >= 3 and f[2]:
            before[f[0]] = line + "\n"
    newer = set()   # accounts whose numbers Claude Code's status line gave after the last read here
    for i, (keys, at_) in live_read(path("live")).items():
        f = (prev.get(i, i).rstrip("\n").split("\t") + ["", "", "", ""])[:4]
        if at_ > (int(f[3]) if f[3].isdigit() else 0):
            newer.add(i)
            keys = live_merge(f[2], keys)
            text = ", ".join(f"{l['name']} {l['used']:.0f}%" for l in cached_limits(f"{i}\t\t{keys}") if l["name"] in ("5-hour", "week"))
            before[i] = f"{i}\t{text}\t{keys}\t{at_}\n"
    asked = {}   # per account not in use: when to ask again, and the pause 'asked too often' set (0 when it answered)
    for line in read("asked").splitlines():
        f = line.split("\t")
        try:
            asked[f[0]] = (float(f[1]), int(f[2]))
        except (IndexError, ValueError):
            pass

    in_use = SLOT if any(r["id"] == SLOT for r in ROWS) else "default"
    cur_row = next(r for r in ROWS if r["id"] == in_use)
    rest = IDLE_EVERY > 0 and not HIT and asked.get(in_use, (0.0, 0))[1] > 0 and now < asked[in_use][0]   # asking again at once keeps it blocked
    by = {in_use: fetch(cur_row, ask=False) if rest else fetch_retry(cur_row)}   # every round: it is the one that switches
    if by[in_use].pop("cached", False):   # as if it had just said so again
        by[in_use]["error"] = f"asked too often; again in {ago(asked[in_use][0] - now)}"
    if in_use in newer and (by[in_use]["error"] or "").startswith(("asked too often", "usage unavailable", "offline")):
        by[in_use]["live"] = cached_limits(before[in_use])   # what Claude Code itself was told: enough to see that it is full
    urgent = HIT or blocking(by[in_use]) is not None   # about to hand over: the account it hands over to needs today's numbers

    def may_ask(i):   # an account not in use is asked every IDLE_EVERY seconds, or after the pause 'asked too often' set
        nxt, pause = asked.get(i, (0.0, 0))
        return IDLE_EVERY <= 0 or now >= nxt or (urgent and pause == 0)

    for row in ROWS:
        if row["id"] in by:
            continue
        i = row["id"]
        r = fetch(row, ask=may_ask(i))
        if r.get("cached"):
            if i in before:
                r["limits"] = cached_limits(before[i])
            elif i in prev:   # no numbers were ever read for it: what it said last (asked too often, sign-in expired) stands
                r["error"] = prev[i].split("\t")[1]
            else:
                r = fetch(row)   # never seen: ask now
        by[i] = r
    results = [by[r["id"]] for r in ROWS]

    full = {r["id"]: blocking(r) for r in results if blocking(r)}
    write("full", "".join(f"{i}\t{l['name']}\t{l['used']:.0f}\t{int(l['resets'] or 0)}\n" for i, l in full.items()))

    def transient(r):
        return r["error"] and not r["error"].startswith(("not logged in", "holds #") + EXPIRED)

    def seen(r):   # id, what a person reads (ccp service status), name:used:resets for the status line, when it was read, a note
        i = r["id"]
        if r.get("cached"):
            return before.get(i) or prev[i]
        old = before.get(i, "").rstrip("\n").split("\t")
        if r["error"] and i in before and (transient(r) or r["error"].startswith(EXPIRED)):
            note = "expired" if r["error"].startswith(EXPIRED) else "aside" if r["error"].startswith("kept aside") else ""   # the numbers stay, the status line says why they are old
            return "\t".join(old[0:3] + [old[3] if len(old) > 3 else ""] + ([note] if note else [])) + "\n"
        if r["error"] and r["error"].startswith(EXPIRED):
            return f"{i}\t{r['error']}\t\t\texpired\n"
        ls = [l for l in r["limits"] if l["name"] in ("5-hour", "week")]
        ms = [l for l in r["limits"] if l["name"].startswith("week · ")]   # a model's own weekly limit (Fable)

        def key(l):
            return "5h" if l["name"] == "5-hour" else "wk" if l["name"] == "week" else "m." + l["name"][7:].replace(" ", "_")
        text = r["error"] or ", ".join(f"{l['name']} {l['used']:.0f}%" for l in ls) or "no limits reported"
        keys = " ".join(f"{key(l)}:{l['used']:.0f}:{int(l['resets'] or 0)}" for l in ls + ms)
        return f"{i}\t{text}\t{keys}" + ("" if r["error"] else f"\t{int(now)}") + "\n"
    write("seen", "".join(seen(r) for r in results))   # what this check saw

    def name(i):
        r = by[i]
        return f"#{r['n']} {r['email']}" if r["email"] != "-" else r["label"]

    for r in results:   # an account not in use that says 'asked too often' waits twice as long each time, up to 10 min; the others go on
        i, err = r["id"], r["error"] or ""
        if r.get("cached") or (i == in_use and rest):
            continue
        if i == in_use and not err.startswith("asked too often"):   # asked every round, unless it was told to wait
            asked[i] = (now, 0)
            continue
        if err.startswith(("asked too often", "usage unavailable", "offline")):
            pause = max(min(300 if i == in_use else 600, max(asked.get(i, (0.0, 0))[1], 60) * 2), r.get("wait", 0))
            why = "the usage endpoint says asked too often" if err.startswith("asked") else err
            print(time.strftime("%Y-%m-%d %H:%M:%S ") + f"{name(i)}: {why}; asking about it again in {pause}s", flush=True)
        else:
            pause = 0
        asked[i] = (now + (pause or IDLE_EVERY), pause)
    write("asked", "".join(f"{i}\t{int(nxt)}\t{p}\n" for i, (nxt, p) in asked.items() if i in by))

    bench = {}   # an account ccp moved off because it was full: while it cannot be asked, not lent again before that limit resets
    for line in read("benched").splitlines():
        f = line.split("\t")
        try:
            if f[0] in by and float(f[1]) > now:
                bench[f[0]] = float(f[1])
        except (IndexError, ValueError):
            pass

    def frees(l):
        return f", free in {ago(l['resets'] - time.time())}" if l["resets"] else ""

    def last_used(i):   # it cannot be asked now: its last good numbers, the fullest 5-hour or week limit that has not reset since
        f = before.get(i, "").rstrip("\n").split("\t")   # None when never seen
        if len(f) < 3 or not f[2]:
            return None
        top = 0.0
        for part in f[2].split():
            key, _, rest = part.partition(":")
            used, _, resets = rest.partition(":")
            if key in ("5h", "wk"):
                try:
                    if not (resets.isdigit() and 0 < int(resets) < time.time()):
                        top = max(top, float(used))
                except ValueError:
                    pass
        return top

    def last_room(i):   # by its last good numbers it has room; a try when never seen
        u = last_used(i)
        return u is None or u < at

    def room(r, unknown_ok):   # its login can take over in ~/.claude
        if r["id"] in full or not r["lendable"]:
            return False
        if not r["error"]:
            return True   # fresh numbers under the limit: it freed up, benched or not
        if r["id"] in bench:
            return False   # moved off it because it was full, and nothing says that has changed
        if r["error"].startswith(EXPIRED):
            return unknown_ok and last_room(r["id"])   # Claude Code renews it when it starts; not when it was full when last read
        return unknown_ok and transient(r) and last_room(r["id"])

    def tell(msg):
        print(time.strftime("%Y-%m-%d %H:%M:%S ") + msg, flush=True)
        if os.environ.get("CCP_NO_NOTIFY"):
            return
        try:
            if sys.platform == "darwin":
                subprocess.run(["osascript", "-e", "on run argv", "-e", 'display notification (item 1 of argv) with title "ccp"',
                                "-e", "end run", msg], capture_output=True, timeout=10)
            elif shutil.which("notify-send"):
                subprocess.run(["notify-send", "ccp", msg], capture_output=True, timeout=10)
        except Exception:
            pass

    def use(i):   # ccp watch puts that account's login in ~/.claude (swap_login) after this check
        write("want", i + "\n")

    cur = SLOT if SLOT in by else "default"
    if HIT and cur not in full and by[cur]["error"]:   # a session just hit a limit. Numbers that say the account in use has room
        lu = last_used(cur)   # win: the session may still hold an older token (the account ccp left, or the one Claude Code's daemon
        if lu is None or lu >= min(at, 95):   # read when it started). It cannot be asked now: the limit error is the evidence,
            full[cur] = {"name": "5-hour", "used": 100.0, "resets": None}   # unless its last numbers were low
    moved, _, mfree = read("moved").partition("\t")   # the account it first switched from, and when that one frees up
    gone, _, gone_at = read("gone").strip().partition("\t")   # the account whose login was found gone, and when ccp acted on it
    if by[cur]["error"] == "not logged in":   # signed out, or its login reached its time limit and Claude Code could not renew it
        if gone != cur or not gone_at.isdigit() or now - int(gone_at) > GONE_WAIT:   # going back to it by hand is left alone for a while: time to sign in
            write("gone", f"{cur}\t{int(now)}\n")
            again = f"sign in again: ccp use {by[cur]['n']}, then claude auth login"
            there = [r for r in results if r["id"] != cur and r["lendable"] and r["error"] != "not logged in"]
            to = next((r["id"] for r in there if room(r, True)), there[0]["id"] if there else None)   # one with room first
            if to:   # even a full one: it answers until its limit, a login that is gone answers nothing
                use(to)
                if to == moved:
                    remove("moved")
                tell(f"{name(cur)}'s login is gone ({again}). Claude Code now uses {name(to)}'s login; sessions stay where they are.")
            elif gone != cur:
                tell(f"{name(cur)}'s login is gone and no other account is signed in ({again}).")
        return
    if gone and (gone not in by or by[gone]["error"] != "not logged in"):
        remove("gone")
    if cur in full:
        l = full[cur]
        to = next((r["id"] for r in results if r["id"] != cur and room(r, True)), None)
        if to:
            use(to)
            bench[cur] = l["resets"] or now + 3600   # not back on it before it frees up, even when a read then fails
            write("benched", "".join(f"{i}\t{int(u)}\n" for i, u in bench.items()))
            if to == moved:   # back on the account it first switched from
                remove("moved")
            elif moved not in by:   # remember the first one, to go back to it
                write("moved", f"{cur}\t{int(l['resets'] or 0)}\n")
            remove("stuck")
            tell(f"{name(cur)} is at {l['used']:.0f}% of its {l['name']} limit{frees(l)}. Claude Code now uses {name(to)}'s login; sessions stay where they are.")
        elif not os.path.exists(path("stuck")):
            write("stuck", cur + "\n")
            tell(f"Every account is full. {name(cur)} is at {l['used']:.0f}% of its {l['name']} limit{frees(l)}.")
        return
    remove("stuck")
    if moved and moved not in by:
        remove("moved")
    elif moved and moved != cur and (room(by[moved], False) or (by[moved]["lendable"] and by[moved]["error"] and mfree.isdigit()
                                                                and 0 < int(mfree) < time.time())):   # kept aside: its limit reset
        use(moved)
        remove("moved")
        tell(f"{name(moved)} has room again. Claude Code uses its login again; sessions stay where they are.")
    elif moved == cur:
        remove("moved")


if MODE == "watch":
    watch()
elif MODE == "json":
    json.dump([fetch(r) for r in ROWS], sys.stdout, indent=2)
    print()
elif MODE == "top" and sys.stdin.isatty() and sys.stdout.isatty():
    top()
else:
    print("\n".join(lines([fetch(r) for r in ROWS], time.time())))
PY

cmd_init() {   # eval "$(ccp init zsh)" in ~/.zshrc (or bash): plain `claude` picks the profile
  case "${1:-}" in
    zsh|bash|"") cat <<'EOF'
claude() { command ccp run -- "$@"; }
EOF
    ;;
    *) die "init: zsh or bash" ;;
  esac
}

self_path() {   # where this ccp lives; a Homebrew link stays a link, so upgrades keep working
  echo "$(cd "$(dirname "$0")" && pwd -P)/$(basename "$0")"
}

setup_shell() {   # setup_shell <ccp>: the shell start-up file runs `ccp init`, so plain `claude` goes through ccp
  local me="$1" sh rc
  sh="$(basename "${SHELL:-}")"
  case "$sh" in
    zsh) rc="$HOME/.zshrc" ;;
    bash) rc="$HOME/.bashrc"; [ "$(uname -s)" = Darwin ] && rc="$HOME/.bash_profile" ;;
    *) say "· shell: $sh is not zsh or bash; add  eval \"\$(ccp init bash)\"  yourself"; return 0 ;;
  esac
  if grep -q '# >>> ccp >>>' "$rc" 2>/dev/null || grep -q 'ccp init' "$rc" 2>/dev/null; then say "✓ shell: $rc already runs ccp init"; return 0; fi
  {
    printf '\n# >>> ccp >>>  plain `claude` follows ccp (accounts, switching); `ccp setup --undo` removes this\n'
    command -v ccp >/dev/null 2>&1 || printf 'export PATH="%s:$PATH"\n' "$(dirname "$me")"
    printf 'eval "$(%s init %s)"\n' "$me" "$sh"
    printf '# <<< ccp <<<\n'
  } >> "$rc"
  say "✓ shell: $rc runs ccp init (new terminals)"
}

statusline_edit() {   # statusline_edit on <command> <seconds> | off | state: the status line in ~/.claude/settings.json. ccp
                      # changes only its own (a command with "ccp prompt"), never yours. on, off: exit 0 changed, 3 nothing to
                      # change, 1 not valid JSON. state: "on<TAB>seconds" (empty: no timer), "off<TAB>" or "yours<TAB>command"
  python3 - "$BASE/settings.json" "$@" <<'PY'
import json, os, sys
path, what = sys.argv[1], sys.argv[2]
try:
    with open(path) as f:
        s = json.load(f)
except FileNotFoundError:
    s = {}
except Exception:
    print("· status line: " + path + " is not valid JSON; left alone")
    sys.exit(1)
line = s.get("statusLine") or {}
cur = line.get("command", "")
mine = "ccp prompt" in cur
if what == "state":
    print(("on\t" + str(line.get("refreshInterval", ""))) if mine else ("yours\t" + cur) if cur else "off\t")
    sys.exit(0)
if cur and not mine:
    print("· status line: yours stays (" + cur + ")" + ("; add $(ccp prompt --usage) to it if you like" if what == "on" else ""))
    sys.exit(3)
if what == "on":
    # refreshInterval: Claude Code runs the command again every N seconds, not only when the conversation changes, so an
    # idle session shows what ccp service saw last
    cmd, every = sys.argv[3], int(sys.argv[4])
    if cur == cmd and line.get("refreshInterval") == every:
        print("✓ status line: already shows every account's limits, redrawn every %ds" % every)
        sys.exit(3)
    s["statusLine"] = dict(line, type="command", command=cmd, refreshInterval=every)
    done = "✓ status line: every account's limits under the prompt, redrawn every %ds" % every
elif mine:
    del s["statusLine"]
    done = "✓ status line: removed"
else:
    print("✓ status line: already off")
    sys.exit(3)
tmp = path + ".ccp-tmp"
with open(tmp, "w") as f:
    json.dump(s, f, indent=2, ensure_ascii=False)
    f.write("\n")
os.replace(tmp, path)
print(done)
PY
}

setup_statusline() {   # setup_statusline <ccp>: every account's limits under Claude Code's prompt, unless ccp statusline off;
                       # redrawn as often as ccp service checks (--every, 60 s). ccp prompt --usage reads only ~/.claude-profiles
                       # (seen), never the usage endpoint, so running it on a timer in every session costs no requests
  local me="$1" every
  if [ "$(conf statusline)" = off ]; then say "· status line: off, as you set it (ccp statusline on)"; return 3; fi
  case "$me" in "$HOME"/.claude*/plugins/*) me=ccp ;; esac   # a plugin's copy moves with each update
  every="$(auto_get every)"; case "$every" in ""|*[!0-9]*) every=60 ;; esac
  statusline_edit on "$me prompt --usage" "$every"
}

hook_edit() {   # hook_edit on <command> | off | state: ccp's StopFailure hook in ~/.claude/settings.json (a command with "ccp limit-hit";
                # yours stay). Claude Code runs it when a turn ends on a usage limit, so ccp switches at once instead of at the next
                # check. on, off: exit 0 changed, 3 nothing to change, 1 not valid JSON. state: on or off
  python3 - "$BASE/settings.json" "$@" <<'PY'
import json, os, sys
path, what = sys.argv[1], sys.argv[2]
try:
    with open(path) as f:
        s = json.load(f)
except FileNotFoundError:
    s = {}
except Exception:
    print("· limit hook: " + path + " is not valid JSON; left alone")
    sys.exit(1)
hooks = s.get("hooks") if isinstance(s.get("hooks"), dict) else {}
groups = hooks.get("StopFailure") if isinstance(hooks.get("StopFailure"), list) else []


def mine(g):
    return isinstance(g, dict) and any(isinstance(h, dict) and "ccp limit-hit" in (h.get("command") or "") for h in (g.get("hooks") or []))


have = [g for g in groups if mine(g)]
if what == "state":
    print("on" if have else "off")
    sys.exit(0)
if what == "on":
    want = {"matcher": "rate_limit", "hooks": [{"type": "command", "command": sys.argv[3]}]}
    if have == [want]:
        print("✓ limit hook: already in; a session that hits a usage limit makes ccp switch at once")
        sys.exit(3)
    groups = [g for g in groups if not mine(g)] + [want]
    done = "✓ limit hook: a session that hits a usage limit makes ccp switch at once (sessions read settings.json again)"
elif have:
    groups = [g for g in groups if not mine(g)]
    done = "✓ limit hook: removed"
else:
    print("✓ limit hook: already off")
    sys.exit(3)
if groups:
    hooks["StopFailure"] = groups
else:
    hooks.pop("StopFailure", None)
if hooks:
    s["hooks"] = hooks
else:
    s.pop("hooks", None)
tmp = path + ".ccp-tmp"
with open(tmp, "w") as f:
    json.dump(s, f, indent=2, ensure_ascii=False)
    f.write("\n")
os.replace(tmp, path)
print(done)
PY
}

setup_hook() {   # setup_hook <ccp>: Claude Code's StopFailure hook (rate_limit) runs `ccp limit-hit`, unless ccp config hook off
  local me="$1"
  if [ "$(conf hook)" = off ]; then say "· limit hook: off, as you set it (ccp config hook on)"; return 3; fi
  case "$me" in "$HOME"/.claude*/plugins/*) me=ccp ;; esac   # a plugin's copy moves with each update
  hook_edit on "$me limit-hit"
}

cmd_statusline() {   # ccp statusline [on|off|status]: every account's limits under Claude Code's prompt, or not. The choice is
                     # remembered (ccp config statusline), so ccp setup leaves the status line out once you turned it off
  local st v rc
  command -v python3 >/dev/null 2>&1 || die "statusline needs python3"
  case "${1:-status}" in
    on) set_conf statusline on; setup_statusline "$(self_path)"; rc=$? ;;
    off) set_conf statusline off; statusline_edit off; rc=$?
      say "ccp setup leaves it out from now on (ccp statusline on puts it back)" ;;
    status)
      st="$(statusline_edit state)" || { say "$st"; return 1; }
      v="$(printf '%s\n' "$st" | cut -f2-)"
      case "$st" in
        on*) if [ -n "$v" ]; then v="redrawn every ${v}s"; else v="redrawn only when the conversation changes (ccp statusline on adds a timer)"; fi
          say "status line: on, every account's limits under Claude Code's prompt, $v" ;;
        off*) say "status line: off (ccp statusline on)" ;;
        *) say "status line: yours ($v); ccp leaves it alone" ;;
      esac
      [ "$(conf statusline)" = on ] || say "ccp setup leaves it out: you turned it off"
      return 0 ;;
    *) die "usage: ccp statusline [on|off|status]" ;;
  esac
  # Claude Code watches its settings files and reloads them on change; a new statusLine command runs at once (its docs)
  [ "$rc" = 0 ] && say "takes effect when Claude Code reads settings.json again: running sessions reload it on their own when it changes, new ones read it at start"
  [ "$rc" != 1 ]
}

setup_plugin() {   # the Claude Code plugin: /ccp:switch, /ccp:usage
  local c src="${CCP_PLUGIN_SOURCE:-yuna-studio/claude-profiles}"
  c="$(real_claude 2>/dev/null)" || { say "· plugin: Claude Code not found"; return 0; }
  if "$c" plugin list 2>/dev/null | grep -q 'ccp@claude-profiles'; then say "✓ plugin: ccp is installed"; return 0; fi
  "$c" plugin marketplace list 2>/dev/null | grep -q 'claude-profiles' || "$c" plugin marketplace add "$src" >/dev/null 2>&1 \
    || { say "· plugin: could not add the marketplace $src"; return 0; }
  if "$c" plugin install ccp@claude-profiles >/dev/null 2>&1; then say "✓ plugin: ccp installed (new Claude Code sessions)"
  else say "· plugin: install failed; try  claude plugin install ccp@claude-profiles"; fi
}

setup_undo() {   # ccp setup --undo: take out what setup put in (the plugin and your profiles stay)
  local rc
  for rc in "$HOME/.zshrc" "$HOME/.bashrc" "$HOME/.bash_profile"; do
    [ -f "$rc" ] && grep -q '# >>> ccp >>>' "$rc" || continue
    awk '/^# >>> ccp >>>/{skip=1} !skip{print} /^# <<< ccp <<</{skip=0}' "$rc" > "$rc.ccp-tmp" && mv "$rc.ccp-tmp" "$rc"
    say "✓ shell: removed from $rc"
  done
  local line; line="$(statusline_edit off)" && say "$line"   # only when there was one of ccp's to take out
  local hk; hk="$(hook_edit off)" && say "$hk"
  [ -f "${CCP_AGENTS_DIR:-$HOME/Library/LaunchAgents}/$AGENT.plist" ] && cmd_service stop >/dev/null && say "✓ service: stopped"
  return 0
}

cmd_setup() {   # ccp setup [--undo] [--no-shell] [--no-statusline] [--no-plugin] [--no-service]: everything, once per computer
  local shell=1 line=1 plugin=1 service=1 me
  while [ $# -gt 0 ]; do
    case "$1" in
      --undo) setup_undo; return ;;
      --no-shell) shell=0 ;;
      --no-statusline) line=0 ;;
      --no-plugin) plugin=0 ;;
      --no-service) service=0 ;;
      *) die "usage: ccp setup [--undo] [--no-shell] [--no-statusline] [--no-plugin] [--no-service]" ;;
    esac
    shift
  done
  command -v python3 >/dev/null 2>&1 || die "setup needs python3"
  me="$(self_path)"
  [ "$shell" = 1 ] && setup_shell "$me"
  [ "$line" = 1 ] && setup_statusline "$me"
  [ "$plugin" = 1 ] && setup_plugin
  if [ "$service" = 1 ]; then
    if [ "$(uname -s)" = Darwin ] || [ -n "${CCP_LAUNCHCTL:-}" ]; then cmd_service start >/dev/null && say "✓ service: running (ccp service status)"
    else say "· service: macOS only; keep 'ccp watch' running (systemd --user, tmux)"; fi
  fi
  say ""
  say "next: ccp add (sign in another account once) · open a new terminal · ccp ls"
}

status_line() {   # status_line <id of this session>: a column per account, a row per limit (bar, percent, time to reset),
                  # as ccp watch last saw them
  local fresh=0 ko=0
  [ -n "$(find "$CCP_HOME/seen" -mmin -15 2>/dev/null)" ] && fresh=1
  case "${CCP_LANG:-${LC_ALL:-${LANG:-}}}" in ko*) ko=1 ;; esac
  CCP_ROWS="$(usage_rows </dev/null)" CCP_THIS="${1:-}" CCP_FRESH="$fresh" CCP_SEEN="$CCP_HOME/seen" CCP_KO="$ko" python3 -c "$LIVE_PY$STATUS_PY"
}

IFS= read -r -d '' STATUS_PY <<'PY' || true
import json, os, re, select, sys, time, unicodedata

ROWS = [dict(zip(("n", "id", "dir", "label"), l.split("\t"))) for l in os.environ.get("CCP_ROWS", "").splitlines() if l]
THIS, KO, COLOR = os.environ.get("CCP_THIS", ""), os.environ.get("CCP_KO") == "1", not os.environ.get("NO_COLOR")
W = ({"this": "이 세션", "wait": "확인 중", "out": "로그인 필요", "expired": "갱신 필요", "busy": "조회 막힘", "aside": "보관 중", "mixed": "다른 계정 로그인"} if KO else
     {"this": "this session", "wait": "checking", "out": "signed out", "expired": "needs renewal", "busy": "rate limited", "aside": "kept aside", "mixed": "another account's login"})
OLD = 120   # seconds: numbers older than this say how old they are
NOW = time.time()
SEEN = {}
if os.environ.get("CCP_FRESH") == "1":
    try:
        for line in open(os.environ["CCP_SEEN"]):
            f = line.rstrip("\n").split("\t")
            if f[0]:
                SEEN[f[0]] = tuple((f[1:] + ["", "", "", ""])[:4])   # what a person reads, the numbers, when they were read, a note
    except OSError:
        pass
LIVE_AT = os.path.join(os.path.dirname(os.environ["CCP_SEEN"]), "live")
LIVE = live_read(LIVE_AT)
IDS = [r["id"] for r in ROWS]


def given():   # what Claude Code writes to its status line: this session's own 5-hour and week limits, and when it last worked
    buf, end = b"", time.time() + 0.5
    try:
        if sys.stdin is None or sys.stdin.isatty():
            return "", 0
        while time.time() < end:
            if select.select([0], [], [], 0.1)[0]:
                part = os.read(0, 65536)
                if not part:
                    break
                buf += part
        d = json.loads(buf.decode())
        rl = d.get("rate_limits") or {}
        keys = [f"{k}:{float(rl[n]['used_percentage']):.0f}:{int(rl[n]['resets_at'])}" for k, n in (("5h", "five_hour"), ("wk", "seven_day")) if rl.get(n)]
        return " ".join(keys), int(os.stat(d["transcript_path"]).st_mtime) if keys else 0
    except Exception:
        return "", 0


def last(i):   # its limits as last known, and when: what ccp watch read, with a newer status line's laid over
    _, keys, asof, _ = SEEN.get(i, ("", "", "", ""))
    at = int(asof) if asof.isdigit() else 0
    lk, lat = LIVE.get(i, ("", 0))
    return (live_merge(keys, lk), lat) if lat > at else (keys, at)


def week(keys):   # when its week resets: what tells one account's numbers from another's
    return next((int(t.split(":")[2]) for t in keys.split() if t.startswith("wk:") and t.count(":") == 2 and t.split(":")[2].isdigit()), 0)


def whose(wk):   # a session may still hold the login ccp left: its numbers go to the account whose week they are, or to none
    known = {i: week(last(i)[0]) for i in IDS}
    same = [i for i in IDS if known[i] and abs(known[i] - wk) <= 300]
    if same:
        return same[0] if len(same) == 1 else None
    others = [i for i in IDS if i != THIS and SEEN.get(i, ("",))[0] != "not logged in"]
    if THIS in IDS and all(known[i] > NOW for i in others) and known[THIS] < wk:
        return THIS   # no other account's week, and those are all known
    return None


def take():
    keys, at = given()
    wk = week(keys)
    i = whose(wk) if wk > NOW else None
    if not i:
        return
    had, when = last(i)
    if at <= when:   # older than what is known (a session that has been idle)
        return
    LIVE[i] = (live_merge(had, keys), at)
    try:
        tmp = f"{LIVE_AT}.{os.getpid()}"
        with open(tmp, "w") as f:
            f.writelines(f"{k}\t{v[0]}\t{v[1]}\n" for k, v in LIVE.items() if k in IDS)
        os.replace(tmp, LIVE_AT)
    except OSError:
        pass


if SEEN:
    take()


def paint(code, text):
    return f"\033[{code}m{text}\033[0m" if COLOR else text


def width(text):   # what the terminal shows: escapes take no room, Korean takes two
    text = re.sub(r"\033\[[0-9;]*m", "", text)
    return sum(0 if unicodedata.combining(ch) else 2 if unicodedata.east_asian_width(ch) in "WF" else 1 for ch in text)


def tone(used):   # soft green, orange, red
    return "38;5;167" if used >= 90 else "38;5;179" if used >= 70 else "38;5;108"


def bar(used, cells=10):   # eighths of a cell: 80 steps
    used = max(0.0, min(100.0, used))
    full, part = divmod(round(used / 100 * cells * 8), 8)
    filled = "█" * full + ("▏▎▍▌▋▊▉"[part - 1] if part else "")
    if not COLOR:
        return filled + "░" * (cells - len(filled))
    return f"\033[{tone(used)};48;5;237m{filled}{' ' * (cells - len(filled))}\033[0m"


def left(ts):   # 5d2h, 4h49m, 9m
    sec = max(0, int(ts - NOW))
    d, rest = divmod(sec, 86400)
    h, m = rest // 3600, rest % 3600 // 60
    return f"{d}d{h}h" if d else f"{h}h{m}m" if h else f"{m}m"


def parse(i):   # {"5h": (used, resets), "wk": …, "m.Fable": …} as ccp watch last saw it
    out = {}
    for tok in (last(i)[0] if SEEN else "").split():
        key, used, ts = (tok.split(":") + ["0", "0"])[:3]
        try:
            out[key] = (float(used or 0), int(ts) if ts.isdigit() else 0)
        except ValueError:
            pass
    return out


def label(key):
    return {"5h": "5h", "wk": "week"}.get(key, key[2:].replace("_", " ") if key.startswith("m.") else key)


data = {r["id"]: parse(r["id"]) for r in ROWS}
kinds = ["5h", "wk"] + sorted({k for d in data.values() for k in d if k.startswith("m.")})
kinds = [k for k in kinds if any(k in d for d in data.values())]   # one row per limit, the same row in every column
pad = max((len(label(k)) for k in kinds), default=4)


def old_text(sec):   # 4m ago, 1h20m ago
    m, h = int(sec) // 60 % 60, int(sec) // 3600
    return (f"{h}시간 {m}분 전" if h else f"{m}분 전") if KO else (f"{h}h{m:02d}m ago" if h else f"{m}m ago")


def again(i):   # when ccp asks about it next, once it was told to wait
    try:
        with open(os.path.join(os.path.dirname(os.environ["CCP_SEEN"]), "asked")) as f:
            for c in (l.rstrip("\n").split("\t") for l in f):
                if c[0] == i and int(c[2]) > 0 and float(c[1]) > NOW:
                    return f" · {left(float(c[1]))}" + (" 뒤" if KO else "")
    except (OSError, ValueError, IndexError):
        pass
    return ""


def column(row):
    n, i = row["n"], row["id"]
    name = f"#{n}" if i == "default" or i.startswith("acct-") else f"#{n} {i}"
    text, _, asof, note = SEEN.get(i, ("", "", "", ""))
    if SEEN and last(i)[1]:
        asof = str(last(i)[1])
    expired = note == "expired" or text.startswith(("needs renewal", "sign-in expired"))
    aside = note == "aside" or text.startswith("kept aside")   # #1's own login waits while ~/.claude holds another's
    tags = (([old_text(NOW - int(asof))] if asof.isdigit() and NOW - int(asof) >= OLD else []) + ([W["expired"]] if expired and data[i] else [])
            + ([W["aside"]] if aside and data[i] else []))
    lines = [(paint("1;7", f" ▶ {name} {W['this']} ") if i == THIS else paint("1", name)) + (paint("2", " · " + " · ".join(tags)) if tags else "")]
    d = data[i]
    if not d:
        if text == "not logged in":
            lines.append(paint("2", W["out"]))
        elif text.startswith("holds #"):   # its numbers would be the other account's
            lines.append(paint("38;5;179", W["mixed"]))
        elif aside:   # its token ran out while it waited and nothing was read before: numbers come back with it (ccp use 1)
            lines.append(paint("2", W["aside"]))
        elif expired:   # nothing was ever read, and it will not be until that account is opened once
            lines += [paint("38;5;179", W["expired"]), paint("2", f"ccp run -p {n}")]
        elif text.startswith(("asked too often", "offline", "usage unavailable")):
            lines.append(paint("2", W["busy"] + again(i)))
        elif SEEN or text:
            lines.append(paint("2", W["wait"]))
        return lines
    for k in kinds:
        if k not in d:
            lines.append([paint("2", f"{label(k):<{pad}} {'·' * 10}    -"), ""])
            continue
        used, ts = d[k]
        lines.append([f"{label(k):<{pad}} {bar(used)} {paint(tone(used), f'{used:>3.0f}%')}", paint("38;5;245", left(ts) if ts else "")])
    if expired:   # the numbers are the last ones read; this is how to get new ones
        lines.append(paint("2", f"ccp run -p {n}"))
    return lines


cols = [column(r) for r in ROWS]
for c in cols:   # time left lines up on the right of each column
    rows = [l for l in c if isinstance(l, list)]
    wl = max((width(l[0]) for l in rows), default=0)
    wr = max((width(l[1]) for l in rows), default=0)
    for k, l in enumerate(c):
        if isinstance(l, list):
            c[k] = l[0] + " " * (wl - width(l[0]) + 2) + " " * (wr - width(l[1])) + l[1]
widths = [max(width(l) for l in c) for c in cols]
sep = paint("38;5;240", "│")
out = []
for k in range(max(len(c) for c in cols)):
    cells = [(c[k] if k < len(c) else "") for c in cols]
    line = f"  {sep}  ".join(cell + " " * (w - width(cell)) for cell, w in zip(cells, widths)).rstrip()
    if line.startswith(" "):   # Claude Code drops the spaces a line starts with: a blank that is not a space keeps the columns
        line = "\u2800" + line[1:]
    out.append(line)
print("\n".join(out), end="")
PY

cmd_prompt() {   # ccp prompt [--usage]: inside Claude Code the account it runs on ("#2 work"), in a shell the one `claude` would use
                 # here; --usage lists every account with its limits, for Claude Code's status line
  local id="" inside=0
  if [ -n "${CCP_ACTIVE:-}" ]; then id="$(ref "$CCP_ACTIVE" 2>/dev/null)"; inside=1
  elif [ -n "${CLAUDECODE:-}" ]; then   # a Claude Code started without ccp: its config folder says which account
    inside=1
    case "${CLAUDE_CONFIG_DIR:-}" in "") id=default ;; "$CCP_HOME"/*) id="$(ref "$(basename "$CLAUDE_CONFIG_DIR")" 2>/dev/null)" ;; esac
  else id="$(resolve . 2>/dev/null | cut -f1)"; id="$(ref "$id" 2>/dev/null)"; fi
  [ "$id" = default ] && id="$(holder)"
  if [ "${1:-}" = --usage ]; then status_line "$id"; return 0; fi
  [ -n "$id" ] || return 0
  if [ "$inside" = 1 ] || [ "$id" != default ]; then printf '%s' "$(label "$id")"; fi   # a shell prompt stays quiet on #1
}

usage() {
  cat <<EOF
ccp $VERSION — several Claude Code accounts on one computer, no logging in again

  ccp setup                     once per computer: shell, status line, Claude Code plugin, service   (--undo)
  ccp statusline [on|off]       every account's limits under Claude Code's prompt, or not (on by default; ccp setup keeps
                                your choice). Without on|off: whether it is on. Sessions take it when they read settings again

  ccp add [name] [-N]           new profile at the end, or at number N (the rest move down); signs in once
                                [--isolated] [--no-login] [--email you@x.com] [--sso] [--console]
  ccp ls                        profiles by number, their accounts and plans, folder rules
  ccp usage [--json]            each account's limits: used, left, when they reset
  ccp top [--every 60]          the same, live in the terminal (r refresh, q quit)
  ccp use <n|name>              that account's login in ~/.claude: every session stays put and uses it (ccp use 1: #1's own)
  ccp here <n|name> [dir]       this folder and everything in it uses that profile   (ccp here --rm [dir])
  ccp mv <n|name> <N>           move a profile to number N
  ccp which [dir]               which profile a claude run here would use, and why
  ccp run [-p n|name] [-- args] run Claude Code with the profile for here (or -p)
  ccp sw <n|name>               ccp use n, then the last conversation here goes on
  ccp service start [--at 99]   in the background: when the account in use is full, ~/.claude takes the login of the
                                next one with room; sessions stay where they are   (stop · status)
  ccp watch [--at 99]           the same in this terminal
  ccp config [key value]        at <percent> (99) · respawn on|off (on) · continue on|off (on) · statusline on|off (on) ·
                                hook on|off (on): when to switch, whether running sessions restart in place to take the new
                                login, whether a cut-off one goes on, whether the status line shows every account's limits,
                                whether a session that hits a usage limit makes ccp switch at once (Claude Code's StopFailure hook)
  ccp env [n|name]              eval "\$(ccp env 2)": pin this shell to a profile
  ccp login <n|name>            sign a profile in again
  ccp rm <n|name> [--yes]       sign out and delete a profile
  ccp init zsh|bash             add  eval "\$(ccp init zsh)"  to ~/.zshrc: plain \`claude\` follows the rules
  ccp prompt [--usage]          "#2 work" for your shell prompt; --usage: every account's limits for Claude Code's status line
  inside Claude Code: ccp sw 2 (or /ccp:switch 2) puts #2's login in ~/.claude: this session and every other one keep
  running where they are (background sessions at once; a terminal that runs claude through ccp reopens in place)

#1 is your normal ~/.claude. Folder: CCP_PROFILE > folder rule > ~/.claude. Profiles live in $CCP_HOME.
EOF
}

main() {
  local c="${1:-help}"; [ $# -gt 0 ] && shift
  case "$c" in
    add) cmd_add "$@" ;;
    mv|move) cmd_mv "$@" ;;
    login) cmd_login "$@" ;;
    ls|list) cmd_ls ;;
    use) cmd_use "$@" ;;
    here) cmd_here "$@" ;;
    which) cmd_which "$@" ;;
    env) cmd_env "$@" ;;
    run) cmd_run "$@" ;;
    sw|switch) cmd_sw "$@" ;;
    _respawn) cmd__respawn "$@" ;;
    limit-hit) cmd_limit_hit ;;
    _limit_hit) cmd__limit_hit ;;
    watch) cmd_watch "$@" ;;
    service) cmd_service "$@" ;;
    config) cmd_config "$@" ;;
    usage) cmd_usage once "$@" ;;
    top) cmd_usage top "$@" ;;
    rm|remove) cmd_rm "$@" ;;
    init) cmd_init "$@" ;;
    setup) cmd_setup "$@" ;;
    prompt) cmd_prompt "$@" ;;
    statusline) cmd_statusline "$@" ;;
    -v|--version|version) say "ccp $VERSION" ;;
    -h|--help|help) usage ;;
    *) usage >&2; exit 2 ;;
  esac
}

main "$@"; exit $?   # on one line: bash never reads past it, even if this file is replaced while it runs
