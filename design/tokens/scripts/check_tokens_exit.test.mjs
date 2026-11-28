import assert from "node:assert/strict"
import { exitStatus } from "./check_tokens.mjs"

assert.equal(exitStatus({ stylesheetFails: 9, focusFails: 0, pairFails: 0 }), 1)
assert.equal(exitStatus({ stylesheetFails: 0, focusFails: 1, pairFails: 0 }), 1)
assert.equal(exitStatus({ stylesheetFails: 0, focusFails: 0, pairFails: 1 }), 1)
assert.equal(exitStatus({ stylesheetFails: 0, focusFails: 0, pairFails: 0 }), 0)

console.log("check_tokens exit status ok")
