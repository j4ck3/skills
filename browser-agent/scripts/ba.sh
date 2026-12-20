#!/usr/bin/env bash
# Wrapper for the browser-agent stack on tower (browser-use + Bitwarden aac).
# Runs on the tower host, where the docker CLI lives.
#
#   ba.sh py [--creds DOMAIN] [-w DIR]   run a browser-use Python script read from stdin;
#                                        --creds injects AAC_USERNAME/AAC_PASSWORD/AAC_TOTP/...
#                                        from Bitwarden via `aac run --env-all`
#   ba.sh shot [NAME] [--full]           screenshot the attached tab; prints the DSH-readable path
#   ba.sh sh CMD...                      run a shell command in the agent container
#   ba.sh status                         aac pairing + browser-use doctor + open tabs
set -eu
C=browser-agent
X="docker exec -i -u browseruse"
SHOTS_HOST=/srv/appdata/t3code/home/.dsh/cache/browser-agent
SHOTS_DSH=/home/t3/.dsh/cache/browser-agent
WS_HOST=/srv/appdata/browser-agent/workspace

cmd=${1:-}; [ $# -gt 0 ] && shift
case "$cmd" in
  py)
    domain=; dir=/workspace
    while [ $# -gt 0 ]; do
      case "$1" in
        --creds) domain=$2; shift 2 ;;
        -w) dir=$2; shift 2 ;;
        *) echo "unknown arg: $1" >&2; exit 2 ;;
      esac
    done
    if [ -n "$domain" ]; then
      # aac writes its tracing lines to stdout; drop the INFO ones, keep errors and the exit code
      set -o pipefail
      $X -w "$dir" $C aac run --domain "$domain" --env-all -- browser-use \
        | { grep -v 'INFO.*aac::' || true; }
    else
      $X -w "$dir" $C browser-use
    fi
    ;;
  shot)
    name=${1:-shot}; full=False
    [ "${2:-}" = "--full" ] && full=True
    # A hidden tab never renders, so on timeout bring the attached tab to front and retry.
    $X $C browser-use >/dev/null <<PY
try:
    capture_screenshot("/workspace/.shot.png", full=$full)
except RuntimeError:
    activate_tab(current_tab()); wait(1)
    capture_screenshot("/workspace/.shot.png", full=$full)
PY
    mkdir -p "$SHOTS_HOST"
    mv "$WS_HOST/.shot.png" "$SHOTS_HOST/$name.png"
    chown -R 1000:100 "$SHOTS_HOST"
    echo "$SHOTS_DSH/$name.png"
    ;;
  sh)
    $X -w /workspace $C sh -c "$*"
    ;;
  status)
    $X $C aac connections list 2>&1 | sed 's/\x1b\[[0-9;]*m//g'
    echo 'print(list_tabs())' | $X $C browser-use
    ;;
  *)
    sed -n '2,12p' "$0"; exit 2 ;;
esac
