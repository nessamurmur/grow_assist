#!/bin/sh
set -eu

root=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
leader=""
bundle="$root/priv/static/client.js"
had_bundle=0
if [ -e "$bundle" ]; then had_bundle=1; fi

cleanup_test() {
  if [ -n "$leader" ]; then
    /bin/kill -s KILL -- -"$leader" 2>/dev/null || true
  fi
  if [ -s "$tmp/child" ]; then
    /bin/kill -s KILL -- -"$(cat "$tmp/child")" 2>/dev/null || true
  fi
  if [ "$had_bundle" -eq 0 ]; then rm -f "$bundle"; fi
  rm -rf "$tmp"
}
trap cleanup_test EXIT

cat > "$tmp/gleam" <<'STUB'
#!/bin/sh
if [ "$#" -gt 1 ]; then
  if [ ! -s ../priv/static/client.js ]; then echo "// test bundle" > ../priv/static/client.js; fi
  exit 0
fi
echo "$$" > "$FIXTURE/child"
exec node "$FIXTURE/server.cjs"
STUB
cat > "$tmp/server.cjs" <<'STUB'
const { createServer } = require("node:http")
const { writeFileSync } = require("node:fs")
const server = createServer((req, res) => res.end("ready"))
server.listen(Number(process.env.PORT), "127.0.0.1")
process.on("SIGTERM", () => {
  server.close(() => {
    writeFileSync(process.env.FIXTURE + "/stopped", "")
    process.exit(0)
  })
})
STUB
cat > "$tmp/npm" <<'STUB'
#!/bin/sh
exit 0
STUB
cat > "$tmp/npx" <<'STUB'
#!/bin/sh
touch "$FIXTURE/scanning"
exec sleep 60
STUB
chmod +x "$tmp/gleam" "$tmp/npm" "$tmp/npx"

port=$(node -e 'const s = require("node:net").createServer(); s.listen(0, "127.0.0.1", () => { console.log(s.address().port); s.close() })')
# Reset the SIGINT disposition inherited from the background launch.
FIXTURE="$tmp" TMPDIR="$tmp" PATH="$tmp:$PATH" PORT="$port" A11Y_BASE_URL= \
  perl -e '$SIG{INT} = "DEFAULT"; exec @ARGV or die $!' \
  setsid dash "$root/scripts/a11y.sh" > "$tmp/runner.log" 2>&1 &
leader=$!

i=0
while [ ! -f "$tmp/scanning" ] && [ "$i" -lt 100 ]; do
  i=$((i + 1))
  sleep 0.1
done
if [ ! -f "$tmp/scanning" ]; then
  cat "$tmp/runner.log" >&2
  exit 1
fi

/bin/kill -s INT -- -"$leader"
status=0
wait "$leader" || status=$?
leader=""
test "$status" -eq 130
if [ ! -f "$tmp/stopped" ] || kill -0 "$(cat "$tmp/child")" 2>/dev/null; then
  echo "a11y.sh did not terminate its server with SIGTERM" >&2
  exit 1
fi
test -z "$(find "$tmp" -name 'grow-assist-a11y.*' -print)"
echo "a11y interrupt cleanup ok"
