#!/bin/sh
# Score the eval suite. Exit 0 when every case passes, and exit 1 when a case fails.
# Replies are stubs. No provider is called and no API key is read.
set -eu

root=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
cd "$root"

if ! command -v gleam >/dev/null 2>&1; then
  if [ -x "$HOME/.local/bin/gleam" ]; then
    export PATH="$HOME/.local/OTP-29.1.1/bin:$HOME/.local/elixir/bin:$HOME/.local/bin:$PATH"
  fi
fi

output=$(gleam run --no-print-progress -m grow_assist/eval)
printf '%s\n' "$output"
code=$(printf '%s\n' "$output" | awk '/^eval_exit / { code = $2 } END { print code }')
case "$code" in
  0) exit 0 ;;
  1) exit 1 ;;
  *)
    echo "eval command did not report eval_exit" >&2
    exit 1
    ;;
esac
