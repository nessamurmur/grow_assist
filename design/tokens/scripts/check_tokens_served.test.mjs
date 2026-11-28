import assert from "node:assert/strict"
import { createServer } from "node:http"
import { readServedSheet, servedFailures } from "./check_tokens.mjs"

const generated = `:root {
  --component-focus-ring: #10b981;
  --component-focus-gapShadow: 0px 0px 0px 2px #022c22;
  --component-focus-ringShadow: 0px 0px 0px 5px #10b981;
}
`

const focus = `textarea:focus-visible,
input:focus-visible,
.stage-card:focus-visible,
.btn-primary:focus-visible {
    outline: 3px solid var(--component-focus-ring);
    outline-offset: 2px;
    box-shadow: var(--component-focus-gapShadow), var(--component-focus-ringShadow);
}
@media (forced-colors: active) {
    textarea:focus-visible,
    input:focus-visible,
    .stage-card:focus-visible,
    .btn-primary:focus-visible {
        outline-color: Highlight;
        box-shadow: none;
    }
}
`

let styles = focus
let tokens = generated

const server = createServer((request, response) => {
  const body = request.url === "/static/tokens.css" ? tokens : request.url === "/static/styles.css" ? styles : null
  if (body == null) {
    response.writeHead(404)
    response.end()
    return
  }
  response.writeHead(200, { "content-type": "text/css" })
  response.end(body)
})

await new Promise((resolve) => server.listen(0, "127.0.0.1", resolve))
const base = `http://127.0.0.1:${server.address().port}`

async function gate() {
  const served = await readServedSheet(base)
  return servedFailures({ ...served, generated })
}

const passed = await gate()
assert.deepEqual(passed, [], "restored sheet should pass")
console.log("focus ring restored: pass")
console.log("token name restored: pass")

styles = focus.replace("box-shadow: var(--component-focus-gapShadow), var(--component-focus-ringShadow);", "")
const ringRemoved = await gate()
assert.ok(ringRemoved.some((line) => line.includes("two-band focus ring")), ringRemoved.join("\n"))
console.log("focus ring removed: fail")
console.log(ringRemoved.filter((line) => line.includes("focus ring")).join("\n"))

styles = focus
const restored = await gate()
assert.deepEqual(restored, [])
console.log("focus ring restored: pass")

const generatedWithoutRing = generated.replace("  --component-focus-ring: #10b981;\n", "")
tokens = generatedWithoutRing
const tokenRemoved = servedFailures({ styles, tokens, generated: generatedWithoutRing })
assert.ok(tokenRemoved.some((line) => line.includes("--component-focus-ring is missing")), tokenRemoved.join("\n"))
console.log("token name removed: fail")
console.log(tokenRemoved.find((line) => line.includes("missing from the token JSON")))

tokens = generated
styles = focus.replace("var(--component-focus-ring)", "var(--component-focus-missing)")
const varRemoved = await gate()
assert.ok(varRemoved.some((line) => line.includes("var(--component-focus-missing)")), varRemoved.join("\n"))
console.log("var() name removed: fail")
console.log(varRemoved.find((line) => line.includes("var(--component-focus-missing)")))

styles = focus
const bothRestored = await gate()
assert.deepEqual(bothRestored, [])
console.log("token name restored: pass")

server.close()
