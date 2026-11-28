#!/bin/sh
# Build the client, serve the app, and run the axe gate plus Lighthouse.
# No model is called and no API key is read.
set -eu

root=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
cd "$root"

if ! command -v gleam >/dev/null 2>&1; then
  if [ -x "$HOME/.local/bin/gleam" ]; then
    export PATH="$HOME/.local/OTP-29.1.1/bin:$HOME/.local/elixir/bin:$HOME/.local/bin:$PATH"
  fi
fi

port=${PORT:-8080}
if [ -n "${A11Y_BASE_URL:-}" ]; then
  base=$A11Y_BASE_URL
  own_server=0
else
  base="http://127.0.0.1:${port}"
  own_server=1
fi

# A server already on this port is not the build under test. Scanning it
# can pass a view the current tree no longer renders.
if [ "$own_server" -eq 1 ] && curl -fsS --max-time 2 "$base/" -o /dev/null 2>/dev/null; then
  echo "port ${port} is already in use at ${base}. Stop that server, or set A11Y_BASE_URL to scan it on purpose." >&2
  exit 1
fi

(cd client && gleam run -m lustre/dev build --outdir=../priv/static --no-html)
test -s priv/static/client.js

started=0
log=""
pid=""

cleanup() {
  rm -f -- "$log"
  if [ "$started" -ne 1 ] || [ -z "$pid" ]; then
    return
  fi
  # gleam run waits on erl. Signalling the launcher alone leaves the VM
  # listening, and the next run would scan that stale server.
  kill -TERM -"$pid" 2>/dev/null || true
  i=0
  while [ "$i" -lt 5 ]; do
    if ! kill -0 -"$pid" 2>/dev/null; then
      return
    fi
    i=$((i + 1))
    sleep 1
  done
  kill -KILL -"$pid" 2>/dev/null || true
}
trap cleanup EXIT
# dash does not run EXIT when the script's process group receives SIGINT.
# Exiting from INT and TERM runs cleanup, which kills the server group.
trap 'exit 130' INT
trap 'exit 143' TERM

if [ "$own_server" -eq 1 ]; then
  log=$(mktemp "${TMPDIR:-/tmp}/grow-assist-a11y.XXXXXX")
  started=1
  if command -v setsid >/dev/null 2>&1; then
    PORT="$port" setsid gleam run >"$log" 2>&1 &
    pid=$!
  else
    PORT="$port" perl -e 'use POSIX (); POSIX::setsid(); exec @ARGV or die $!' gleam run >"$log" 2>&1 &
    pid=$!
  fi
  ready=0
  i=0
  while [ "$i" -lt 120 ]; do
    if curl -fsS --max-time 2 "$base/" -o /dev/null 2>/dev/null; then
      ready=1
      break
    fi
    if ! kill -0 "$pid" 2>/dev/null; then
      break
    fi
    i=$((i + 1))
    sleep 2
  done
  if [ "$ready" -ne 1 ]; then
    echo "grow assist did not serve $base" >&2
    cat "$log" >&2 || true
    exit 1
  fi
fi

cd "$root/a11y"
if [ ! -d node_modules/@playwright/test ]; then
  npm ci
fi
npx playwright install chromium

if [ -z "${CHROME_PATH:-}" ]; then
  CHROME_PATH=$(node -p 'require("@playwright/test").chromium.executablePath()' 2>/dev/null || true)
  if [ ! -x "${CHROME_PATH:-}" ]; then
    if [ -x "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" ]; then
      CHROME_PATH="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
    elif [ -x /usr/bin/google-chrome ]; then
      CHROME_PATH=/usr/bin/google-chrome
    else
      CHROME_PATH=""
    fi
  fi
  if [ -n "$CHROME_PATH" ]; then
    export CHROME_PATH
  fi
fi

export A11Y_BASE_URL="$base"
set +e
npx playwright test
axe_status=$?
npx lhci autorun
lighthouse_status=$?
set -e

if [ "$axe_status" -ne 0 ]; then
  exit "$axe_status"
fi
exit "$lighthouse_status"
