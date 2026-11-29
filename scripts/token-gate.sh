#!/bin/sh
# Serve Grow Assist and run the token contrast checker against the HTTP CSS.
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
base="http://127.0.0.1:${port}"

if curl -fsS --max-time 2 "$base/" -o /dev/null 2>/dev/null; then
  echo "port ${port} is already in use at ${base}. Stop that server before the token gate." >&2
  exit 1
fi

started=0
log=""
pid=""

cleanup() {
  rm -f -- "$log"
  if [ "$started" -ne 1 ] || [ -z "$pid" ]; then
    return
  fi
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
trap 'exit 130' INT
trap 'exit 143' TERM

log=$(mktemp "${TMPDIR:-/tmp}/grow-assist-tokens.XXXXXX")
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
  if curl -fsS --max-time 2 "$base/static/styles.css" -o /dev/null 2>/dev/null; then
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
  echo "grow assist did not serve $base/static/styles.css" >&2
  cat "$log" >&2 || true
  exit 1
fi

GROW_ASSIST_URL="$base" node design/tokens/scripts/check_tokens.mjs
