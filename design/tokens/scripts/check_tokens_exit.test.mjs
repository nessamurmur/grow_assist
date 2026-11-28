import assert from "node:assert/strict"
import { execFile } from "node:child_process"
import { cpSync, existsSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs"
import { createServer } from "node:http"
import { tmpdir } from "node:os"
import { join } from "node:path"

const tmp = mkdtempSync(join(tmpdir(), "check-tokens-"))
const staticDir = new URL("../../../priv/static/", import.meta.url)
const styles = readFileSync(new URL("styles.css", staticDir), "utf8")
const tokens = readFileSync(new URL("tokens.css", staticDir), "utf8")
let servedStyles = styles
const server = createServer((request, response) => {
  if (request.url === "/static/styles.css") response.end(servedStyles)
  else if (request.url === "/static/tokens.css") response.end(tokens)
  else response.writeHead(404).end()
})

try {
  cpSync(new URL("../", import.meta.url), tmp, { recursive: true })
  await new Promise((resolve) => server.listen(0, "127.0.0.1", resolve))
  const env = { ...process.env, GROW_ASSIST_URL: `http://127.0.0.1:${server.address().port}` }
  const run = () => new Promise((resolve) => {
    execFile(process.execPath, [join(tmp, "scripts/check_tokens.mjs")], { env, timeout: 10000 },
      (error, stdout, stderr) => resolve({ status: error ? error.code : 0, stdout, stderr }))
  })

  const good = await run()
  assert.equal(good.status, 0, good.stdout + good.stderr)
  assert.match(good.stdout, /stylesheet fails 0/)
  const report = join(tmp, "build/stylesheet-contrast.tsv")
  const goodRows = readFileSync(report, "utf8")
  assert.match(goodRows, /^product link\ttext\t4\.5\t5\.48\t.*\tpass\t/m)
  assert.match(goodRows, /^product link hover\ttext\t4\.5\t7\.68\t.*\tpass\t/m)

  servedStyles = styles.replace(
    "background: var(--primitive-color-green-700);",
    "background: var(--primitive-color-green-500);",
  )
  const bad = await run()
  assert.equal(bad.status, 1, bad.stdout + bad.stderr)
  assert.match(bad.stdout, /served CSS checks failed 0/)
  assert.match(bad.stdout, /stylesheet fails 1/)
  assert.match(readFileSync(report, "utf8"), /^product link\ttext\t4\.5\t2\.54\t.*\tfail\t/m)
  console.log(bad.stdout.trim())

  writeFileSync(join(tmp, "grow_assist.resolver.json"), "{")
  const malformed = await run()
  assert.equal(malformed.status, 1)
  for (const name of ["contrast", "focus-contrast", "stylesheet-contrast"]) {
    for (const extension of ["json", "tsv"]) {
      assert.equal(existsSync(join(tmp, "build", `${name}.${extension}`)), false)
    }
  }
  console.log("invalid token JSON leaves no contrast reports")
} finally {
  server.close()
  rmSync(tmp, { recursive: true, force: true })
}
