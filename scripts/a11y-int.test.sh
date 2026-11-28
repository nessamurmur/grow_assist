#!/bin/sh
# dash skips an EXIT trap on SIGINT. a11y.sh must still kill its server.
set -eu

root=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
script=$root/scripts/a11y.sh
grep -F "trap cleanup EXIT" "$script" >/dev/null
grep -F "trap 'exit 130' INT" "$script" >/dev/null
grep -F "trap 'exit 143' TERM" "$script" >/dev/null
grep -F "already in use" "$script" >/dev/null

tmp=$(mktemp -d)
log=$tmp/log
child=$tmp/child
runner=$tmp/runner
cleanup_test() {
  if [ -s "$child" ]; then
    pid=$(cat "$child" 2>/dev/null || true)
    if [ -n "$pid" ]; then
      kill -KILL -"$pid" 2>/dev/null || true
    fi
  fi
  rm -rf "$tmp"
}
trap cleanup_test EXIT

cat > "$runner" << 'END'
#!/bin/sh
set -eu
pid=""
cleanup() {
  echo CLEANUP >> "$LOG"
  if [ -n "$pid" ]; then
    kill -TERM -"$pid" 2>/dev/null || true
  fi
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
setsid sleep 90 &
pid=$!
echo "$pid" > "$CHILD"
echo STARTED >> "$LOG"
sleep 30
END
chmod +x "$runner"

# A background job can inherit SIGINT ignored. Reset it before the fixture
# starts, or dash will refuse the INT trap and Ctrl+C will not run cleanup.
LOG=$log CHILD=$child perl -e 'use POSIX (); $SIG{INT} = "DEFAULT"; $SIG{TERM} = "DEFAULT"; exec @ARGV or die $!' setsid "$runner" &
leader=$!
i=0
while [ "$i" -lt 50 ]; do
  if [ -s "$log" ] && grep -q STARTED "$log"; then
    break
  fi
  i=$((i + 1))
  sleep 0.1
done
if ! grep -q STARTED "$log"; then
  echo "interrupt fixture did not start" >&2
  exit 1
fi

/bin/kill -s INT -- -"$leader" 2>/dev/null || true
i=0
while [ "$i" -lt 25 ]; do
  if ! kill -0 "$leader" 2>/dev/null; then
    break
  fi
  i=$((i + 1))
  sleep 0.2
done

if ! grep -q CLEANUP "$log"; then
  echo "SIGINT did not run cleanup" >&2
  exit 1
fi
child_pid=$(cat "$child")
if kill -0 "$child_pid" 2>/dev/null; then
  echo "server process group survived SIGINT" >&2
  exit 1
fi
echo "a11y interrupt cleanup ok"
