#!/bin/bash
# Claude Code statusline script
# Reads the statusline JSON from stdin, plus the login account from
# $CLAUDE_CONFIG_DIR/.claude.json, and displays:
#   env | user@host:dir | branch | worktree | account | model | ctx | 5h | 7d

if ! command -v jq >/dev/null 2>&1; then
  exit 0
fi

input=$(cat)

# Execution environment detection
env_label=""
if [ "${SANDBOX_RUNTIME:-}" = "1" ] || [ "${CLAUDE_CODE_BUBBLEWRAP:-}" = "1" ]; then
  env_label="Sandbox"
elif [ -f /.dockerenv ] || [ -n "${REMOTE_CONTAINERS:-}" ]; then
  env_label="DevContainer"
fi

# Working directory (last 2 segments)
cwd=$(echo "$input" | jq -r '.cwd // empty')
[[ -z "$cwd" ]] && cwd="$PWD"
short_dir=$(echo "$cwd" | awk -F'/' '{if(NF>=2) print $(NF-1)"/"$NF; else print $NF}')

# Git branch
branch=$(git -C "$cwd" branch --show-current 2>/dev/null)

# Git worktree directory name. A linked worktree has its own git dir while the
# common dir stays with the main checkout, so the two differ there and match
# everywhere else.
# Not the default path format: from a subdirectory git reports the git dir as
# absolute and the common dir as relative, so the main checkout would differ too.
worktree=""
dirs=$(git -C "$cwd" rev-parse --path-format=absolute --git-dir --git-common-dir 2>/dev/null)
git_dir=${dirs%%$'\n'*}
common_dir=${dirs#*$'\n'}
if [ -n "$git_dir" ] && [ "$git_dir" != "$common_dir" ]; then
  toplevel=$(git -C "$cwd" rev-parse --show-toplevel 2>/dev/null)
  if [ -n "$toplevel" ]; then worktree=$(basename "$toplevel"); fi
fi

# Model display name
model=$(echo "$input" | jq -r '.model.display_name // empty')

# Context used percentage
ctx_pct=$(echo "$input" | jq -r '.context_window.used_percentage // empty')

# Rate limits
five_hour=$(echo "$input" | jq -r '.rate_limits.five_hour.used_percentage // empty')
seven_day=$(echo "$input" | jq -r '.rate_limits.seven_day.used_percentage // empty')

# Hostname
host=$(hostname -s 2>/dev/null || hostname)

# Claude login account (switches with CLAUDE_CONFIG_DIR).
# Display form is controlled by CLAUDE_STATUSLINE_ACCOUNT:
#   masked (default) | full | domain | off
account_mode="${CLAUDE_STATUSLINE_ACCOUNT:-masked}"
account_raw=""
account_marker=""
case "$account_mode" in
  masked|full|domain|off) ;;
  # An unrecognized value is a typo in a knob that hides an address, so keep the
  # address off the screen and say the mode was not understood.
  *) account_marker="?mode"; account_mode="off" ;;
esac
if [ "$account_mode" != "off" ]; then
  # "off" is handled here rather than in format_account: skipping the read keeps
  # the address out of the process entirely.
  if ! account_raw=$(jq -r '.oauthAccount.emailAddress // empty' \
    "${CLAUDE_CONFIG_DIR:-$HOME}/.claude.json" 2>/dev/null); then
    # The config file is missing, unreadable, or not valid JSON. Say so instead
    # of dropping the segment, which would look identical to "off" and to an
    # API-key login that has no account to show. The statusline hides stderr and
    # blanks the whole line on a non-zero exit, so the report has to go inline.
    # Run `claude --debug` for the underlying error.
    account_marker="?"
  fi
fi

# $1=address, $2=mode → formatted address on stdout (empty if nothing to show)
format_account() {
  local addr="$1" mode="$2" local_part domain out
  [ -n "$addr" ] || return 0
  case "$addr" in
    ?*@?*) local_part="${addr%%@*}"; domain="${addr#*@}" ;;
    *)     local_part="$addr"; domain="" ;;
  esac
  case "$mode" in
    full)
      out="$addr"
      ;;
    domain)
      # Domain only — omit the segment entirely when there is no domain
      if [ -n "$domain" ]; then out="@${domain}"; fi
      ;;
    *)
      # masked: keep the address off shared screens, screenshots, and recordings
      # while still telling two logins apart. Only the first character of the
      # local part survives, the mask is fixed-width so the original length
      # cannot be read back, and a single-character local part is masked whole.
      if [ "${#local_part}" -le 1 ]; then
        out="***"
      else
        out="${local_part:0:1}***"
      fi
      if [ -n "$domain" ]; then out="${out}@${domain}"; fi
      ;;
  esac
  printf '%s' "$out"
}

account=$(format_account "$account_raw" "$account_mode")
if [ -n "$account_marker" ]; then account="$account_marker"; fi

# ANSI colors
red='\033[31m'
cyan='\033[96m'
blue='\033[94m'
magenta='\033[95m'
yellow='\033[33m'
green='\033[32m'
sep='\033[37m'
reset='\033[0m'

# Fine bar with gradient color (green → yellow → red)
bar_for_pct() {
  local raw="$1"
  local pct=${raw%%.*}
  # 空文字や非数値は 0 として扱う
  if ! [[ "$pct" =~ ^[0-9]+$ ]]; then
    pct=0
  fi
  local color width=10
  if [ "$pct" -ge 80 ] 2>/dev/null; then
    color="$red"
  elif [ "$pct" -ge 50 ] 2>/dev/null; then
    color="$yellow"
  else
    color="$green"
  fi
  local blocks=(' ' '▏' '▎' '▍' '▌' '▋' '▊' '▉')
  local filled=$((pct * width))
  local full=$((filled / 100))
  local frac=$(( (filled - full * 100) * 8 / 100 ))
  local bar="" i
  for ((i=0; i<full && i<width; i++)); do bar="${bar}█"; done
  if [ "$full" -lt "$width" ]; then
    if [ "$frac" -gt 0 ]; then
      bar="${bar}${blocks[$frac]}"
    fi
    local remaining=$((width - full - (frac > 0 ? 1 : 0)))
    for ((i=0; i<remaining; i++)); do bar="${bar}░"; done
  fi
  printf '%b' "${color}${bar}${reset} ${pct}%"
}

# Build output: 2 lines
# Line 1: env | user@host:dir | branch | worktree | account
user=$(whoami 2>/dev/null || echo "$USER")
line1=""
if [ -n "$env_label" ]; then line1="📦 ${red}${env_label}${sep} | "; fi
line1="${line1}🏠 ${cyan}${user}${sep}@${cyan}${host}${sep}:${blue}${short_dir}"
if [ -n "$branch" ]; then line1="${line1}${sep} | 🌿 ${magenta}${branch}"; fi
if [ -n "$worktree" ]; then line1="${line1}${sep} | 🌳 ${green}${worktree}"; fi
if [ -n "$account" ]; then line1="${line1}${sep} | 📧 ${cyan}${account}"; fi
line1="${line1}${reset}"

# Line 2: model | ctx | 5h | 7d (Fine Bar style)
line2=""
if [ -n "$model" ]; then line2="🤖 ${yellow}${model}${reset}"; fi
if [ -n "$ctx_pct" ]; then line2="${line2}${sep} | ${reset}🧠 ctx $(bar_for_pct "$ctx_pct")"; fi
if [ -n "$five_hour" ]; then line2="${line2}${sep} | ${reset}⏱️ 5h $(bar_for_pct "$five_hour")"; fi
if [ -n "$seven_day" ]; then line2="${line2}${sep} | ${reset}📅 7d $(bar_for_pct "$seven_day")"; fi

printf '%b\n%b' "$line1" "$line2"
